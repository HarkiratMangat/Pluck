import SwiftUI

/// A pastel sky with cotton candy clouds, worked out rather than photographed: layers of them at different distances, thin in places
/// and open in others, so that the window shows through.
enum Sky {
    typealias Tone = SIMD3<Float>

    /// The same clouds by day and in the evening. A pale colour laid thinly over a dark window turns grey or brown, so there the light is
    /// deeper, and the words before it are pale.
    struct Look: Sendable {
        /// The light behind the clouds: `sun` where it stands, and what it goes over into on both sides of it, to the farthest.
        var sun: Tone, near: Tone, far: Tone, farthest: Tone
        /// The top of a cloud, its underside, and what it casts on the ones behind it.
        var top: Tone, under: Tone, shadow: Tone, pale = Tone(0.95, 0.96, 1.00)
        /// `dim` is what is left of the light at its farthest.
        var brightness: Float, darkness: Float, strength: Float, dim: Float
        /// How much paler every other cloud is than the light on it. By day they all are pale.
        var paleness: Float
        /// How far from the sun, from 0 to 1, each colour goes over into the next.
        var turns: (SIMD2<Float>, SIMD2<Float>, SIMD2<Float>)
        static let day = Look(sun: Tone(1.00, 0.78, 0.56), near: Tone(1.00, 0.60, 0.74), far: Tone(0.74, 0.66, 0.97), farthest: Tone(0.50, 0.86, 0.96),
                              top: Tone(1.00, 0.96, 0.94), under: Tone(0.66, 0.56, 0.94), shadow: Tone(0.50, 0.42, 0.74), brightness: 0.50, darkness: 0.20, strength: 0.86, dim: 0.80, paleness: 0, turns: (.init(0.10, 0.34), .init(0.44, 0.64), .init(0.68, 0.84)))
        static let evening = Look(sun: Tone(1.00, 0.63, 0.64), near: Tone(1.00, 0.50, 0.74), far: Tone(0.64, 0.56, 1.00), farthest: Tone(0.30, 0.76, 1.00),
                                  top: Tone(1.00, 0.86, 0.94), under: Tone(0.30, 0.22, 0.66), shadow: Tone(0.06, 0.04, 0.12), brightness: 0.14, darkness: 0.36, strength: 0.54, dim: 0.96, paleness: 0.34,
                                  turns: (.init(0.18, 0.32), .init(0.38, 0.50), .init(0.52, 0.66)))
    }

    /// What is seen of it.
    static let view = (width: 400, height: 92)

    /// One layer: a strip that shows the same at its end as at its beginning, so that it can go round for ever. One picture, and not
    /// two side by side, whose edges would show as a line. `cover` is how thick the clouds are, and lets the light through in their shape.
    /// `relief` lies on top: their lit heads, their undersides and their shadows.
    struct Band: @unchecked Sendable { var cover: CGImage, relief: CGImage, around: Int, seconds: Double }
    /// `light` goes the other way, behind all of the layers.
    struct Scene: @unchecked Sendable { var bands: [Band], light: CGImage, around: Int, seconds: Double }
    static let day = scene(.day), evening = scene(.evening)
    static func scene(_ isEvening: Bool) -> Scene? { isEvening ? evening : day }
    /// How many of the layers are behind the words. The last one passes before them, below the line.
    static let behind = 4

    /// From the back to the front: what is far away is small, high up, pale and slow. What is near is large, low and quick.
    private static func scene(_ look: Look) -> Scene? {
        let plans: [(around: Int, speed: Double, blur: Int, shadow: Float, pale: Float, cloud: @Sendable (Float, Float) -> SIMD4<Float>)] = [
            (560, 3, 0, 0, 0, { haze($0, $1, 560) }),
            (520, 6, 2, 0, 1.7, Clouds(around: 520, count: 7, size: 40, foot: 0.28...0.50, strength: 0.60, seed: 22).at),
            (700, 14, 2, 0.6, 0.9, Clouds(around: 700, count: 5, size: 76, foot: 0.46...0.72, strength: 0.85, seed: 5).at),
            (1000, 30, 1, 1, 0.7, Clouds(around: 1000, count: 5, size: 118, foot: 0.70...0.86, strength: 1, seed: 23).at),
            (1120, 54, 1, 1, 1.8, below(Clouds(around: 1120, count: 5, size: 130, foot: 1.28...1.34, strength: 1, seed: 7).at))]
        let made = Made(plans.count)
        DispatchQueue.concurrentPerform(iterations: plans.count) { i in
            let plan = plans[i], h = view.height
            var all = [SIMD4<Float>](repeating: .zero, count: plan.around * h)
            for y in 0..<h { for x in 0..<plan.around { all[y * plan.around + x] = plan.cloud(Float(x), Float(y)) } }
            if plan.blur > 0 { soften(&all, plan.around, h, plan.blur) }
            // Each cloud casts a soft shadow a little below itself, which lifts it off what is behind.
            var cast = all
            if plan.shadow > 0 { soften(&cast, plan.around, h, 4) }
            let relief = all.indices.map { n -> SIMD4<Float> in
                let up = all[n].x * look.brightness * look.strength, down = all[n].y * 0.6 * look.strength, pale = all[n].z * plan.pale * look.paleness * look.strength
                let shadow = plan.shadow > 0 ? cast[max(0, n / plan.around - 6) * plan.around + n % plan.around].w * plan.shadow * look.darkness * (1 - all[n].w) : 0
                return SIMD4(look.top * up + look.pale * pale + look.under * down + look.shadow * shadow, up + pale + down + shadow)
            }
            let wide = plan.around + view.width
            if let cover = picture(all.map { SIMD4(repeating: $0.w * look.strength) }, plan.around, wide), let relief = picture(relief, plan.around, wide) {
                made.set(i, Band(cover: cover, relief: relief, around: plan.around, seconds: Double(plan.around) / plan.speed))
            }
        }
        // So wide and so slow that nobody sees it go: a cloud drifts through it and has turned from pink to lilac.
        let around = 900
        guard let bands = made.all, let light = picture((0..<around * view.height).map { light(Float($0 % around), Float($0 / around), Float(around), look) }, around, around + view.width) else { return nil }
        return Scene(bands: bands, light: light, around: around, seconds: 110)
    }
    private final class Made: @unchecked Sendable {
        private var bands: [Band?], lock = NSLock()
        init(_ n: Int) { bands = Array(repeating: nil, count: n) }
        func set(_ i: Int, _ b: Band) { lock.withLock { bands[i] = b } }
        var all: [Band]? { let b = bands.compactMap { $0 }; return b.count == bands.count ? b : nil }
    }

    /// The light behind them. From the sun outwards it cools and dims, slanting a little, and its borders wander.
    private static func light(_ x: Float, _ y: Float, _ w: Float, _ look: Look) -> SIMD4<Float> {
        let at = x / w + (y / Float(view.height) - 0.5) * 0.12 + (cloud(x, y, w, scale: 170, flat: 1.2, sizes: 3, seed: 51) - 0.5) * 0.30
        // 0 at the sun, 1 at the farthest from it.
        let away = abs((at - at.rounded(.down)) * 2 - 1)
        let (a1, a2, a3) = look.turns
        let c = mix(mix(mix(look.sun, look.near, smooth(a1.x, a1.y, away)), look.far, smooth(a2.x, a2.y, away)), look.farthest, smooth(a3.x, a3.y, away))
        let a = 1 - (1 - look.dim) * smooth(0.10, 0.75, away)
        return SIMD4(c * a, a)
    }

    /// Never higher than the foot of the words, which stand at the middle: it passes before them.
    private static func below(_ cloud: @escaping @Sendable (Float, Float) -> SIMD4<Float>) -> @Sendable (Float, Float) -> SIMD4<Float> {
        { x, y in cloud(x, y) * smooth(60, 74, y) }
    }

    /// How each of them is described, point by point: how much light falls on it from above, how much of it is underside, how
    /// pale it is, and how thick. The first three are counted by the thickness already.

    /// Far away: broad and thin, and open in places.
    @Sendable private static func haze(_ x: Float, _ y: Float, _ w: Float) -> SIMD4<Float> {
        SIMD4(0, 0, 0, smooth(0.40, 0.72, cloud(x, y, w, scale: 130, flat: 1.5, sizes: 3, seed: 3)) * 0.42)
    }

    /// Clouds as they are built: round puffs, large in the middle and small at the ends, on a flatter foot. Open sky lies between them.
    private struct Clouds: Sendable {
        private struct Puff { var x: Float, y: Float, r: Float, much: Float, isPale: Bool }
        private var puffs: [Puff] = []
        private let around: Float, size: Float, strength: Float, seed: Int

        /// `foot` is how far down they stand, from the top of what is seen (0) to its bottom (1).
        init(around: Int, count: Int, size: Float, foot: ClosedRange<Float>, strength: Float, seed: Int) {
            (self.around, self.size, self.strength, self.seed) = (Float(around), size, strength, seed)
            for i in 0..<count {
                func any(_ k: Int) -> Float { hash(i, k, seed) }
                let step = Float(around) / Float(count), long = size * (0.72 + any(1) * 0.56), high = long * 0.24
                let x = (Float(i) + 0.5 + (any(2) - 0.5) * 0.5) * step, down = Float(view.height) * (foot.lowerBound + any(3) * (foot.upperBound - foot.lowerBound))
                for k in 0..<17 {
                    // Towards its ends a cloud gets lower and thinner, and frays: an upright end would look like an edge.
                    let t = Float(k) / 8 - 1, arch = max(0, 1 - t * t), soft = size * 0.06 + 2
                    puffs.append(Puff(x: x + t * long * 0.6 + (any(k + 20) - 0.5) * soft, y: down - arch * high * (0.1 + any(k + 40) * 1.05) + (any(k + 80) - 0.5) * soft, r: soft + arch * high * (0.5 + any(k + 60) * 0.55),
                                      much: 0.22 + arch * 0.7, isPale: i % 2 == 0))
                }
            }
        }

        /// How thick it is there, and how much of that is a pale cloud.
        private func thick(_ x: Float, _ y: Float) -> (Float, Float) {
            var sum: Float = 0, pale: Float = 0
            for p in puffs {
                var dx = abs(x - p.x)
                dx = min(dx, around - dx)
                let dy = y - p.y, d = (dx * dx * 0.7 + dy * dy) / (p.r * p.r * 3.2)
                if d < 1 { let k = (1 - d) * (1 - d) * p.much; sum += k; if p.isPale { pale += k } }
            }
            return (sum, pale)
        }

        @Sendable func at(_ x: Float, _ y: Float) -> SIMD4<Float> {
            // Candy floss has no clean edge. It is pushed about less than the push itself is wide, or its edge folds into a straight line.
            let wide = max(24, size * 0.45)
            let u = x + (cloud(x, y, around, scale: wide, flat: 1, sizes: 4, seed: seed + 70) - 0.5) * wide * 0.7, v = y + (cloud(x, y, around, scale: wide, flat: 1, sizes: 4, seed: seed + 80) - 0.5) * wide * 0.55
            let (here, pale) = thick(u, v)
            guard here > 0 else { return .zero }
            let light = max(-1, min(1, (here - thick(u, v - 3 - size * 0.04).0) * 0.8))
            // Worn thin in places, down to a veil that the window shows through.
            let thin = 0.25 + smooth(0.30, 0.62, cloud(x, y, around, scale: max(50, size * 0.6), flat: 1.3, sizes: 3, seed: seed + 90)) * 0.75
            let much = smooth(0, 1.9, here) * strength * thin
            return SIMD4(max(0, light) * much, max(0, -light) * much, pale / here * much, much)
        }
    }

    /// Both ends thin out over a long way, the top and the bottom over a short one: the outline is that of the clouds, and not an oval.
    static func rim(_ x: Float, _ y: Float) -> Float {
        let dx = abs((x + 0.5) / Float(view.width) * 2 - 1), dy = abs((y + 0.5) / Float(view.height) * 2 - 1)
        return (1 - smooth(0.40, 1, dx)) * (1 - smooth(0.48, 1, dy))
    }

    /// The same as a picture to cut with.
    static let mask: CGImage? = picture((0..<view.width * view.height).map { SIMD4(repeating: rim(Float($0 % view.width), Float($0 / view.width))) }, view.width, view.width)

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
    private static func picture(_ all: [SIMD4<Float>], _ around: Int, _ w: Int) -> CGImage? {
        let h = view.height
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue), let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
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

/// Who makes Pluck, at the foot of About. Quiet until the pointer comes: then a sky opens behind it, the name climbs, and the heart sends a light through it.
struct MakerLine: View {
    @State private var isUnder = false
    /// The pointer is there and the sky is drawn. Before that, dark words would stand on a dark window.
    @State private var isOver = false
    /// How often it has gone round: the heart bounces, its echo fades, the light runs through the name, and then all is still for a while.
    @State private var rounds = 0
    /// Counts the changes of the system's colours, so that the heart looks again.
    @State private var changes = 0
    @Environment(\.accessibilityReduceMotion) private var isCalm
    @Environment(\.colorScheme) private var scheme
    private var isEvening: Bool { scheme == .dark }
    /// The accent colour chosen in System Settings, at rest and on the sky. With Multicolour nobody has chosen one, macOS leaves it to
    /// each app, and a heart is red: a little lighter in the evening, where the ground is dark.
    private var heart: Color {
        changes >= 0 && UserDefaults.standard.object(forKey: "AppleAccentColor") != nil ? Color(nsColor: .controlAccentColor) : isEvening ? Color(red: 1, green: 0.29, blue: 0.31) : Color(red: 0.89, green: 0.13, blue: 0.20)
    }
    /// Dark enough for the pale clouds of the day, and light enough for those of the evening.
    private var onSky: Color { isEvening ? .white.opacity(0.95) : Color(red: 0.24, green: 0.18, blue: 0.36) }

    var body: some View {
        HStack(spacing: 3.5) {
            Text("Made with").shadow(color: shade, radius: 3)
            Heart(colour: heart, isFull: isOver, isCalm: isCalm, rounds: rounds).zIndex(-1)
            Text("by").shadow(color: shade, radius: 3)
            name.hidden().overlay { litName }
        }
        .font(.system(size: 12)).foregroundStyle(isOver ? onSky : Ink.detail)
        .animation(.easeOut(duration: 0.3), value: isOver)
        .padding(.horizontal, 22).padding(.vertical, 9)
        .background { sky(0..<Sky.behind) }
        .overlay { sky(Sky.behind..<Sky.behind + 1) }
        .contentShape(Rectangle()).onHover { isUnder = $0 }
        .task(id: isUnder) {
            if isUnder { _ = await Task.detached(priority: .userInitiated) { [isEvening] in Sky.scene(isEvening) != nil && Sky.mask != nil }.value }
            if !Task.isCancelled { isOver = isUnder }
        }
        .task(id: isOver) {
            // It fills first. A round is 6 s of slow movement and 2.5 s of rest.
            guard isOver, !isCalm else { return }
            try? await Task.sleep(for: .seconds(0.3))
            while !Task.isCancelled { rounds += 1; try? await Task.sleep(for: .seconds(8.5)) }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in changes += 1 }
        .accessibilityElement(children: .ignore).accessibilityLabel("Made with love by Up So High")
    }

    /// Under the white words of the evening. Not around the heart or the light: there it would swallow the glow.
    private var shade: Color { .black.opacity(isOver && isEvening ? 0.8 : 0) }

    private var name: some View {
        HStack(spacing: 3.5) {
            ForEach(Array(["Up", "So", "High"].enumerated()), id: \.offset) { i, word in
                Text(word).font(.system(size: 13, weight: .semibold, design: .serif))
                    // Only the step up comes one word after the other. The colour changes with the rest.
                    .animation(.spring(duration: 0.45, bounce: 0.45).delay(isOver ? 0.08 + Double(i) * 0.09 : 0)) { $0.offset(y: isOver && !isCalm ? -[1, 2.5, 4][i] : 0) }
            }
        }
    }

    /// The name as one sees it. When the echoes of the heart have gone, a light passes slowly through it.
    private var litName: some View {
        Color.clear.keyframeAnimator(initialValue: -1.0, trigger: rounds) { _, at in LitName(name: name, isEvening: isEvening, isOver: isOver, at: at).fixedSize() } keyframes: { _ in
            MoveKeyframe(-0.62)
            LinearKeyframe(-0.62, duration: 1.6)
            // At an even pace: it comes up and goes by itself, and easing would only make it rush across the letters.
            LinearKeyframe(1.62, duration: 4.4)
        }
    }

    private func sky(_ which: Range<Int>) -> some View {
        SkyPatch(which: which, isEvening: isEvening, isOpen: isOver, isStill: isCalm).id(isEvening).frame(width: CGFloat(Sky.view.width), height: CGFloat(Sky.view.height)).allowsHitTesting(false)
    }
}

/// The heart in that line: an outline, which fills from the middle while the pointer is there, and then bounces softly now and then.
struct Heart: View {
    var colour: Color, isFull: Bool, isCalm: Bool, rounds: Int
    @Environment(\.colorScheme) private var scheme

    /// The heart itself, and how far each of its two echoes has come, from 0 to 1.
    struct Bounce { var size = 1.0, first = 0.0, second = 0.0 }

    /// It swells slowly, sinks back a little past its size, and comes to rest. At the top two echoes leave it, one after the other.
    @KeyframesBuilder<Bounce> static var bounce: some Keyframes<Bounce> {
        KeyframeTrack(\.size) { CubicKeyframe(1.26, duration: 0.42); CubicKeyframe(0.95, duration: 0.46); CubicKeyframe(1.03, duration: 0.40); CubicKeyframe(1, duration: 0.40) }
        KeyframeTrack(\.first) { LinearKeyframe(0, duration: 0.30); LinearKeyframe(1, duration: 1.70, timingCurve: .easeOut) }
        KeyframeTrack(\.second) { LinearKeyframe(0, duration: 0.68); LinearKeyframe(1, duration: 1.70, timingCurve: .easeOut) }
    }

    func drawn(_ now: Bounce) -> some View {
        ZStack {
            echo(now.first, 0.85)
            echo(now.second, 0.45)
            Group {
                Image(systemName: "heart")
                Image(systemName: "heart.fill").scaleEffect(isFull || isCalm ? 1 : 0.3).opacity(isFull ? 1 : 0)
                    .animation(.spring(duration: 0.35, bounce: 0.3), value: isFull)
            }
            .scaleEffect(now.size)
        }
        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(colour)
        .frame(width: 13, height: 12)
    }

    /// A thin outline that grows out of the heart and dissolves.
    @ViewBuilder private func echo(_ way: Double, _ strength: Double) -> some View {
        if isFull, way > 0, way < 1 {
            let heart = Image(systemName: "heart").font(.system(size: 30, weight: .light)).fixedSize()
            ZStack { heart.blur(radius: 3).opacity(0.7); heart }
                // On the evening sky red is a dark colour.
                .brightness(scheme == .dark ? 0.2 : 0)
                .scaleEffect(0.40 + way * 0.62).opacity(strength * min(1, way * 8) * pow(1 - way, 1.3))
        }
    }

    var body: some View {
        drawn(Bounce()).hidden().overlay { Color.clear.keyframeAnimator(initialValue: Bounce(), trigger: rounds) { _, now in drawn(now) } keyframes: { _ in Self.bounce } }
    }
}

/// The name, and the light that passes through it. `at` is where the middle of the light is: 0 at the beginning of the name, 1 at its end.
/// From the back to the front: the shadow of the evening, the glow, the letters. There is only one set of letters, and their own colour
/// changes. Pale ones laid over the dark ones would show a dark edge, and flash as they come.
struct LitName<Name: View>: View {
    var name: Name, isEvening: Bool, isOver: Bool, at: Double
    typealias Tone = SIMD3<Double>

    /// What the letters are, what they become in the light, and what they become in the middle of it.
    private var ink: Tone { isEvening ? Tone(1, 1, 1) : Tone(0.24, 0.18, 0.36) }
    private var lit: Tone { isEvening ? Tone(1, 0.84, 0.95) : Tone(0.62, 0.40, 0.95) }
    /// By day nearly white, with a breath of lilac: in pure white they melt into the glow.
    private var brightest: Tone { isEvening ? lit : Tone(0.895, 0.83, 1) }
    /// Half as wide as the light is, and how much of that is its middle.
    private var half: Double { 0.62 }
    private var middle: Double { 0.62 }
    /// How much light there is. It begins at nothing, before the first letter, and ends at nothing after the last.
    private var lift: Double { let k = (at + half) / (1 + 2 * half); return k > 0 && k < 1 ? min(1, (isEvening ? 1 : 1.25) * sin(.pi * k)) : 0 }
    /// No edge anywhere: it falls off as a bell does.
    private func bell(_ x: Double, _ steep: Double) -> Double { max(0, exp(-x * x * steep) - 0.015) * lift }

    var body: some View {
        ZStack {
            name.foregroundStyle(.black).blur(radius: 3).opacity(isOver && isEvening ? 0.75 : 0)
            if isOver, lift > 0 {
                glow.fixedSize().padding(24).mask { along { .white.opacity(bell($0, 4.2)) } }.padding(-24)
                // macOS draws white letters a little bolder than black ones. Cut out in the wrong one they would jump.
                name.hidden().overlay { along(colour).padding(-24).mask { name.foregroundStyle(isEvening ? .white : .black).fixedSize() } }
            } else { name }
        }
    }

    /// Pink in the evening. By day white, since a colour doesn't show between dark letters and pale clouds.
    private var glow: some View {
        ZStack {
            if isEvening {
                let pink = Color(red: 1, green: 0.30, blue: 0.63)
                name.foregroundStyle(pink).blur(radius: 9)
                name.foregroundStyle(pink).blur(radius: 4).opacity(0.95)
                name.foregroundStyle(pink).blur(radius: 1.8).opacity(0.75)
            } else { ForEach(Array([9, 6, 4, 3, 3, 1.8].enumerated()), id: \.offset) { _, wide in name.foregroundStyle(.white).blur(radius: wide) } }
        }
    }

    private func colour(_ x: Double) -> Color {
        var c = ink + (lit - ink) * bell(x, 4.2)
        c += (brightest - c) * bell(x, 4.2 / (middle * middle))
        return Color(red: c.x, green: c.y, blue: c.z).opacity(isEvening ? 0.95 : 1)
    }

    /// From well before the name to well after it, by how far each place is from the middle of the light.
    private func along(_ what: @escaping (Double) -> Color) -> some View {
        GeometryReader { g in
            let w = g.size.width - 48, n = 60
            LinearGradient(stops: (0...n).map { i in .init(color: what((-0.4 + 1.8 * Double(i) / Double(n) - at) / half), location: Double(i) / Double(n)) }, startPoint: .leading, endPoint: .trailing)
                .frame(width: w * 1.8).position(x: 24 + w * 0.5, y: g.size.height / 2)
        }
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
            guard let scene = Sky.scene(isEvening), let mask = Sky.mask else { return }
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
                for n in which {
                    let band = scene.bands[n], from = Self.from + Double(n) * 0.37
                    // The light, seen through the clouds of this layer. Each layer is lit from another part of the sky, so that they stand apart.
                    let lit = CALayer(), light = CALayer(), cover = CALayer(), relief = CALayer()
                    lit.frame = CGRect(origin: .zero, size: size)
                    place(light, scene.light, around: scene.around, seconds: scene.seconds, from: Self.from * 3 + Double(n) * 0.29, isBackwards: true, isStill: isStill)
                    place(cover, band.cover, around: band.around, seconds: band.seconds, from: from, isStill: isStill)
                    place(relief, band.relief, around: band.around, seconds: band.seconds, from: from, isStill: isStill)
                    lit.addSublayer(light)
                    lit.mask = cover
                    all.addSublayer(lit)
                    all.addSublayer(relief)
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

        /// Another piece of sky each time, and the same for the layers behind the words and before them.
        private static var from: Double { (CACurrentMediaTime() / 7.3).rounded() * 0.381 }

        private func place(_ strip: CALayer, _ picture: CGImage, around: Int, seconds: Double, from: Double, isBackwards: Bool = false, isStill: Bool) {
            let from = from - from.rounded(.down), all = Double(around)
            (strip.anchorPoint, strip.frame, strip.contents) = (.zero, CGRect(x: 0, y: 0, width: picture.width, height: picture.height), picture)
            guard !isStill else { return strip.position.x = -(from * all).rounded() }
            let drift = CABasicAnimation(keyPath: "position.x")
            (drift.fromValue, drift.toValue, drift.duration, drift.repeatCount, drift.timeOffset) = (isBackwards ? -all : 0, isBackwards ? 0 : -all, seconds, .infinity, from * seconds)
            // 30 pictures a second cost a fifth less, and looked it.
            drift.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
            strip.add(drift, forKey: "drift")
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
