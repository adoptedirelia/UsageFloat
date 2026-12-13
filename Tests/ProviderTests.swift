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
            try testClaude()
            print("PASS  Claude terminal cleanup, quota windows and reset dates")
            try testAgy()
            print("PASS  AGY conversion, missing fields and window selection")
            try testLocalCLI()
            print("PASS  LocalCLI output, streamed reply and timeout")
        } catch {
            FileHandle.standardError.write(Data("FAIL  \(error)\n".utf8))
            exit(1)
        }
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
        try check(valid?.lines.map(\.value) == ["37.5%", "0%", "100%"], "remaining reported as used")
        try check(valid?.lines.compactMap(\.fraction) == [0.375, 0, 1], "incorrect bar fractions")
        try check(valid?.lines.first?.reset == Date(timeIntervalSince1970: 1_700_002_800), "wrong reset time")
        try check(valid?.lines[1].reset == nil, "invented reset time")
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
