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
    private let water = WaterTracker()
    private var waterPanel: WaterPanel?
    private let breaks = BreakTracker()
    /// How far the window walked left during a break, to walk back on return.
    private var breakShift: CGFloat = 0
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

        water.onRemind = { [weak self] in
            guard let self else { return }
            self.model.remindWater()
            NSSound(named: "Glass")?.play()
            self.showWaterPanel(reminder: true)
        }
        water.start()

        breaks.onRemind = { [weak self] in
            guard let self else { return false }
            // You're away from the keyboard: no need to tell you to get up.
            if self.model.isSleeping(CatModel.now) { return false }
            self.beginBreak()
            return true
        }
        breaks.start()
    }

    // MARK: Stretch break

    private func beginBreak() {
        guard !model.breakWaitingForClick else { return }
        // Walk towards the middle of the screen.
        let vf = (window.screen ?? NSScreen.main)?.visibleFrame ?? window.frame
        let facingLeft = window.frame.midX > vf.midX
        model.startBreak(facingLeft: facingLeft)
        NSSound(named: "Glass")?.play()
        // After swatting the keyboard away, the cat walks the window along.
        DispatchQueue.main.asyncAfter(deadline: .now() + CatModel.throwEnd) { [weak self] in
            guard let self, self.model.breakWaitingForClick else { return }
            let room = facingLeft ? self.window.frame.minX - vf.minX : vf.maxX - self.window.frame.maxX
            let shift = min(150, max(0, room)) * (facingLeft ? -1 : 1)
            self.breakShift = shift
            self.slideWindow(by: shift, duration: CatModel.walkEnd - CatModel.throwEnd)
        }
    }

    private func finishBreak() {
        model.endBreak()
        slideWindow(by: -breakShift, duration: CatModel.returnWalk)
        breakShift = 0
        breaks.reschedule()
    }

    private func slideWindow(by dx: CGFloat, duration: Double) {
        guard dx != 0 else { return }
        var frame = window.frame
        frame.origin.x += dx
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = duration
            ctx.timingFunction = CAMediaTimingFunction(name: .linear)
            window.animator().setFrame(frame, display: true)
        } completionHandler: { [weak self] in
            self?.petWindowMoved()
        }
    }

    @objc private func testBreak() { beginBreak() }

    @objc private func toggleBreaks() { breaks.enabled.toggle() }

    @objc private func setBreakInterval(_ sender: NSMenuItem) {
        breaks.intervalMinutes = BreakTracker.intervals[sender.tag].minutes
    }

    // MARK: Water

    func catClicked() {
        if model.breakWaitingForClick {
            if case .throwing = model.breakPhase(CatModel.now) { return }
            finishBreak()
        } else if model.breakPhase(CatModel.now) != .none {
            return // walking back
        } else if model.waterReminder {
            showWaterPanel(reminder: true)
        } else {
            model.pet()
        }
    }

    private func showWaterPanel(reminder: Bool) {
        waterPanel?.closeQuietly()
        let panel = WaterPanel(
            tracker: water, reminder: reminder,
            onPick: { [weak self] ml in
                guard let self else { return }
                self.water.log(ml)
                self.model.drink(ml)
                self.waterPanel?.closeQuietly()
                self.waterPanel = nil
            },
            onSnooze: { [weak self] in
                guard let self else { return }
                self.water.snooze()
                self.model.waterReminder = false
                self.waterPanel?.closeQuietly()
                self.waterPanel = nil
            },
            onClose: { [weak self] in
                self?.model.waterReminder = false
                self?.waterPanel = nil
            })
        panel.position(near: window.frame)
        panel.orderFrontRegardless()
        waterPanel = panel
    }

    @objc private func openWaterPanel() { showWaterPanel(reminder: false) }

    @objc private func setWaterInterval(_ sender: NSMenuItem) {
        water.intervalMinutes = WaterTracker.intervals[sender.tag].minutes
    }

    @objc private func toggleWater() {
        water.enabled.toggle()
        if !water.enabled {
            model.waterReminder = false
            waterPanel?.closeQuietly()
            waterPanel = nil
        }
    }

    @objc private func undoWater() { water.undoLast() }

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
        menu.addItem(item("💧 今日飲咗 \(water.todayTotal) / \(water.dailyGoal) ml", #selector(openWaterPanel)))
        if !water.todayEntries.isEmpty {
            let log = NSMenuItem(title: "今日紀錄", action: nil, keyEquivalent: "")
            let logMenu = NSMenu()
            for e in water.todayEntries {
                let it = NSMenuItem(title: "\(e.time)　\(e.ml) ml", action: nil, keyEquivalent: "")
                it.isEnabled = false
                logMenu.addItem(it)
            }
            logMenu.addItem(.separator())
            logMenu.addItem(item("取消最後一次紀錄", #selector(undoWater)))
            log.submenu = logMenu
            menu.addItem(log)
        }
        let toggle = item("提示飲水", #selector(toggleWater))
        toggle.state = water.enabled ? .on : .off
        menu.addItem(toggle)
        if water.enabled {
            let interval = NSMenuItem(title: "隔幾耐提一次", action: nil, keyEquivalent: "")
            let intervalMenu = NSMenu()
            for (i, opt) in WaterTracker.intervals.enumerated() {
                let it = item("每 \(opt.title)", #selector(setWaterInterval(_:)))
                it.tag = i
                it.state = opt.minutes == water.intervalMinutes ? .on : .off
                intervalMenu.addItem(it)
            }
            if let mins = water.minutesUntilNext {
                intervalMenu.addItem(.separator())
                let next = NSMenuItem(title: "下次提示：\(mins) 分鐘後", action: nil, keyEquivalent: "")
                next.isEnabled = false
                intervalMenu.addItem(next)
            }
            interval.submenu = intervalMenu
            menu.addItem(interval)
        }

        menu.addItem(.separator())
        let breakToggle = item("提示起身郁動", #selector(toggleBreaks))
        breakToggle.state = breaks.enabled ? .on : .off
        menu.addItem(breakToggle)
        if breaks.enabled {
            let bi = NSMenuItem(title: "隔幾耐提一次", action: nil, keyEquivalent: "")
            let bm = NSMenu()
            for (i, opt) in BreakTracker.intervals.enumerated() {
                let it = item("每 \(opt.title)", #selector(setBreakInterval(_:)))
                it.tag = i
                it.state = opt.minutes == breaks.intervalMinutes ? .on : .off
                bm.addItem(it)
            }
            if let mins = breaks.minutesUntilNext {
                bm.addItem(.separator())
                let next = NSMenuItem(title: "下次提示：\(mins) 分鐘後", action: nil, keyEquivalent: "")
                next.isEnabled = false
                bm.addItem(next)
            }
            bi.submenu = bm
            menu.addItem(bi)
        }
        menu.addItem(item("試吓起身動畫", #selector(testBreak)))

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
