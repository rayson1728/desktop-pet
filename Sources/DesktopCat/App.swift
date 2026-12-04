import AppKit
import ServiceManagement
import SwiftUI

@main
enum DesktopCatMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory) // menu bar app, no Dock icon
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, PetWindowDelegate {
    private let model = CatModel()
    private var window: PetWindow!
    private var statusItem: NSStatusItem!
    private var input: InputMonitor!
    private var watcher: NotificationWatcher!
    private let defaults = UserDefaults.standard

    private enum Key {
        static let scale = "catScale"
        static let originX = "windowOriginX"
        static let originY = "windowOriginY"
        static let onTop = "alwaysOnTop"
        static let watchNotifications = "watchNotifications"
        static let keywords = "notificationKeywords"
    }

    private static let sizes: [(title: String, scale: CGFloat)] = [("細", 0.7), ("中", 1.0), ("大", 1.4)]

    private var scale: CGFloat {
        get { let v = defaults.double(forKey: Key.scale); return v > 0 ? CGFloat(v) : 0.7 }
        set { defaults.set(Double(newValue), forKey: Key.scale) }
    }

    private var alwaysOnTop: Bool {
        get { defaults.object(forKey: Key.onTop) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.onTop) }
    }

    private var watchNotifications: Bool {
        get { defaults.object(forKey: Key.watchNotifications) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.watchNotifications) }
    }

    private var keywords: [String] {
        get { defaults.stringArray(forKey: Key.keywords) ?? NotificationWatcher.defaultKeywords }
        set { defaults.set(newValue, forKey: Key.keywords) }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let args = CommandLine.arguments
        if let i = args.firstIndex(of: "--snapshot"), i + 1 < args.count {
            Snapshot.renderAll(to: URL(fileURLWithPath: args[i + 1]))
            exit(0)
        }

        model.scale = scale
        window = PetWindow(model: model, scale: scale)
        window.delegate = self
        model.window = window
        applyLevel()
        restorePosition()
        window.orderFrontRegardless()

        setUpStatusItem()

        input = InputMonitor { [weak self] category, command, isRepeat in
            self?.model.handleKey(category, command: command, isRepeat: isRepeat)
        }
        input.start()

        watcher = NotificationWatcher(keywords: keywords) { [weak self] name in
            self?.model.notice(name)
        }
        if watchNotifications { watcher.start() }
    }

    // MARK: Window placement

    private func restorePosition() {
        if defaults.object(forKey: Key.originX) != nil {
            let origin = NSPoint(x: defaults.double(forKey: Key.originX), y: defaults.double(forKey: Key.originY))
            let frame = NSRect(origin: origin, size: window.frame.size)
            if NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame) }) {
                window.setFrameOrigin(origin)
                return
            }
        }
        resetPosition()
    }

    @objc private func resetPosition() {
        guard let screen = NSScreen.main else { return }
        let vf = screen.visibleFrame
        window.setFrameOrigin(NSPoint(x: vf.maxX - window.frame.width - 24, y: vf.minY + 8))
        petWindowMoved()
    }

    func petWindowMoved() {
        defaults.set(Double(window.frame.origin.x), forKey: Key.originX)
        defaults.set(Double(window.frame.origin.y), forKey: Key.originY)
    }

    private func applyLevel() {
        window.level = alwaysOnTop ? .floating : .normal
    }

    // MARK: Menu bar

    private func setUpStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            let image = NSImage(systemSymbolName: "cat.fill", accessibilityDescription: "Desktop Cat")
                ?? NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "Desktop Cat")
            image?.isTemplate = true
            button.image = image
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        buildMenu(into: menu)
    }

    func contextMenu() -> NSMenu? {
        let menu = NSMenu()
        buildMenu(into: menu)
        return menu
    }

    private func buildMenu(into menu: NSMenu) {
        menu.addItem(item(window.isVisible ? "收埋貓貓" : "叫貓貓出嚟", #selector(toggleVisible)))

        let sizeItem = NSMenuItem(title: "大小", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for (i, s) in Self.sizes.enumerated() {
            let it = item(s.title, #selector(setSize(_:)))
            it.tag = i
            it.state = abs(s.scale - scale) < 0.01 ? .on : .off
            sizeMenu.addItem(it)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)

        let top = item("永遠喺最上層", #selector(toggleOnTop))
        top.state = alwaysOnTop ? .on : .off
        menu.addItem(top)
        menu.addItem(item("放返去右下角", #selector(resetPosition)))

        menu.addItem(.separator())
        let watch = item("有通知時提我（\(keywords.joined(separator: " / "))）", #selector(toggleWatch))
        watch.state = watchNotifications ? .on : .off
        menu.addItem(watch)
        menu.addItem(item("改提醒名單…", #selector(editKeywords)))
        menu.addItem(item("試吓通知反應", #selector(testNotice)))

        menu.addItem(.separator())
        if InputMonitor.isTrusted {
            let ok = NSMenuItem(title: "✅ 已開鍵盤權限", action: nil, keyEquivalent: "")
            ok.isEnabled = false
            menu.addItem(ok)
        } else {
            menu.addItem(item("⚠️ 開鍵盤權限（輔助使用）…", #selector(openAccessibility)))
        }

        if #available(macOS 13.0, *) {
            let login = item("開機自動啟動", #selector(toggleLaunchAtLogin))
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
            menu.addItem(login)
        }

        menu.addItem(.separator())
        menu.addItem(item("離開", #selector(quit), key: "q"))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let it = NSMenuItem(title: title, action: action, keyEquivalent: key)
        it.target = self
        return it
    }

    @objc private func toggleVisible() {
        if window.isVisible { window.orderOut(nil) } else { window.orderFrontRegardless() }
    }

    @objc private func setSize(_ sender: NSMenuItem) {
        let s = Self.sizes[sender.tag].scale
        scale = s
        model.scale = s
        window.setCatScale(s)
        petWindowMoved()
    }

    @objc private func toggleOnTop() {
        alwaysOnTop.toggle()
        applyLevel()
    }

    @objc private func toggleWatch() {
        watchNotifications.toggle()
        if watchNotifications { watcher.start() } else { watcher.stop() }
    }

    @objc private func editKeywords() {
        let alert = NSAlert()
        alert.messageText = "邊啲 app 或者 bot 有通知時要提你？"
        alert.informativeText = "用逗號分隔。通知入面（app 名、標題或者寄件人）有呢啲字，貓貓就會有反應。"
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 280, height: 24))
        field.stringValue = keywords.joined(separator: ", ")
        alert.accessoryView = field
        alert.addButton(withTitle: "儲存")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let list = field.stringValue
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        keywords = list
        watcher.keywords = list
    }

    @objc private func testNotice() {
        model.notice(keywords.first ?? "Claude")
    }

    @objc private func openAccessibility() {
        InputMonitor.requestTrust()
        InputMonitor.openAccessibilitySettings()
    }

    @objc private func toggleLaunchAtLogin() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "設定唔到開機自動啟動"
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    @objc private func quit() { NSApp.terminate(nil) }
}
