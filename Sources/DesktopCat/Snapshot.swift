import AppKit
import SwiftUI

/// `DesktopCat --snapshot <dir>` renders each pose to a PNG. Used by CI to
/// preview the artwork without running the app interactively.
enum Snapshot {
    @MainActor
    static func renderBreakKeyframes(to url: URL, base: Double) {
        func started(_ m: CatModel) { m.startBreak(now: base) }
        // (caption, seconds after the break starts, seconds after click or nil)
        let frames: [(String, Double, Double?)] = [
            ("1. 夠鐘：一掌撥走鍵盤", 0.25, nil),
            ("2. 鍵盤飛走", 0.5, nil),
            ("3. 向左行（成隻貓移去左邊）", 1.3, nil),
            ("4. 如果喺 mon 左邊，就向右行", 1.6, nil),
            ("5. 伸懶腰", 3.2, nil),
            ("6. 伸盡 + 打喊露", 3.7, nil),
            ("7. 嘔彩虹（一直等你撳佢）", 6.0, nil),
            ("8. 撳咗之後行返去", 8.0, 0.5),
            ("9. 鍵盤跌返落嚟，返回平時", 8.0, 1.6),
        ]
        let size = CatModel.canvasSize
        let views = frames.map { f -> (String, CatModel, Double) in
            let m = CatModel(now: base - 5)
            m.gazeOverride = CGVector(dx: -0.3, dy: 0)
            started(m)
            if f.0.hasPrefix("4.") { m.breakFacingLeft = false }
            if let after = f.2 {
                m.endBreak(now: base + f.1)
                return (f.0, m, base + f.1 + after)
            }
            return (f.0, m, base + f.1)
        }
        let sheet = VStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(0..<3, id: \.self) { col in
                        let i = row * 3 + col
                        VStack(spacing: 2) {
                            CatStillView(model: views[i].1, now: views[i].2)
                                .frame(width: size.width, height: size.height)
                                .background(Color(hex: 0xF3EFE6))
                                .clipped()
                            Text(views[i].0).font(.system(size: 12, weight: .semibold)).foregroundColor(Color(hex: 0x555555))
                        }
                    }
                }
            }
        }
        .padding(12)
        .background(Color.white)
        let r = ImageRenderer(content: sheet)
        r.scale = 1.5
        if let tiff = r.nsImage?.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
            print("wrote break-keyframes.png")
        }
    }

    @MainActor
    static func renderWaterPanel(to url: URL) {
        let view = WaterPromptView(
            reminder: true, total: 750, goal: 2000,
            entries: [.init(time: "10:02", ml: 250), .init(time: "11:15", ml: 350), .init(time: "13:40", ml: 150)],
            onPick: { _ in }, onSnooze: {})
        let host = NSHostingView(rootView: view)
        let size = host.fittingSize
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.borderless], backing: .buffered, defer: false)
        window.contentView = host
        host.frame = NSRect(origin: .zero, size: size)
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: url)
            print("wrote water-panel.png")
        }
    }

    @MainActor
    static func renderAll(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let base: Double = 10_000

        func fresh(_ configure: (CatModel) -> Void) -> CatModel {
            let m = CatModel(now: base - 5)
            m.gazeOverride = CGVector(dx: 0.2, dy: 0.1)
            configure(m)
            return m
        }

        let poses: [(String, CatModel, Double)] = [
            ("1-idle", fresh { _ in }, base + 0.5),
            ("2-look-left", fresh { $0.gazeOverride = CGVector(dx: -1, dy: 0.2) }, base + 0.5),
            ("3-look-up-right", fresh { $0.gazeOverride = CGVector(dx: 0.9, dy: -0.7) }, base + 0.5),
            ("4-typing-left-paw", fresh { m in
                m.handleKey(.regular(leftSide: false), command: false, isRepeat: false, now: base - 0.2)
                m.handleKey(.regular(leftSide: true), command: false, isRepeat: false, now: base - 0.05)
            }, base),
            ("5-typing-fast", fresh { m in
                for i in 0..<16 { m.handleKey(.regular(leftSide: i % 2 == 0), command: false, isRepeat: false, now: base - 1.6 + Double(i) * 0.1) }
            }, base),
            ("6-enter-jump", fresh { m in m.handleKey(.enter, command: false, isRepeat: false, now: base - 0.25) }, base),
            ("7-delete-scratch", fresh { m in m.handleKey(.delete, command: false, isRepeat: false, now: base - 0.3) }, base),
            ("8-escape-startle", fresh { m in m.handleKey(.escape, command: false, isRepeat: false, now: base - 0.1) }, base),
            ("9-petted", fresh { m in m.pet(now: base - 0.5) }, base),
            ("10-drowsy", fresh { m in m.lastActivity = base - 60 }, base + 2),
            ("11-sleeping", fresh { m in m.lastActivity = base - 200 }, base + 0.9),
            ("13-notice-claude", fresh { m in m.notice("Claude", now: base - 0.6) }, base),
            ("14-water-reminder", fresh { m in m.remindWater(now: base - 1) }, base),
            ("15-drinking", fresh { m in m.drink(250, now: base - 1.2) }, base),
            ("12-cmd-wink", fresh { m in m.handleKey(.regular(leftSide: true), command: true, isRepeat: false, now: base - 0.1) }, base),
        ]

        let size = CatModel.canvasSize

        // Contact sheet of every pose, on light and dark backgrounds.
        let sheet = VStack(spacing: 0) {
            ForEach([Color(hex: 0xF3EFE6), Color(hex: 0x2B2D33)], id: \.self) { bg in
                VStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 8) {
                            ForEach(0..<5, id: \.self) { col in
                                let i = min(row * 5 + col, poses.count - 1)
                                VStack(spacing: 0) {
                                    CatStillView(model: poses[i].1, now: poses[i].2)
                                        .frame(width: size.width, height: size.height)
                                    Text(poses[i].0).font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.gray)
                                }
                            }
                        }
                    }
                }
                .padding(10)
                .background(bg)
            }
        }
        let sheetRenderer = ImageRenderer(content: sheet)
        sheetRenderer.scale = 1
        if let tiff = sheetRenderer.nsImage?.tiffRepresentation,
           let rep = NSBitmapImageRep(data: tiff),
           let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: dir.appendingPathComponent("poses.png"))
            print("wrote poses.png")
        }

        renderWaterPanel(to: dir.appendingPathComponent("water-panel.png"))
        renderBreakKeyframes(to: dir.appendingPathComponent("break-keyframes.png"), base: base)

        for (name, model, now) in poses {
            let view = CatStillView(model: model, now: now)
                .frame(width: size.width, height: size.height)
            let renderer = ImageRenderer(content: view)
            renderer.scale = 3
            guard let image = renderer.nsImage,
                  let tiff = image.tiffRepresentation,
                  let rep = NSBitmapImageRep(data: tiff),
                  let png = rep.representation(using: .png, properties: [:]) else {
                print("failed: \(name)")
                continue
            }
            try? png.write(to: dir.appendingPathComponent("\(name).png"))
            print("wrote \(name).png")
        }
    }
}
