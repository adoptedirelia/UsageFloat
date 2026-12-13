import AppKit
import SwiftUI

final class Overlay: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

private struct MeasuredBoard: View {
    let board: Board
    let measure: (CGSize) -> Void
    var body: some View {
        Dashboard(board: board)
            .background(GeometryReader { geometry in
                Color.clear.onAppear { measure(geometry.size) }
                    .onChange(of: geometry.size) { measure($0) }
            })
    }
}

final class AppController: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let board = Board()
    private var lang: AppLanguage { board.language }
    private var status: NSStatusItem!
    private var panel: Overlay!
    private var guideWindow: NSWindow?
    private var guideHost: NSHostingView<GuideView>?
    private let defaults = UserDefaults.standard
    private var placing = false
    private let positionKey = "topRight"
    private var lastShow = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            button.target = self
            button.action = #selector(statusClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        panel = Overlay(contentRect: NSRect(x: 0, y: 0, width: 354, height: 355),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        applyLanguage()
        board.openGuide = { [weak self] in self?.showGuide() }
        board.onLanguageChange = { [weak self] in self?.applyLanguage() }
        panel.isFloatingPanel = true
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.isOpaque = false
        panel.hasShadow = true
        panel.backgroundColor = .clear
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.isMovableByWindowBackground = false
        panel.level = board.pinned ? .floating : .normal
        panel.delegate = self
        board.onPin = { [weak self] pin in self?.panel.level = pin ? .floating : .normal }
        board.hide = { [weak self] in self?.hide() }
        board.menu = { [weak self] in
            DispatchQueue.main.async { self?.showMenu(atStatus: false) }
        }
        let view = FirstClickView(rootView: MeasuredBoard(board: board) { [weak self] size in
            DispatchQueue.main.async { self?.resize(to: size) }
        })
        view.sizingOptions = []
        view.autoresizingMask = [.width, .height]
        panel.contentView = view
        let saved = defaults.string(forKey: positionKey).map(NSPointFromString)
        place(size: board.isSmall ? NSSize(width: 268, height: 130) : NSSize(width: 354, height: 350),
              corner: saved)
        panel.orderFrontRegardless()
        lastShow = Date()
        board.start()
        NotificationCenter.default.addObserver(self, selector: #selector(adjustToDisplays),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(woke),
            name: NSWorkspace.didWakeNotification, object: nil)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if panel != nil { show() }
        return false
    }

    private func applyLanguage() {
        panel.title = lang.appName
        guideWindow?.title = lang.setup
        if let host = guideHost { host.rootView = makeGuide() }
        let image = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: lang.appName)
        image?.isTemplate = true
        status.button?.image = image
        status.button?.toolTip = lang.pick("用量速览 · 单击显隐，右键打开菜单",
                                         "UsageFloat · Click to toggle. Right-click for options.")
        installMainMenu()
    }

    @objc private func showServices() {
        board.selected = nil
        board.managing = true
        show()
    }

    private func makeGuide() -> GuideView {
        GuideView(language: lang, done: { [weak self] in
            self?.guideWindow?.performClose(nil)
        }, switchLanguage: { [weak self] in
            guard let self else { return }
            self.board.language = self.lang == .chinese ? .english : .chinese
        })
    }

    @objc private func closeWindow() {
        if let window = NSApp.keyWindow, window != panel, window.styleMask.contains(.closable) {
            window.performClose(nil)
        } else {
            hide()
        }
    }

    @objc private func showGuide() {
        if guideWindow == nil {
            let host = NSHostingView(rootView: makeGuide())
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 560, height: 570),
                                  styleMask: [.titled, .resizable, .closable, .miniaturizable],
                                  backing: .buffered, defer: false)
            window.contentView = host
            window.title = lang.setup
            window.isReleasedWhenClosed = false
            window.center()
            guideHost = host
            guideWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        guideWindow?.makeKeyAndOrderFront(nil)
    }

    private func addLanguageMenu(to menu: NSMenu) {
        // Keep both language names discoverable even if the current UI is unfamiliar.
        let title = lang.pick("语言 / Language", "Language / 语言")
        let selector = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        selector.image = NSImage(systemSymbolName: "globe", accessibilityDescription: nil)
        let choices = NSMenu(title: title)
        for language in AppLanguage.allCases {
            let item = choices.addItem(withTitle: language.name, action: #selector(changeLanguage(_:)), keyEquivalent: "")
            item.representedObject = language.rawValue
            item.target = self
            item.state = language == lang ? .on : .off
        }
        menu.addItem(selector)
        menu.setSubmenu(choices, for: selector)
    }

    @objc private func changeLanguage(_ item: NSMenuItem) {
        guard let key = item.representedObject as? String, let choice = AppLanguage(rawValue: key),
              choice != lang else { return }
        // Finish tracking the active menu before rebuilding the app's main menu.
        DispatchQueue.main.async { [weak self] in self?.board.language = choice }
    }

    private func installMainMenu() {
        let bar = NSMenu()
        let appItem = NSMenuItem()
        bar.addItem(appItem)
        let menu = NSMenu(title: lang.appName)
        appItem.submenu = menu
        menu.addItem(withTitle: lang.pick("关于用量速览", "About UsageFloat"), action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: lang.showPanel, action: #selector(show), keyEquivalent: "1").target = self
        menu.addItem(withTitle: lang.pick("关闭窗口", "Close Window"), action: #selector(closeWindow), keyEquivalent: "w").target = self
        menu.addItem(withTitle: lang.refresh, action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(withTitle: lang.services, action: #selector(showServices), keyEquivalent: "").target = self
        menu.addItem(withTitle: lang.setup, action: #selector(showGuide), keyEquivalent: "").target = self
        addLanguageMenu(to: menu)
        menu.addItem(.separator())
        menu.addItem(withTitle: lang.pick("隐藏用量速览", "Hide UsageFloat"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(withTitle: lang.quit, action: #selector(quit), keyEquivalent: "q").target = self
        NSApp.mainMenu = bar
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: panel.isVisible && !NSApp.isHidden ? lang.hidePanel : lang.showPanel,
                     action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(withTitle: lang.refresh, action: #selector(refresh), keyEquivalent: "").target = self
        menu.addItem(withTitle: lang.resetPosition, action: #selector(resetPosition), keyEquivalent: "").target = self
        menu.addItem(withTitle: lang.services, action: #selector(showServices), keyEquivalent: "").target = self
        menu.addItem(withTitle: lang.setup, action: #selector(showGuide), keyEquivalent: "").target = self
        addLanguageMenu(to: menu)
        return menu
    }

    func applicationDidHide(_ notification: Notification) {
        board.isVisible = false
    }

    func applicationDidUnhide(_ notification: Notification) {
        if panel != nil && panel.isVisible {
            board.isVisible = true
            board.tick()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        savePosition()
    }

    private var corner: NSPoint { NSPoint(x: panel.frame.maxX, y: panel.frame.maxY) }

    private func place(size: NSSize, corner saved: NSPoint?) {
        guard let fallback = NSScreen.main ?? NSScreen.screens.first else { return }
        let screen = saved.flatMap { p in
            NSScreen.screens.first { $0.frame.contains(NSPoint(x: p.x - 1, y: p.y - 1)) }
        }
        let area = (screen ?? fallback).visibleFrame.insetBy(dx: 4, dy: 4)
        let x = screen == nil ? area.maxX - 14 : saved?.x ?? area.maxX
        let y = screen == nil ? area.maxY - 14 : saved?.y ?? area.maxY
        let origin = NSPoint(x: max(area.minX, min(area.maxX, x) - size.width),
                             y: max(area.minY, min(area.maxY, y) - size.height))
        placing = true
        panel.setFrame(NSRect(origin: origin, size: size), display: true)
        placing = false
        panel.invalidateShadow()
    }

    private func resize(to measured: CGSize) {
        guard measured.width > 0, measured.height > 0 else { return }
        let size = CGSize(width: ceil(measured.width), height: ceil(measured.height))
        if panel.frame.size != size { place(size: size, corner: corner) }
    }

    func windowDidMove(_ notification: Notification) {
        if !placing && panel.isVisible { savePosition() }
    }

    private func savePosition() {
        defaults.set(NSStringFromPoint(corner), forKey: positionKey)
    }

    @objc private func adjustToDisplays() { place(size: panel.frame.size, corner: corner) }
    @objc private func woke() {
        if board.isVisible { board.tick() }
    }

    @objc private func resetPosition() {
        place(size: panel.frame.size, corner: nil)
        savePosition()
        show()
    }

    @objc private func hide() {
        board.isVisible = false
        panel.orderOut(nil)
    }

    @objc private func show() {
        if NSApp.isHidden { NSApp.unhide(nil) }
        board.isVisible = true
        adjustToDisplays()
        panel.orderFrontRegardless()
        if Date().timeIntervalSince(lastShow) > 10 { board.tick() }
        lastShow = Date()
    }

    @objc private func statusClick() {
        if let event = NSApp.currentEvent, event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showMenu(atStatus: true)
        } else { toggle() }
    }

    @objc private func toggle() {
        if panel.isVisible && !NSApp.isHidden { hide() } else { show() }
    }
    @objc private func pin() { board.pinned.toggle() }
    @objc private func mini() { board.mini.toggle(); show() }
    @objc private func refresh() { board.refresh() }
    @objc private func updateInterval(_ item: NSMenuItem) { board.interval = item.tag }
    @objc private func quit() { NSApp.terminate(nil) }

    private func showMenu(atStatus: Bool) {
        let menu = NSMenu()
        func add(_ title: String, _ action: Selector, checked: Bool = false,
                 to list: NSMenu? = nil) -> NSMenuItem {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
            item.target = self
            item.state = checked ? .on : .off
            (list ?? menu).addItem(item)
            return item
        }
        if atStatus { _ = add(panel.isVisible && !NSApp.isHidden ? lang.hidePanel : lang.showPanel, #selector(toggle)) }
        _ = add(lang.pinned, #selector(pin), checked: board.pinned)
        _ = add(lang.pick("精简模式", "Compact View"), #selector(mini), checked: board.mini)
        _ = add(lang.resetPosition, #selector(resetPosition))
        menu.addItem(.separator())
        _ = add(lang.refresh, #selector(refresh))
        let intervals = NSMenu()
        for minutes in [1, 3, 5, 15, 0] {
            let item = add(lang.interval(minutes), #selector(updateInterval(_:)),
                           checked: board.interval == minutes * 60, to: intervals)
            item.tag = minutes * 60
        }
        let holder = NSMenuItem(title: lang.pick("刷新间隔", "Refresh Interval"), action: nil, keyEquivalent: "")
        menu.addItem(holder)
        menu.setSubmenu(intervals, for: holder)
        menu.addItem(withTitle: lang.services, action: #selector(showServices), keyEquivalent: "").target = self
        menu.addItem(withTitle: lang.setup, action: #selector(showGuide), keyEquivalent: "").target = self
        addLanguageMenu(to: menu)
        menu.addItem(.separator())
        _ = add(lang.quit, #selector(quit))
        if atStatus, let button = status.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }
}
