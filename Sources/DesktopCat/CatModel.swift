import AppKit

/// Holds the cat's "mood" as a set of event timestamps. The renderer turns
/// these into poses for any moment in time, so animation is just a function
/// of (model, now).
final class CatModel {
    /// Extra room above the cat for ears, jumps, hearts and Zzz.
    static let topPadding: CGFloat = 36
    /// Extra room on each side, so a rainbow can fly far. Transparent, so
    /// clicks there go straight through to whatever is behind.
    static let sidePadding: CGFloat = 80
    static let canvasSize = CGSize(width: 220 + 2 * sidePadding, height: 230 + topPadding)
    /// Eye midpoint in canvas coordinates (y down). Used to aim the gaze.
    static let eyeMidpoint = CGPoint(x: 110 + sidePadding, y: 80 + topPadding)

    static let drowsyAfter: Double = 45
    static let sleepAfter: Double = 120

    weak var window: NSWindow?
    var scale: CGFloat = 1

    /// Used by snapshot mode to pin the gaze direction.
    var gazeOverride: CGVector?

    var startTime: Double
    var lastActivity: Double
    var lastKeyTime: Double = -100
    var leftTapTime: Double = -100
    var rightTapTime: Double = -100
    var jumpTime: Double = -100
    var scratchStart: Double = -100
    var scratchUntil: Double = -100
    var startleTime: Double = -100
    var winkTime: Double = -100
    var earTwitchTime: Double = -100
    var arrowTime: Double = -100
    var arrowDir = CGVector(dx: 0, dy: 0)
    var petTime: Double = -100
    var wakeTime: Double = -100
    var noticeTime: Double = -100
    var drinkTime: Double = -100
    var drinkAmount: Int = 0
    var waterReminder = false
    var reminderTime: Double = -100
    var breakStart: Double = -100
    var breakReturn: Double = -100
    /// Walk towards the middle of the screen: left if we're on the right half.
    var breakFacingLeft = true
    static let drinkDuration: Double = 3.0
    var noticeName: String = ""
    var recentKeys: [Double] = []
    var pressedKey: (row: Int, col: Int, time: Double) = (0, 0, -100)

    init(now: Double = Date.timeIntervalSinceReferenceDate) {
        startTime = now
        lastActivity = now
    }

    static var now: Double { Date.timeIntervalSinceReferenceDate }

    // MARK: - Derived state

    func idleTime(_ now: Double) -> Double { now - lastActivity }
    func isSleeping(_ now: Double) -> Bool { idleTime(now) > Self.sleepAfter }
    func isDrowsy(_ now: Double) -> Bool {
        let idle = idleTime(now)
        return idle > Self.drowsyAfter && idle <= Self.sleepAfter
    }

    /// Keys per second over the last two seconds.
    func typingSpeed(_ now: Double) -> Double {
        Double(recentKeys.filter { now - $0 < 2 }.count) / 2
    }

    func isScratching(_ now: Double) -> Bool { now >= scratchStart && now < scratchUntil }

    /// Gaze direction, each component roughly in -1...1.
    func gaze(_ now: Double) -> CGVector {
        if now - arrowTime < 1.0 { return arrowDir }
        if isNoticing(now) { return CGVector(dx: 0.85, dy: -0.9) }
        if isDrinking(now) { return CGVector(dx: 0, dy: -0.4) }
        if let g = gazeOverride { return g }
        guard let window else { return .zero }
        let mouse = NSEvent.mouseLocation
        let frame = window.frame
        let eye = CGPoint(x: frame.minX + Self.eyeMidpoint.x * scale,
                          y: frame.maxY - Self.eyeMidpoint.y * scale)
        let dx = mouse.x - eye.x
        let dy = -(mouse.y - eye.y) // flip to view coordinates (y down)
        let dist = max(1, hypot(dx, dy))
        let strength = min(1, dist / (120 * scale))
        return CGVector(dx: dx / dist * strength, dy: dy / dist * strength)
    }

    // MARK: - Events

    func handleKey(_ category: KeyCategory, command: Bool, isRepeat: Bool, now: Double = CatModel.now) {
        // During a stretch break the keyboard is gone, so no typing reactions.
        if breakPhase(now) != .none { lastActivity = now; return }
        if isSleeping(now) { wakeTime = now }
        lastActivity = now
        lastKeyTime = now
        recentKeys.append(now)
        recentKeys.removeAll { now - $0 > 2 }

        switch category {
        case .enter:
            if now - jumpTime > 0.45 { jumpTime = now }
            leftTapTime = now; rightTapTime = now
            pressedKey = (2, 12, now)
        case .delete:
            if !isScratching(now) { scratchStart = now }
            scratchUntil = now + 0.7
            pressedKey = (0, 12, now)
        case .space:
            leftTapTime = now; rightTapTime = now
            pressedKey = (2, 6, now)
        case .escape:
            startleTime = now
            rightTapTime = now
            pressedKey = (0, 0, now)
        case .tab:
            earTwitchTime = now
            rightTapTime = now
            pressedKey = (1, 0, now)
        case let .arrow(dx, dy):
            arrowTime = now
            arrowDir = CGVector(dx: dx, dy: dy)
            leftTapTime = now
            pressedKey = (2, 11, now)
        case let .regular(left):
            if command { winkTime = now }
            // The cat faces us, so its left paw is on our right.
            if left { rightTapTime = now } else { leftTapTime = now }
            let row = Int.random(in: 0...1)
            pressedKey = (row, left ? Int.random(in: 1...5) : Int.random(in: 7...11), now)
        }
        _ = isRepeat
    }

    /// A notification from a watched app/bot showed up.
    func notice(_ name: String, now: Double = CatModel.now) {
        if isSleeping(now) { wakeTime = now }
        lastActivity = now
        noticeTime = now
        noticeName = name
    }

    func drink(_ ml: Int, now: Double = CatModel.now) {
        if isSleeping(now) { wakeTime = now }
        lastActivity = now
        waterReminder = false
        drinkTime = now
        drinkAmount = ml
    }

    func isDrinking(_ now: Double) -> Bool { now - drinkTime >= 0 && now - drinkTime < Self.drinkDuration }

    func remindWater(now: Double = CatModel.now) {
        if isSleeping(now) { wakeTime = now }
        lastActivity = now
        if !waterReminder { reminderTime = now }
        waterReminder = true
    }

    // MARK: Stretch break

    enum BreakPhase: Equatable {
        case none
        case throwing(Double)   // swats the keyboard away
        case walking(Double)    // walks off to the left
        case stretching(Double) // big stretch and yawn
        case rainbow(Double)    // rainbow, until you click
        case returning(Double)  // walks back
        case landing(Double)    // keyboard drops back in
    }

    static let throwEnd = 0.9, walkEnd = 2.7, stretchEnd = 4.6
    static let returnWalk = 1.2, landDuration = 0.5

    func startBreak(facingLeft: Bool = true, now: Double = CatModel.now) {
        breakFacingLeft = facingLeft
        if isSleeping(now) { wakeTime = now }
        lastActivity = now
        breakStart = now
        breakReturn = -100
    }

    /// Click during a break: walk back and put the keyboard back.
    func endBreak(now: Double = CatModel.now) {
        guard breakReturn < breakStart, now - breakStart > Self.throwEnd else { return }
        lastActivity = now
        breakReturn = now
    }

    var breakWaitingForClick: Bool { breakStart > breakReturn }

    func breakPhase(_ now: Double) -> BreakPhase {
        if breakReturn >= breakStart {
            let r = now - breakReturn
            if r < 0 { return .none }
            if r < Self.returnWalk { return .returning(r) }
            if r < Self.returnWalk + Self.landDuration { return .landing(r - Self.returnWalk) }
            return .none
        }
        let t = now - breakStart
        if t < 0 { return .none }
        if t < Self.throwEnd { return .throwing(t) }
        if t < Self.walkEnd { return .walking(t - Self.throwEnd) }
        if t < Self.stretchEnd { return .stretching(t - Self.walkEnd) }
        return .rainbow(t - Self.stretchEnd)
    }

    func isNoticing(_ now: Double) -> Bool { now - noticeTime >= 0 && now - noticeTime < 3.5 }

    func pet(now: Double = CatModel.now) {
        if isSleeping(now) { wakeTime = now }
        lastActivity = now
        petTime = now
    }
}
