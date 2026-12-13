import Foundation

enum AgyProvider {
    // https://antigravity.google/docs/cli/commands/usage/
    static func load() -> MeterReading {
        let files = FileManager.default
        let paths = [
            files.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/agy").path,
            "/opt/homebrew/bin/agy", "/usr/local/bin/agy"
        ]
        guard let path = paths.first(where: files.isExecutableFile(atPath:)) else {
            return MeterReading([], source: "暂无数据", detail: "找不到 Antigravity 命令行工具 agy。",
                                englishDetail: "Couldn’t find the Antigravity CLI (agy).")
        }
        let executable = URL(fileURLWithPath: path)
        // Older releases lack the usage subcommand. Never route text to a prompt.
        guard let version = LocalCLI.run(executable: executable, arguments: ["--version"]),
              let text = String(data: version, encoding: .utf8),
              let range = text.range(of: #"[0-9]+\.[0-9]+\.[0-9]+"#, options: .regularExpression),
              String(text[range]).compare("1.5.22", options: .numeric) != .orderedAscending else {
            return MeterReading([], source: "版本待检查", detail: "请确认 agy 版本为 1.5.22 或更高。",
                                englishDetail: "Check that agy is version 1.5.22 or later.")
        }
        guard let data = LocalCLI.run(executable: executable, arguments: ["usage", "--json"]),
              let reading = parse(data) else {
            return MeterReading([], source: "暂无数据", detail: """
                暂时无法获取 Antigravity 配额。
                请检查网络与登录状态，并在终端运行 agy usage 核对。使用 Gemini API 密钥登录时，此命令不提供配额。
                """, englishDetail: """
                Couldn’t load Antigravity quotas.
                Check your connection and sign-in status, then run agy usage in Terminal. This command can’t show quotas when you sign in with a Gemini API key.
                """)
        }
        return reading
    }

    private struct Response: Decodable {
        let command: Command
        struct Command: Decodable { let data: Payload }
        struct Payload: Decodable { let groups: [Group] }
        struct Group: Decodable {
            let name: String
            let buckets: [Bucket]
            var title: String {
                switch name.lowercased() {
                case "gemini models": return "Gemini"
                case "claude and gpt models": return "Claude/GPT"
                default: return name
                }
            }
        }
        struct Bucket: Decodable {
            let window: String?
            let remaining_fraction: Double?
            let reset_time: String?
        }
    }

    static func parse(_ data: Data, now: Date = Date()) -> MeterReading? {
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else { return nil }
        let iso = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var lines: [MeterLine] = []
        let groups = response.command.data.groups
        for group in groups {
            for (window, label, english) in [("5h", "5 小时", "5h"), ("weekly", "7 天", "7d")] {
                guard let limit = group.buckets.first(where: { $0.window == window }),
                      let remaining = limit.remaining_fraction, (0...1).contains(remaining) else { continue }
                let reset = limit.reset_time.flatMap { iso.date(from: $0) ?? fractional.date(from: $0) }
                if let reset, reset <= now { continue }
                let used = 1 - remaining
                lines.append(MeterLine("\(group.title) · \(label)", percent(used), fraction: used, reset: reset,
                                       englishTitle: "\(group.title) · \(english)"))
            }
        }
        guard !lines.isEmpty else { return nil }
        let names = groups.map(\.name)
        var detail = """
            Antigravity 按模型组计算用量，同组模型共享额度。当前分组为 \(names.joined(separator: "、"))。
            通过 agy usage --json 查询，用 100% 减去剩余比例得到已用比例。部分额度可能没有重置时间。
            """
        var english = """
            Models in each Antigravity group share a quota. Current groups include \(names.joined(separator: ", ")).
            Usage is 100% minus the remaining percentage reported by agy usage --json. Some windows have no reset time.
            """
        if lines.count < groups.reduce(0, { $0 + $1.buckets.count }) {
            detail += "\n仅显示仍有效且提供剩余比例的 5 小时与 7 天额度。"
            english += "\nOnly active 5-hour and 7-day windows with a reported balance appear here."
        }
        return MeterReading(lines, source: "额度已用", detail: detail, asOf: now, englishDetail: english)
    }

    private static func percent(_ fraction: Double) -> String {
        let tenths = Int((fraction * 1000).rounded())
        if tenths == 0 && fraction > 0 { return "<0.1%" }
        if tenths == 1000 && fraction < 1 { return ">99.9%" }
        if tenths % 10 == 0 { return "\(tenths / 10)%" }
        return "\(tenths / 10).\(tenths % 10)%"
    }
}
