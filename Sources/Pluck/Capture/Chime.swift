import AppKit

/// The sound of a copy that worked.
enum Sound: String, CaseIterable, Identifiable {
    /// `pluck` is the older plucked string, called String now, and `rise` is the one called Pluck. Nobody's choice changed with the names.
    case none, rise, drop, shutter, wood, musicBox, paper, glow, pluck, twoNotes, tink, pop, glass, bottle, purr
    var id: String { rawValue }

    static let standard = Sound.rise
    static let own: [Sound] = [.rise, .drop, .shutter, .wood, .musicBox, .paper, .glow, .pluck, .twoNotes]
    static let fromMacOS: [Sound] = [.tink, .pop, .glass, .bottle, .purr]

    var title: String {
        switch self {
        case .rise: "Pluck"
        case .pluck: "String"
        case .musicBox: "Music Box"
        case .twoNotes: "Two Notes"
        default: rawValue.capitalized
        }
    }

    /// Pluck's own as a WAV file, worked out when it is needed. Nil for the others.
    var wave: Data? { samples.map(Synth.wave) }

    private var samples: [Float]? {
        switch self {
        case .rise:  // A breath of air and one round tone, both of which swell in. Nothing starts all at once.
            Synth.swelling([Tone(250, to: 620, slide: 0.19, attack: 0.12, decay: 13), Tone(500, to: 1240, slide: 0.19, attack: 0.12, decay: 13, gain: 0.1)], gust: (from: 200, to: 1100, q: 0.8, length: 0.15, gain: 0.16), length: 0.42, peak: 0.0742)
        case .drop:
            Synth.samples([Tone(480, to: 1180, slide: 0.075, attack: 0.004, decay: 24), Tone(960, to: 2360, slide: 0.075, attack: 0.004, decay: 45, gain: 0.12)],
                          length: 0.24, peak: 0.1134)
        case .shutter:
            Synth.samples([Tone(210, to: 150, slide: 0.03, decay: 75, gain: 0.55), Tone(260, to: 170, slide: 0.03, at: 0.07, decay: 65, gain: 0.7)],
                          [Air(3200, to: 2200, q: 1.4, decay: 170, length: 0.035, gain: 0.8), Air(2400, to: 1500, q: 1.3, at: 0.07, decay: 110, length: 0.055)],
                          length: 0.2, peak: 0.345)
        case .wood:  // The overtones of a wooden bar die at once.
            Synth.samples([Tone(523.25, decay: 11), Tone(523.25 * 3.93, attack: 0.001, decay: 45, gain: 0.28), Tone(523.25 * 9.2, attack: 0.0005, decay: 120, gain: 0.1)],
                          [Air(1800, to: 900, decay: 300, length: 0.02, gain: 0.25)], length: 0.38, peak: 0.1173)
        case .musicBox:
            Synth.samples([(1318.5, 0, 0.8), (1975.5, 0.085, 1)].flatMap { (note: Double, at: Double, gain: Double) in
                [Tone(note, at: at, decay: 7, gain: gain), Tone(note * 2, at: at, decay: 11, gain: gain * 0.22), Tone(note * 5.4, at: at, attack: 0.001, decay: 40, gain: gain * 0.1)]
            }, length: 0.7, peak: 0.091)
        case .paper:
            Synth.samples([Tone(900, at: 0.115, attack: 0.0005, decay: 170, gain: 0.35)],
                          [Air(1400, to: 5200, q: 1, attack: 0.07, decay: 4, length: 0.12, gain: 0.55), Air(3600, to: 2600, q: 1.5, at: 0.115, decay: 130, length: 0.04, gain: 0.9)],
                          length: 0.22, peak: 0.1803)
        case .glow:
            Synth.samples([Tone(523.25, attack: 0.028, decay: 7.5, gain: 0.8), Tone(783.99, at: 0.06, attack: 0.03, decay: 7, gain: 0.8), Tone(1046.5, at: 0.06, attack: 0.04, decay: 12, gain: 0.16)],
                          length: 0.6, peak: 0.0897)
        case .pluck: Synth.strings([(587.33, 0)])
        case .twoNotes: Synth.strings([(587.33, 0), (880, 0.075)])
        default: nil
        }
    }

    @MainActor fileprivate func make() -> NSSound? {
        if let wave { return NSSound(data: wave) }
        guard self != .none, let s = NSSound(named: title) else { return nil }
        s.volume = [.tink: 0.32, .pop: 0.68, .glass: 0.37, .bottle: 0.4, .purr: 0.53][self] ?? 0.35  // All about as loud.
        return s
    }
}

@MainActor
enum Chime {
    private static var ready: (sound: Sound, player: NSSound?)?

    static func warm(_ sound: Sound) { if ready?.sound != sound { ready = (sound, sound.make()) } }

    static func play(_ sound: Sound) {
        warm(sound)
        ready?.player?.stop()
        ready?.player?.play()
        note(sound.rawValue)
    }

    /// The same for every problem, and when nothing was found. Without a sound for successes this one is off too.
    static func fail() {
        guard Preferences.shared.sound != .none else { return }
        failed = failed ?? Bundle.main.url(forResource: "Failed", withExtension: "flac").flatMap { NSSound(contentsOf: $0, byReference: false) }
        ready?.player?.stop()
        failed?.stop()
        if failed?.play() == true { note("failed") }
    }
    private static var failed: NSSound?

    private static func note(_ name: String) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { print("heard: \(name)") }
        #endif
    }
}

/// A note that may slide from one pitch to another, and fades by `decay`. Times are in seconds.
private struct Tone {
    var from, to, slide, at, attack, decay, gain: Double
    init(_ from: Double, to: Double? = nil, slide: Double = 0.05, at: Double = 0, attack: Double = 0.002, decay: Double, gain: Double = 1) {
        (self.from, self.to, self.slide, self.at, self.attack, self.decay, self.gain) = (from, to ?? from, slide, at, attack, decay, gain)
    }
}

/// A breath of noise around one pitch, moving to another.
private struct Air {
    var from, to, q, at, attack, decay, length, gain: Double
    init(_ from: Double, to: Double, q: Double = 1.2, at: Double = 0, attack: Double = 0.001, decay: Double, length: Double, gain: Double = 1) {
        (self.from, self.to, self.q, self.at, self.attack, self.decay, self.length, self.gain) = (from, to, q, at, attack, decay, length, gain)
    }
}

/// Pluck's own sounds, worked out instead of stored: no files, and a few milliseconds at most.
private enum Synth {
    static let rate = 44_100.0

    /// The same noise every time, so a sound is always the same.
    struct Noise {
        var seed: UInt32 = 0x504C_434B
        mutating func next() -> Double {
            seed = seed &* 1_664_525 &+ 1_013_904_223
            return Double(seed >> 16) / 32_768 - 1
        }
    }

    static func ease(_ t: Double) -> Double { let k = min(1, t); return k * k * (3 - 2 * k) }

    static func samples(_ tones: [Tone], _ airs: [Air] = [], length: Double, peak: Double) -> [Float] {
        var out = [Double](repeating: 0, count: Int(length * rate))
        for v in tones {
            var phase = 0.0
            for i in Int(v.at * rate)..<out.count {
                let t = Double(i) / rate - v.at
                phase += 2 * .pi * v.from * (v.to == v.from ? 1 : pow(v.to / v.from, ease(t / v.slide))) / rate
                out[i] += sin(phase) * ease(t / v.attack) * exp(-t * v.decay) * v.gain
            }
        }
        for a in airs {
            var noise = Noise(), low = 0.0, band = 0.0
            for i in Int(a.at * rate)..<min(out.count, Int((a.at + a.length) * rate)) {
                let t = Double(i) / rate - a.at, f = 2 * sin(.pi * a.from * pow(a.to / a.from, t / a.length) / rate)
                low += f * band
                band += f * (noise.next() - low - band / a.q)
                out[i] += band * ease(t / a.attack) * exp(-t * a.decay) * min(1, (a.length - t) / 0.008) * a.gain
            }
        }
        // Ends in silence rather than in a click.
        for i in out.indices { out[i] *= min(1, Double(out.count - i) / (0.05 * rate)) }
        let top = out.map(abs).max() ?? 1
        return out.map { Float($0 / max(top, 0.001) * peak) }
    }

    /// Tones that come in slowly and only then begin to fade, over a gust of air that grows and is let go.
    static func swelling(_ tones: [Tone], gust g: (from: Double, to: Double, q: Double, length: Double, gain: Double), length: Double, peak: Double) -> [Float] {
        var out = [Double](repeating: 0, count: Int(length * rate)), noise = Noise(), low = 0.0, band = 0.0
        for i in 0..<Int(g.length * rate) {
            let t = Double(i) / rate, k = t / g.length, f = 2 * sin(.pi * g.from * pow(g.to / g.from, k) / rate)
            low += f * band
            band += f * (noise.next() - low - band / g.q)
            out[i] = band * pow(k, 1.8) * min(1, (g.length - t) / 0.006) * g.gain
        }
        for v in tones {
            var phase = 0.0
            for i in out.indices {
                let t = Double(i) / rate
                phase += 2 * .pi * v.from * pow(v.to / v.from, ease(t / v.slide)) / rate
                out[i] += sin(phase) * ease(t / v.attack) * exp(-max(0, t - v.attack) * v.decay) * min(1, (length - t) / 0.06) * v.gain
            }
        }
        for i in out.indices { out[i] *= min(1, Double(out.count - i) / (0.03 * rate)) }
        let top = out.map(abs).max() ?? 1
        return out.map { Float($0 / max(top, 0.001) * peak) }
    }

    /// Plucked strings, after Karplus and Strong: a short burst of noise goes round a loop as long as one wave, and loses a
    /// little of its edge every time.
    static func strings(_ notes: [(frequency: Double, start: Double)], length: Double = 0.42) -> [Float] {
        var out = [Float](repeating: 0, count: Int((length + (notes.map(\.start).max() ?? 0)) * rate))
        for (frequency, start) in notes {
            var noise = Noise()
            var loop = (0..<Int(rate / frequency - 0.5)).map { _ in Float(noise.next()) }
            // A fingertip rather than a pick: the harshest part is taken off first.
            for _ in 0..<6 { loop = loop.indices.map { (loop[$0] + loop[($0 + 1) % loop.count]) / 2 } }
            let middle = loop.reduce(0, +) / Float(loop.count), offset = Int(start * rate), count = Int(length * rate)
            for i in 0..<count where offset + i < out.count {
                let k = i % loop.count, t = Double(i) / rate
                let shape = min(1, t / 0.0015) * exp(-t * 7) * min(1, (length - t) / 0.06)
                out[offset + i] += (loop[k] - middle) * Float(shape)
                loop[k] = 0.996 * (loop[k] + loop[(k + 1) % loop.count]) / 2
            }
        }
        let peak = out.map(abs).max() ?? 1
        return out.map { $0 / max(peak, 0.001) * 0.16 }
    }

    /// A WAV file in memory, one channel of 16 bits.
    static func wave(_ samples: [Float]) -> Data {
        var d = Data()
        func put<T: FixedWidthInteger>(_ v: T) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let size = UInt32(samples.count * 2)
        d.append(contentsOf: "RIFF".utf8); put(36 + size); d.append(contentsOf: "WAVEfmt ".utf8)
        put(UInt32(16)); put(UInt16(1)); put(UInt16(1)); put(UInt32(rate)); put(UInt32(rate * 2)); put(UInt16(2)); put(UInt16(16))
        d.append(contentsOf: "data".utf8); put(size)
        for s in samples { put(Int16(max(-1, min(1, s)) * 32_767)) }
        return d
    }
}
