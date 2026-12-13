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

final class Board: ObservableObject {
    @Published private(set) var data = [Service: MeterReading]()
    @Published private(set) var busy = Set<Service>()
    @Published private(set) var now = Date()
    @Published private(set) var checked: Date?
    @Published var language = AppLanguage.initial() {
        didSet {
            UserDefaults.standard.set(language.rawValue, forKey: AppLanguage.preferenceKey)
            onLanguageChange?()
        }
    }
    var onLanguageChange: (() -> Void)?
    func reading(_ service: Service) -> MeterReading? { data[service]?.localized(language) }

    @Published var managing = false
    @Published private(set) var disabled = Set(
        (UserDefaults.standard.stringArray(forKey: "disabledServices") ?? []).compactMap(Service.init(rawValue:))
    )
    static func visibleServices(in data: [Service: MeterReading], disabled: Set<Service>, at now: Date) -> [Service] {
        Service.allCases.filter { service in
            !disabled.contains(service) && data[service]?.lines.contains {
                $0.fraction != nil && ($0.reset ?? .distantFuture) > now
            } == true
        }
    }

    var visibleServices: [Service] { Self.visibleServices(in: data, disabled: disabled, at: now) }

    func setEnabled(_ enabled: Bool, for service: Service) {
        guard enabled == disabled.contains(service) else { return }
        if enabled {
            disabled.remove(service)
            if !busy.contains(service) { load(service) }
        } else {
            disabled.insert(service)
            data.removeValue(forKey: service)
            if selected == service { selected = nil }
        }
        UserDefaults.standard.set(disabled.map(\.rawValue).sorted(), forKey: "disabledServices")
    }

    var openGuide: (() -> Void)?

    @Published var selected: Service?
    @Published var pinned = UserDefaults.standard.object(forKey: "pin") as? Bool ?? true {
        didSet { UserDefaults.standard.set(pinned, forKey: "pin"); onPin?(pinned) }
    }
    @Published var mini = UserDefaults.standard.bool(forKey: "mini") {
        didSet { UserDefaults.standard.set(mini, forKey: "mini"); selected = nil; managing = false }
    }
    @Published var interval = UserDefaults.standard.object(forKey: "interval") as? Int ?? 180 {
        didSet { UserDefaults.standard.set(interval, forKey: "interval") }
    }
    var isSmall: Bool { mini && selected == nil && !managing && !visibleServices.isEmpty }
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
        Service.allCases.filter { !disabled.contains($0) }.forEach(load)
        if busy.isEmpty { checked = now }
    }

    private func load(_ service: Service) {
        busy.insert(service)
        DispatchQueue.global(qos: .utility).async {
            let reading = service.load()
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.now = Date()
                self.busy.remove(service)
                if !self.disabled.contains(service) {
                    self.data[service] = reading
                    if self.selected == service && !self.visibleServices.contains(service) {
                        self.selected = nil
                    }
                }
                if self.busy.isEmpty { self.checked = self.now }
            }
        }
    }
}
