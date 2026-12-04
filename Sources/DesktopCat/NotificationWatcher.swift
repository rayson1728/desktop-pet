import AppKit
import ApplicationServices

/// Notices when a notification from one of the watched apps/bots appears.
///
/// macOS has no public API for reading other apps' notifications, so this
/// uses the Accessibility permission the cat already has for the keyboard:
///  1. It looks at the on-screen notification banners (owned by the
///     Notification Center process) and checks whether any text in them
///     contains a watched name such as "Claude", "Muse" or "Grok".
///  2. It reads the red badge number on Dock icons whose name matches.
///
/// Only the matched name is passed on. Banner text is compared in memory
/// and immediately discarded; nothing is logged or stored.
final class NotificationWatcher {
    static let defaultKeywords = ["Claude", "Muse", "Grok"]

    var keywords: [String]
    private let onNotice: (String) -> Void
    private var timer: Timer?
    /// Banner fingerprints already reacted to, with the time we saw them.
    private var seenBanners: [Int: Date] = [:]
    private var dockBadges: [String: String] = [:]
    private var primed = false

    init(keywords: [String], onNotice: @escaping (String) -> Void) {
        self.keywords = keywords
        self.onNotice = onNotice
    }

    func start() {
        guard timer == nil else { return }
        primed = false
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func poll() {
        guard AXIsProcessTrusted(), !keywords.isEmpty else { return }
        let now = Date()
        seenBanners = seenBanners.filter { now.timeIntervalSince($0.value) < 600 }

        var hits: [String] = []
        hits += checkBanners(now: now)
        hits += checkDockBadges()

        // The first pass only records what is already on screen, so the cat
        // doesn't react to old notifications right after launch.
        if primed, let first = hits.first { onNotice(first) }
        primed = true
    }

    // MARK: Notification banners

    private static let notificationCenterIDs = ["com.apple.notificationcenterui", "com.apple.UserNotificationCenter"]

    private func checkBanners(now: Date) -> [String] {
        var hits: [String] = []
        for id in Self.notificationCenterIDs {
            for app in NSRunningApplication.runningApplications(withBundleIdentifier: id) {
                let axApp = AXUIElementCreateApplication(app.processIdentifier)
                for window in Self.children(of: axApp, attribute: kAXWindowsAttribute) {
                    // Each banner is a group somewhere under the window; collect
                    // the text of every group that looks like one notification.
                    for banner in Self.bannerTexts(in: window) {
                        guard let name = match(banner) else { continue }
                        let key = banner.hashValue
                        if seenBanners[key] == nil { hits.append(name) }
                        seenBanners[key] = now
                    }
                }
            }
        }
        return hits
    }

    /// Returns one combined string per notification-like element.
    private static func bannerTexts(in window: AXUIElement) -> [String] {
        var results: [String] = []
        func visit(_ el: AXUIElement, depth: Int) {
            guard depth < 12 else { return }
            let role = string(el, kAXRoleAttribute) ?? ""
            let subrole = string(el, kAXSubroleAttribute) ?? ""
            let kids = children(of: el, attribute: kAXChildrenAttribute)
            // A notification is usually an AXGroup (subrole AXNotificationCenterBanner
            // or similar) whose text lives in its description or static texts.
            if role == kAXGroupRole as String || subrole.localizedCaseInsensitiveContains("notification") {
                var text = [string(el, kAXDescriptionAttribute), string(el, kAXTitleAttribute)]
                    .compactMap { $0 }.joined(separator: " ")
                for k in kids where (string(k, kAXRoleAttribute) ?? "") == kAXStaticTextRole as String {
                    text += " " + (string(k, kAXValueAttribute) ?? "")
                }
                if !text.trimmingCharacters(in: .whitespaces).isEmpty { results.append(text) }
            }
            for k in kids { visit(k, depth: depth + 1) }
        }
        visit(window, depth: 0)
        return results
    }

    // MARK: Dock badges

    private func checkDockBadges() -> [String] {
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return [] }
        let axDock = AXUIElementCreateApplication(dock.processIdentifier)
        var hits: [String] = []
        for list in Self.children(of: axDock, attribute: kAXChildrenAttribute) {
            for item in Self.children(of: list, attribute: kAXChildrenAttribute) {
                guard let title = Self.string(item, kAXTitleAttribute), let name = match(title) else { continue }
                let badge = Self.string(item, "AXStatusLabel") ?? ""
                let old = dockBadges[title] ?? ""
                if !badge.isEmpty && badge != old && (Int(badge) ?? 1) >= (Int(old) ?? 0) {
                    hits.append(name)
                }
                dockBadges[title] = badge
            }
        }
        return hits
    }

    // MARK: Helpers

    private func match(_ text: String) -> String? {
        keywords.first { !$0.isEmpty && text.localizedCaseInsensitiveContains($0) }
    }

    private static func string(_ el: AXUIElement, _ attribute: String) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attribute as CFString, &value) == .success else { return nil }
        return value as? String
    }

    private static func children(of el: AXUIElement, attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(el, attribute as CFString, &value) == .success,
              let array = value as? [AXUIElement] else { return [] }
        return array
    }
}
