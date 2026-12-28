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

/// Who makes Pluck, at the foot of About. Quiet until the pointer comes: then a sky opens behind it, the heart beats, and the name climbs.
struct MakerLine: View {
    @State private var isUnder = false
    /// The pointer is there and the sky is drawn. Before that, dark words would stand on a dark window.
    @State private var isOver = false
    @State private var beats = 0
    @State private var passes = 0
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
            Text("Made with")
            Heart(colour: heart, isFull: isOver, isCalm: isCalm, beats: beats)
            Text("by")
            name.overlay { if isOver && !isCalm { light } }
        }
        .font(.system(size: 12)).foregroundStyle(isOver ? onSky : Ink.detail)
        .shadow(color: .black.opacity(isOver && isEvening ? 0.8 : 0), radius: 3)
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
            // It fills first, and then it beats: about 60 times a minute, as a calm heart does.
            guard isOver, !isCalm else { return }
            try? await Task.sleep(for: .seconds(0.3))
            var beat = 0
            while !Task.isCancelled {
                beats += 1
                if beat % 4 == 0 { passes += 1 }
                beat += 1
                try? await Task.sleep(for: .seconds(1.05))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSColor.systemColorsDidChangeNotification)) { _ in changes += 1 }
        .accessibilityElement(children: .ignore).accessibilityLabel("Made with love by Up So High")
    }

    private var name: some View {
        HStack(spacing: 3.5) {
            ForEach(Array(["Up", "So", "High"].enumerated()), id: \.offset) { i, word in
                Text(word).font(.system(size: 13, weight: .semibold, design: .serif))
                    // Only the step up comes one word after the other. The colour changes with the rest.
                    .animation(.spring(duration: 0.45, bounce: 0.45).delay(isOver ? 0.08 + Double(i) * 0.09 : 0)) { $0.offset(y: isOver && !isCalm ? -[1, 2.5, 4][i] : 0) }
            }
        }
    }

    /// Now and then a heartbeat runs on through the name: a soft pink light, always the same one, that hardly changes the letters and
    /// lies faintly around them.
    private var light: some View {
        let pink = Color(red: 1, green: 0.45, blue: 0.72), glow = isEvening ? 0.8 : 0.55
        return Color.clear.keyframeAnimator(initialValue: -0.5, trigger: passes) { _, at in
            // Off to the side there is nothing to draw.
            if at > -0.32, at < 1.32 {
                ZStack {
                    name.foregroundStyle(pink).blur(radius: 5).opacity(glow)
                    name.foregroundStyle(pink).blur(radius: 2).opacity(glow * 0.6)
                    name.foregroundStyle(isEvening ? Color(red: 1, green: 0.85, blue: 0.95) : pink.opacity(0.35))
                }
                .fixedSize().padding(14)
                .mask { LinearGradient(colors: [.clear, .white, .clear], startPoint: UnitPoint(x: at - 0.32, y: 0.5), endPoint: UnitPoint(x: at + 0.32, y: 0.5)) }
                // It comes up as it enters, and goes as it leaves.
                .opacity(sin(.pi * (at + 0.32) / 1.64))
            }
        } keyframes: { _ in
            MoveKeyframe(-0.35)
            LinearKeyframe(-0.35, duration: 0.14)
            CubicKeyframe(1.35, duration: 1.5)
        }
    }

    private func sky(_ which: Range<Int>) -> some View {
        SkyPatch(which: which, isEvening: isEvening, isOpen: isOver, isStill: isCalm).id(isEvening).frame(width: CGFloat(Sky.view.width), height: CGFloat(Sky.view.height)).allowsHitTesting(false)
    }
}

/// The heart in that line: an outline, which fills from the middle and beats while the pointer is there.
struct Heart: View {
    var colour: Color, isFull: Bool, isCalm: Bool, beats: Int

    /// One beat: the heart itself, and the push it sends out.
    struct Beat { var size = 1.0, push = 1.0, strength = 0.0 }

    /// It draws itself together, strikes hard, falls back, strikes again more softly, and comes to rest slowly.
    @KeyframesBuilder<Beat> static var beat: some Keyframes<Beat> {
        KeyframeTrack(\.size) {
            CubicKeyframe(0.93, duration: 0.08); CubicKeyframe(1.27, duration: 0.10); CubicKeyframe(1.03, duration: 0.13)
            CubicKeyframe(1.14, duration: 0.09); CubicKeyframe(0.985, duration: 0.18); CubicKeyframe(1, duration: 0.22)
        }
        KeyframeTrack(\.push) { LinearKeyframe(1.1, duration: 0.12); CubicKeyframe(2.05, duration: 0.55, startVelocity: 4.2, endVelocity: 0) }
        KeyframeTrack(\.strength) { LinearKeyframe(0, duration: 0.12); LinearKeyframe(0.45, duration: 0.05); LinearKeyframe(0, duration: 0.42) }
    }

    var body: some View {
        drawn(Beat()).hidden().overlay { Color.clear.keyframeAnimator(initialValue: Beat(), trigger: beats) { _, now in drawn(now) } keyframes: { _ in Self.beat } }
    }

    func drawn(_ now: Beat) -> some View {
        ZStack {
            Image(systemName: "heart").scaleEffect(now.push).opacity(isFull ? now.strength : 0)
            Group {
                Image(systemName: "heart")
                Image(systemName: "heart.fill").scaleEffect(isFull || isCalm ? 1 : 0.3).opacity(isFull ? 1 : 0)
                    .animation(.spring(duration: 0.35, bounce: 0.3), value: isFull)
            }
            .scaleEffect(now.size)
        }
        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(colour)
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
            // Soft and slow as they are, more pictures a second would only cost more.
            drift.preferredFrameRateRange = CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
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
