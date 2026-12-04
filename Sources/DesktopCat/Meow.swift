import AppKit

/// A synthesized "meow" (no audio files needed): a pitch glide through
/// harmonics shaped by moving formants, roughly "mi-a-ow".
enum Meow {
    private static var sound: NSSound?

    static func play() {
        if sound == nil, let s = NSSound(data: wav()) { sound = s }
        sound?.stop()
        sound?.play()
    }

    private static func contour(_ u: Double, _ pts: [(Double, Double)]) -> Double {
        for i in 0..<(pts.count - 1) {
            let (u0, v0) = pts[i], (u1, v1) = pts[i + 1]
            if u <= u1 {
                var t = (u - u0) / (u1 - u0)
                t = t * t * (3 - 2 * t)
                return v0 + (v1 - v0) * t
            }
        }
        return pts[pts.count - 1].1
    }

    static func wav() -> Data {
        let sr = 44_100.0, dur = 0.62
        let n = Int(sr * dur)
        let f0p: [(Double, Double)] = [(0, 560), (0.3, 820), (0.55, 760), (1, 470)]
        let f1p: [(Double, Double)] = [(0, 450), (0.35, 950), (0.7, 800), (1, 500)]
        let f2p: [(Double, Double)] = [(0, 2300), (0.35, 1500), (0.7, 1100), (1, 850)]
        var phases = [Double](repeating: 0, count: 12)
        var samples = [Double](repeating: 0, count: n)
        var peak = 1e-9
        for i in 0..<n {
            let u = Double(i) / Double(n), t = Double(i) / sr
            let f0 = contour(u, f0p) * (1 + 0.012 * sin(2 * .pi * 5.5 * t))
            let f1 = contour(u, f1p), f2 = contour(u, f2p)
            var s = 0.0
            for k in 1...12 {
                let f = f0 * Double(k)
                if f > sr / 2 { break }
                let a = (f - f1) / 380, b = (f - f2) / 520
                let w = exp(-a * a) + 0.55 * exp(-b * b) + 0.08 / Double(k)
                phases[k - 1] += 2 * .pi * f / sr
                s += w * sin(phases[k - 1])
            }
            let env = pow(max(0, min(1, t / 0.04) * min(1, (dur - t) / 0.18)), 1.3)
            samples[i] = s * env
            peak = max(peak, abs(samples[i]))
        }

        var data = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; data.append(Data(bytes: &x, count: 2)) }
        let bytes = UInt32(n * 2)
        data.append("RIFF".data(using: .ascii)!); u32(36 + bytes)
        data.append("WAVE".data(using: .ascii)!)
        data.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1)
        u32(UInt32(sr)); u32(UInt32(sr) * 2); u16(2); u16(16)
        data.append("data".data(using: .ascii)!); u32(bytes)
        for v in samples {
            var x = Int16(v / peak * 0.8 * 32767).littleEndian
            data.append(Data(bytes: &x, count: 2))
        }
        return data
    }
}
