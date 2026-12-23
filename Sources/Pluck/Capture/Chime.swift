import AppKit

/// The sound of a copy that worked.
enum Sound: String, CaseIterable, Identifiable {
    case none, pluck, twoNotes, tink, pop, glass, bottle, purr
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .pluck: "Pluck"
        case .twoNotes: "Two Notes"
        default: rawValue.capitalized
        }
    }

    /// Pluck's own are worked out when they are needed, the others come with macOS.
    @MainActor fileprivate func make() -> NSSound? {
        switch self {
        case .none: return nil
        case .pluck: return Strings.sound([(587.33, 0)])
        case .twoNotes: return Strings.sound([(587.33, 0), (880, 0.075)])
        default:
            let s = NSSound(named: title)
            s?.volume = [.tink: 0.32, .pop: 0.68, .glass: 0.37, .bottle: 0.4, .purr: 0.53][self] ?? 0.35  // All about as loud.
            return s
        }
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
    }
}

/// A plucked string, after Karplus and Strong: a short burst of noise goes round a loop as long as one wave, and loses a
/// little of its edge every time. It costs no file and well under a millisecond.
enum Strings {
    static let rate = 44_100.0

    static func samples(_ notes: [(frequency: Double, start: Double)], length: Double = 0.42) -> [Float] {
        var out = [Float](repeating: 0, count: Int((length + (notes.map(\.start).max() ?? 0)) * rate))
        for (frequency, start) in notes {
            // The same noise every time, so it always sounds the same.
            var seed: UInt32 = 0x504C_434B
            var loop = (0..<Int(rate / frequency - 0.5)).map { _ -> Float in
                seed = seed &* 1_664_525 &+ 1_013_904_223
                return Float(seed >> 16) / 32_768 - 1
            }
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

    static func sound(_ notes: [(frequency: Double, start: Double)]) -> NSSound? { NSSound(data: wave(samples(notes))) }
}
