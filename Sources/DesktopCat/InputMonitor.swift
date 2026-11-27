import AppKit
import ApplicationServices

/// Watches key presses system-wide. Only the physical key code and whether
/// Command is held are inspected; characters are never read, logged or stored.
final class InputMonitor {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var trustTimer: Timer?
    private let onKey: (KeyCategory, Bool, Bool) -> Void
    var onTrustChanged: ((Bool) -> Void)?

    init(onKey: @escaping (KeyCategory, _ command: Bool, _ isRepeat: Bool) -> Void) {
        self.onKey = onKey
    }

    static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Shows the system prompt that asks for Accessibility access.
    static func requestTrust() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func start() {
        // Events while our own app is focused (e.g. the menu is open).
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event)
            return event
        }

        if Self.isTrusted {
            installGlobal()
        } else {
            Self.requestTrust()
            // Poll until the user grants access, then start listening.
            trustTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] timer in
                guard let self, Self.isTrusted else { return }
                timer.invalidate()
                self.trustTimer = nil
                self.installGlobal()
                self.onTrustChanged?(true)
            }
        }
    }

    private func installGlobal() {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handle(event)
        }
    }

    private func handle(_ event: NSEvent) {
        let category = KeyCategory.from(keyCode: event.keyCode)
        let command = event.modifierFlags.contains(.command)
        onKey(category, command, event.isARepeat)
    }

    deinit {
        if let m = globalMonitor { NSEvent.removeMonitor(m) }
        if let m = localMonitor { NSEvent.removeMonitor(m) }
        trustTimer?.invalidate()
    }
}
