import SwiftUI
import AppKit

/// Restrict window dragging to the text / blank area of the title bar.
struct DragArea: NSViewRepresentable {
    final class Handle: NSView {
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> Handle { Handle() }
    func updateNSView(_ nsView: Handle, context: Context) {}
}

struct SymbolButton: View {
    let icon: String
    let hint: String
    var active = false
    let action: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(active ? .accentColor : (over ? .primary : .secondary))
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 7).fill(Color.primary.opacity(over ? 0.09 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over = $0 }
        .help(hint).accessibilityLabel(hint)
    }
}

struct Brand: View {
    let service: Service
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let color = service.color(scheme)
        ZStack {
            switch service {
            case .claude:
                ForEach(0..<6, id: \.self) { index in
                    Capsule().fill(color).frame(width: 2.4, height: index % 2 == 0 ? 18 : 16)
                        .rotationEffect(.degrees(8 + Double(index) * 30))
                }
            case .codex:
                RoundedRectangle(cornerRadius: 5, style: .continuous).fill(color)
                    .frame(width: 18, height: 16)
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .heavy))
                    .foregroundColor(.white).offset(x: -2.5)
                Capsule().fill(Color.white).frame(width: 5, height: 1.65).offset(x: 3.5, y: 3.25)
            case .agy:
                Path { p in
                    p.move(to: CGPoint(x: 1.6, y: 15))
                    p.addCurve(to: CGPoint(x: 10, y: 3.8), control1: CGPoint(x: 6, y: 14), control2: CGPoint(x: 6.8, y: 3.8))
                    p.addCurve(to: CGPoint(x: 18.4, y: 15), control1: CGPoint(x: 13.2, y: 3.8), control2: CGPoint(x: 14, y: 14))
                }
                .stroke(LinearGradient(colors: [Color(hex: 0x528FFA), color, Color(hex: 0xE3A24C)], startPoint: .leading, endPoint: .trailing),
                        style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            }
        }
        .frame(width: 20, height: 20).accessibilityHidden(true)
    }
}

private struct Gauge: View {
    let fraction: Double
    let color: Color
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.095))
                if fraction > 0 {
                    Capsule().fill(color)
                        .frame(width: min(proxy.size.width, max(3, proxy.size.width * CGFloat(fraction))))
                }
            }
        }
        .frame(height: 6).accessibilityHidden(true)
    }
}

struct Dashboard: View {
    @ObservedObject var board: Board
    @Environment(\.colorScheme) private var scheme
    @State private var hovered: Service?
    private var lang: AppLanguage { board.language }
    private var dark: Bool { scheme == .dark }
    private var secondary: Color { Color(hex: dark ? 0xADB5C2 : 0x636D7E) }
    private var ink: Color { Color(hex: dark ? 0xF1F4FA : 0x1A2332) }
    private var edge: CGFloat { board.isSmall ? 12 : 17 }

    var body: some View {
        VStack(spacing: 0) {
            header
            if board.managing {
                rule
                serviceSettings
            } else if let service = board.selected, board.visibleServices.contains(service) {
                rule
                detail(service)
            } else if board.visibleServices.isEmpty {
                rule
                emptyBoard
            } else if board.isSmall {
                ForEach(board.visibleServices) { service in
                    miniRow(service)
                }
                .padding(.horizontal, edge)
                .padding(.vertical, 2)
                Color.clear.frame(height: 9)
            } else {
                ForEach(board.visibleServices) { service in
                    rule
                    section(service)
                }
            }
            if !board.isSmall {
                rule
                footer
            }
        }
        .font(.system(size: 12))
        .foregroundColor(ink)
        .frame(width: board.isSmall ? 268 : 354)
        .fixedSize(horizontal: true, vertical: true)
        .background(
            LinearGradient(colors: dark ? [Color(hex: 0x222934), Color(hex: 0x171B23)] :
                              [Color(hex: 0xFFFFFF), Color(hex: 0xF5F8FC)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
            .strokeBorder(Color.primary.opacity(dark ? 0.16 : 0.09), lineWidth: 1).allowsHitTesting(false))
    }

    private var rule: some View {
        Rectangle().fill(Color.primary.opacity(0.10)).frame(height: 0.7).padding(.horizontal, edge)
    }

    private var switchLanguage: some View {
        let hint = lang.pick("Switch to English", "切换为简体中文")
        return Button {
            board.language = lang == .chinese ? .english : .chinese
        } label: {
            Text(lang.pick("EN", "中"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(secondary)
                .frame(width: 24, height: 19)
                .background(RoundedRectangle(cornerRadius: 5).stroke(secondary.opacity(0.35)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(hint).help(hint)
    }

    private var openSetup: some View {
        Button { board.openGuide?() } label: {
            Label(lang.setup, systemImage: "book")
        }.buttonStyle(.link)
    }

    private var emptyBoard: some View {
        VStack(spacing: 10) {
            if !board.busy.isEmpty {
                Text(lang.pick("正在查找可用额度…", "Checking for available quotas…"))
                    .foregroundColor(secondary)
            } else {
                Text(lang.pick("暂无可显示的额度", "No quotas to show"))
                    .font(.system(size: 14, weight: .semibold))
                Text(lang.pick("只需接入你使用的服务，登录后点击刷新。", "Connect the services you use, then refresh."))
                    .foregroundColor(secondary).multilineTextAlignment(.center)
                openSetup
            }
        }
        .padding(.vertical, 18)
        .padding(.horizontal, edge)
    }

    private func serviceStatus(_ service: Service) -> String {
        if board.disabled.contains(service) { return lang.pick("已关闭，停止查询", "Off · No checks") }
        if board.busy.contains(service) { return lang.updating }
        if board.visibleServices.contains(service) { return lang.pick("已显示", "Visible") }
        return board.reading(service)?.detail ?? lang.pick("等待检查", "Waiting for a check")
    }

    private var serviceSettings: some View {
        VStack(alignment: .leading, spacing: 13) {
            Text(lang.pick("主窗只显示有额度数据的服务。关闭开关即可停止查询。", "Only services with quota data appear on the panel. Turn off a service to stop checking it."))
                .foregroundColor(secondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Service.allCases) { service in
                HStack(alignment: .top, spacing: 8) {
                    Brand(service: service)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(service == .agy ? "Antigravity (AGY)" : service.rawValue)
                            .font(.system(size: 13, weight: .semibold))
                        Text(serviceStatus(service))
                            .foregroundColor(secondary).font(.system(size: 11.5))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 2)
                    Toggle(service.rawValue, isOn: Binding(
                        get: { !board.disabled.contains(service) },
                        set: { board.setEnabled($0, for: service) }))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        .accessibilityLabel(service.rawValue)
                }
            }
            openSetup
        }
        .padding(.vertical, 14).padding(.horizontal, edge)
    }

    private var navigating: Bool { board.selected != nil || board.managing }
    private var title: String {
        if board.managing { return lang.services }
        if board.selected != nil { return lang.pick("用量详情", "Usage details") }
        return board.isSmall ? lang.pick("额度已用", "Usage") : lang.appName
    }

    private var header: some View {
        HStack(spacing: 3) {
            if navigating {
                SymbolButton(icon: "chevron.left", hint: lang.pick("返回用量速览", "Back to overview")) {
                    board.selected = nil
                    board.managing = false
                }
            }
            HStack(spacing: 8) {
                if !navigating {
                    HStack(alignment: .bottom, spacing: 2.4) {
                        ForEach(Service.allCases) { service in
                            Capsule().fill(service.color(scheme))
                                .frame(width: 3.8, height: service == .claude ? 10 : service == .codex ? 17 : 13)
                        }
                    }.frame(width: 20)
                }
                Text(title).lineLimit(1).minimumScaleFactor(0.85)
                    .font(.system(size: board.isSmall ? 13 : 14, weight: .semibold))
                Spacer(minLength: 0)
            }
            .frame(height: 32).overlay(DragArea().help(lang.pick("拖动以移动悬浮窗", "Drag to move the panel")))
            if board.isSmall { refresh }
            switchLanguage
            SymbolButton(icon: board.pinned ? "pin.fill" : "pin", hint: board.pinned ? lang.pick("取消置顶", "Stop keeping on top") : lang.pinned,
                         active: board.pinned) { board.pinned.toggle() }
            if !navigating {
                SymbolButton(icon: board.mini ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left",
                             hint: board.mini ? lang.pick("展开全部用量", "Show all quotas") : lang.pick("精简模式，显示各服务最高已用比例", "Compact view shows the highest usage per service")) {
                    board.mini.toggle()
                }
            }
            SymbolButton(icon: "ellipsis", hint: lang.pick("语言、刷新间隔和其他选项", "Language, refresh interval and more")) { board.menu?() }
            SymbolButton(icon: "minus", hint: lang.hidePanel) { board.hide?() }
        }
        .padding(.leading, edge).padding(.trailing, edge - 4)
        .frame(height: board.isSmall ? 37 : 45)
    }

    private var refresh: some View {
        Group {
            if board.busy.isEmpty {
                SymbolButton(icon: "arrow.clockwise", hint: lang.refresh) { board.refresh() }
            } else {
                ProgressView().controlSize(.small).frame(width: 24, height: 24).accessibilityLabel(lang.updating)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 6) {
            if board.busy.isEmpty {
                Circle().fill(board.visibleServices.isEmpty ? secondary : Service.agy.color(scheme))
                    .frame(width: 6, height: 6)
                Text(board.disabled.count == Service.allCases.count ? lang.pick("已暂停", "Paused") :
                     lang.pick("已检查 ", "Checked ") + (board.checked.map(lang.clock) ?? ""))
            } else {
                Text(lang.updating)
            }
            Spacer(minLength: 0)
            if !board.managing {
                Button {
                    board.selected = nil
                    board.managing = true
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "slider.horizontal.3")
                        Text(lang.services)
                    }
                }.buttonStyle(.plain).help(lang.services)
                Text("·").foregroundColor(secondary.opacity(0.65))
            }
            if board.disabled.count < Service.allCases.count { Text(lang.interval(board.interval / 60)) }
            refresh
        }
        .foregroundColor(secondary)
        .font(.system(size: 11)).monospacedDigit()
        .padding(.leading, edge).padding(.trailing, edge - 4)
        .frame(height: 35)
    }

    private func serviceLabel(_ service: Service) -> some View {
        HStack(spacing: 7) {
            Brand(service: service)
            Text(service.rawValue).font(.system(size: 14, weight: .semibold, design: .rounded))
            Spacer(minLength: 4)
            if let reading = board.reading(service) {
                let isSnapshot = board.data[service]?.source == "已用 · 快照"
                let isOld = reading.asOf.map { board.now.timeIntervalSince($0) >= 600 } ?? false
                if (isOld || isSnapshot), let date = reading.asOf {
                    Text(Calendar.current.isDate(date, inSameDayAs: board.now) ? lang.clock(date) : lang.date(date))
                        .foregroundColor(isOld ? .orange : secondary).font(.system(size: 10.5))
                }
                Text(reading.source).font(.system(size: 11)).foregroundColor(isSnapshot && isOld ? .orange : secondary)
            }
            if !navigating {
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
                    .foregroundColor(secondary.opacity(0.78))
            }
        }
    }

    private func section(_ service: Service) -> some View {
        Button { board.selected = service } label: {
            VStack(spacing: 8) {
                serviceLabel(service)
                metrics(service)
            }
            .padding(.horizontal, edge).padding(.vertical, 12)
            .background(RoundedRectangle(cornerRadius: 10).fill(ink.opacity(hovered == service ? 0.045 : 0))
                .padding(.horizontal, 6).padding(.vertical, 3))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in hovered = over ? service : nil }
        .help(lang.pick("查看 \(service.rawValue) 数据来源和用量详情", "View \(service.rawValue) usage and data source"))
    }

    @ViewBuilder private func metrics(_ service: Service) -> some View {
        if let reading = board.reading(service) {
            if reading.lines.isEmpty {
                Text(reading.firstNote).font(.system(size: 12)).foregroundColor(secondary)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 5) {
                    ForEach(reading.lines.indices, id: \.self) { index in
                        let line = reading.lines[index]
                        let expired = (line.reset ?? .distantFuture) <= board.now
                        let alarm = (line.fraction ?? 0) >= 0.9
                        HStack(spacing: 7) {
                            Text(line.title).font(.system(size: 11.5, weight: .medium))
                                .frame(width: 111, alignment: .leading)
                            Gauge(fraction: expired ? 0 : line.fraction ?? 0,
                                  color: alarm ? .orange : service.color(scheme))
                            Text(expired ? "—" : line.value).font(.system(size: 12.5, weight: .semibold, design: .rounded))
                                .foregroundColor(alarm && !expired ? .orange : ink)
                                .frame(width: 47, alignment: .trailing)
                            HStack(spacing: 3) {
                                if line.reset != nil {
                                    Image(systemName: "clock.arrow.circlepath").font(.system(size: 10)).accessibilityHidden(true)
                                }
                                Text(lang.remaining(line.reset, at: board.now))
                            }
                            .font(.system(size: 11)).foregroundColor(secondary)
                            .frame(width: 69, alignment: .trailing)
                            .help(line.reset.map { lang.pick("重置时间 ", "Resets ") + lang.date($0) } ?? lang.pick("服务未提供重置时间", "No reset time provided"))
                        }
                        .frame(height: 17).monospacedDigit().lineLimit(1).minimumScaleFactor(0.82)
                    }
                }
            }
        } else {
            VStack(spacing: 5) {
                ForEach(0..<(service == .agy ? 4 : (service == .claude ? 3 : 1)), id: \.self) { _ in
                    Capsule().fill(ink.opacity(0.07)).frame(height: 6).frame(height: 17)
                }
            }
        }
    }

    private func miniRow(_ service: Service) -> some View {
        let line = board.reading(service)?.representative
        let expired = (line?.reset ?? .distantFuture) <= board.now
        let hasQuota = line?.fraction != nil
        return Button { board.selected = service } label: {
            HStack(spacing: 6) {
                Brand(service: service)
                Text(service.rawValue).font(.system(size: 12.5, weight: .semibold, design: .rounded))
                Spacer(minLength: 0)
                if let line {
                    Text(line.title).font(.system(size: 10.5)).foregroundColor(secondary)
                    Text(expired ? lang.expired : line.value)
                        .font(.system(size: 12.5, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor((line.fraction ?? 0) >= 0.9 ? .orange : service.color(scheme))
                        .frame(minWidth: hasQuota ? 45 : 0, alignment: .trailing)
                } else {
                    Text(board.busy.contains(service) ? lang.updating : lang.pick("暂无数据", "Unavailable")).foregroundColor(secondary)
                }
            }
            .lineLimit(1).minimumScaleFactor(0.8)
            .frame(height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(miniHint(service))
    }

    private func miniHint(_ service: Service) -> String {
        guard let reading = board.reading(service) else { return lang.updating }
        return ([reading.source] + reading.lines.map { $0.title + "  " + $0.value }).joined(separator: "\n")
    }

    private func detail(_ service: Service) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            serviceLabel(service)
            if let reading = board.reading(service) {
                if !reading.lines.isEmpty { metrics(service) }
                if reading.lines.contains(where: { $0.reset != nil }) {
                    VStack(spacing: 6) {
                        ForEach(reading.lines.indices, id: \.self) { index in
                            let line = reading.lines[index]
                            if let date = line.reset {
                                HStack {
                                    Text(line.title + lang.pick(" 重置", " resets"))
                                    Spacer()
                                    Text(lang.date(date)).monospacedDigit()
                                }
                            }
                        }
                    }.foregroundColor(secondary).font(.system(size: 11.5))
                }
                Text(reading.detail).lineSpacing(3).foregroundColor(secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let date = reading.asOf {
                    Text(lang.pick("数据时间  ", "As of  ") + lang.date(date)).font(.system(size: 11))
                        .foregroundColor(secondary)
                }
            } else { metrics(service) }
            if service == .claude {
                HStack {
                    Spacer()
                    Button {
                        if let url = URL(string: "https://claude.ai/settings/usage") { NSWorkspace.shared.open(url) }
                    } label: {
                        Label(lang.pick("官网用量", "Open Claude usage"), systemImage: "arrow.up.right.square")
                    }.buttonStyle(.link)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, edge).padding(.vertical, 14)
    }
}
