import Foundation

/// Only the app's UI preference is saved. Never override macOS language settings.
enum AppLanguage: String, CaseIterable {
    case chinese = "zh-Hans"
    case english = "en"

    static let preferenceKey = "displayLanguage"

    static func initial(in defaults: UserDefaults = .standard,
                        preferred: [String] = Locale.preferredLanguages) -> AppLanguage {
        if let stored = defaults.string(forKey: preferenceKey), let value = Self(rawValue: stored) {
            return value
        }
        return preferred.first?.lowercased().split(separator: "-").first == "zh" ? .chinese : .english
    }

    func pick(_ zh: String, _ en: String) -> String { self == .chinese ? zh : en }

    var name: String { pick("简体中文", "English") }
    var services: String { pick("服务", "Services") }
    var setup: String { pick("接入教程", "Setup Guide") }
    var appName: String { pick("用量速览", "UsageFloat") }
    var refresh: String { pick("立即刷新", "Refresh Now") }
    var updating: String { pick("更新中…", "Refreshing…") }
    var expired: String { pick("待刷新", "Pending") }
    var showPanel: String { pick("显示悬浮窗", "Show Panel") }
    var hidePanel: String { pick("隐藏悬浮窗", "Hide Panel") }
    var resetPosition: String { pick("移回屏幕右上角", "Move to Top Right") }
    var pinned: String { pick("始终置顶", "Keep on Top") }
    var quit: String { pick("退出用量速览", "Quit UsageFloat") }

    func interval(_ minutes: Int) -> String {
        minutes == 0 ? pick("手动刷新", "Manual") : pick("每 \(minutes) 分钟", "Every \(minutes) min")
    }

    func clock(_ date: Date) -> String {
        format(date, pattern: "HH:mm")
    }

    func date(_ date: Date) -> String {
        format(date, pattern: pick("M 月 d 日 HH:mm", "MMM d, HH:mm"))
    }

    private func format(_ date: Date, pattern: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: pick("zh_CN", "en_US_POSIX"))
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = pattern
        return formatter.string(from: date)
    }

    func remaining(_ reset: Date?, at now: Date) -> String {
        guard let reset else { return "—" }
        let seconds = reset.timeIntervalSince(now)
        guard seconds > 0 else { return expired }
        if seconds < 60 { return pick("<1分", "<1m") }
        let minutes = Int(seconds / 60)
        let hours = minutes / 60
        if hours < 1 { return pick("\(minutes)分", "\(minutes)m") }
        let days = hours / 24
        if days == 0 {
            return pick("\(hours)时", "\(hours)h") +
                (minutes % 60 == 0 ? "" : pick("\(minutes % 60)分", " \(minutes % 60)m"))
        }
        return pick("\(days)天", "\(days)d") +
            (hours % 24 == 0 ? "" : pick("\(hours % 24)时", " \(hours % 24)h"))
    }
}
