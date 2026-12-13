import Foundation

/// Offline fixtures only. Never call a provider's load() or edit the real user's settings.
@main
struct ProviderTests {
    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ description: String) { self.description = description }
    }

    static func check(_ result: Bool, _ message: String, line: Int = #line) throws {
        if !result { throw Failure("ProviderTests.swift:\(line) — \(message)") }
    }

    static func main() {
        do {
            try testLanguage()
            print("PASS  Language defaults, saved preferences and localized times")
            try testServiceVisibility()
            print("PASS  Service visibility, expiration, zero usage and display order")
            try testClaude()
            print("PASS  Claude terminal cleanup, bilingual quota windows and reset dates")
            try testCodex()
            print("PASS  Codex bilingual windows, fallback labels and response selection")
            try testAgy()
            print("PASS  AGY bilingual quotas, conversion and missing fields")
            try testLocalCLI()
            print("PASS  LocalCLI output, streamed reply and timeout")
        } catch {
            FileHandle.standardError.write(Data("FAIL  \(error)\n".utf8))
            exit(1)
        }
    }

    static func testServiceVisibility() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        func visible(_ data: [Service: MeterReading], disabled: Set<Service> = []) -> [Service] {
            Board.visibleServices(in: data, disabled: disabled, at: now)
        }
        func reading(_ lines: MeterLine...) -> MeterReading {
            MeterReading(lines, source: "Test", detail: "Fixture", asOf: now)
        }
        let zero = MeterLine("5h", "0%", fraction: 0)
        let active = MeterLine("7d", "40%", fraction: 0.4, reset: now.addingTimeInterval(60))
        let expired = MeterLine("5h", "100%", fraction: 1, reset: now.addingTimeInterval(-1))
        let due = MeterLine("7d", "10%", fraction: 0.1, reset: now)
        try check(visible([:]).isEmpty, "empty response should hide every service")
        try check(visible([.codex: reading(MeterLine("7d", "—"))]).isEmpty,
                  "missing usage mistaken for a zero balance")
        try check(visible([.agy: reading(), .claude: reading(), .codex: reading(active)]) == [.codex],
                  "unavailable services appeared alongside a valid quota")
        try check(visible([.agy: reading(zero)]) == [.agy], "a zero usage reading is still valid")
        try check(visible([.claude: reading(expired), .codex: reading(due)]).isEmpty,
                  "expired quotas are still visible")
        let data: [Service: MeterReading] = [.agy: reading(zero), .codex: reading(active),
                                             .claude: reading(expired, active)]
        try check(visible(data) == Service.allCases, "invalid order or mixed-validity service hidden")
        try check(visible(data, disabled: [.codex]) == [.claude, .agy], "disabled service still visible")
        try check(visible(data, disabled: Set(Service.allCases)).isEmpty, "disabled all but panel still has rows")
    }

    static func testLanguage() throws {
        let suite = "UsageFloat.Tests.\(UUID().uuidString)"
        guard let defaults = UserDefaults(suiteName: suite) else { throw Failure("missing test defaults") }
        defer { defaults.removePersistentDomain(forName: suite) }
        func initial(_ preferences: [String]) -> AppLanguage {
            AppLanguage.initial(in: defaults, preferred: preferences)
        }
        try check(initial(["zh-Hans-CN", "en"]) == .chinese, "Chinese system preference ignored")
        try check(initial(["zh-Hant-TW"]) == .chinese, "Chinese region variant not recognized")
        try check(initial(["en-US", "zh"]) == .english && initial(["fr"]) == .english && initial([]) == .english,
                  "language fallback should use the primary locale or English")
        defaults.set(AppLanguage.english.rawValue, forKey: AppLanguage.preferenceKey)
        try check(initial(["zh-CN"]) == .english, "English preference ignored")
        defaults.set(AppLanguage.chinese.rawValue, forKey: AppLanguage.preferenceKey)
        try check(initial(["en-US"]) == .chinese, "Chinese preference ignored")
        defaults.set("unknown", forKey: AppLanguage.preferenceKey)
        try check(initial(["zh-CN"]) == .chinese, "invalid preference did not fall back")

        // Construct a local date so the same fixture works in every time zone.
        let calendar = Calendar(identifier: .gregorian)
        let now = calendar.date(from: DateComponents(year: 2024, month: 7, day: 8, hour: 19, minute: 5))!
        let en = AppLanguage.english, zh = AppLanguage.chinese
        try check(en.date(now) == "Jul 8, 19:05" && zh.date(now) == "7 月 8 日 19:05", "wrong localized dates")
        try check(en.clock(now) == "19:05" && zh.clock(now) == "19:05", "incorrect local time")
        let cases: [(TimeInterval?, String, String)] = [
            (nil, "—", "—"), (0, "Pending", "待刷新"), (59, "<1m", "<1分"),
            (60, "1m", "1分"), (3600, "1h", "1时"), (3720, "1h 2m", "1时2分"),
            (86400, "1d", "1天"), (183600, "2d 3h", "2天3时")
        ]
        for (seconds, english, chinese) in cases {
            let reset = seconds.map { now.addingTimeInterval($0) }
            try check(en.remaining(reset, at: now) == english && zh.remaining(reset, at: now) == chinese,
                      "incorrect countdown for \(english)")
        }
    }

    static func checkTranslation(_ original: MeterReading, titles: [String]) throws {
        let english = original.localized(.english)
        let text = ([english.source, english.detail] + english.lines.map(\.title)).joined(separator: " ")
        let hasChinese = text.unicodeScalars.contains { (0x3400...0x9FFF).contains($0.value) }
        try check(!hasChinese, "untranslated label in \(text)")
        try check(!english.source.isEmpty && !english.detail.isEmpty, "translation lost copy")
        try check(english.lines.map(\.title) == titles, "wrong titles or order")
        try check(english.asOf == original.asOf && english.lines.map(\.reset) == original.lines.map(\.reset),
                  "language change altered reset times or snapshot date")
        try check(english.lines.map(\.value) == original.lines.map(\.value) &&
                  english.lines.map(\.fraction) == original.lines.map(\.fraction), "language change altered usage")
        try check(original.localized(.chinese) == original, "switching back lost original copy")
    }

    static func testClaude() throws {
        let iso = ISO8601DateFormatter()
        // Synthetic plan windows in Chicago, including a reset on leap day.
        let now = iso.date(from: "2024-02-24T13:00:00Z")!
        let screen = """
        Usage tab
        Usage: 0 input, 0 output
        Current session
        24% used
        Resets 9:25am (America/Chicago)
        Current week (all models)
        51% used
        Resets Feb 29 at 4pm (America/Chicago)
        Current week (Example)
        83% used
        Resets Feb 29 at 4pm (America/Chicago)
        What's contributing to your usage?
        Subagents 68%
        Skills 32%
        Usage credits
        92% used
        """
        let decorated = "\u{1B}]0;discard-this-title\u{07}" + screen
            .replacingOccurrences(of: "24% used", with: "\u{1B}[32m24%\u{1B}[0m used")
            .replacingOccurrences(of: "Current week", with: "Current\u{1B}[1Cweek")
        let plain = ClaudeTerminal.clean(Data(decorated.utf8))
        try check(plain == screen, "terminal colors, cursor movement or title left in output")
        guard let reading = ClaudeProvider.parse(plain, now: now) else {
            throw Failure("no Claude plan quotas")
        }
        try checkTranslation(reading, titles: ["Session · 5h", "All models · 7d", "Example · 7d"])
        try check(reading.localized(.chinese).lines.first?.title == "会话 · 5 小时", "missing Chinese session title")
        guard let cached = ClaudeProvider.parse("Cached usage\n" + plain, now: now) else {
            throw Failure("missing Claude snapshot")
        }
        try checkTranslation(cached, titles: ["Session · 5h", "All models · 7d", "Example · 7d"])
        try check(cached.localized(.english).source == "Snapshot" && cached.asOf == nil,
                  "cached reading lost its snapshot label or invented a timestamp")
        try check(reading.lines.map(\.value) == ["24%", "51%", "83%"], "quota order or labels incorrect")
        try check(reading.lines.compactMap(\.fraction) == [0.24, 0.51, 0.83], "incorrect Claude bar fractions")
        try check(reading.lines.last?.title.contains("Example") == true, "missing weekly model name")
        let session = iso.date(from: "2024-02-24T15:25:00Z")!
        let weekly = iso.date(from: "2024-02-29T22:00:00Z")!
        try check(reading.lines.compactMap(\.reset) == [session, weekly, weekly], "wrong reset times")

        for invalid in [
            "", "Usage tab\nLoading…", "Current session\n101% used",
            "Current week (all models)\nWhat's contributing to your usage?\nSkills 33% used",
            "Usage: 0 input, 0 output\nUsage credits\n8% used"
        ] {
            try check(ClaudeProvider.parse(invalid, now: now) == nil, "invalid or unrelated percentage accepted")
        }

        // The UTC year has changed but in Chicago it is still Dec 31, 11:45pm.
        let newYear = """
        Usage tab
        Current session
        0% used
        Resets 12am (America/Chicago)
        Current week (all models)
        100% used
        Resets Jan 4 at 12pm (America/Chicago)
        What's contributing to your usage?
        """
        let rollover = ClaudeProvider.parse(newYear, now: iso.date(from: "2025-01-01T05:45:00Z")!)
        try check(rollover?.lines.compactMap(\.fraction) == [0, 1], "lost boundary percentages")
        try check(rollover?.lines.compactMap(\.reset) == [
            iso.date(from: "2025-01-01T06:00:00Z")!, iso.date(from: "2025-01-04T18:00:00Z")!
        ], "midnight or New Year reset incorrect")
    }

    static func testCodex() throws {
        func parse(_ limits: String) throws -> MeterReading {
            let reply = #"""
            {"id":1,"result":{}}
            {"id":2,"result":{"rateLimits":{"limitId":"codex",\#(limits)}}}
            """#
            guard let reading = CodexProvider.parse(Data(reply.utf8)) else { throw Failure("no Codex quotas") }
            return reading
        }
        let reset = Int(Date().timeIntervalSince1970) + 3600
        let primary = #""primary":{"usedPercent":42,"windowDurationMins":300,"resetsAt":\#(reset)}"#
        let secondary = #""secondary":{"usedPercent":80,"windowDurationMins":10080}"#
        let reading = try parse(primary + "," + secondary)
        try checkTranslation(reading, titles: ["5h", "7d"])
        try check(reading.localized(.chinese).lines.map(\.title) == ["5 小时", "7 天"], "wrong Chinese Codex windows")
        try check(reading.lines.map(\.value) == ["42%", "80%"] && reading.localized(.english).source == "Quota used",
                  "wrong Codex percentages or source")
        try check(reading.lines.first?.reset == Date(timeIntervalSince1970: Double(reset)), "wrong Codex reset")
        try checkTranslation(try parse(#""primary":{"usedPercent":0,"windowDurationMins":75}"#), titles: ["75m"])
        try checkTranslation(try parse(#""primary":{"usedPercent":1},"secondary":{"usedPercent":2}"#),
                             titles: ["Primary", "Secondary"])
    }

    static func testAgy() throws {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        func parse(_ groups: String) -> MeterReading? {
            let payload = #"{"command":{"data":{"groups":[\#(groups)]}}}"#
            return AgyProvider.parse(Data(payload.utf8), now: now)
        }
        let valid = parse(#"""
        {"name":"Gemini Models","buckets":[
          {"window":"5h","remaining_fraction":0.625,"reset_time":"2023-11-14T23:00:00.000Z"},
          {"window":"weekly","remaining_fraction":1}
        ]},
        {"name":"Claude and GPT Models","buckets":[
          {"window":"5h","remaining_fraction":0},
          {"window":"weekly","remaining_fraction":0.75,"reset_time":"2023-11-14T20:00:00Z"}
        ]}
        """#)
        guard let valid else { throw Failure("no AGY quotas") }
        try checkTranslation(valid, titles: ["Gemini · 5h", "Gemini · 7d", "Claude/GPT · 5h"])
        try check(valid.localized(.chinese).lines.last?.title == "Claude/GPT · 5 小时", "missing Chinese group title")
        try check(valid.lines.map(\.value) == ["37.5%", "0%", "100%"], "remaining reported as used")
        try check(valid.lines.compactMap(\.fraction) == [0.375, 0, 1], "incorrect bar fractions")
        try check(valid.lines.first?.reset == Date(timeIntervalSince1970: 1_700_002_800), "wrong reset time")
        try check(valid.lines[1].reset == nil, "invented reset time")
        let invalid = parse(#"""
        {"name":"Unknown","buckets":[
          {"window":"5h"},{"window":"weekly","remaining_fraction":-0.1},
          {"window":"hourly","remaining_fraction":0.25}
        ]}
        """#)
        try check(invalid == nil && parse("") == nil, "missing values must not become usage")
    }

    static func testLocalCLI() throws {
        let cat = URL(fileURLWithPath: "/bin/cat")
        let payload = Data("fixture\n".utf8)
        try check(LocalCLI.run(executable: cat, arguments: [], input: payload, timeout: 2) == payload,
                  "normal CLI output failed")
        let streamed = LocalCLI.run(executable: cat, arguments: [], input: payload, timeout: 2,
                                    until: { $0 == payload })
        try check(streamed == payload, "streaming response failed")
        let start = ProcessInfo.processInfo.systemUptime
        let slow = LocalCLI.run(executable: URL(fileURLWithPath: "/bin/sleep"), arguments: ["6"], timeout: 0.15)
        let elapsed = ProcessInfo.processInfo.systemUptime - start
        try check(slow == nil && elapsed >= 0.1 && elapsed < 3, "timeout failed after \(elapsed) seconds")
    }
}
