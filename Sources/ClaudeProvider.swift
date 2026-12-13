import Foundation

enum ClaudeProvider {
    static func load() -> MeterReading {
        guard let executable = ClaudeTerminal.executable else {
            return MeterReading([], source: "暂无数据", detail: "找不到 Claude Code 命令行工具 claude。",
                                englishDetail: "Couldn’t find the Claude Code CLI (claude).")
        }
        let text = ClaudeTerminal.usage(executable: executable) ?? ""
        if let reading = parse(text) { return reading }
        let reason, english: String
        if text.localizedCaseInsensitiveContains("trust") ||
            ClaudeTerminal.workingDirectory(home: FileManager.default.homeDirectoryForCurrentUser) == nil {
            reason = "未找到可直接打开的 Claude Code 目录。\n请在自己信任的项目中打开 Claude Code，确认 /usage 可用后再刷新。"
            english = "No trusted Claude Code folder found.\nOpen Claude Code in a project you trust. Verify that /usage works, then refresh."
        } else if text.localizedCaseInsensitiveContains("429") || text.localizedCaseInsensitiveContains("rate limit") {
            reason = "Claude 暂时限制了查询频率。\n请稍后刷新，或在菜单中调长刷新间隔。"
            english = "Claude is limiting usage checks.\nTry again later or choose a longer refresh interval in the menu."
        } else {
            reason = "暂时无法获取 Claude 订阅额度。\n请检查 Claude Code 登录和网络，确认 /usage 能显示套餐用量后再刷新。"
            english = "Couldn’t load Claude plan usage.\nCheck your connection and Claude Code sign-in. Verify that /usage shows your plan limits, then refresh."
        }
        return MeterReading([], source: "暂无数据", detail: reason, englishDetail: english)
    }

    private static func match(_ pattern: String, _ text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) else { return nil }
        return (0..<m.numberOfRanges).map { n in
            Range(m.range(at: n), in: text).map { String(text[$0]) } ?? ""
        }
    }

    // The screen-reader UI prints a heading, a percentage and an optional reset line.
    // Strictly pair them so credits, category breakdowns and the session cost cannot
    // be mistaken for plan limits. Keep the last occurrence on terminal repaint.
    static func parse(_ text: String, now: Date = Date()) -> MeterReading? {
        let lines = text.split(whereSeparator: { $0.isNewline })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        var order: [String] = []
        var values = [String: MeterLine]()
        for (i, line) in lines.enumerated() {
            guard let title = match(#"^Current\s+(session|week)(?:\s*\(([A-Za-z0-9 .+&/-]{1,34})\))?\s*:?\s*(.*)$"#, line) else { continue }
            let session = title[1].lowercased() == "session"
            let group = title[2].trimmingCharacters(in: .whitespaces)
            let allModels = group.isEmpty || group.lowercased() == "all models"
            let weekly = group.replacingOccurrences(of: #"(?i)\s+only$"#, with: "", options: .regularExpression)
            let label = session ? "会话 · 5 小时" : (allModels ? "全模型" : weekly) + " · 7 天"
            let englishLabel = session ? "Session · 5h" : (allModels ? "All models" : weekly) + " · 7d"
            let rest = [title[3]] + Array(lines.dropFirst(i + 1).prefix(3))
            let window = rest.prefix { part in
                !part.lowercased().hasPrefix("current ") &&
                !part.lowercased().hasPrefix("what") && !part.lowercased().hasPrefix("usage credits") &&
                !part.lowercased().hasPrefix("extra usage")
            }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
            guard let amount = match(#"^[█▉▊▋▌▍▎▏░▒▓▕▐▰▱⣿⣀━─\s]*([0-9]{1,3}(?:\.[0-9]+)?)\s*%\s*(used|left|remaining)\b"#, window),
                  let number = Double(amount[1]), (0...100).contains(number) else { continue }
            let percent = amount[2].lowercased() == "used" ? number : 100 - number
            let value = String(format: percent == percent.rounded() ? "%.0f%%" : "%.1f%%", percent)
            let reset = resetDate(window, now: now)
            if values[label] == nil { order.append(label) }
            values[label] = MeterLine(label, value, fraction: percent / 100, reset: reset, englishTitle: englishLabel)
        }
        guard !order.isEmpty else { return nil }
        let old = text.localizedCaseInsensitiveContains("as of ") ||
                  text.localizedCaseInsensitiveContains("cached usage")
        var note = "来自 Claude Code 的 /usage。会话额度与周额度分别计算，单独列出的模型还受各自的周额度限制。"
        var english = "Claude Code’s /usage command reports separate session and weekly limits. Models listed individually also have their own weekly limits."
        if old {
            note += "\nClaude 返回了历史快照，实际用量可能已变化。"
            english += "\nClaude returned a cached snapshot. Usage may have changed."
        }
        return MeterReading(order.compactMap { values[$0] }, source: old ? "已用 · 快照" : "额度已用",
                            detail: note, asOf: old ? nil : now, englishDetail: english)
    }

    // The reset can give just a time or include a month and day for a weekly window.
    private static func resetDate(_ text: String, now: Date) -> Date? {
        let pattern = #"\bresets?\s+(?:at\s+)?(?:([a-z]{3,9})\s+(\d{1,2}),?\s+(?:at\s+)?)?(\d{1,2})(?::(\d{2}))?\s*(am|pm)?(?:\s*\(([A-Za-z_/+0-9-]+)\))?"#
        guard let parts = match(pattern, text), var hour = Int(parts[3]) else { return nil }
        let minute = Int(parts[4]) ?? 0
        if !parts[5].isEmpty {
            guard (1...12).contains(hour) else { return nil }
            hour = hour % 12 + (parts[5].lowercased() == "pm" ? 12 : 0)
        }
        guard hour < 24, minute < 60 else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: parts[6]) ?? TimeZone(abbreviation: parts[6]) ?? .current
        var comp = DateComponents()
        comp.hour = hour
        comp.minute = minute
        comp.second = 0
        if !parts[1].isEmpty {
            let months = ["jan","feb","mar","apr","may","jun","jul","aug","sep","oct","nov","dec"]
            guard let month = months.firstIndex(of: String(parts[1].lowercased().prefix(3))),
                  let day = Int(parts[2]), (1...31).contains(day) else { return nil }
            comp.month = month + 1
            comp.day = day
        }
        guard let next = cal.nextDate(after: now, matching: comp, matchingPolicy: .nextTime),
              next.timeIntervalSince(now) < 8 * 86400 else { return nil }
        return next
    }
}
