import AppKit
import SwiftUI

/// Reminds you to drink water on an interval and keeps today's log.
/// Everything is stored locally in UserDefaults.
final class WaterTracker {
    static let amounts = [150, 250, 350]
    static let intervals: [(title: String, minutes: Int)] = [
        ("30 分鐘", 30), ("45 分鐘", 45), ("1 個鐘", 60), ("1.5 個鐘", 90), ("2 個鐘", 120),
    ]
    static let snoozeMinutes = 10

    struct Entry { let time: String; let ml: Int }

    private let defaults = UserDefaults.standard
    private var timer: Timer?
    private var nextDue = Date.distantFuture
    var onRemind: (() -> Void)?

    var intervalMinutes: Int {
        get { defaults.object(forKey: "waterInterval") as? Int ?? 60 }
        set { defaults.set(newValue, forKey: "waterInterval"); reschedule() }
    }

    /// Master on/off switch for reminders (logging still works when off).
    var enabled: Bool {
        get { defaults.object(forKey: "waterEnabled") as? Bool ?? true }
        set { defaults.set(newValue, forKey: "waterEnabled"); reschedule() }
    }

    var dailyGoal: Int {
        get { defaults.object(forKey: "waterGoal") as? Int ?? 2000 }
        set { defaults.set(newValue, forKey: "waterGoal") }
    }

    func start() {
        reschedule()
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in self?.tick() }
    }

    /// Next reminder one full interval from now.
    func reschedule() {
        let mins = intervalMinutes
        nextDue = enabled && mins > 0 ? Date().addingTimeInterval(Double(mins) * 60) : .distantFuture
    }

    func snooze() {
        nextDue = Date().addingTimeInterval(Double(Self.snoozeMinutes) * 60)
    }

    var minutesUntilNext: Int? {
        guard nextDue != .distantFuture else { return nil }
        return max(0, Int(ceil(nextDue.timeIntervalSinceNow / 60)))
    }

    private func tick() {
        guard enabled, Date() >= nextDue else { return }
        // Wait a full interval before asking again, even if this one is ignored.
        reschedule()
        onRemind?()
    }

    // MARK: Log

    private static func dayKey(_ date: Date = Date()) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return "water." + f.string(from: date)
    }

    func log(_ ml: Int) {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        var list = defaults.stringArray(forKey: Self.dayKey()) ?? []
        list.append("\(f.string(from: Date()))|\(ml)")
        defaults.set(list, forKey: Self.dayKey())
        reschedule()
    }

    func undoLast() {
        var list = defaults.stringArray(forKey: Self.dayKey()) ?? []
        guard !list.isEmpty else { return }
        list.removeLast()
        defaults.set(list, forKey: Self.dayKey())
    }

    var todayEntries: [Entry] {
        (defaults.stringArray(forKey: Self.dayKey()) ?? []).compactMap { raw in
            let parts = raw.split(separator: "|")
            guard parts.count == 2, let ml = Int(parts[1]) else { return nil }
            return Entry(time: String(parts[0]), ml: ml)
        }
    }

    var todayTotal: Int { todayEntries.reduce(0) { $0 + $1.ml } }
}

// MARK: - Popup

/// Small floating panel: pick how much you drank, and see today's total.
final class WaterPanel: NSPanel {
    init(tracker: WaterTracker, reminder: Bool,
         onPick: @escaping (Int) -> Void, onSnooze: @escaping () -> Void, onClose: @escaping () -> Void) {
        super.init(contentRect: NSRect(x: 0, y: 0, width: 290, height: 200),
                   styleMask: [.titled, .closable, .nonactivatingPanel, .utilityWindow, .fullSizeContentView],
                   backing: .buffered, defer: false)
        title = reminder ? "飲水時間！" : "飲水紀錄"
        titlebarAppearsTransparent = true
        level = .floating
        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]

        let view = WaterPromptView(
            reminder: reminder,
            total: tracker.todayTotal,
            goal: tracker.dailyGoal,
            entries: tracker.todayEntries,
            onPick: onPick, onSnooze: onSnooze)
        let host = NSHostingView(rootView: view)
        contentView = host
        setContentSize(host.fittingSize)
        closeHandler = onClose
    }

    private var closeHandler: (() -> Void)?
    private var closingFromButton = false

    func closeQuietly() {
        closingFromButton = true
        close()
    }

    override func close() {
        if !closingFromButton { closeHandler?() }
        super.close()
    }

    /// Place the panel just above (or beside) the cat.
    func position(near frame: NSRect) {
        let screen = NSScreen.screens.first { $0.frame.intersects(frame) } ?? NSScreen.main
        let vf = screen?.visibleFrame ?? frame
        var origin = NSPoint(x: frame.midX - self.frame.width / 2, y: frame.maxY + 6)
        if origin.y + self.frame.height > vf.maxY { origin.y = frame.minY + frame.height * 0.3 ; origin.x = frame.minX - self.frame.width - 6 }
        origin.x = min(max(origin.x, vf.minX + 8), vf.maxX - self.frame.width - 8)
        origin.y = min(max(origin.y, vf.minY + 8), vf.maxY - self.frame.height - 8)
        setFrameOrigin(origin)
    }
}

struct WaterPromptView: View {
    let reminder: Bool
    let total: Int
    let goal: Int
    let entries: [WaterTracker.Entry]
    let onPick: (Int) -> Void
    let onSnooze: () -> Void

    private let blue = Color(hex: 0x3BA3D9)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(reminder ? "飲啖水先啦 🐱💧 飲咗幾多？" : "飲咗幾多水？")
                .font(.system(size: 14, weight: .semibold, design: .rounded))

            HStack(spacing: 8) {
                ForEach(WaterTracker.amounts, id: \.self) { ml in
                    Button { onPick(ml) } label: {
                        VStack(spacing: 2) {
                            Image(systemName: ml >= 350 ? "waterbottle.fill" : (ml >= 250 ? "mug.fill" : "cup.and.saucer.fill"))
                                .font(.system(size: 18))
                            Text("\(ml) ml").font(.system(size: 12, weight: .semibold, design: .rounded))
                        }
                        .frame(width: 66, height: 50)
                    }
                    .buttonStyle(.bordered)
                    .tint(blue)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("今日飲咗").foregroundColor(.secondary)
                    Spacer()
                    Text(verbatim: "\(total) / \(goal) ml").fontWeight(.semibold)
                }
                .font(.system(size: 12, design: .rounded))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.secondary.opacity(0.2))
                        Capsule().fill(blue)
                            .frame(width: geo.size.width * min(1, Double(total) / Double(max(goal, 1))))
                    }
                }
                .frame(height: 8)
                if !entries.isEmpty {
                    Text(entries.suffix(6).map { "\($0.time) \($0.ml)ml" }.joined(separator: " · "))
                        .font(.system(size: 10, design: .rounded))
                        .foregroundColor(.secondary)
                        .lineLimit(2)
                }
            }

            if reminder {
                Button("遲 \(WaterTracker.snoozeMinutes) 分鐘再提我", action: onSnooze)
                    .buttonStyle(.link)
                    .font(.system(size: 11))
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 30)
        .padding(.bottom, 14)
        .frame(width: 290, alignment: .leading)
    }
}
