import Foundation

enum CodexProvider {
    static func load() -> MeterReading {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let cli = ["/opt/homebrew/bin/codex", "/usr/local/bin/codex", home + "/.local/bin/codex"]
        let desktop = ["/Applications/Codex.app/Contents/Resources/codex",
                       home + "/Applications/Codex.app/Contents/Resources/codex"]
        guard let path = (cli + desktop).first(where: FileManager.default.isExecutableFile(atPath:)) else {
            return MeterReading([], source: "暂无数据", detail: "找不到 Codex CLI 或 Codex 桌面应用。",
                                englishDetail: "Couldn’t find the Codex CLI or desktop app.")
        }
        let executable = URL(fileURLWithPath: path)
        // Old session files survive logout. Check only the standalone CLI's
        // local exit status without parsing or displaying account information.
        let snapshot = latestSnapshot()
        if snapshot != nil, cli.contains(path), !executable.resolvingSymlinksInPath().path.contains(".app/"),
           LocalCLI.run(executable: executable, arguments: ["login", "status"], timeout: 4) == nil {
            return MeterReading([], source: "暂无数据", detail: "无法确认 Codex 登录状态。\n请在终端运行 codex login status 核对。",
                                englishDetail: "Couldn’t verify your Codex sign-in.\nRun codex login status in Terminal to check.")
        }
        if let snapshot, Date().timeIntervalSince(snapshot.date) < 120,
           let fresh = reading(snapshot.limits, asOf: snapshot.date) {
            return fresh
        }
        if let live = fetchLimits(executable: executable) {
            return live
        }
        if let snapshot, let cached = reading(snapshot.limits, asOf: snapshot.date) {
            return cached
        }
        return MeterReading([], source: "暂无数据", detail:
            "暂时无法读取 Codex 额度。\n请检查网络和 Codex CLI 的登录状态。仅使用 API 密钥的账号可能没有订阅额度数据。",
            englishDetail: "Couldn’t load Codex quotas.\nCheck your connection and Codex CLI sign-in. Accounts that use only an API key may have no plan usage data.")
    }

    // The app server uses camelCase. Local event logs use snake_case and
    // window_minutes instead of windowDurationMins. Decode only quota metadata.
    private struct Window: Decodable {
        let usedPercent: Double
        let windowDurationMins: Int?
        let windowMinutes: Int?
        let resetsAt: TimeInterval?

        var title: (String, String)? {
            guard let minutes = windowDurationMins ?? windowMinutes, minutes > 0 else { return nil }
            if minutes % 1440 == 0 { return ("\(minutes / 1440) 天", "\(minutes / 1440)d") }
            if minutes % 60 == 0 { return ("\(minutes / 60) 小时", "\(minutes / 60)h") }
            return ("\(minutes) 分钟", "\(minutes)m")
        }
    }
    private struct Limits: Decodable {
        let limitId: String?
        let primary: Window?
        let secondary: Window?
        var isCodex: Bool { limitId == nil || limitId == "codex" }
    }

    private static func reading(_ limits: Limits, asOf snapshot: Date? = nil) -> MeterReading? {
        let now = Date()
        let lines = [limits.primary, limits.secondary].enumerated().compactMap { index, window -> MeterLine? in
            guard let window, (0...100).contains(window.usedPercent) else { return nil }
            let date = window.resetsAt.map { Date(timeIntervalSince1970: $0) }
            // Do not invent a zero balance after a reset or retain undated old samples.
            if let date, date <= now { return nil }
            if date == nil, let snapshot, now.timeIntervalSince(snapshot) >= 120 { return nil }
            let (title, englishTitle) = window.title ?? (index == 0 ? ("主额度", "Primary") : ("次额度", "Secondary"))
            let percent = window.usedPercent
            let value = String(format: percent == percent.rounded() ? "%.0f%%" : "%.1f%%", percent)
            return MeterLine(title, value, fraction: percent / 100, reset: date, englishTitle: englishTitle)
        }
        guard !lines.isEmpty else { return nil }
        let detail, english: String
        if let snapshot {
            let fresh = now.timeIntervalSince(snapshot) < 120
            detail = (fresh ? "取自最近一次 Codex 本机用量记录。" : "实时查询未取得额度，显示本机最近的有效记录。")
                + "切换账号或在其他设备使用后，快照可能与当前额度不同。"
            english = (fresh ? "Showing the latest local Codex usage record." :
                        "Live usage is unavailable. Showing the last valid local record.")
                + " This snapshot may be out of date if you switched accounts or used Codex on another device."
        } else {
            detail = "通过本机 Codex CLI 查询当前账号的已用额度。只显示服务返回的额度周期。"
            english = "Usage comes from the account signed in to the local Codex CLI. Only the quota windows reported by Codex appear here."
        }
        return MeterReading(lines, source: snapshot == nil ? "额度已用" : "已用 · 快照",
                            detail: detail, asOf: snapshot ?? now, englishDetail: english)
    }

    // https://developers.openai.com/codex/app-server/#6-rate-limits-chatgpt
    private struct Response: Decodable {
        struct Failure: Decodable {
            let code: Int?
            let message: String?
            var needsLogin: Bool {
                let reason = message?.lowercased() ?? ""
                return code == 401 || ["not logged in", "not signed in", "not authenticated",
                                       "login required", "authentication required"].contains(where: reason.contains)
            }
        }
        struct Result: Decodable {
            let rateLimits: Limits?
            let rateLimitsByLimitId: [String: Limits]?
        }
        let id: Int
        let result: Result?
        let error: Failure?
    }

    private static func response(_ data: Data) -> Response? {
        let decoder = JSONDecoder()
        for line in data.split(separator: 10) {
            if let message = try? decoder.decode(Response.self, from: line), message.id == 2 {
                return message
            }
        }
        return nil
    }

    static func parse(_ data: Data) -> MeterReading? {
        guard let message = response(data) else { return nil }
        // A confirmed sign-out must not fall back to a previous account's quota.
        if message.error?.needsLogin == true {
            return MeterReading([], source: "暂无数据", detail: "请登录 Codex 后再刷新。",
                                englishDetail: "Sign in to Codex, then refresh.")
        }
        guard let result = message.result,
              let limits = result.rateLimitsByLimitId?["codex"] ?? result.rateLimits,
              limits.isCodex else { return nil }
        return reading(limits)
    }

    private static func fetchLimits(executable: URL) -> MeterReading? {
        let request = """
        {"id":1,"method":"initialize","params":{"clientInfo":{"name":"usage_float","title":"UsageFloat","version":"1.0.0"}}}
        {"method":"initialized"}
        {"id":2,"method":"account/rateLimits/read"}
        """ + "\n"
        // Closing stdin before the response arrives cancels the read request.
        guard let data = LocalCLI.run(executable: executable, arguments: ["app-server", "--stdio"],
                                      input: Data(request.utf8), timeout: 8,
                                      until: { response($0) != nil }) else { return nil }
        return parse(data)
    }

    private struct Event: Decodable {
        struct Payload: Decodable {
            let type: String
            let rateLimits: Limits
        }
        let timestamp: String
        let type: String
        let payload: Payload
    }

    private struct Snapshot {
        let limits: Limits
        let date: Date
    }

    private static func latestSnapshot() -> Snapshot? {
        let fm = FileManager.default
        let root = ProcessInfo.processInfo.environment["CODEX_HOME"].map { URL(fileURLWithPath: $0) }
            ?? fm.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
        let keys: Set<URLResourceKey> = [.contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey]
        guard let files = fm.enumerator(at: root.appendingPathComponent("sessions"),
                                        includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles]) else { return nil }
        let now = Date()
        let cutoff = now.addingTimeInterval(-7 * 86400)
        var entries = [(URL, Date)]()
        for case let file as URL in files where file.pathExtension == "jsonl" && file.lastPathComponent.hasPrefix("rollout-") {
            guard let attrs = try? file.resourceValues(forKeys: keys), attrs.isRegularFile == true,
                  attrs.isSymbolicLink != true, let date = attrs.contentModificationDate, date > cutoff else { continue }
            entries.append((file, date))
        }
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let marker = Data(#""payload":{"type":"token_count","#.utf8)
        var latest: Snapshot?
        for (url, modified) in entries.sorted(by: { $0.1 > $1.1 }).prefix(16) {
            if let latest, modified < latest.date.addingTimeInterval(-1) { break }
            guard let handle = try? FileHandle(forReadingFrom: url) else { continue }
            defer { try? handle.close() }
            let cap: UInt64 = 512 * 1024
            guard let end = try? handle.seekToEnd(),
                  (try? handle.seek(toOffset: end > cap ? end - cap : 0)) != nil,
                  let data = try? handle.read(upToCount: Int(cap)) else { continue }
            // Skip all unrelated events before decoding, including conversation messages.
            for line in data.split(separator: 10).reversed() where line.count < 32_768 {
                guard line.prefix(256).range(of: marker) != nil,
                      let event = try? decoder.decode(Event.self, from: line),
                      event.type == "event_msg", event.payload.type == "token_count",
                      event.payload.rateLimits.isCodex,
                      let date = iso.date(from: event.timestamp), date > cutoff, date <= now.addingTimeInterval(5) else { continue }
                if date > (latest?.date ?? cutoff) {
                    latest = Snapshot(limits: event.payload.rateLimits, date: date)
                }
                break
            }
        }
        return latest
    }
}
