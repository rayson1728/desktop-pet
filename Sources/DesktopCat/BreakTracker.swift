import Foundation

/// Reminds you to get up and move around on an interval.
final class BreakTracker {
    static let intervals: [(title: String, minutes: Int)] = [
        ("30 分鐘", 30), ("45 分鐘", 45), ("1 個鐘", 60), ("1.5 個鐘", 90), ("2 個鐘", 120),
    ]

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var nextDue = Date.distantFuture
    /// Called when it's time. Return false to skip (e.g. you're away).
    var onRemind: (() -> Bool)?

    var enabled: Bool {
        get { defaults.object(forKey: "breakEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "breakEnabled"); reschedule() }
    }

    var intervalMinutes: Int {
        get { defaults.object(forKey: "breakInterval") as? Int ?? 60 }
        set { defaults.set(newValue, forKey: "breakInterval"); reschedule() }
    }

    func start() {
        reschedule()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.tick() }
    }

    func reschedule() {
        nextDue = enabled ? Date().addingTimeInterval(Double(intervalMinutes) * 60) : .distantFuture
    }

    var minutesUntilNext: Int? {
        guard nextDue != .distantFuture else { return nil }
        return max(0, Int(ceil(nextDue.timeIntervalSinceNow / 60)))
    }

    private func tick() {
        guard enabled, Date() >= nextDue else { return }
        reschedule()
        _ = onRemind?()
    }
}
