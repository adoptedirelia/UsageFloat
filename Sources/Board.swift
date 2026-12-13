import AppKit
import SwiftUI

enum Service: String, CaseIterable, Identifiable {
    case claude = "Claude", codex = "Codex", agy = "AGY"
    var id: Self { self }

    func load() -> MeterReading {
        switch self {
        case .claude: return ClaudeProvider.load()
        case .codex: return CodexProvider.load()
        case .agy: return AgyProvider.load()
        }
    }

    func color(_ scheme: ColorScheme) -> Color {
        switch self {
        case .claude: return Color(hex: scheme == .dark ? 0xFF996F : 0xCE5E32)
        case .codex: return Color(hex: scheme == .dark ? 0x78A9FF : 0x346BE3)
        case .agy: return Color(hex: scheme == .dark ? 0x53DAB6 : 0x028568)
        }
    }
}

extension Color {
    init(hex: Int) {
        self.init(red: Double((hex >> 16) & 255) / 255,
                  green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension MeterReading {
    // A minimized row shows the most depleted quota.
    var representative: MeterLine? {
        lines.max { ($0.fraction ?? -1) < ($1.fraction ?? -1) }
    }

    var firstNote: String {
        detail.components(separatedBy: .newlines).first ?? detail
    }
}

enum Format {
    static func clock(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: date)
    }

    static func date(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "M 月 d 日 HH:mm"
        return f.string(from: date)
    }

    static func remaining(_ reset: Date?, at now: Date) -> String {
        guard let reset else { return "—" }
        let t = reset.timeIntervalSince(now)
        guard t > 0 else { return "待刷新" }
        if t < 60 { return "<1分" }
        let m = Int(t / 60)
        if m < 60 { return "\(m)分" }
        if m < 1440 { return "\(m / 60)时" + (m % 60 == 0 ? "" : "\(m % 60)分") }
        return "\(m / 1440)天" + (m / 60 % 24 == 0 ? "" : "\(m / 60 % 24)时")
    }
}

final class Board: ObservableObject {
    @Published private(set) var data = [Service: MeterReading]()
    @Published private(set) var busy = Set<Service>()
    @Published private(set) var now = Date()
    @Published private(set) var checked: Date?
    @Published var selected: Service?
    @Published var pinned = UserDefaults.standard.object(forKey: "pin") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pinned, forKey: "pin"); onPin?(pinned) }
    }
    @Published var mini = UserDefaults.standard.bool(forKey: "mini") {
        didSet { UserDefaults.standard.set(mini, forKey: "mini"); selected = nil }
    }
    @Published var interval = UserDefaults.standard.object(forKey: "interval") as? Int ?? 180 {
        didSet { UserDefaults.standard.set(interval, forKey: "interval") }
    }
    var isSmall: Bool { mini && selected == nil }
    var onPin: ((Bool) -> Void)?
    var hide: (() -> Void)?
    var menu: (() -> Void)?
    private var timer: Timer?
    private var lastResetCheck = Date.distantPast
    var isVisible = true

    func start() {
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 15, repeats: true) { [weak self] _ in self?.tick() }
        timer?.tolerance = 2
    }

    func tick() {
        now = Date()
        guard isVisible, busy.isEmpty, interval > 0 else { return }
        let needsReset = data.values.contains { reading in
            reading.lines.contains { $0.reset.map { $0 <= self.now } ?? false }
        }
        if now.timeIntervalSince(checked ?? .distantPast) >= Double(interval)
            || (needsReset && now.timeIntervalSince(lastResetCheck) >= 60) {
            lastResetCheck = now
            refresh()
        }
    }

    func refresh() {
        guard busy.isEmpty else { return }
        now = Date()
        Service.allCases.forEach(load)
    }

    private func load(_ service: Service) {
        busy.insert(service)
        DispatchQueue.global(qos: .utility).async {
            let reading = service.load()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.now = Date()
                self.busy.remove(service)
                if reading.lines.isEmpty, let previous = self.data[service], let asOf = previous.asOf,
                   self.now.timeIntervalSince(asOf) < 1800,
                   previous.lines.contains(where: { ($0.reset ?? .distantFuture) > self.now }) {
                    let valid = previous.lines.filter { ($0.reset ?? .distantFuture) > self.now }
                    self.data[service] = MeterReading(valid, source: "已用 · 快照",
                        detail: reading.detail + "\n当前显示最近一次成功读取的额度。", asOf: asOf)
                } else {
                    self.data[service] = reading
                }
                if self.busy.isEmpty { self.checked = self.now }
            }
        }
    }
}
