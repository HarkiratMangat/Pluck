import SwiftUI

/// A pastel evening sky, worked out rather than photographed: two layers of clouds that can drift for ever, since their left and
/// right ends fit together, and the ragged patch of it that shows behind a line of words.
enum Sky {
    typealias Tone = SIMD3<Float>
    static let aqua = Tone(0.66, 0.89, 0.93), lilac = Tone(0.81, 0.74, 0.92), pink = Tone(1.00, 0.72, 0.79), peach = Tone(1.00, 0.80, 0.69), cream = Tone(1.00, 0.95, 0.92)

    /// Points along the ground, once around, and how high.
    static let width = 720, height = 92

    struct Layers: @unchecked Sendable { var far: CGImage, near: CGImage, patch: CGImage }
    /// Some 90 ms, so not on the main thread, and only once somebody wants to see it.
    static let layers: Layers? = {
        guard let far = picture(width, height, far), let near = picture(width, height, near), let patch = picture(patchSize.0, patchSize.1, patch) else { return nil }
        return Layers(far: far, near: near, patch: patch)
    }()
    static let patchSize = (360, 92)

    /// The sky itself, from aqua over lilac to peach, with broad soft banks in it.
    private static func far(_ x: Float, _ y: Float) -> SIMD4<Float> {
        let bank = cloud(x, y, scale: 150, seed: 3), high = cloud(x, y, scale: 230, seed: 11)
        var c = mix(aqua, lilac, smooth(0.30, 0.62, high))
        c = mix(c, peach, smooth(0.46, 0.74, bank))
        c = mix(c, cream, smooth(0.52, 0.80, cloud(x, y, scale: 90, seed: 23)) * 0.65)
        return SIMD4(c, 1)
    }
    /// Puffs in front of it, lit from above: cream on top, pink in the middle, lilac below.
    private static func near(_ x: Float, _ y: Float) -> SIMD4<Float> {
        let here = cloud(x, y, scale: 84, flat: 1.15, seed: 41), above = cloud(x, y - 9, scale: 84, flat: 1.15, seed: 41), a = smooth(0.40, 0.68, here), light = max(-1, min(1, (here - above) * 5))
        let c = light > 0 ? mix(pink, cream, light * 0.75) : mix(pink, lilac, -light * 0.9)
        return SIMD4(c, a * 0.9)
    }
    /// How much of the sky shows: all of it behind the words, nothing at the rim, and in between the edge of a cloud.
    private static func patch(_ x: Float, _ y: Float) -> SIMD4<Float> {
        let w = Float(patchSize.0) / 2, h = Float(patchSize.1) / 2, dx = (x - w) / w, dy = (y - h) / h
        let d = pow(pow(abs(dx), 2.6) + pow(abs(dy), 2.2), 1 / 2.4), puffs = (cloud(x, y, scale: 48, flat: 1, sizes: 3, seed: 77) - 0.5) * 0.60
        return SIMD4(1, 1, 1, (1 - smooth(0.50, 0.86, d - puffs * smooth(0.2, 0.6, d))) * (1 - smooth(0.86, 1, max(abs(dx), abs(dy)))))
    }

    // MARK: Noise

    private static func mix(_ a: Tone, _ b: Tone, _ k: Float) -> Tone { a + (b - a) * max(0, min(1, k)) }
    private static func smooth(_ a: Float, _ b: Float, _ v: Float) -> Float { let k = max(0, min(1, (v - a) / (b - a))); return k * k * (3 - 2 * k) }
    private static func hash(_ x: Int, _ y: Int, _ seed: Int) -> Float {
        var n = UInt32(truncatingIfNeeded: x &* 374_761_393 &+ y &* 668_265_263 &+ seed &* 974_634_777)
        n = (n ^ (n >> 13)) &* 1_274_126_177
        return Float((n ^ (n >> 16)) & 0xFFFF) / 65535
    }
    /// Every point of a grid leans its own way, and in between they blend. The grid comes round again after `around` points. About 0 to 1.
    private static func noise(_ x: Float, _ y: Float, _ around: Int, _ seed: Int) -> Float {
        let i = Int(x.rounded(.down)), j = Int(y.rounded(.down)), u = x - Float(i), v = y - Float(j)
        func ease(_ t: Float) -> Float { t * t * t * (t * (t * 6 - 15) + 10) }
        func at(_ p: Int, _ q: Int) -> Float {
            let turn = hash((((i + p) % around) + around) % around, j + q, seed) * 2 * .pi
            return cos(turn) * (u - Float(p)) + sin(turn) * (v - Float(q))
        }
        let a = ease(u), top = at(0, 0) + (at(1, 0) - at(0, 0)) * a, bottom = at(0, 1) + (at(1, 1) - at(0, 1)) * a
        return 0.5 + (top + (bottom - top) * ease(v)) * 0.95
    }
    /// Several sizes of it on top of each other, pushed about by a sixth, which is what makes a cloud billow. `flat` draws it out sideways.
    private static func cloud(_ x: Float, _ y: Float, scale: Float, flat: Float = 1.7, sizes: Int = 5, seed: Int) -> Float {
        let cells = max(1, Int((Float(width) / scale).rounded())), unit = Float(width) / Float(cells)
        var around = cells, px = x / unit, py = y / unit * flat
        let push = noise(px * 2, py * 2, around * 2, seed + 5) - 0.5
        px += push * 0.55; py += push * 0.35
        var sum: Float = 0, part: Float = 0.5, whole: Float = 0
        for i in 0..<sizes {
            sum += noise(px, py, around, seed + i) * part
            whole += part
            part *= 0.46; px *= 2; py *= 2; around *= 2
        }
        return sum / whole
    }

    private static func picture(_ w: Int, _ h: Int, _ tone: (Float, Float) -> SIMD4<Float>) -> CGImage? {
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        for y in 0..<h { for x in 0..<w {
            let t = tone(Float(x), Float(y)), i = (y * w + x) * 4
            for k in 0..<3 { p[i + k] = UInt8(max(0, min(1, t[k] * t.w)) * 255) }
            p[i + 3] = UInt8(max(0, min(1, t.w)) * 255)
        } }
        return c.makeImage()
    }
}

/// Who makes Pluck, at the foot of About. Quiet until the pointer comes: then a sky opens behind it, the heart beats, and the name climbs.
struct MakerLine: View {
    @State private var isUnder = false
    /// The pointer is there and the sky is drawn. Before that, dark words would stand on a dark window.
    @State private var isOver = false
    @State private var beats = 0
    @Environment(\.accessibilityReduceMotion) private var isCalm
    /// Dark enough for any of the clouds, in light and dark mode.
    private static let onSky = Color(red: 0.24, green: 0.18, blue: 0.36), rose = Color(red: 0.86, green: 0.24, blue: 0.42)

    var body: some View {
        HStack(spacing: 3.5) {
            Text("Made with")
            ZStack { Image(systemName: "heart").opacity(isOver ? 0 : 1); Image(systemName: "heart.fill").foregroundStyle(Self.rose).opacity(isOver ? 1 : 0) }
                .font(.system(size: 10.5, weight: .medium))
                .keyframeAnimator(initialValue: 1.0, trigger: beats) { $0.scaleEffect($1) } keyframes: { _ in
                    // Two strokes, as a heart has.
                    CubicKeyframe(1.28, duration: 0.12); CubicKeyframe(1.02, duration: 0.12); CubicKeyframe(1.18, duration: 0.11); CubicKeyframe(1, duration: 0.24)
                }
            Text("by")
            HStack(spacing: 3.5) {
                ForEach(Array(["Up", "So", "High"].enumerated()), id: \.offset) { i, word in
                    Text(word).font(.system(size: 13, weight: .semibold, design: .serif))
                        // Only the step up comes one word after the other. The colour changes with the rest.
                        .animation(.spring(duration: 0.45, bounce: 0.45).delay(isOver ? 0.08 + Double(i) * 0.09 : 0)) { $0.offset(y: isOver && !isCalm ? -[1, 2.5, 4][i] : 0) }
                }
            }
        }
        .font(.system(size: 12)).foregroundStyle(isOver ? Self.onSky : Ink.detail)
        .animation(.easeOut(duration: 0.3), value: isOver)
        .padding(.horizontal, 22).padding(.vertical, 9)
        .background { SkyPatch(isOpen: isOver, isStill: isCalm).frame(width: CGFloat(Sky.patchSize.0), height: CGFloat(Sky.patchSize.1)).allowsHitTesting(false) }
        .contentShape(Rectangle()).onHover { isUnder = $0 }
        .task(id: isUnder) {
            if isUnder { _ = await Task.detached(priority: .userInitiated) { Sky.layers != nil }.value }
            if !Task.isCancelled { isOver = isUnder }
        }
        .task(id: isOver) { while isOver, !isCalm, !Task.isCancelled { beats += 1; try? await Task.sleep(for: .seconds(1.3)) } }
        .accessibilityElement(children: .ignore).accessibilityLabel("Made with love by Up So High")
    }
}

/// The clouds behind it. macOS's own window server moves them, so they cost Pluck nothing while they drift, and out of sight nothing moves.
private struct SkyPatch: NSViewRepresentable {
    var isOpen: Bool, isStill: Bool
    func makeNSView(context: Context) -> Sheet { Sheet() }
    func updateNSView(_ v: Sheet, context: Context) { v.turn(isOpen, isStill: isStill) }

    final class Sheet: NSView {
        private let all = CALayer(), far = CALayer(), near = CALayer(), rim = CALayer()
        private var isOpen = false
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        func turn(_ open: Bool, isStill: Bool) {
            guard open != isOpen else { return }
            isOpen = open
            guard open else { return close() }
            Task {
                guard let layers = await Task.detached(priority: .userInitiated, operation: { Sky.layers }).value, isOpen else { return }
                self.open(layers, isStill: isStill)
            }
        }

        private func open(_ sky: Sky.Layers, isStill: Bool) {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if all.superlayer == nil {
                wantsLayer = true
                layer?.addSublayer(all)
                all.opacity = 0
                all.addSublayer(far); all.addSublayer(near)
                all.mask = rim
            }
            let w = CGFloat(Sky.width), h = CGFloat(Sky.height)
            (all.frame, rim.frame, rim.contents) = (bounds, bounds, sky.patch)
            for (band, picture) in [(far, sky.far), (near, sky.near)] {
                // Two of them side by side: when the first has gone by, the second lies where it was.
                if band.sublayers == nil {
                    for i in 0..<2 { let part = CALayer(); (part.frame, part.contents) = (CGRect(x: CGFloat(i) * w, y: 0, width: w, height: h), picture); band.addSublayer(part) }
                }
                (band.anchorPoint, band.bounds, band.position) = (.zero, CGRect(x: 0, y: 0, width: 2 * w, height: h), .zero)
            }
            CATransaction.commit()
            if !isStill {
                for (band, seconds) in [(far, 48.0), (near, 26.0)] where band.animation(forKey: "drift") == nil {
                    let drift = CABasicAnimation(keyPath: "position.x")
                    // Another piece of sky each time.
                    (drift.fromValue, drift.toValue, drift.duration, drift.repeatCount, drift.timeOffset) = (0, -w, seconds, .infinity, .random(in: 0..<seconds))
                    band.add(drift, forKey: "drift")
                }
                let puff = CASpringAnimation(perceptualDuration: 0.7, bounce: 0.25)
                (puff.keyPath, puff.fromValue, puff.toValue) = ("transform.scale", 0.82, 1)
                rim.add(puff, forKey: "puff")
            }
            fade(to: 1, over: 0.3) {}
        }

        private func close() {
            guard all.superlayer != nil else { return }
            fade(to: 0, over: 0.3) { [weak self] in
                guard let self, !isOpen else { return }
                for band in [far, near] { band.removeAllAnimations(); band.sublayers = nil }
            }
        }

        private func fade(to value: Float, over seconds: Double, then done: @escaping () -> Void) {
            CATransaction.begin()
            CATransaction.setCompletionBlock(done)
            let fade = CABasicAnimation(keyPath: "opacity")
            (fade.fromValue, fade.toValue, fade.duration, fade.timingFunction) = (all.presentation()?.opacity ?? all.opacity, value, seconds, CAMediaTimingFunction(name: .easeOut))
            all.opacity = value
            all.add(fade, forKey: "fade")
            CATransaction.commit()
        }
    }
}
