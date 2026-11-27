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
    static let coat = Color(hex: 0xE9A158)
    static let coatLight = Color(hex: 0xF2BD7E)
    static let stripe = Color(hex: 0xC2702F)
    static let outline = Color(hex: 0x9A5A26)
    static let cream = Color(hex: 0xFCEBD2)
    static let earInner = Color(hex: 0xF4B3A6)
    static let nose = Color(hex: 0xE8907F)
    static let mouth = Color(hex: 0x6B3B22)
    static let irisOuter = Color(hex: 0xD8C95E)
    static let irisInner = Color(hex: 0x93B24C)
    static let eyeLine = Color(hex: 0x5E4A24)
    static let pupil = Color(hex: 0x1E1A16)
    static let whisker = Color(hex: 0xFFF7EA)
    static let blush = Color(hex: 0xF49A9A)
    static let kbFrame = Color(hex: 0x2E2E33)
    static let kbPlate = Color(hex: 0xE6DFCF)
    static let key = Color(hex: 0xFBFAF6)
    static let keyShadow = Color(hex: 0xC4BBA6)
    static let keyAccent = Color(hex: 0xE5853A)
    static let keyAccentShadow = Color(hex: 0xA95A1E)
    static let keyPressed = Color(hex: 0xFFD7A3)
    static let zzz = Color(hex: 0x8C7FB0)
    static let heart = Color(hex: 0xF0607A)
    static let sparkle = Color(hex: 0xFFCC33)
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

    init(model: CatModel, now: Double) {
        t = now - model.startTime
        sleeping = model.isSleeping(now)
        drowsy = model.isDrowsy(now)

        let jumpDt = now - model.jumpTime
        jump = jumpDt >= 0 && jumpDt < 0.5 ? sin(.pi * jumpDt / 0.5) * 22 : 0

        happy = (now - model.petTime < 1.6) || (jumpDt >= 0 && jumpDt < 0.8)
        startled = now - model.startleTime < 0.7
        surprised = startled || now - model.wakeTime < 0.9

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
        c.translateBy(x: 0, y: CatModel.topPadding)

        // Soft shadow under the keyboard.
        c.fill(Path(ellipseIn: CGRect(x: 36, y: 212, width: 148, height: 10)),
               with: .color(.black.opacity(0.13)))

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

        drawKeyboard(c, model: model, now: now)
        drawArms(cat, pose, model: model, now: now)
        drawEffects(cat, pose, model: model, now: now)
    }

    // MARK: Tail

    private static func drawTail(_ c: GraphicsContext, _ p: Pose) {
        let speed = p.sleeping ? 0.5 : (p.fast ? 5.0 : 1.7)
        let amp = p.sleeping ? 2.0 : (p.fast ? 9.0 : 7.0)
        let sway = sin(p.t * speed) * amp
        var tail = Path()
        tail.move(to: CGPoint(x: 146, y: 186))
        tail.addCurve(to: CGPoint(x: 188 + sway, y: 112),
                      control1: CGPoint(x: 198, y: 192),
                      control2: CGPoint(x: 206 + sway * 0.4, y: 140))
        c.stroke(tail, with: .color(Palette.outline), style: StrokeStyle(lineWidth: 14, lineCap: .round))
        c.stroke(tail, with: .color(Palette.coat), style: StrokeStyle(lineWidth: 11.5, lineCap: .round))
        c.stroke(tail, with: .color(Palette.stripe),
                 style: StrokeStyle(lineWidth: 11.5, lineCap: .butt, dash: [4.5, 7], dashPhase: 10))
    }

    // MARK: Body

    private static func bodyPath() -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 80, y: 106))
        p.addCurve(to: CGPoint(x: 58, y: 194), control1: CGPoint(x: 64, y: 128), control2: CGPoint(x: 52, y: 168))
        p.addQuadCurve(to: CGPoint(x: 162, y: 194), control: CGPoint(x: 110, y: 206))
        p.addCurve(to: CGPoint(x: 140, y: 106), control1: CGPoint(x: 168, y: 168), control2: CGPoint(x: 156, y: 128))
        p.closeSubpath()
        return p
    }

    private static func drawBody(_ c: GraphicsContext) {
        let body = bodyPath()
        c.stroke(body, with: .color(Palette.outline), lineWidth: 2.6)
        c.fill(body, with: .color(Palette.coat))

        var inner = c
        inner.clip(to: body)
        // Chest
        inner.fill(Path(ellipseIn: CGRect(x: 88, y: 110, width: 44, height: 64)), with: .color(Palette.cream))
        // Side stripes
        let stripe = StrokeStyle(lineWidth: 5, lineCap: .round)
        for (y, len) in [(138.0, 20.0), (156.0, 22.0), (174.0, 20.0)] {
            for side in [false, true] {
                var s = Path()
                let x0: CGFloat = 54
                let a = CGPoint(x: x0, y: y), b = CGPoint(x: x0 + len, y: y + 6), ctl = CGPoint(x: x0 + len * 0.55, y: y - 3)
                if side {
                    s.move(to: CGPoint(x: mirrored(a.x), y: a.y))
                    s.addQuadCurve(to: CGPoint(x: mirrored(b.x), y: b.y), control: CGPoint(x: mirrored(ctl.x), y: ctl.y))
                } else {
                    s.move(to: a)
                    s.addQuadCurve(to: b, control: ctl)
                }
                inner.stroke(s, with: .color(Palette.stripe), style: stripe)
            }
        }
    }

    // MARK: Head

    private static func earPath(left: Bool, inner: Bool) -> Path {
        let pts: [CGPoint] = inner
            ? [CGPoint(x: 72, y: 58), CGPoint(x: 75, y: 30), CGPoint(x: 95, y: 46)]
            : [CGPoint(x: 63, y: 68), CGPoint(x: 72, y: 17), CGPoint(x: 103, y: 44)]
        let m = pts.map { left ? $0 : CGPoint(x: mirrored($0.x), y: $0.y) }
        var p = Path()
        p.move(to: m[0])
        // Round the tip a little.
        let tipA = CGPoint(x: m[1].x + (m[0].x - m[1].x) * 0.15, y: m[1].y + (m[0].y - m[1].y) * 0.15)
        let tipB = CGPoint(x: m[1].x + (m[2].x - m[1].x) * 0.15, y: m[1].y + (m[2].y - m[1].y) * 0.15)
        p.addLine(to: tipA)
        p.addQuadCurve(to: tipB, control: m[1])
        p.addLine(to: m[2])
        p.closeSubpath()
        return p
    }

    private static func headPath() -> Path {
        var p = Path(ellipseIn: CGRect(x: 62, y: 40, width: 96, height: 78))
        p.addPath(Path(ellipseIn: CGRect(x: 58, y: 70, width: 104, height: 46)))
        return p
    }

    private static func drawHead(_ c: GraphicsContext, _ p: Pose) {
        // Ears
        for left in [true, false] {
            var e = c
            let base = left ? CGPoint(x: 82, y: 54) : CGPoint(x: mirrored(82), y: 54)
            var angle = 0.0
            if left { angle -= 16 * p.earTwitch }
            angle += (left ? -1 : 1) * 14 * p.scratch     // flatten while scratching
            if p.sleeping { angle += left ? -6 : 6 }
            e.translateBy(x: base.x, y: base.y)
            e.rotate(by: .degrees(angle))
            if p.startled { e.scaleBy(x: 1, y: 1.12) }
            e.translateBy(x: -base.x, y: -base.y)
            let outer = earPath(left: left, inner: false)
            e.stroke(outer, with: .color(Palette.outline), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
            e.fill(outer, with: .color(Palette.coat))
            e.fill(earPath(left: left, inner: true), with: .color(Palette.earInner))
        }

        // Head shape (outline drawn first, so only the outside edge shows)
        let head = headPath()
        c.stroke(Path(ellipseIn: CGRect(x: 62, y: 40, width: 96, height: 78)), with: .color(Palette.outline), lineWidth: 2.6)
        c.stroke(Path(ellipseIn: CGRect(x: 58, y: 70, width: 104, height: 46)), with: .color(Palette.outline), lineWidth: 2.6)
        c.fill(head, with: .color(Palette.coat))

        var h = c
        h.clip(to: head)
        // Lighter face center
        h.fill(Path(ellipseIn: CGRect(x: 78, y: 62, width: 64, height: 44)), with: .color(Palette.coatLight.opacity(0.7)))
        // Forehead "M" stripes
        let s = StrokeStyle(lineWidth: 3.6, lineCap: .round)
        for (a, b) in [((110.0, 42.0), (110.0, 58.0)),
                       ((98.0, 45.0), (101.5, 58.0)),
                       ((122.0, 45.0), (118.5, 58.0)),
                       ((87.0, 51.0), (92.0, 60.0)),
                       ((133.0, 51.0), (128.0, 60.0))] {
            var line = Path()
            line.move(to: CGPoint(x: a.0, y: a.1))
            line.addLine(to: CGPoint(x: b.0, y: b.1))
            h.stroke(line, with: .color(Palette.stripe), style: s)
        }
        // Cheek stripes
        for (y, len) in [(80.0, 14.0), (89.0, 12.0)] {
            for left in [true, false] {
                var line = Path()
                let x0: CGFloat = 58
                let a = CGPoint(x: left ? x0 : mirrored(x0), y: y)
                let b = CGPoint(x: left ? x0 + len : mirrored(x0 + len), y: y + 2)
                line.move(to: a)
                line.addLine(to: b)
                h.stroke(line, with: .color(Palette.stripe), style: StrokeStyle(lineWidth: 3.4, lineCap: .round))
            }
        }
        // Cream muzzle and chin
        h.fill(Path(ellipseIn: CGRect(x: 91, y: 90, width: 38, height: 20)), with: .color(Palette.cream))
        h.fill(Path(ellipseIn: CGRect(x: 97, y: 102, width: 26, height: 14)), with: .color(Palette.cream))

        if p.happy {
            h.fill(Path(ellipseIn: CGRect(x: 72, y: 92, width: 14, height: 8)), with: .color(Palette.blush.opacity(0.55)))
            h.fill(Path(ellipseIn: CGRect(x: 134, y: 92, width: 14, height: 8)), with: .color(Palette.blush.opacity(0.55)))
        }

        drawEyes(c, p)
        drawNoseAndMouth(c, p)
        drawWhiskers(c)
    }

    // MARK: Eyes

    private enum EyeStyle { case open(Double), sleep, happy, squint }

    private static func drawEyes(_ c: GraphicsContext, _ p: Pose) {
        for (i, center) in [CGPoint(x: 92, y: 80), CGPoint(x: 128, y: 80)].enumerated() {
            let isLeft = i == 0
            let style: EyeStyle
            if p.sleeping { style = .sleep }
            else if p.scratch > 0.3 { style = .squint }
            else if p.happy { style = .happy }
            else if p.wink && isLeft { style = .happy }
            else if p.surprised { style = .open(1) }
            else { style = .open(p.blink) }
            drawEye(c, center: center, style: style, isLeft: isLeft, p)
        }
    }

    private static func drawEye(_ c: GraphicsContext, center: CGPoint, style: EyeStyle, isLeft: Bool, _ p: Pose) {
        let line = StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round)
        switch style {
        case .sleep:
            var arc = Path()
            arc.move(to: CGPoint(x: center.x - 8, y: center.y + 1))
            arc.addQuadCurve(to: CGPoint(x: center.x + 8, y: center.y + 1), control: CGPoint(x: center.x, y: center.y + 8))
            c.stroke(arc, with: .color(Palette.eyeLine), style: line)
        case .happy:
            var arc = Path()
            arc.move(to: CGPoint(x: center.x - 8, y: center.y + 3))
            arc.addQuadCurve(to: CGPoint(x: center.x + 8, y: center.y + 3), control: CGPoint(x: center.x, y: center.y - 8))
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
                l.move(to: CGPoint(x: center.x - 9, y: center.y + 2))
                l.addQuadCurve(to: CGPoint(x: center.x + 9, y: center.y + 2), control: CGPoint(x: center.x, y: center.y + 5))
                c.stroke(l, with: .color(Palette.eyeLine), style: line)
                return
            }
            let rx: CGFloat = p.surprised ? 11 : 10
            let ry: CGFloat = (p.surprised ? 12 : 11) * openness
            let shape = Path(ellipseIn: CGRect(x: center.x - rx, y: center.y - ry + (1 - openness) * 4, width: rx * 2, height: ry * 2))
            c.fill(shape, with: .radialGradient(Gradient(colors: [Palette.irisInner, Palette.irisOuter]),
                                                center: center, startRadius: 1, endRadius: rx))
            var inside = c
            inside.clip(to: shape)
            let px = center.x + p.gaze.dx * 4.5
            let py = center.y + p.gaze.dy * 4.5
            let pw: CGFloat = p.surprised ? 10 : 6.5
            let ph: CGFloat = p.surprised ? 11 : 14
            inside.fill(Path(ellipseIn: CGRect(x: px - pw / 2, y: py - ph / 2, width: pw, height: ph)), with: .color(Palette.pupil))
            if p.fast {
                inside.fill(sparklePath(center: CGPoint(x: px - 2, y: py - 3), radius: 4.5), with: .color(.white))
            } else {
                inside.fill(Path(ellipseIn: CGRect(x: px - 4.6, y: py - 5.8, width: 4.4, height: 4.4)), with: .color(.white))
                inside.fill(Path(ellipseIn: CGRect(x: px + 1.4, y: py + 2.2, width: 2, height: 2)), with: .color(.white.opacity(0.85)))
            }
            c.stroke(shape, with: .color(Palette.eyeLine), lineWidth: 1.6)
        }
    }

    // MARK: Nose, mouth, whiskers

    private static func drawNoseAndMouth(_ c: GraphicsContext, _ p: Pose) {
        var nose = Path()
        nose.move(to: CGPoint(x: 104.5, y: 91))
        nose.addQuadCurve(to: CGPoint(x: 115.5, y: 91), control: CGPoint(x: 110, y: 88.5))
        nose.addQuadCurve(to: CGPoint(x: 110, y: 97), control: CGPoint(x: 114.5, y: 94.5))
        nose.addQuadCurve(to: CGPoint(x: 104.5, y: 91), control: CGPoint(x: 105.5, y: 94.5))
        nose.closeSubpath()
        c.fill(nose, with: .color(Palette.nose))

        let line = StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round)
        if p.happy || p.surprised {
            let r = p.surprised && !p.happy ? CGRect(x: 106.5, y: 99, width: 7, height: 7) : CGRect(x: 104, y: 99, width: 12, height: 8)
            var mouth = Path()
            if p.happy {
                mouth.move(to: CGPoint(x: r.minX, y: r.minY))
                mouth.addLine(to: CGPoint(x: r.maxX, y: r.minY))
                mouth.addQuadCurve(to: CGPoint(x: r.minX, y: r.minY), control: CGPoint(x: r.midX, y: r.maxY + 4))
                mouth.closeSubpath()
            } else {
                mouth = Path(ellipseIn: r)
            }
            c.fill(mouth, with: .color(Color(hex: 0xC4534A)))
            c.stroke(mouth, with: .color(Palette.mouth), style: line)
        } else {
            var m = Path()
            m.move(to: CGPoint(x: 110, y: 97))
            m.addLine(to: CGPoint(x: 110, y: 100))
            m.addQuadCurve(to: CGPoint(x: 103.5, y: 101), control: CGPoint(x: 106.5, y: 104))
            m.move(to: CGPoint(x: 110, y: 100))
            m.addQuadCurve(to: CGPoint(x: 116.5, y: 101), control: CGPoint(x: 113.5, y: 104))
            c.stroke(m, with: .color(Palette.mouth), style: line)
        }
    }

    private static func drawWhiskers(_ c: GraphicsContext) {
        let style = StrokeStyle(lineWidth: 1.1, lineCap: .round)
        for (from, to) in [((95.0, 98.0), (62.0, 92.0)), ((95.0, 101.0), (61.0, 102.0)), ((96.0, 104.0), (64.0, 111.0))] {
            for left in [true, false] {
                var w = Path()
                w.move(to: CGPoint(x: left ? from.0 : mirrored(from.0), y: from.1))
                w.addLine(to: CGPoint(x: left ? to.0 : mirrored(to.0), y: to.1))
                c.stroke(w, with: .color(Palette.whisker.opacity(0.95)), style: style)
            }
        }
    }

    // MARK: Keyboard

    /// Row 2 is: [accent x2] [key] [key] [space x5] [key] [key] [accent x2]
    private static let bottomRow: [(start: Int, span: Int, accent: Bool)] =
        [(0, 2, true), (2, 1, false), (3, 1, false), (4, 5, false), (9, 1, false), (10, 1, false), (11, 2, true)]

    private static func drawKeyboard(_ c: GraphicsContext, model: CatModel, now: Double) {
        let frame = Path(roundedRect: CGRect(x: 28, y: 176, width: 164, height: 42), cornerRadius: 10)
        c.fill(frame, with: .color(Palette.kbFrame))
        c.stroke(frame, with: .color(Color(hex: 0x5A5A62)), lineWidth: 1)
        c.fill(Path(roundedRect: CGRect(x: 33, y: 180, width: 154, height: 33), cornerRadius: 6), with: .color(Palette.kbPlate))

        let x0: CGFloat = 36, unit: CGFloat = 148 / 13, gap: CGFloat = 1.6, keyH: CGFloat = 7.6
        let rowsY: [CGFloat] = [183, 192.5, 202]
        let pressedActive = now - model.pressedKey.time < 0.14

        func keyRect(row: Int, start: Int, span: Int) -> CGRect {
            CGRect(x: x0 + CGFloat(start) * unit + gap / 2, y: rowsY[row],
                   width: CGFloat(span) * unit - gap, height: keyH)
        }
        func drawKey(_ r: CGRect, accent: Bool, pressed: Bool) {
            let shadow = accent ? Palette.keyAccentShadow : Palette.keyShadow
            let face = pressed ? (accent ? Palette.keyAccentShadow : Palette.keyPressed) : (accent ? Palette.keyAccent : Palette.key)
            c.fill(Path(roundedRect: r.offsetBy(dx: 0, dy: 1.3), cornerRadius: 2), with: .color(shadow))
            c.fill(Path(roundedRect: pressed ? r.offsetBy(dx: 0, dy: 1.1) : r, cornerRadius: 2), with: .color(face))
        }

        for row in 0..<2 {
            for col in 0..<13 {
                let pressed = pressedActive && model.pressedKey.row == row && model.pressedKey.col == col
                let accent = row == 0 && col == 12
                drawKey(keyRect(row: row, start: col, span: 1), accent: accent, pressed: pressed)
            }
        }
        for cell in bottomRow {
            let pressed = pressedActive && model.pressedKey.row == 2
                && (cell.start..<(cell.start + cell.span)).contains(model.pressedKey.col)
            drawKey(keyRect(row: 2, start: cell.start, span: cell.span), accent: cell.accent, pressed: pressed)
        }
    }

    // MARK: Arms and paws

    private static func pawOffset(sinceTap dt: Double, hover: Double) -> Double {
        if dt < 0 { return hover }
        if dt < 0.06 { return lerp(hover, 4, smooth(dt / 0.06)) }
        if dt < 0.22 { return lerp(4, hover, smooth((dt - 0.06) / 0.16)) }
        return hover
    }

    private static func drawArms(_ c: GraphicsContext, _ p: Pose, model: CatModel, now: Double) {
        let leftShoulder = CGPoint(x: 87, y: 140), rightShoulder = CGPoint(x: 133, y: 140)
        let restY: CGFloat = 177
        let sleepRest: Double = p.sleeping ? 1 : 0

        var leftPaw = CGPoint(x: 88, y: restY + pawOffset(sinceTap: now - model.leftTapTime, hover: p.hover) + sleepRest)
        var rightPaw = CGPoint(x: 132, y: restY + pawOffset(sinceTap: now - model.rightTapTime, hover: p.hover) + sleepRest)

        if p.scratch > 0 {
            let head = CGPoint(x: 150 + p.gaze.dx * 2.5, y: 58 + p.headDrop)
            let wiggle = CGPoint(x: sin(now * 38) * 3, y: cos(now * 38) * 2.5)
            rightPaw = CGPoint(x: lerp(rightPaw.x, head.x + wiggle.x, p.scratch),
                               y: lerp(rightPaw.y, head.y + wiggle.y, p.scratch))
        }
        // Little push when jumping: paws stretch down a bit.
        if p.jump > 0 {
            leftPaw.y += p.jump * 0.25
            rightPaw.y += p.jump * 0.25
        }

        for (shoulder, paw) in [(leftShoulder, leftPaw), (rightShoulder, rightPaw)] {
            var arm = Path()
            arm.move(to: shoulder)
            arm.addLine(to: paw)
            c.stroke(arm, with: .color(Palette.outline), style: StrokeStyle(lineWidth: 18.5, lineCap: .round))
            c.stroke(arm, with: .color(Palette.coat), style: StrokeStyle(lineWidth: 16, lineCap: .round))
        }
        for paw in [leftPaw, rightPaw] {
            let r = CGRect(x: paw.x - 12, y: paw.y - 7.5, width: 24, height: 15)
            c.stroke(Path(ellipseIn: r), with: .color(Palette.outline), lineWidth: 2)
            c.fill(Path(ellipseIn: r), with: .color(Palette.cream))
            var toes = Path()
            for dx in [-3.5, 3.5] {
                toes.move(to: CGPoint(x: paw.x + dx, y: paw.y + 3))
                toes.addLine(to: CGPoint(x: paw.x + dx, y: paw.y + 6.5))
            }
            c.stroke(toes, with: .color(Palette.outline.opacity(0.6)), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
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

        // "!" when startled or woken up
        if p.surprised {
            c.draw(Text("!").font(.system(size: 22, weight: .black, design: .rounded)).foregroundColor(Palette.alert),
                   at: CGPoint(x: 160, y: 30))
        }
    }
}
