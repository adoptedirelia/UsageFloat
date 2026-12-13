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
    private var status: NSStatusItem!
    private var panel: Overlay!
    private let defaults = UserDefaults.standard
    private var placing = false
    private let positionKey = "topRight"
    private var lastShow = Date.distantPast

    func applicationDidFinishLaunching(_ notification: Notification) {
        installMainMenu()
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = status.button {
            let image = NSImage(systemSymbolName: "chart.bar.fill", accessibilityDescription: "用量速览")
            image?.isTemplate = true
            button.image = image
            button.target = self
            button.action = #selector(statusClick)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "用量速览 · 单击显隐，右键打开菜单"
        }

        panel = Overlay(contentRect: NSRect(x: 0, y: 0, width: 354, height: 355),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.title = "用量速览"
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
        board.menu = { [weak self] in self?.showMenu(atStatus: false) }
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

    private func installMainMenu() {
        let bar = NSMenu()
        let appItem = NSMenuItem()
        bar.addItem(appItem)
        let menu = NSMenu(title: "用量速览")
        appItem.submenu = menu
        menu.addItem(withTitle: "关于用量速览", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "显示悬浮窗", action: #selector(show), keyEquivalent: "1").target = self
        menu.addItem(withTitle: "隐藏悬浮窗", action: #selector(hide), keyEquivalent: "w").target = self
        menu.addItem(withTitle: "立即刷新", action: #selector(refresh), keyEquivalent: "r").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "隐藏用量速览", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(withTitle: "退出用量速览", action: #selector(quit), keyEquivalent: "q").target = self
        NSApp.mainMenu = bar
    }

    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: panel.isVisible ? "隐藏悬浮窗" : "显示悬浮窗",
                     action: #selector(toggle), keyEquivalent: "").target = self
        menu.addItem(withTitle: "立即刷新", action: #selector(refresh), keyEquivalent: "").target = self
        menu.addItem(withTitle: "移回屏幕右上角", action: #selector(resetPosition), keyEquivalent: "").target = self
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
        if atStatus { _ = add(panel.isVisible ? "隐藏悬浮窗" : "显示悬浮窗", #selector(toggle)) }
        _ = add("始终置顶", #selector(pin), checked: board.pinned)
        _ = add("精简模式", #selector(mini), checked: board.mini)
        _ = add("移回屏幕右上角", #selector(resetPosition))
        menu.addItem(.separator())
        _ = add("立即刷新", #selector(refresh))
        let intervals = NSMenu()
        for minutes in [1, 3, 5, 15, 0] {
            let item = add(minutes == 0 ? "仅手动" : "每 \(minutes) 分钟", #selector(updateInterval(_:)),
                           checked: board.interval == minutes * 60, to: intervals)
            item.tag = minutes * 60
        }
        let holder = NSMenuItem(title: "刷新间隔", action: nil, keyEquivalent: "")
        menu.addItem(holder)
        menu.setSubmenu(intervals, for: holder)
        menu.addItem(.separator())
        _ = add("退出用量速览", #selector(quit))
        if atStatus, let button = status.button {
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: button.bounds.maxY), in: button)
        } else {
            menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        }
    }
}
