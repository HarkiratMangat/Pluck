import CoreGraphics
import Foundation

struct Reading {
    var characters: [String]
    var confidence: Float
    /// Width of the blank strip before each character, in 48ths of the line height.
    var gaps: [Int] = []
    var centers: [Int] = []
    /// How sure the network is of each character.
    var scores: [Float] = []
    /// The model for the script the line seems to be in, when the main one was asked and doesn't read it itself.
    var model: String?
    var text: String { characters.joined() }

    /// Character spacing as a fraction of the line height, if the characters sit on a fixed grid.
    var pitch: Float? {
        guard characters.count >= 8 else { return nil }
        let n = Float(characters.count), meanIndex = (n - 1) / 2
        let mean = centers.reduce(0) { $0 + Float($1) } / n
        var top: Float = 0, bottom: Float = 0
        for (i, c) in centers.enumerated() {
            top += (Float(i) - meanIndex) * (Float(c) - mean)
            bottom += (Float(i) - meanIndex) * (Float(i) - meanIndex)
        }
        let slope = top / bottom
        guard slope > 4 else { return nil }
        let error = centers.enumerated().map { abs(Float($1) - mean - (Float($0) - meanIndex) * slope) }.sorted()
        // One step of the network is 8 pixels, or 4 for the scripts of India, so half a character of slack is as tight as this can be.
        return error[error.count * 9 / 10] < max(6, slope * 0.45) ? slope / 48 : nil
    }
    /// Three times a space or more, in the units of `gaps`.
    static let wideGap = 30
    static let empty = Reading(characters: [], confidence: 0)
}

extension Reading {
    /// Puts an emoji where it stands on the line. `x` is in the units of `centers`.
    mutating func insert(_ emoji: String, at x: Int, spaceBefore: Bool, spaceAfter: Bool) {
        // The blank it leaves was often read as a space already.
        let i = centers.firstIndex { $0 > x } ?? centers.count
        let before = spaceBefore && i > 0 && characters[i - 1] != " ", after = spaceAfter && i < centers.count && characters[i] != " "
        var from = i, to = i
        if !spaceBefore, i > 0, characters[i - 1] == " " { from = i - 1 }
        if !spaceAfter, i < centers.count, characters[i] == " " { to = i + 1 }
        let new = (before ? [" "] : []) + [emoji] + (after ? [" "] : [])
        characters.replaceSubrange(from..<to, with: new)
        centers.replaceSubrange(from..<to, with: new.map { _ in x })
        scores.replaceSubrange(from..<to, with: new.map { _ in 1 })
    }

    /// The stretches between spaces.
    private var words: [Range<Int>] {
        var result: [Range<Int>] = [], start = 0
        for i in 0...characters.count where i == characters.count || characters[i] == " " {
            if i > start { result.append(start..<i) }
            start = i + 1
        }
        return result
    }
    private func score(_ r: Range<Int>) -> Float { scores[r].reduce(0, +) / Float(r.count) }

    /// How sure the network is of some of the characters. 0 when there are none.
    func sureness(of isWanted: (String) -> Bool) -> Float {
        let those = zip(characters, scores).filter { isWanted($0.0) }
        return those.reduce(0) { $0 + $1.1 } / Float(max(1, those.count))
    }

    /// A thin hyphen, as Hebrew has before its numbers, is easily taken for a space. Where `other` saw one, it is one.
    func hyphenated(like other: Reading) -> Reading {
        var result = self
        for (k, c) in other.characters.enumerated() where c == "-" && other.scores[k] > 0.8 {
            guard let i = characters.indices.first(where: { characters[$0] == " " && abs(centers[$0] - other.centers[k]) <= 6 }) else { continue }
            // Seen beside the gap already, it isn't written twice.
            if i > 0 && characters[i - 1] == "-" || i + 1 < characters.count && characters[i + 1] == "-" { continue }
            (result.characters[i], result.scores[i]) = (c, other.scores[k])
        }
        return result
    }

    /// Takes over words that `other`, a second reading of the same picture, is surer of: an English name in a Russian
    /// sentence, which the Russian model spells with letters that look alike.
    func borrowing(from other: Reading, unless foreign: (String) -> Bool) -> Reading {
        guard scores.count == characters.count, other.scores.count == other.characters.count else { return self }
        let theirs = other.words
        var result = self
        for mine in words.reversed() {
            let from = centers[mine.lowerBound], to = centers[mine.upperBound - 1]
            guard let match = theirs.first(where: { abs(other.centers[$0.lowerBound] - from) <= 14 && abs(other.centers[$0.upperBound - 1] - to) <= 14 }),
                  other.characters[match].contains(where: { $0.unicodeScalars.contains { $0.isASCII && $0.properties.isAlphabetic } }),
                  other.score(match) > score(mine) + 0.02, other.score(match) > 0.9, !foreign(other.characters[match].joined()) else { continue }
            result.characters.replaceSubrange(mine, with: other.characters[match])
            result.centers.replaceSubrange(mine, with: other.centers[match])
            result.scores.replaceSubrange(mine, with: other.scores[match])
        }
        if !result.scores.isEmpty { result.confidence = result.scores.reduce(0, +) / Float(result.scores.count) }
        return result
    }
}

/// Turns a cropped line of text into characters.
final class Recognizer {
    private let session: Session
    private let characters: [String]
    private let lineHeight = 48
    private let workers: Int
    /// Asked before every line.
    var isCancelled: () -> Bool = { false }
    /// What the extra rows after the characters stand for: the scripts a line can be in, "standard" first.
    private let scripts: [String]
    /// The same rows by the model that reads them. The first one is left out.
    private let kinds: [(model: String, rows: [Int])]
    /// For a model that wants the ink alone, whatever its color, with more blank space around the line: how much, in heights of the line.
    private let room: (above: Float, below: Float, beside: Float)?

    init(path: String, dictionary: String, workers: Int, room: (above: Float, below: Float, beside: Float)? = nil) throws {
        self.workers = workers
        self.room = room
        session = try Session(path: path, threads: max(1, workers / 2))
        let list = try String(contentsOfFile: dictionary, encoding: .utf8).components(separatedBy: "\n")
        characters = [""] + list + [" "]
        let names = URL(fileURLWithPath: dictionary).deletingLastPathComponent().appendingPathComponent("scripts.txt")
        scripts = (try? String(contentsOf: names, encoding: .utf8))?.split(separator: "\n").map(String.init) ?? []
        kinds = Dictionary(grouping: scripts.indices.dropFirst()) { [scripts] in Script(rawValue: scripts[$0])?.model ?? "" }.map { ($0, $1) }.sorted { $0.0 < $1.0 }
    }

    func read(_ boxes: [TextBox], in image: PixelImage) throws -> [Reading] {
        var results = [Reading](repeating: .empty, count: boxes.count)
        var jobs: [(index: Int, crop: PixelImage)] = []
        for (i, box) in boxes.enumerated() {
            if box.height > box.width * 2.2 {
                // Tall and thin is either sideways text or a lone "1", "l" or "|". Read it every way and keep the best.
                jobs.append((i, crop(box, in: image, turned: 0)))
                jobs.append((i, crop(box, in: image, turned: 1)))
                jobs.append((i, crop(box, in: image, turned: -1)))
            } else {
                jobs.append((i, crop(box, in: image, turned: 0)))
            }
        }
        // One line per run and several runs at once beats batching: there is no padding to compute (or to misread),
        // and both of the chip's matrix units stay busy. Longest first, so the last worker is not left with a big one.
        jobs.sort { $0.crop.width > $1.crop.width }
        let lock = NSLock()
        var failure: Error?
        var next = 0
        DispatchQueue.concurrentPerform(iterations: min(workers, jobs.count)) { _ in
            while true {
                lock.lock()
                let mine = next
                next += 1
                let stop = mine >= jobs.count || failure != nil
                lock.unlock()
                if stop { return }
                if isCancelled() { lock.withLock { failure = CancellationError() }; return }
                let job = jobs[mine]
                do {
                    let reading = try run(job.crop)
                    lock.lock()
                    // Nothing read is still worth keeping: the line may be in another script.
                    if reading.confidence >= results[job.index].confidence { results[job.index] = reading }
                    lock.unlock()
                } catch {
                    lock.lock(); failure = error; lock.unlock()
                }
            }
        }
        if let failure { throw failure }
        // The reader of Hebrew and Georgian finds the spaces by itself.
        if room == nil { restoreSpaces(in: &results) }
        return results
    }

    /// The network sometimes reads "PM on" as "PMon" at small sizes. The blank strip between the words is still there,
    /// so measure it against the spaces that were read and put the missing ones back.
    private func restoreSpaces(in readings: inout [Reading]) {
        func spaceGaps(_ r: Reading) -> [Int] { r.characters.indices.filter { r.characters[$0] == " " }.map { r.gaps[$0] }.filter { $0 > 0 }.sorted() }
        let page = readings.flatMap(spaceGaps).sorted(), common = page.count >= 3 ? page[page.count / 2] : 14
        for i in readings.indices {
            let r = readings[i]
            let own = spaceGaps(r)
            let usual = own.count >= 2 ? own[own.count / 2] : common
            let needed = max(8, Int((Float(usual) * 0.78).rounded()))
            // A 1 leaves most of its room empty at the right, in Helvetica 0.9 of what a space leaves, and with a space 1.2 or more. Or 11/11/2011 would
            // be a row of ones. At its left, and beside a letter, there is less.
            func needs(_ a: String, _ b: String) -> Int { a == "1" && !Self.isLetter(b) ? max(needed + 2, usual, common) : needed }
            var text: [String] = [], centers: [Int] = [], scores: [Float] = [], gaps: [Int] = []
            for (k, c) in r.characters.enumerated() {
                if k > 0, c != " ", r.characters[k - 1] != " ", r.gaps[k] >= needs(r.characters[k - 1], c), Self.takesSpaces(c), Self.takesSpaces(r.characters[k - 1]) {
                    text.append(" ")
                    centers.append((r.centers[k - 1] + r.centers[k]) / 2)
                    scores.append(1)
                    gaps.append(r.gaps[k])
                }
                text.append(c)
                centers.append(r.centers[k])
                scores.append(r.scores[k])
                gaps.append(r.gaps[k])
            }
            readings[i].characters = text
            readings[i].centers = centers
            readings[i].scores = scores
            readings[i].gaps = gaps
        }
    }

    private static func isLetter(_ c: String) -> Bool { c.first?.isLetter == true }

    /// Chinese, Japanese and fullwidth characters are set wide apart without any space between them.
    /// Thai has no spaces between words, and Arabic letters leave gaps inside them.
    private static func takesSpaces(_ c: String) -> Bool {
        guard let u = c.unicodeScalars.first else { return true }
        return u.value < 0x2E80 && !Script.thai.contains(u) && !Script.arabic.contains(u)
    }

    private func crop(_ box: TextBox, in image: PixelImage, turned: Int) -> PixelImage {
        var box = box
        if let room {
            box.center += box.down * (box.height * (room.below - room.above) / 2)
            box.width = max(box.width, box.height * 1.25) + box.height * room.beside * 2
            box.height *= 1 + room.above + room.below
        }
        let (w, h) = turned == 0 ? (box.width, box.height) : (box.height, box.width)
        let targetWidth = min(3200, max(16, Int(((w + h * 0.4) / h * Float(lineHeight)).rounded(.up))))
        if turned == 0, box.angle == 0 {
            // A lone "}" or "1" is hard to tell apart without some blank space around it.
            let w = room == nil ? max(w, h * 1.25) : w
            if room != nil {
                let (x, y, cw, ch) = (Int((box.center.x - w / 2).rounded()), Int((box.center.y - h / 2).rounded()), max(1, Int(w.rounded())), max(1, Int(h.rounded())))
                let tw = min(3200, max(16, Int((Float(cw) / Float(ch) * Float(lineHeight)).rounded(.up))))
                if x >= 0, y >= 0, x + cw <= image.width, y + ch <= image.height { return image.resampled((x, y, cw, ch), to: (tw, lineHeight)) }
                return image.cut(x, y, cw, ch).resampled((0, 0, cw, ch), to: (tw, lineHeight))
            }
            let x0 = max(0, Int((box.center.x - w / 2).rounded())), y0 = max(0, Int((box.center.y - h / 2).rounded()))
            let x1 = min(image.width, Int((box.center.x + w / 2).rounded())), y1 = min(image.height, Int((box.center.y + h / 2).rounded()))
            let (cw, ch) = (max(1, x1 - x0), max(1, y1 - y0))
            let tw = min(3200, max(16, Int((Float(cw) / Float(ch) * Float(lineHeight)).rounded(.up))))
            return image.resampled((min(x0, image.width - 1), min(y0, image.height - 1), cw, ch), to: (tw, lineHeight))
        }
        var (right, down) = (box.right, box.down)
        if turned == 1 { (right, down) = (box.down, -box.right) }
        if turned == -1 { (right, down) = (-box.down, box.right) }
        // Rotated fits run a little short at the ends.
        let reach = w + h * 0.4
        return image.sampled(origin: box.center - right * (reach / 2) - down * (h / 2), right: right, down: down,
                             size: (reach, h), to: (targetWidth, lineHeight))
    }

    /// The exact picture the network sees for a box, as bytes: three planes of 48 rows. For training only.
    func planes(_ box: TextBox, in image: PixelImage) -> (width: Int, bytes: [UInt8]) {
        let c = crop(box, in: image, turned: 0)
        var input = [Float](repeating: 0, count: 3 * lineHeight * c.width)
        input.withUnsafeMutableBufferPointer { c.writePlanar(into: $0.baseAddress!, planeWidth: c.width, planeHeight: lineHeight, mean: (0.5, 0.5, 0.5), std: (0.5, 0.5, 0.5)) }
        return (c.width, input.map { UInt8(max(0, min(255, ($0 * 0.5 + 0.5) * 255 + 0.5))) })
    }

    private func run(_ crop: PixelImage) throws -> Reading {
        if let room { return try runInk(crop, room) }
        let width = crop.width
        var input = [Float](repeating: 0, count: 3 * lineHeight * width)
        input.withUnsafeMutableBufferPointer {
            crop.writePlanar(into: $0.baseAddress!, planeWidth: width, planeHeight: lineHeight, mean: (0.5, 0.5, 0.5), std: (0.5, 0.5, 0.5))
        }
        return try session.run(&input, shape: [1, 3, Int64(lineHeight), Int64(width)]) { data, dims in
            let steps = dims[1] - scripts.count
            var reading = decode(data, steps: steps, crop: crop, stepWidth: Float(width) / Float(steps))
            // Rows after the last step say how likely each script is. An unsure reading is itself a sign of a foreign one.
            func share(_ row: Int) -> Float { data[(steps + row) * 2 + 1] }
            if let row = scripts.indices.dropFirst().max(by: { share($0) < share($1) }), let best = kinds.first(where: { $0.rows.contains(row) }) {
                let likely = best.rows.reduce(0) { $0 + share($1) }
                // Hebrew and Georgian among English words are easily missed, and their reader tells when it isn't either.
                let needed: (Float, Float) = best.model == Script.myna ? (0.3, 0.03) : (0.6, 0.12)
                if likely > needed.0 || likely > needed.1 && reading.confidence < 0.9 {
                    reading.model = best.model
                }
            }
            return reading
        }
    }

    private func runInk(_ crop: PixelImage, _ room: (above: Float, below: Float, beside: Float)) throws -> Reading {
        let width = (crop.width + 3) / 4 * 4
        var input = [Float](repeating: 0, count: lineHeight * width)
        input.withUnsafeMutableBufferPointer { crop.writeInk(into: $0.baseAddress!, planeWidth: width) }
        var reading = try session.run(&input, shape: [1, 1, Int64(lineHeight), Int64(width)]) { data, dims in
            decode(data, steps: dims[1], crop: crop, stepWidth: Float(width) / Float(dims[1]))
        }
        // Back to the measure of the other models, so that their readings of a line can be compared.
        let scale = 1 + room.above + room.below
        reading.centers = reading.centers.map { Int((Float($0) * scale - room.beside * Float(lineHeight)).rounded()) }
        reading.gaps = reading.gaps.map { Int((Float($0) * scale).rounded()) }
        return reading
    }

    /// Greedy CTC over (class, probability) pairs: collapse repeats, drop blanks.
    private func decode(_ data: UnsafePointer<Float>, steps: Int, crop: PixelImage, stepWidth: Float) -> Reading {
        var text: [String] = [], centers: [Int] = [], scores: [Float] = [], total: Float = 0, last = 0
        for step in 0..<steps {
            let best = Int(data[step * 2])
            if best != 0, best != last, best < characters.count {
                text.append(characters[best])
                centers.append(Int((Float(step) + 0.5) * stepWidth))
                scores.append(data[step * 2 + 1])
                total += data[step * 2 + 1]
            }
            last = best
        }
        guard !text.isEmpty else { return .empty }
        let blank = crop.blankColumns()
        var gaps = [Int](repeating: 0, count: text.count)
        for k in text.indices where k > 0 {
            // For a space, look between its neighbours; otherwise between this character and the one before.
            let to = min(text[k] == " " && k + 1 < centers.count ? centers[k + 1] : centers[k], blank.count)
            var run = 0
            for x in min(centers[k - 1], to)..<to { run = blank[x] ? run + 1 : 0; gaps[k] = max(gaps[k], run) }
        }
        return Reading(characters: text, confidence: total / Float(text.count), gaps: gaps, centers: centers, scores: scores)
    }
}
