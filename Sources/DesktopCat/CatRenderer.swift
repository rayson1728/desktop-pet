import SwiftUI

// MARK: - Palette (modeled on an orange tabby: ginger coat, darker stripes,
// cream chin, pink nose, yellow-green eyes)

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }
}

private enum Palette {
    static let coat = Color(hex: 0xEBA45C)
    static let coatLight = Color(hex: 0xF3BE82)
    static let stripe = Color(hex: 0xC97733)
    static let crease = Color(hex: 0xB8692B, alpha: 0.55)
    static let paw = Color(hex: 0xF6CE9C)
    static let cream = Color(hex: 0xFCEFDC)
    static let earInner = Color(hex: 0xF2AFA3)
    static let nose = Color(hex: 0xE8907F)
    static let mouth = Color(hex: 0x5A3420)
    static let irisOuter = Color(hex: 0xE0C43C)
    static let irisInner = Color(hex: 0xB4C24A)
    static let eyeLine = Color(hex: 0x3A2A1E)
    static let pupil = Color(hex: 0x231C16)
    static let whisker = Color(hex: 0x3E2C20, alpha: 0.8)
    static let blush = Color(hex: 0xF49A9A)
    static let kbFrame = Color(hex: 0x1F1F22)
    static let key = Color(hex: 0xFBFAF6)
    static let keyGrey = Color(hex: 0xD6D7CC)
    static let keyAccent = Color(hex: 0xE9A14A)
    static let keyPressed = Color(hex: 0xFFD7A3)
    static let zzz = Color(hex: 0x8C7FB0)
    static let heart = Color(hex: 0xF0607A)
    static let sparkle = Color(hex: 0xF5D75E)
    static let alert = Color(hex: 0xE5533A)
}

// MARK: - Math helpers

@inline(__always) private func clamp(_ x: Double, _ lo: Double = 0, _ hi: Double = 1) -> Double { min(hi, max(lo, x)) }
@inline(__always) private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }
@inline(__always) private func smooth(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }

private func mirrored(_ x: CGFloat) -> CGFloat { 220 - x }

// MARK: - Pose

/// Everything the drawing code needs, computed once per frame.
private struct Pose {
    var t: Double
    var sleeping: Bool
    var drowsy: Bool
    var jump: Double
    var happy: Bool
    var startled: Bool
    var surprised: Bool
    var scratch: Double
    var fast: Bool
    var wink: Bool
    var earTwitch: Double
    var gaze: CGVector
    var tilt: Double
    var headDrop: Double
    var breathe: Double
    var puff: Double
    var hover: Double
    var blink: Double // 1 = open, 0 = closed
    var noticing: Bool
    /// 0 = cup down, 1 = cup at mouth
    var drink: Double
    var sipping: Bool
    /// 0 = paws on keyboard, 1 = holding the cup up, waiting for you
    var hold: Double
    var throwing: Double // 0...1 swipe amount while swatting the keyboard

    init(model: CatModel, now: Double) {
        t = now - model.startTime
        sleeping = model.isSleeping(now)
        drowsy = model.isDrowsy(now)

        let jumpDt = now - model.jumpTime
        jump = jumpDt >= 0 && jumpDt < 0.5 ? sin(.pi * jumpDt / 0.5) * 22 : 0
        noticing = model.isNoticing(now)
        let drinkDt = now - model.drinkTime
        if drinkDt >= 0 && drinkDt < CatModel.drinkDuration {
            let up = smooth(drinkDt / 0.35)
            let down = 1 - smooth((drinkDt - (CatModel.drinkDuration - 0.45)) / 0.45)
            drink = min(up, down)
            sipping = drinkDt > 0.35 && drinkDt < CatModel.drinkDuration - 0.45
        } else {
            drink = 0
            sipping = false
        }
        hold = model.waterReminder && drink == 0 ? smooth((now - model.reminderTime) / 0.4) : 0
        if case let .throwing(bt) = model.breakPhase(now) {
            throwing = sin(.pi * clamp(bt / 0.55))
            hold = 0
        } else {
            throwing = 0
        }
        let noticeDt = now - model.noticeTime
        if noticeDt >= 0 && noticeDt < 0.3 { jump = max(jump, sin(.pi * noticeDt / 0.3) * 8) }

        happy = (now - model.petTime < 1.6) || (jumpDt >= 0 && jumpDt < 0.8)
            || (now - model.drinkTime >= 0 && now - model.drinkTime < CatModel.drinkDuration + 0.8)
        startled = now - model.startleTime < 0.7
        surprised = startled || now - model.wakeTime < 0.9 || noticing

        if now >= model.scratchStart {
            let inA = (now - model.scratchStart) / 0.12
            let outA = (model.scratchUntil - now) / 0.15
            scratch = smooth(min(inA, outA))
        } else {
            scratch = 0
        }

        fast = model.typingSpeed(now) >= 6
        wink = now - model.winkTime < 0.35

        let twitchDt = now - model.earTwitchTime
        earTwitch = twitchDt >= 0 && twitchDt < 0.35 ? sin(.pi * twitchDt / 0.35) : 0

        gaze = sleeping ? CGVector(dx: 0, dy: 0.3) : model.gaze(now)

        let arrowDt = now - model.arrowTime
        let arrowTilt = arrowDt < 1.0 ? model.arrowDir.dx * 9 * (1 - smooth((arrowDt - 0.7) / 0.3)) : 0
        tilt = sleeping ? 7 : arrowTilt + gaze.dx * 2

        headDrop = sleeping ? 7 : (drowsy ? 3 : 0)
        headDrop -= drink * 3 + (sipping ? (1 + sin(t * 9)) * 0.8 : 0)
        breathe = sleeping ? sin(t * 1.7) : sin(t * 2.3) * 0.3
        puff = startled ? 1 + 0.05 * (1 - smooth((now - model.startleTime) / 0.7)) : 1

        let activity = clamp(1 - (now - model.lastKeyTime - 0.8) / 0.5)
        hover = -5 * activity

        if sleeping {
            blink = 0
        } else {
            let cycle = t.truncatingRemainder(dividingBy: 4.3)
            let b = cycle < 0.16 ? abs(cycle / 0.08 - 1) : 1
            blink = drowsy ? min(b, 0.42 + 0.08 * sin(t * 0.8)) : b
        }
    }
}

// MARK: - Renderer

enum CatRenderer {
    static func draw(_ ctx: GraphicsContext, size: CGSize, model: CatModel, now: Double) {
        let pose = Pose(model: model, now: now)
        var c = ctx
        c.scaleBy(x: size.width / CatModel.canvasSize.width,
                  y: size.height / CatModel.canvasSize.height)
        c.translateBy(x: CatModel.sidePadding, y: CatModel.topPadding)

        let phase = model.breakPhase(now)
        switch phase {
        case .walking, .stretching, .rainbow, .returning:
            drawBreakScene(c, phase: phase, model: model, now: now)
            return
        default:
            break
        }

        // Keyboard flying away (throw) or dropping back in (landing).
        var kb = c
        var kbAlpha = 1.0
        if case let .throwing(t) = phase {
            let k = clamp((t - 0.3) / 0.6)
            kb.translateBy(x: 110 + 230 * k, y: 198 - 70 * sin(.pi * k * 0.8) + 90 * k * k)
            kb.rotate(by: .degrees(160 * k))
            kb.translateBy(x: -110, y: -198)
            kbAlpha = 1 - smooth((k - 0.7) / 0.3)
        } else if case let .landing(t) = phase {
            let k = clamp(t / CatModel.landDuration)
            let drop = (1 - k) * (1 - k) * -160 + (k > 0.8 ? sin(.pi * (k - 0.8) / 0.2) * -4 : 0)
            kb.translateBy(x: 0, y: drop)
        }

        // Soft shadow under the keyboard.
        c.fill(Path(ellipseIn: CGRect(x: 36, y: 214, width: 148, height: 9)),
               with: .color(.black.opacity(0.13 * kbAlpha)))

        var cat = c
        cat.translateBy(x: 0, y: -pose.jump)
        cat.translateBy(x: 110, y: 196)
        cat.scaleBy(x: pose.puff * (1 + pose.breathe * 0.006),
                    y: pose.puff * (1 + pose.breathe * 0.014))
        cat.translateBy(x: -110, y: -196)

        drawTail(cat, pose)
        drawBody(cat)

        var head = cat
        head.translateBy(x: pose.gaze.dx * 2.5, y: pose.gaze.dy * 1.5 + pose.headDrop)
        head.translateBy(x: 110, y: 112)
        head.rotate(by: .degrees(pose.tilt))
        head.translateBy(x: -110, y: -112)
        drawHead(head, pose)

        if kbAlpha > 0 {
            kb.opacity = kbAlpha
            drawKeyboard(kb, model: model, now: now)
        }
        drawArms(cat, pose, model: model, now: now)
        drawEffects(cat, pose, model: model, now: now)
    }

    // MARK: Tail (short, stubby bobtail)

    private static func drawTail(_ c: GraphicsContext, _ p: Pose) {
        let speed = p.sleeping ? 0.6 : (p.fast || p.noticing ? 9.0 : 2.2)
        let amp = p.sleeping ? 2.0 : (p.fast ? 14.0 : 9.0)
        var t = c
        let base = CGPoint(x: 157, y: 172)
        t.translateBy(x: base.x, y: base.y)
        t.rotate(by: .degrees(sin(p.t * speed) * amp - 8))
        t.translateBy(x: -base.x, y: -base.y)
        var tail = Path()
        tail.move(to: base)
        tail.addQuadCurve(to: CGPoint(x: 185, y: 156), control: CGPoint(x: 179, y: 172))
        t.stroke(tail, with: .color(Palette.coat), style: StrokeStyle(lineWidth: 15, lineCap: .round))
        var band = Path()
        band.move(to: CGPoint(x: 179, y: 154))
        band.addLine(to: CGPoint(x: 187, y: 166))
        t.stroke(band, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    // MARK: Body (one chubby pear shape, no outlines)

    private static func bodyPath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 110, y: 96))
        p.addCurve(to: CGPoint(x: 49, y: 160), control1: CGPoint(x: 70, y: 96), control2: CGPoint(x: 49, y: 124))
        p.addCurve(to: CGPoint(x: 110, y: 196), control1: CGPoint(x: 49, y: 190), control2: CGPoint(x: 80, y: 196))
        p.addCurve(to: CGPoint(x: 171, y: 160), control1: CGPoint(x: 140, y: 196), control2: CGPoint(x: 171, y: 190))
        p.addCurve(to: CGPoint(x: 110, y: 96), control1: CGPoint(x: 171, y: 124), control2: CGPoint(x: 150, y: 96))
        p.closeSubpath()
        return p
    }

    private static func drawBody(_ c: GraphicsContext) {
        let body = bodyPath()
        c.fill(body, with: .color(Palette.coat))

        var inner = c
        inner.clip(to: body)
        // Thin curved side stripes
        let stripe = StrokeStyle(lineWidth: 2.4, lineCap: .round)
        for y in [132.0, 146.0, 160.0] {
            for left in [true, false] {
                let x0: CGFloat = 50, len: CGFloat = 16
                func m(_ x: CGFloat) -> CGFloat { left ? x : mirrored(x) }
                var s = Path()
                s.move(to: CGPoint(x: m(x0), y: y))
                s.addQuadCurve(to: CGPoint(x: m(x0 + len), y: y + 7), control: CGPoint(x: m(x0 + len * 0.7), y: y - 1))
                inner.stroke(s, with: .color(Palette.stripe), style: stripe)
            }
        }
    }

    // MARK: Head

    private static func earPath(left: Bool, inner: Bool) -> Path {
        let pts: [CGPoint] = inner
            ? [CGPoint(x: 74, y: 56), CGPoint(x: 77, y: 32), CGPoint(x: 96, y: 46)]
            : [CGPoint(x: 64, y: 66), CGPoint(x: 73, y: 22), CGPoint(x: 104, y: 46)]
        let m = pts.map { left ? $0 : CGPoint(x: mirrored($0.x), y: $0.y) }
        var p = Path()
        p.move(to: m[0])
        let r = inner ? 0.25 : 0.3
        let tipA = CGPoint(x: m[1].x + (m[0].x - m[1].x) * r, y: m[1].y + (m[0].y - m[1].y) * r)
        let tipB = CGPoint(x: m[1].x + (m[2].x - m[1].x) * r, y: m[1].y + (m[2].y - m[1].y) * r)
        p.addLine(to: tipA)
        p.addQuadCurve(to: tipB, control: m[1])
        p.addLine(to: m[2])
        p.closeSubpath()
        return p
    }

    private static func headPath() -> Path {
        var p = Path(ellipseIn: CGRect(x: 63, y: 42, width: 94, height: 74))
        p.addPath(Path(ellipseIn: CGRect(x: 60, y: 66, width: 100, height: 52)))
        return p
    }

    private static func drawHead(_ c: GraphicsContext, _ p: Pose) {
        for left in [true, false] {
            var e = c
            let base = left ? CGPoint(x: 84, y: 54) : CGPoint(x: mirrored(84), y: 54)
            var angle = 0.0
            if left { angle -= 16 * p.earTwitch }
            angle += (left ? -1 : 1) * 14 * p.scratch
            if p.sleeping { angle += left ? -6 : 6 }
            e.translateBy(x: base.x, y: base.y)
            e.rotate(by: .degrees(angle))
            if p.startled || p.noticing { e.scaleBy(x: 1, y: 1.12) }
            e.translateBy(x: -base.x, y: -base.y)
            e.fill(earPath(left: left, inner: false), with: .color(Palette.coat))
            e.fill(earPath(left: left, inner: true), with: .color(Palette.earInner))
        }

        let head = headPath()
        c.fill(head, with: .color(Palette.coat))

        var h = c
        h.clip(to: head)
        // Three little forehead marks
        for (a, b) in [((100.0, 49.0), (102.0, 57.0)), ((110.0, 47.0), (110.0, 56.0)), ((120.0, 49.0), (118.0, 57.0))] {
            var line = Path()
            line.move(to: CGPoint(x: a.0, y: a.1))
            line.addLine(to: CGPoint(x: b.0, y: b.1))
            h.stroke(line, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        }
        // Thin cheek stripes
        for y in [82.0, 90.0] {
            for left in [true, false] {
                var line = Path()
                let x0: CGFloat = 60
                line.move(to: CGPoint(x: left ? x0 : mirrored(x0), y: y))
                line.addLine(to: CGPoint(x: left ? x0 + 9 : mirrored(x0 + 9), y: y + 1.5))
                h.stroke(line, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
            }
        }
        // White chin
        h.fill(Path(ellipseIn: CGRect(x: 98, y: 100, width: 24, height: 14)), with: .color(Palette.cream))

        if p.happy {
            h.fill(Path(ellipseIn: CGRect(x: 70, y: 94, width: 14, height: 8)), with: .color(Palette.blush.opacity(0.55)))
            h.fill(Path(ellipseIn: CGRect(x: 136, y: 94, width: 14, height: 8)), with: .color(Palette.blush.opacity(0.55)))
        }

        drawEyes(c, p)
        drawNoseAndMouth(c, p)
        drawWhiskers(c)
    }

    // MARK: Eyes

    private enum EyeStyle { case open(Double), sleep, happy, squint }

    private static func drawEyes(_ c: GraphicsContext, _ p: Pose) {
        for (i, center) in [CGPoint(x: 90, y: 81), CGPoint(x: 130, y: 81)].enumerated() {
            let isLeft = i == 0
            let style: EyeStyle
            if p.sleeping { style = .sleep }
            else if p.scratch > 0.3 || p.throwing > 0.05 { style = .squint }
            else if p.happy { style = .happy }
            else if p.wink && isLeft { style = .happy }
            else if p.surprised { style = .open(1) }
            else { style = .open(p.blink) }
            drawEye(c, center: center, style: style, isLeft: isLeft, p)
        }
    }

    private static func drawEye(_ c: GraphicsContext, center: CGPoint, style: EyeStyle, isLeft: Bool, _ p: Pose) {
        let line = StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)
        switch style {
        case .sleep:
            var arc = Path()
            arc.move(to: CGPoint(x: center.x - 9, y: center.y + 1))
            arc.addQuadCurve(to: CGPoint(x: center.x + 9, y: center.y + 1), control: CGPoint(x: center.x, y: center.y + 8))
            c.stroke(arc, with: .color(Palette.eyeLine), style: line)
        case .happy:
            var arc = Path()
            arc.move(to: CGPoint(x: center.x - 9, y: center.y + 3))
            arc.addQuadCurve(to: CGPoint(x: center.x + 9, y: center.y + 3), control: CGPoint(x: center.x, y: center.y - 8))
            c.stroke(arc, with: .color(Palette.eyeLine), style: line)
        case .squint:
            var v = Path()
            let dir: CGFloat = isLeft ? 1 : -1
            v.move(to: CGPoint(x: center.x - 7 * dir, y: center.y - 6))
            v.addLine(to: CGPoint(x: center.x + 6 * dir, y: center.y))
            v.addLine(to: CGPoint(x: center.x - 7 * dir, y: center.y + 6))
            c.stroke(v, with: .color(Palette.eyeLine), style: line)
        case .open(let openness):
            if openness < 0.12 {
                var l = Path()
                l.move(to: CGPoint(x: center.x - 10, y: center.y + 2))
                l.addQuadCurve(to: CGPoint(x: center.x + 10, y: center.y + 2), control: CGPoint(x: center.x, y: center.y + 5))
                c.stroke(l, with: .color(Palette.eyeLine), style: line)
                return
            }
            let rx: CGFloat = p.surprised ? 13.5 : 12.5
            let ry: CGFloat = (p.surprised ? 14 : 13) * openness
            let shape = Path(ellipseIn: CGRect(x: center.x - rx, y: center.y - ry + (1 - openness) * 5, width: rx * 2, height: ry * 2))
            c.fill(shape, with: .radialGradient(Gradient(colors: [Palette.irisInner, Palette.irisOuter]),
                                                center: center, startRadius: 1, endRadius: rx))
            var inside = c
            inside.clip(to: shape)
            let px = center.x + p.gaze.dx * 5.5
            let py = center.y + p.gaze.dy * 5
            let pw: CGFloat = p.surprised ? 11 : 7
            let ph: CGFloat = p.surprised ? 12 : 16
            inside.fill(Path(ellipseIn: CGRect(x: px - pw / 2, y: py - ph / 2, width: pw, height: ph)), with: .color(Palette.pupil))
            if p.fast {
                inside.fill(sparklePath(center: CGPoint(x: px - 2, y: py - 3), radius: 5), with: .color(.white))
            } else {
                inside.fill(Path(ellipseIn: CGRect(x: px - 5, y: py - 6.5, width: 4.6, height: 4.6)), with: .color(.white))
                inside.fill(Path(ellipseIn: CGRect(x: px + 1.6, y: py + 2.6, width: 2.2, height: 2.2)), with: .color(.white.opacity(0.85)))
            }
        }
    }

    // MARK: Nose, mouth, whiskers

    private static func drawNoseAndMouth(_ c: GraphicsContext, _ p: Pose) {
        var nose = Path()
        nose.move(to: CGPoint(x: 105.5, y: 93))
        nose.addQuadCurve(to: CGPoint(x: 114.5, y: 93), control: CGPoint(x: 110, y: 91))
        nose.addQuadCurve(to: CGPoint(x: 110, y: 98), control: CGPoint(x: 113.5, y: 96))
        nose.addQuadCurve(to: CGPoint(x: 105.5, y: 93), control: CGPoint(x: 106.5, y: 96))
        nose.closeSubpath()
        c.fill(nose, with: .color(Palette.nose))

        let line = StrokeStyle(lineWidth: 1.3, lineCap: .round, lineJoin: .round)
        if p.happy || p.surprised {
            let r = p.surprised && !p.happy ? CGRect(x: 107, y: 100, width: 6, height: 6) : CGRect(x: 105, y: 100, width: 10, height: 7)
            var mouth = Path()
            if p.happy {
                mouth.move(to: CGPoint(x: r.minX, y: r.minY))
                mouth.addLine(to: CGPoint(x: r.maxX, y: r.minY))
                mouth.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY + 4))
                mouth.closeSubpath()
            } else {
                mouth = Path(ellipseIn: r)
            }
            c.fill(mouth, with: .color(Color(hex: 0xB9473F)))
        } else {
            var m = Path()
            m.move(to: CGPoint(x: 110, y: 98))
            m.addLine(to: CGPoint(x: 110, y: 100.5))
            m.addQuadCurve(to: CGPoint(x: 105, y: 101.5), control: CGPoint(x: 107.5, y: 104))
            m.move(to: CGPoint(x: 110, y: 100.5))
            m.addQuadCurve(to: CGPoint(x: 115, y: 101.5), control: CGPoint(x: 112.5, y: 104))
            c.stroke(m, with: .color(Palette.mouth), style: line)
        }
    }

    private static func drawWhiskers(_ c: GraphicsContext) {
        let style = StrokeStyle(lineWidth: 1.1, lineCap: .round)
        let sets: [((Double, Double), (Double, Double), (Double, Double))] = [
            ((82, 96), (54, 89), (68, 91)),
            ((82, 99), (52, 99), (67, 97.5)),
            ((83, 102), (55, 109), (69, 104)),
        ]
        for (from, to, ctl) in sets {
            for left in [true, false] {
                func m(_ x: Double) -> CGFloat { left ? x : mirrored(x) }
                var w = Path()
                w.move(to: CGPoint(x: m(from.0), y: from.1))
                w.addQuadCurve(to: CGPoint(x: m(to.0), y: to.1), control: CGPoint(x: m(ctl.0), y: ctl.1))
                c.stroke(w, with: .color(Palette.whisker), style: style)
            }
        }
    }

    // MARK: Keyboard

    /// Row 2 is: [accent x2] [key] [key] [space x5] [key] [key] [accent x2]
    private static let bottomRow: [(start: Int, span: Int, accent: Bool)] =
        [(0, 2, true), (2, 1, false), (3, 1, false), (4, 5, false), (9, 1, false), (10, 1, false), (11, 2, true)]

    private static func drawKeyboard(_ c: GraphicsContext, model: CatModel, now: Double) {
        let frame = Path(roundedRect: CGRect(x: 28, y: 178, width: 164, height: 40), cornerRadius: 7)
        c.fill(frame, with: .color(Palette.kbFrame))
        c.stroke(frame, with: .color(Color(hex: 0x4A4A50)), lineWidth: 0.8)

        let x0: CGFloat = 34, unit: CGFloat = 152 / 13, gap: CGFloat = 1.4, keyH: CGFloat = 9
        // The keyboard faces the cat, so from our side it is rotated 180°:
        // the space bar row is nearest the cat's paws.
        let rowsY: [CGFloat] = [203, 192.5, 182]
        let pressedActive = now - model.pressedKey.time < 0.14

        func keyRect(row: Int, start: Int, span: Int) -> CGRect {
            CGRect(x: x0 + CGFloat(13 - start - span) * unit + gap / 2, y: rowsY[row],
                   width: CGFloat(span) * unit - gap, height: keyH)
        }
        func drawKey(_ r: CGRect, color: Color, pressed: Bool) {
            let face = pressed ? Palette.keyPressed : color
            c.fill(Path(roundedRect: pressed ? r.offsetBy(dx: 0, dy: 0.8) : r, cornerRadius: 1.6), with: .color(face))
        }

        for row in 0..<2 {
            for col in 0..<13 {
                let pressed = pressedActive && model.pressedKey.row == row && model.pressedKey.col == col
                var color = Palette.key
                if row == 0 && (col == 0 || col == 12) { color = Palette.keyGrey }
                if row == 1 && col == 0 { color = Palette.keyAccent }
                if row == 1 && col == 12 { color = Palette.keyGrey }
                drawKey(keyRect(row: row, start: col, span: 1), color: color, pressed: pressed)
            }
        }
        for cell in bottomRow {
            let pressed = pressedActive && model.pressedKey.row == 2
                && (cell.start..<(cell.start + cell.span)).contains(model.pressedKey.col)
            let color = cell.start == 11 ? Palette.keyAccent : (cell.accent ? Palette.keyGrey : Palette.key)
            drawKey(keyRect(row: 2, start: cell.start, span: cell.span), color: color, pressed: pressed)
        }
    }

    // MARK: Arms and paws (no outlines; only a soft crease line)

    private static func pawOffset(sinceTap dt: Double, hover: Double) -> Double {
        if dt < 0 { return hover }
        if dt < 0.06 { return lerp(hover, 4, smooth(dt / 0.06)) }
        if dt < 0.22 { return lerp(4, hover, smooth((dt - 0.06) / 0.16)) }
        return hover
    }

    private static func drawArms(_ c: GraphicsContext, _ p: Pose, model: CatModel, now: Double) {
        let leftShoulder = CGPoint(x: 82, y: 142), rightShoulder = CGPoint(x: 138, y: 142)
        let restY: CGFloat = 180
        let sleepRest: Double = p.sleeping ? 1 : 0

        var leftPaw = CGPoint(x: 90, y: restY + pawOffset(sinceTap: now - model.leftTapTime, hover: p.hover) + sleepRest)
        var rightPaw = CGPoint(x: 130, y: restY + pawOffset(sinceTap: now - model.rightTapTime, hover: p.hover) + sleepRest)

        if p.scratch > 0 {
            let head = CGPoint(x: 152 + p.gaze.dx * 2.5, y: 60 + p.headDrop)
            let wiggle = CGPoint(x: sin(now * 38) * 3, y: cos(now * 38) * 2.5)
            rightPaw = CGPoint(x: lerp(rightPaw.x, head.x + wiggle.x, p.scratch),
                               y: lerp(rightPaw.y, head.y + wiggle.y, p.scratch))
        }
        if p.throwing > 0 {
            rightPaw = CGPoint(x: lerp(rightPaw.x, 176, p.throwing), y: lerp(rightPaw.y, 170, p.throwing))
        }
        if p.hold > 0 && p.drink == 0 {
            let bob = sin(p.t * 3) * 1.5
            let cupY = 140 + bob
            leftPaw = CGPoint(x: lerp(leftPaw.x, 94, p.hold), y: lerp(leftPaw.y, cupY + 9, p.hold))
            rightPaw = CGPoint(x: lerp(rightPaw.x, 126, p.hold), y: lerp(rightPaw.y, cupY + 9, p.hold))
            drawCup(c, center: CGPoint(x: 110, y: lerp(176, cupY, p.hold)), level: 0.82, tilt: 0)
        }
        if p.drink > 0 {
            let cupY = 116 + p.headDrop * 0.5
            leftPaw = CGPoint(x: lerp(leftPaw.x, 94, p.drink), y: lerp(leftPaw.y, cupY + 9, p.drink))
            rightPaw = CGPoint(x: lerp(rightPaw.x, 126, p.drink), y: lerp(rightPaw.y, cupY + 9, p.drink))
            drawCup(c, center: CGPoint(x: 110, y: lerp(140, cupY, p.drink)),
                    level: p.sipping ? max(0.25, 0.8 - (now - model.drinkTime - 0.35) * 0.25) : (now - model.drinkTime > 1 ? 0.25 : 0.8),
                    tilt: p.sipping ? -10 - sin(p.t * 9) * 3 : 0)
        }
        if p.jump > 0 {
            leftPaw.y += p.jump * 0.25
            rightPaw.y += p.jump * 0.25
        }

        for (isLeft, shoulder, paw) in [(true, leftShoulder, leftPaw), (false, rightShoulder, rightPaw)] {
            var arm = Path()
            arm.move(to: shoulder)
            arm.addLine(to: paw)
            c.stroke(arm, with: .color(Palette.coat), style: StrokeStyle(lineWidth: 17, lineCap: .round))

            // Soft crease along the inner side of the arm
            let dx = paw.x - shoulder.x, dy = paw.y - shoulder.y
            let len = max(1, hypot(dx, dy))
            let nx = -dy / len * (isLeft ? -1 : 1), ny = dx / len * (isLeft ? -1 : 1)
            let off: CGFloat = 7
            var crease = Path()
            crease.move(to: CGPoint(x: shoulder.x + dx * 0.35 + nx * off, y: shoulder.y + dy * 0.35 + ny * off))
            crease.addLine(to: CGPoint(x: paw.x - dx * 0.12 + nx * off, y: paw.y - dy * 0.12 + ny * off))
            c.stroke(crease, with: .color(Palette.crease), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))

            let r = CGRect(x: paw.x - 10.5, y: paw.y - 6.5, width: 21, height: 13)
            c.fill(Path(ellipseIn: r), with: .color(Palette.paw))
            var toes = Path()
            for tx in [-3.2, 3.2] {
                toes.move(to: CGPoint(x: paw.x + tx, y: paw.y + 2.5))
                toes.addLine(to: CGPoint(x: paw.x + tx, y: paw.y + 5.5))
            }
            c.stroke(toes, with: .color(Palette.crease), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
    }

    // MARK: Effects

    static func sparklePath(center: CGPoint, radius r: CGFloat) -> Path {
        var p = Path()
        let k = r * 0.28
        p.move(to: CGPoint(x: center.x, y: center.y - r))
        p.addQuadCurve(to: CGPoint(x: center.x + r, y: center.y), control: CGPoint(x: center.x + k, y: center.y - k))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + r), control: CGPoint(x: center.x + k, y: center.y + k))
        p.addQuadCurve(to: CGPoint(x: center.x - r, y: center.y), control: CGPoint(x: center.x - k, y: center.y + k))
        p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - r), control: CGPoint(x: center.x - k, y: center.y - k))
        p.closeSubpath()
        return p
    }

    private static func heartPath(center: CGPoint, size s: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: center.x, y: center.y + s * 0.45))
        p.addCurve(to: CGPoint(x: center.x - s * 0.5, y: center.y - s * 0.1),
                   control1: CGPoint(x: center.x - s * 0.2, y: center.y + s * 0.25),
                   control2: CGPoint(x: center.x - s * 0.5, y: center.y + s * 0.1))
        p.addArc(center: CGPoint(x: center.x - s * 0.25, y: center.y - s * 0.15), radius: s * 0.25,
                 startAngle: .degrees(170), endAngle: .degrees(0), clockwise: false)
        p.addArc(center: CGPoint(x: center.x + s * 0.25, y: center.y - s * 0.15), radius: s * 0.25,
                 startAngle: .degrees(180), endAngle: .degrees(10), clockwise: false)
        p.addCurve(to: CGPoint(x: center.x, y: center.y + s * 0.45),
                   control1: CGPoint(x: center.x + s * 0.5, y: center.y + s * 0.1),
                   control2: CGPoint(x: center.x + s * 0.2, y: center.y + s * 0.25))
        p.closeSubpath()
        return p
    }

    private static func drawCup(_ c: GraphicsContext, center: CGPoint, level: Double, tilt: Double) {
        var g = c
        g.translateBy(x: center.x, y: center.y)
        g.rotate(by: .degrees(tilt))
        let w: CGFloat = 28, h: CGFloat = 32
        var glass = Path()
        glass.move(to: CGPoint(x: -w / 2, y: -h / 2))
        glass.addLine(to: CGPoint(x: w / 2, y: -h / 2))
        glass.addLine(to: CGPoint(x: w / 2 - 3, y: h / 2 - 3))
        glass.addQuadCurve(to: CGPoint(x: -w / 2 + 3, y: h / 2 - 3), control: CGPoint(x: 0, y: h / 2 + 1))
        glass.closeSubpath()
        g.fill(glass, with: .color(Color(hex: 0xE4F4FB, alpha: 0.95)))
        var water = g
        water.clip(to: glass)
        let top = h / 2 - CGFloat(level) * h
        water.fill(Path(CGRect(x: -w, y: top, width: w * 2, height: h)), with: .color(Color(hex: 0x6EC3E8)))
        var shine = Path()
        shine.move(to: CGPoint(x: -w / 2 + 4, y: -h / 2 + 4))
        shine.addLine(to: CGPoint(x: -w / 2 + 6, y: h / 2 - 6))
        g.stroke(shine, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 2, lineCap: .round))
        g.stroke(Path(CGRect(x: -w / 2, y: -h / 2 - 0.5, width: w, height: 1)), with: .color(Color(hex: 0x9FD6EE)), lineWidth: 1)
    }

    private static func drawBubble(_ c: GraphicsContext, text: String, age: Double, hold: Bool = false, exclaim: Bool = true) {
        let pop = age < 0.18 ? smooth(age / 0.18) : (!hold && age > 3.2 ? 1 - smooth((age - 3.2) / 0.3) : 1)
        guard pop > 0 else { return }
        let label = exclaim ? text + "!" : text
        // Measure the real text so it sits exactly in the middle of the bubble.
        let resolved = c.resolve(Text(label).font(.system(size: 12, weight: .heavy, design: .rounded))
            .foregroundColor(Color(hex: 0x3A2A1E)))
        let textSize = resolved.measure(in: CGSize(width: 200, height: 40))
        let width = min(140, ceil(textSize.width) + 24)
        let rect = CGRect(x: 214 - width, y: -32, width: width, height: 24)
        var b = c
        b.opacity = pop
        b.translateBy(x: rect.minX + 14, y: rect.maxY + 6)
        b.scaleBy(x: 0.6 + 0.4 * pop, y: 0.6 + 0.4 * pop)
        b.translateBy(x: -(rect.minX + 14), y: -(rect.maxY + 6))
        var tail = Path()
        tail.move(to: CGPoint(x: rect.minX + 10, y: rect.maxY - 2))
        tail.addLine(to: CGPoint(x: rect.minX + 6, y: rect.maxY + 7))
        tail.addLine(to: CGPoint(x: rect.minX + 20, y: rect.maxY - 2))
        tail.closeSubpath()
        let bubble = Path(roundedRect: rect, cornerRadius: 12)
        b.fill(bubble.offsetBy(dx: 0, dy: 1.5), with: .color(.black.opacity(0.15)))
        b.fill(bubble, with: .color(.white))
        b.fill(tail, with: .color(.white))
        b.draw(resolved, in: CGRect(x: rect.midX - textSize.width / 2, y: rect.midY - textSize.height / 2,
                                    width: textSize.width, height: textSize.height))
    }

    private static func drawEffects(_ c: GraphicsContext, _ p: Pose, model: CatModel, now: Double) {
        // Zzz while sleeping
        if p.sleeping {
            for i in 0..<3 {
                let phase = (p.t / 2.4 + Double(i) / 3).truncatingRemainder(dividingBy: 1)
                var z = c
                z.opacity = sin(.pi * phase)
                let size = 10 + phase * 8
                z.draw(Text("z").font(.system(size: size, weight: .heavy, design: .rounded)).foregroundColor(Palette.zzz),
                       at: CGPoint(x: 150 + phase * 26, y: 50 - phase * 40))
            }
        }

        // Hearts when petted
        let petDt = now - model.petTime
        if petDt >= 0 && petDt < 1.6 {
            for (i, x) in [96.0, 118.0, 140.0].enumerated() {
                let local = clamp((petDt - Double(i) * 0.15) / 1.3)
                guard local > 0 && local < 1 else { continue }
                var h = c
                h.opacity = sin(.pi * local)
                h.fill(heartPath(center: CGPoint(x: x + sin(local * 6 + Double(i)) * 4, y: 36 - local * 34), size: 12),
                       with: .color(Palette.heart))
            }
        }

        // Sparkles while typing fast or jumping
        if p.fast || p.jump > 0 {
            for (i, pt) in [CGPoint(x: 54, y: 36), CGPoint(x: 168, y: 30), CGPoint(x: 176, y: 74), CGPoint(x: 44, y: 84)].enumerated() {
                let tw = 0.5 + 0.5 * sin(p.t * 9 + Double(i) * 1.7)
                c.fill(sparklePath(center: pt, radius: 3 + 4 * tw), with: .color(Palette.sparkle.opacity(0.5 + 0.5 * tw)))
            }
        }

        // Speech bubble naming who sent the notification
        let drinkDt = now - model.drinkTime
        if drinkDt > 0.5 && drinkDt < CatModel.drinkDuration + 0.6 {
            let k = clamp((drinkDt - 0.5) / (CatModel.drinkDuration + 0.1))
            var t = c
            t.opacity = sin(.pi * k)
            t.draw(Text("+\(model.drinkAmount)ml").font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundColor(Color(hex: 0x3BA3D9)),
                   at: CGPoint(x: 182, y: 30 - k * 34))
        }

        if model.waterReminder && !p.noticing {
            drawBubble(c, text: "飲水喇 💧", age: 1, hold: true, exclaim: false)
        } else if p.noticing {
            drawBubble(c, text: model.noticeName, age: now - model.noticeTime)
        } else if p.surprised {
            // "!" when startled or woken up
            c.draw(Text("!").font(.system(size: 22, weight: .black, design: .rounded)).foregroundColor(Palette.alert),
                   at: CGPoint(x: 160, y: 30))
        }
    }
}

// MARK: - Stretch break (side view)

extension CatRenderer {
    fileprivate static let rainbowColors: [Color] = [
        Color(hex: 0xF0605A), Color(hex: 0xF5A04A), Color(hex: 0xF7D85A),
        Color(hex: 0x7CCB6B), Color(hex: 0x5AAEE8), Color(hex: 0x9B7FD9),
    ]

    /// Side-view cat for the walk / stretch / rainbow / walk-back part of a break.
    fileprivate static func drawBreakScene(_ c: GraphicsContext, phase: CatModel.BreakPhase, model: CatModel, now: Double) {
        let t = now - model.startTime
        var walking = false, facingLeft = model.breakFacingLeft
        var stretch = 0.0, yawn = 0.0, rainbow = 0.0
        var bubble = true

        switch phase {
        case .walking:
            walking = true
        case let .stretching(st):
            let dur = CatModel.stretchEnd - CatModel.walkEnd
            stretch = smooth(st / 0.45) * (1 - smooth((st - (dur - 0.45)) / 0.45))
            yawn = smooth((st - 0.4) / 0.4) * (1 - smooth((st - (dur - 0.6)) / 0.35))
        case let .rainbow(rt):
            rainbow = smooth(rt / 0.6)
        case .returning:
            walking = true
            facingLeft = !model.breakFacingLeft
            bubble = false
        default:
            break
        }

        var g = c
        if !facingLeft {
            g.translateBy(x: 220, y: 0)
            g.scaleBy(x: -1, y: 1)
        }
        // Ground shadow
        g.fill(Path(ellipseIn: CGRect(x: 86, y: 192, width: 116, height: 9)), with: .color(.black.opacity(0.12)))
        let step = walking ? t * 10 : 0
        let bob = walking ? abs(sin(step)) * 2 : 0

        // Key points, blended between standing (0) and stretching (1).
        func mix(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: lerp(a.x, b.x, stretch), y: lerp(a.y, b.y, stretch)) }
        let bodyC = mix(CGPoint(x: 144, y: 156 - bob), CGPoint(x: 142, y: 160))
        let bodyRot = -16 * stretch
        let headC = mix(CGPoint(x: 100, y: 134 - bob), CGPoint(x: 88, y: 160))
        let frontTop = mix(CGPoint(x: 118, y: 174 - bob), CGPoint(x: 110, y: 182))
        let backTop = mix(CGPoint(x: 168, y: 174 - bob), CGPoint(x: 174, y: 154))

        func foot(_ top: CGPoint, phase ph: Double, stretched: CGPoint) -> CGPoint {
            var f = CGPoint(x: top.x, y: 196)
            if walking {
                f.x += sin(step + ph) * 7
                f.y -= max(0, cos(step + ph)) * 4
            }
            return mix(f, stretched)
        }
        let farShade = Color(hex: 0xD98E48)

        func leg(_ top: CGPoint, _ footPt: CGPoint, far: Bool) {
            var p = Path()
            p.move(to: top)
            p.addLine(to: footPt)
            g.stroke(p, with: .color(far ? farShade : Palette.coat), style: StrokeStyle(lineWidth: 15, lineCap: .round))
            g.fill(Path(ellipseIn: CGRect(x: footPt.x - 8, y: footPt.y - 4.5, width: 16, height: 9)),
                   with: .color(far ? Color(hex: 0xE9B886) : Palette.paw))
        }

        // Rainbow out of the mouth, pouring down in front (drawn behind the cat)
        if rainbow > 0 {
            let mouth = CGPoint(x: headC.x - 24, y: headC.y + 14)
            // Big arc: shoots up and out, lands far away
            let land = CGPoint(x: mouth.x - 150, y: 197)
            let wobble = CGFloat(sin(t * 6)) * 6
            var arc = Path()
            arc.move(to: mouth)
            arc.addCurve(to: land,
                         control1: CGPoint(x: mouth.x - 40, y: mouth.y - 70 + wobble),
                         control2: CGPoint(x: land.x + 20, y: mouth.y - 60 - wobble))
            let trimmed = arc.trimmedPath(from: 0, to: rainbow)
            let band: CGFloat = 5
            for (i, color) in rainbowColors.enumerated() {
                let off = (CGFloat(i) - 2.5) * band
                g.stroke(trimmed.applying(CGAffineTransform(translationX: 0, y: off)),
                         with: .color(color), style: StrokeStyle(lineWidth: band + 0.8, lineCap: .round))
            }
            // Shimmer flowing along the stream
            var shimmer = g
            shimmer.opacity = 0.5
            shimmer.stroke(trimmed, with: .color(.white),
                           style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [4, 16], dashPhase: -CGFloat(t * 60)))
            if rainbow >= 1 {
                // Splash and sparkles where it lands, plus a few along the arc
                for i in 0..<7 {
                    let ang = Double(i) / 7 * .pi + t * 0.5
                    let r = 10 + 8 * sin(t * 5 + Double(i))
                    let pt = CGPoint(x: land.x + CGFloat(cos(ang) * r * 1.6), y: land.y - 4 - CGFloat(abs(sin(ang)) * r))
                    let tw = 0.5 + 0.5 * sin(t * 9 + Double(i) * 1.3)
                    g.fill(sparklePath(center: pt, radius: 2.5 + 3.5 * tw), with: .color(rainbowColors[i % 6].opacity(0.6 + 0.4 * tw)))
                }
                for k in [0.3, 0.55, 0.8] {
                    let p = arc.trimmedPath(from: k - 0.01, to: k).currentPoint ?? mouth
                    let tw = 0.5 + 0.5 * sin(t * 7 + k * 10)
                    g.fill(sparklePath(center: CGPoint(x: p.x, y: p.y - 22), radius: 3 + 3 * tw),
                           with: .color(Palette.sparkle.opacity(0.5 + 0.5 * tw)))
                }
            }
        }
        // Far legs
        leg(CGPoint(x: frontTop.x + 8, y: frontTop.y), foot(CGPoint(x: frontTop.x + 8, y: frontTop.y), phase: .pi, stretched: CGPoint(x: 62, y: 196)), far: true)
        leg(CGPoint(x: backTop.x + 8, y: backTop.y), foot(CGPoint(x: backTop.x + 8, y: backTop.y), phase: 0, stretched: CGPoint(x: 178, y: 196)), far: true)

        // Bobtail
        var tg = g
        let tailBase = CGPoint(x: bodyC.x + 46, y: bodyC.y - 12 - 12 * stretch)
        tg.translateBy(x: tailBase.x, y: tailBase.y)
        tg.rotate(by: .degrees(-35 - 25 * stretch + sin(t * (walking ? 8 : 3)) * 10))
        var tail = Path()
        tail.move(to: .zero)
        tail.addLine(to: CGPoint(x: 16, y: 0))
        tg.stroke(tail, with: .color(Palette.coat), style: StrokeStyle(lineWidth: 13, lineCap: .round))
        var band = Path()
        band.move(to: CGPoint(x: 12, y: -6))
        band.addLine(to: CGPoint(x: 12, y: 6))
        tg.stroke(band, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 3, lineCap: .round))

        // Body
        var bg = g
        bg.translateBy(x: bodyC.x, y: bodyC.y)
        bg.rotate(by: .degrees(bodyRot))
        let body = Path(ellipseIn: CGRect(x: -52, y: -32, width: 104, height: 62))
        bg.fill(body, with: .color(Palette.coat))
        var stripes = bg
        stripes.clip(to: body)
        for x in [-20.0, -3.0, 14.0, 31.0] {
            var s = Path()
            s.move(to: CGPoint(x: x, y: -33))
            s.addQuadCurve(to: CGPoint(x: x + 3, y: -13), control: CGPoint(x: x + 5, y: -23))
            stripes.stroke(s, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }

        // Near legs
        leg(frontTop, foot(frontTop, phase: 0, stretched: CGPoint(x: 52, y: 196)), far: false)
        leg(backTop, foot(backTop, phase: .pi, stretched: CGPoint(x: 172, y: 196)), far: false)

        // Head
        drawSideHead(g, center: headC, yawn: yawn, rainbow: rainbow, t: t, gaze: model.gaze(now))

        if bubble {
            drawBubble(c, text: "起身郁吓啦！", age: 1, hold: true, exclaim: false)
        }
    }

    fileprivate static func drawSideHead(_ g: GraphicsContext, center h: CGPoint, yawn: Double, rainbow: Double, t: Double, gaze: CGVector) {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: h.x + x, y: h.y + y) }
        // Ears (back ear first)
        for (pts, inner) in [([pt(4, -22), pt(16, -46), pt(26, -14)], [pt(9, -22), pt(16, -38), pt(21, -18)]),
                             ([pt(-24, -16), pt(-18, -46), pt(-2, -26)], [pt(-19, -19), pt(-16, -38), pt(-7, -26)])] {
            var e = Path(); e.addLines(pts); e.closeSubpath()
            g.fill(e, with: .color(Palette.coat))
            var i = Path(); i.addLines(inner); i.closeSubpath()
            g.fill(i, with: .color(Palette.earInner))
        }
        let head = Path(ellipseIn: CGRect(x: h.x - 30, y: h.y - 28, width: 60, height: 54))
        g.fill(head, with: .color(Palette.coat))
        var hc = g
        hc.clip(to: head)
        for (a, b) in [(pt(-6, -27), pt(-5, -18)), (pt(2, -28), pt(2, -19)), (pt(10, -27), pt(9, -18))] {
            var l = Path(); l.move(to: a); l.addLine(to: b)
            hc.stroke(l, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
        }
        for y in [CGFloat(4), 11] {
            var l = Path(); l.move(to: pt(12, y)); l.addLine(to: pt(24, y + 2))
            hc.stroke(l, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
        // White muzzle and chin, kept inside the face outline
        hc.fill(Path(ellipseIn: CGRect(x: h.x - 34, y: h.y + 1, width: 27, height: 24)), with: .color(Palette.cream))
        // Nose on the edge of the face
        g.fill(Path(ellipseIn: CGRect(x: h.x - 31, y: h.y + 3, width: 6, height: 5)), with: .color(Palette.nose))

        // Eye
        let eye = pt(-14, -2)
        let line = StrokeStyle(lineWidth: 2.4, lineCap: .round)
        if yawn > 0.3 {
            var l = Path()
            l.move(to: CGPoint(x: eye.x - 7, y: eye.y + 1))
            l.addQuadCurve(to: CGPoint(x: eye.x + 7, y: eye.y + 1), control: CGPoint(x: eye.x, y: eye.y + 6))
            g.stroke(l, with: .color(Palette.eyeLine), style: line)
        } else if rainbow > 0 {
            var l = Path()
            l.move(to: CGPoint(x: eye.x - 7, y: eye.y + 3))
            l.addQuadCurve(to: CGPoint(x: eye.x + 7, y: eye.y + 3), control: CGPoint(x: eye.x, y: eye.y - 6))
            g.stroke(l, with: .color(Palette.eyeLine), style: line)
        } else {
            let shape = Path(ellipseIn: CGRect(x: eye.x - 7.5, y: eye.y - 9, width: 15, height: 18))
            g.fill(shape, with: .radialGradient(Gradient(colors: [Palette.irisInner, Palette.irisOuter]),
                                                center: eye, startRadius: 1, endRadius: 8))
            let px = eye.x - 2.5
            g.fill(Path(ellipseIn: CGRect(x: px - 2.5, y: eye.y - 6, width: 5, height: 12)), with: .color(Palette.pupil))
            g.fill(Path(ellipseIn: CGRect(x: px - 3.5, y: eye.y - 5.5, width: 3.4, height: 3.4)), with: .color(.white))
        }

        // Mouth: a side-view open jaw (wedge) for the yawn or the rainbow
        let open = max(yawn, rainbow > 0 ? 1.0 : 0)
        if open > 0.05 {
            let corner = pt(-10, 11 + 2 * open)
            let upper = pt(-28, 7 - 2 * open)
            let lower = pt(-20, 9 + 16 * open)
            var m = Path()
            m.move(to: corner)
            m.addQuadCurve(to: upper, control: pt(-19, 7 - open))
            m.addQuadCurve(to: lower, control: pt(-30, 10 + 10 * open))
            m.addQuadCurve(to: corner, control: pt(-13, 13 + 8 * open))
            m.closeSubpath()
            // White lower jaw rim
            var jaw = Path()
            jaw.move(to: corner)
            jaw.addQuadCurve(to: lower, control: pt(-13, 13 + 8 * open))
            g.stroke(jaw, with: .color(Palette.cream), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            g.fill(m, with: .color(Color(hex: 0x7A2E2A)))
            var inside = g
            inside.clip(to: m)
            // Tongue
            inside.fill(Path(ellipseIn: CGRect(x: lower.x - 4, y: lower.y - 5 * open - 1, width: 13, height: 8)),
                        with: .color(Color(hex: 0xEE8C8C)))
            // Little fang
            var fang = Path()
            fang.move(to: pt(-25.5, 8.4)); fang.addLine(to: pt(-22.5, 8.4)); fang.addLine(to: pt(-24.2, 12))
            fang.closeSubpath()
            g.fill(fang, with: .color(.white))
        } else {
            // Closed mouth: tiny curve under the nose
            var m = Path()
            m.move(to: pt(-27, 9)); m.addQuadCurve(to: pt(-20, 11), control: pt(-24, 12))
            g.stroke(m, with: .color(Palette.mouth), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
        }

        // Whiskers
        for (dy, ey) in [(CGFloat(8), CGFloat(2)), (11, 11), (14, 20)] {
            var w = Path()
            w.move(to: pt(-20, dy))
            w.addQuadCurve(to: pt(-52, ey), control: pt(-38, dy - 1))
            g.stroke(w, with: .color(Palette.whisker), style: StrokeStyle(lineWidth: 1, lineCap: .round))
        }
    }
}
