import SwiftUI

/// A pastel sky with cotton candy clouds, worked out rather than photographed: layers of them at different distances, thin in places
/// and open in others, so that the window shows through.
enum Sky {
    typealias Tone = SIMD3<Float>

    /// The same clouds in the colours of the day and of the evening. A pale colour laid thinly over a dark window turns grey or brown,
    /// so there they are deeper, and the words before them are light.
    struct Look: Sendable {
        var aqua: Tone, lilac: Tone, pink: Tone, peach: Tone
        /// Where the light falls on a cloud, its underside, and what it casts on the ones behind it.
        var light: Tone, shade: Tone, shadow: Tone
        var brightness: Float, darkness: Float, strength: Float
        static let day = Look(aqua: Tone(0.53, 0.87, 0.95), lilac: Tone(0.76, 0.68, 0.96), pink: Tone(1.00, 0.62, 0.76), peach: Tone(1.00, 0.76, 0.60),
                              light: Tone(1.00, 0.95, 0.93), shade: Tone(0.70, 0.60, 0.94), shadow: Tone(0.50, 0.42, 0.74), brightness: 0.55, darkness: 0.20, strength: 0.80)
        static let evening = Look(aqua: Tone(0.34, 0.72, 0.94), lilac: Tone(0.66, 0.54, 0.98), pink: Tone(0.98, 0.48, 0.72), peach: Tone(1.00, 0.53, 0.55),
                                  light: Tone(1.00, 0.76, 0.88), shade: Tone(0.44, 0.34, 0.84), shadow: Tone(0.06, 0.04, 0.12), brightness: 0.35, darkness: 0.36, strength: 0.52)
    }

    /// What is seen of it.
    static let view = (width: 400, height: 92)

    /// One layer: a strip that shows the same at its end as at its beginning, so that it can go round for ever. One picture, and not
    /// two side by side, whose edges would show as a line.
    struct Band: @unchecked Sendable { var picture: CGImage, around: Int, seconds: Double }
    static let day = bands(.day), evening = bands(.evening)
    static func bands(_ isEvening: Bool) -> [Band]? { isEvening ? evening : day }
    /// How many of them are behind the words. The last one passes before them, below the line.
    static let behind = 4

    /// From the back to the front: what is far away is small, high up, pale and slow. What is near is large, low and quick.
    private static func bands(_ look: Look) -> [Band]? {
        let plans: [(around: Int, speed: Double, blur: Int, shadow: Float, tone: @Sendable (Float, Float) -> SIMD4<Float>)] = [
            (560, 3, 0, 0, { haze($0, $1, 560, look) }),
            (520, 6, 2, 0, Clouds(around: 520, count: 7, size: 40, foot: 0.28...0.50, tones: [look.lilac, look.aqua, look.lilac, look.peach], strength: 0.60, look: look, seed: 22).tone),
            (700, 14, 2, 0.6, Clouds(around: 700, count: 5, size: 76, foot: 0.46...0.72, tones: [look.peach, look.lilac, look.aqua], strength: 0.85, look: look, seed: 5).tone),
            (1000, 30, 1, 1, Clouds(around: 1000, count: 5, size: 118, foot: 0.70...0.86, tones: [look.pink, look.aqua, look.pink, look.lilac, look.pink], strength: 1, look: look, seed: 23).tone),
            (1120, 54, 1, 1, below(Clouds(around: 1120, count: 5, size: 130, foot: 1.28...1.34, tones: [look.pink, look.lilac, look.peach], strength: 1, look: look, seed: 7).tone))]
        let made = Made(plans.count)
        DispatchQueue.concurrentPerform(iterations: plans.count) { i in
            let plan = plans[i]
            if let picture = drawn(plan.around, plan.around + view.width, blur: plan.blur, shadow: (look.shadow, look.darkness * plan.shadow), plan.tone) { made.set(i, Band(picture: picture, around: plan.around, seconds: Double(plan.around) / plan.speed)) }
        }
        return made.all
    }
    private final class Made: @unchecked Sendable {
        private var bands: [Band?], lock = NSLock()
        init(_ n: Int) { bands = Array(repeating: nil, count: n) }
        func set(_ i: Int, _ b: Band) { lock.withLock { bands[i] = b } }
        var all: [Band]? { let b = bands.compactMap { $0 }; return b.count == bands.count ? b : nil }
    }

    /// Never higher than the foot of the words, which stand at the middle: it passes before them.
    private static func below(_ tone: @escaping @Sendable (Float, Float) -> SIMD4<Float>) -> @Sendable (Float, Float) -> SIMD4<Float> {
        { x, y in var t = tone(x, y); t.w *= smooth(60, 74, y); return t }
    }

    /// Far away: broad and thin, aqua going over into lilac, and open in places.
    @Sendable private static func haze(_ x: Float, _ y: Float, _ w: Float, _ look: Look) -> SIMD4<Float> {
        SIMD4(mix(look.aqua, look.lilac, smooth(0.38, 0.62, cloud(x, y, w, scale: 190, seed: 11))), smooth(0.40, 0.72, cloud(x, y, w, scale: 130, flat: 1.5, sizes: 3, seed: 3)) * 0.42 * look.strength)
    }

    /// Clouds as they are built: round puffs, large in the middle and small at the ends, on a flatter foot. Open sky lies between them.
    private struct Clouds: Sendable {
        private struct Puff { var x: Float, y: Float, r: Float, much: Float, tone: Tone }
        private var puffs: [Puff] = []
        private let around: Float, size: Float, strength: Float, look: Look, seed: Int

        /// `foot` is how far down they stand, from the top of what is seen (0) to its bottom (1).
        init(around: Int, count: Int, size: Float, foot: ClosedRange<Float>, tones: [Tone], strength: Float, look: Look, seed: Int) {
            (self.around, self.size, self.strength, self.look, self.seed) = (Float(around), size, strength, look, seed)
            for i in 0..<count {
                func any(_ k: Int) -> Float { hash(i, k, seed) }
                let step = Float(around) / Float(count), long = size * (0.72 + any(1) * 0.56), high = long * 0.24
                let x = (Float(i) + 0.5 + (any(2) - 0.5) * 0.5) * step, down = Float(view.height) * (foot.lowerBound + any(3) * (foot.upperBound - foot.lowerBound))
                for k in 0..<17 {
                    // Towards its ends a cloud gets lower and thinner, and frays: an upright end would look like an edge.
                    let t = Float(k) / 8 - 1, arch = max(0, 1 - t * t), soft = size * 0.06 + 2
                    puffs.append(Puff(x: x + t * long * 0.6 + (any(k + 20) - 0.5) * soft, y: down - arch * high * (0.1 + any(k + 40) * 1.05) + (any(k + 80) - 0.5) * soft, r: soft + arch * high * (0.5 + any(k + 60) * 0.55),
                                      much: 0.22 + arch * 0.7, tone: tones[i % tones.count]))
                }
            }
        }

        /// How thick it is there, and in which colour.
        private func thick(_ x: Float, _ y: Float) -> (Float, Tone) {
            var sum: Float = 0, tone = Tone()
            for p in puffs {
                var dx = abs(x - p.x)
                dx = min(dx, around - dx)
                let dy = y - p.y, d = (dx * dx * 0.7 + dy * dy) / (p.r * p.r * 3.2)
                if d < 1 { let k = (1 - d) * (1 - d) * p.much; sum += k; tone += p.tone * k }
            }
            return (sum, sum > 0 ? tone / sum : tone)
        }

        @Sendable func tone(_ x: Float, _ y: Float) -> SIMD4<Float> {
            // Candy floss has no clean edge. It is pushed about less than the push itself is wide, or its edge folds into a straight line.
            let wide = max(24, size * 0.45)
            let u = x + (cloud(x, y, around, scale: wide, flat: 1, sizes: 4, seed: seed + 70) - 0.5) * wide * 0.7, v = y + (cloud(x, y, around, scale: wide, flat: 1, sizes: 4, seed: seed + 80) - 0.5) * wide * 0.55
            let (here, own) = thick(u, v)
            guard here > 0 else { return SIMD4(look.light, 0) }
            let light = max(-1, min(1, (here - thick(u, v - 3 - size * 0.04).0) * 0.8))
            // Worn thin in places, down to a veil that the window shows through.
            let thin = 0.25 + smooth(0.30, 0.62, cloud(x, y, around, scale: max(50, size * 0.6), flat: 1.3, sizes: 3, seed: seed + 90)) * 0.75
            return SIMD4(light > 0 ? mix(own, look.light, light * look.brightness) : mix(own, look.shade, -light * 0.6), smooth(0, 1.9, here) * strength * look.strength * thin)
        }
    }

    /// Both ends thin out over a long way, the top and the bottom over a short one: the outline is that of the clouds, and not an oval.
    static func rim(_ x: Float, _ y: Float) -> Float {
        let dx = abs((x + 0.5) / Float(view.width) * 2 - 1), dy = abs((y + 0.5) / Float(view.height) * 2 - 1)
        return (1 - smooth(0.40, 1, dx)) * (1 - smooth(0.48, 1, dy))
    }

    /// The same as a picture to cut with.
    static let mask: CGImage? = drawn(view.width, view.width) { SIMD4(1, 1, 1, rim($0, $1)) }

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
    private static func cloud(_ x: Float, _ y: Float, _ width: Float, scale: Float, flat: Float = 1.7, sizes: Int = 5, seed: Int) -> Float {
        let cells = max(1, Int((width / scale).rounded())), unit = width / Float(cells)
        var around = cells, px = x / unit, py = y / unit * flat
        let push = noise(px * 2, py * 2, around * 2, seed + 5) - 0.5
        px += push * 0.3; py += push * 0.2
        var sum: Float = 0, part: Float = 0.5, whole: Float = 0
        for i in 0..<sizes {
            sum += noise(px, py, around, seed + i) * part
            whole += part
            part *= 0.46; px *= 2; py *= 2; around *= 2
        }
        return sum / whole
    }

    /// Once around, and then as much of the beginning again as is seen at a time.
    private static func drawn(_ around: Int, _ w: Int, blur: Int = 0, shadow: (tone: Tone, much: Float) = (Tone(), 0), _ tone: (Float, Float) -> SIMD4<Float>) -> CGImage? {
        let h = view.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var all = [SIMD4<Float>](repeating: .zero, count: around * h)
        for y in 0..<h {
            for x in 0..<around { let t = tone(Float(x), Float(y)), a = max(0, min(1, t.w)); all[y * around + x] = SIMD4(t.x * a, t.y * a, t.z * a, a) }
        }
        if blur > 0 { soften(&all, around, h, blur) }
        // Each cloud casts a soft shadow a little below itself, which lifts it off what is behind.
        if shadow.much > 0 {
            var cast = all
            soften(&cast, around, h, 4)
            for y in 0..<h {
                for x in 0..<around { let a = cast[max(0, y - 6) * around + x].w * shadow.much, i = y * around + x; all[i] += SIMD4(shadow.tone * a, a) * (1 - all[i].w) }
            }
        }
        for y in 0..<h {
            for x in 0..<w { let t = all[y * around + x % around], i = (y * w + x) * 4; for k in 0..<4 { p[i + k] = UInt8(max(0, min(1, t[k])) * 255) } }
        }
        return c.makeImage()
    }
    /// Three times the average of the neighbours comes close to a lens. Sideways it goes on around the end.
    private static func soften(_ all: inout [SIMD4<Float>], _ w: Int, _ h: Int, _ blur: Int) {
        for _ in 0..<3 {
            var next = all
            for y in 0..<h { for x in 0..<w { var sum = SIMD4<Float>.zero; for d in -blur...blur { sum += all[y * w + (x + d + w) % w] }; next[y * w + x] = sum / Float(2 * blur + 1) } }
            for y in 0..<h { for x in 0..<w { var sum = SIMD4<Float>.zero; for d in -blur...blur { sum += next[max(0, min(h - 1, y + d)) * w + x] }; all[y * w + x] = sum / Float(2 * blur + 1) } }
        }
    }
}

/// Who makes Pluck, at the foot of About. Quiet until the pointer comes: then a sky opens behind it, the heart beats, and the name climbs.
struct MakerLine: View {
    @State private var isUnder = false
    /// The pointer is there and the sky is drawn. Before that, dark words would stand on a dark window.
    @State private var isOver = false
    @State private var beats = 0
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @Environment(\.colorScheme) private var scheme
    private var isEvening: Bool { scheme == .dark }
    /// Dark enough for the pale clouds of the day, and light enough for those of the evening.
    private var onSky: Color { isEvening ? .white.opacity(0.95) : Color(red: 0.24, green: 0.18, blue: 0.36) }
    private var rose: Color { isEvening ? Color(red: 1, green: 0.42, blue: 0.60) : Color(red: 0.86, green: 0.24, blue: 0.42) }

    var body: some View {
        HStack(spacing: 3.5) {
            Text("Made with")
            ZStack { Image(systemName: "heart").opacity(isOver ? 0 : 1); Image(systemName: "heart.fill").foregroundStyle(rose).opacity(isOver ? 1 : 0) }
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
        .font(.system(size: 12)).foregroundStyle(isOver ? onSky : Ink.detail)
        .shadow(color: .black.opacity(isOver && isEvening ? 0.45 : 0), radius: 2.5)
        .animation(.easeOut(duration: 0.3), value: isOver)
        .padding(.horizontal, 22).padding(.vertical, 9)
        .background { sky(0..<Sky.behind) }
        .overlay { sky(Sky.behind..<Sky.behind + 1) }
        .contentShape(Rectangle()).onHover { isUnder = $0 }
        .task(id: isUnder) {
            if isUnder { _ = await Task.detached(priority: .userInitiated) { [isEvening] in Sky.bands(isEvening) != nil && Sky.mask != nil }.value }
            if !Task.isCancelled { isOver = isUnder }
        }
        .task(id: isOver) { while isOver, !isCalm, !Task.isCancelled { beats += 1; try? await Task.sleep(for: .seconds(1.3)) } }
        .accessibilityElement(children: .ignore).accessibilityLabel("Made with love by Up So High")
    }

    private func sky(_ which: Range<Int>) -> some View {
        SkyPatch(which: which, isEvening: isEvening, isOpen: isOver, isStill: isCalm).id(isEvening).frame(width: CGFloat(Sky.view.width), height: CGFloat(Sky.view.height)).allowsHitTesting(false)
    }
}

/// Some of the layers of the sky. macOS's own window server moves them, so they cost Pluck next to nothing while they drift, and out
/// of sight nothing moves.
private struct SkyPatch: NSViewRepresentable {
    var which: Range<Int>, isEvening: Bool, isOpen: Bool, isStill: Bool
    func makeNSView(context: Context) -> Sheet { Sheet(which, isEvening: isEvening) }
    func updateNSView(_ v: Sheet, context: Context) { v.turn(isOpen, isStill: isStill) }

    final class Sheet: NSView {
        private let which: Range<Int>, isEvening: Bool, all = CALayer(), rim = CALayer()
        private var isOpen = false
        override var isFlipped: Bool { true }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        init(_ which: Range<Int>, isEvening: Bool) { (self.which, self.isEvening) = (which, isEvening); super.init(frame: .zero) }
        required init?(coder: NSCoder) { nil }

        /// The pictures are there by now: the line waits for them before it opens.
        func turn(_ open: Bool, isStill: Bool) {
            guard open != isOpen else { return }
            isOpen = open
            if open { self.open(isStill: isStill) } else { close() }
        }

        private func open(isStill: Bool) {
            guard let bands = Sky.bands(isEvening), let mask = Sky.mask else { return }
            let size = CGSize(width: Sky.view.width, height: Sky.view.height)
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            if all.superlayer == nil {
                wantsLayer = true
                layer?.addSublayer(all)
                (all.opacity, all.mask, rim.contents) = (0, rim, mask)
                (all.frame, rim.frame) = (CGRect(origin: .zero, size: size), CGRect(origin: .zero, size: size))
            }
            if all.sublayers == nil {
                for band in bands[which] {
                    let strip = CALayer()
                    (strip.anchorPoint, strip.frame, strip.contents) = (.zero, CGRect(x: 0, y: 0, width: band.picture.width, height: band.picture.height), band.picture)
                    all.addSublayer(strip)
                    // Another piece of sky each time.
                    let from = Double.random(in: 0..<1)
                    guard !isStill else { strip.position.x = -(from * Double(band.around)).rounded(); continue }
                    let drift = CABasicAnimation(keyPath: "position.x")
                    (drift.fromValue, drift.toValue, drift.duration, drift.repeatCount, drift.timeOffset) = (0, -Double(band.around), band.seconds, .infinity, from * band.seconds)
                    strip.add(drift, forKey: "drift")
                }
            }
            CATransaction.commit()
            if !isStill {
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
                all.sublayers = nil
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
