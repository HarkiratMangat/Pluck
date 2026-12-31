import Accelerate
import CoreGraphics
import CoreText
import Foundation

/// Reads emoji by comparing pictures. macOS draws each one from a single font, so the picture on the screen and the
/// picture in the font are the same, and no network is needed to tell which it is.
final class EmojiReader: @unchecked Sendable {
    struct Match {
        var text: String, rect: CGRect, distance: Float
        /// Blank pixels between the picture and whatever stands left and right of it.
        var before: CGFloat, after: CGFloat
    }
    private struct Spot: Hashable {
        var rect: CGRect, paper: SIMD3<Float>, before: CGFloat, after: CGFloat
        /// Whether there is strong colour in its row.
        var isAmongColour: Bool
    }

    static let shared = EmojiReader()
    private static let side = 20, coarse = 5
    private var texts: [String] = [], aspects: [Float] = [], colourless: [Bool] = []
    /// Per emoji: side × side pixels of premultiplied B, G, R, then A. About 6 MB in all.
    private var fine: [UInt8] = [], rough: [Float] = []
    private let lock = NSLock()
    private var isReady = false

    /// Has the pictures ready, the first time colour shows up in a capture: from the table on disk, or by drawing them.
    func prepare() {
        lock.lock(); defer { lock.unlock() }
        guard !isReady else { return }
        if let table = EmojiTable.load() {
            (texts, aspects, colourless, fine, rough) = (table.texts, table.aspects, table.colourless.map { $0 == 1 }, table.fine, table.rough)
            isReady = true
            return
        }
        draw()
    }

    /// Everything that was drawn, to be kept for next time.
    func table() -> EmojiTable.Contents {
        lock.lock(); defer { lock.unlock() }
        if !isReady { draw() }
        return .init(texts: texts, aspects: aspects, colourless: colourless.map { $0 ? 1 : 0 }, fine: fine, rough: rough)
    }

    /// Draws every emoji once, which takes about a third of a second. macOS keeps some 55 MB of their pictures for as long as
    /// the program runs and offers no way to let go of them, so the app has this done elsewhere: see EmojiTable.
    private func draw() {
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 40, nil)
        let list = Self.candidates().filter { Self.isOnePicture($0, font) }
        let n = Self.side * Self.side * 4, m = Self.coarse * Self.coarse * 4
        fine.reserveCapacity(list.count * n); rough.reserveCapacity(list.count * m)
        var results = [(text: String, aspect: Float, fine: [Float])?](repeating: nil, count: list.count)
        results.withUnsafeMutableBufferPointer { out in
            nonisolated(unsafe) let out = out
            DispatchQueue.concurrentPerform(iterations: list.count) { i in
                guard let picture = Self.draw(list[i], font) else { return }
                out[i] = (list[i], picture.aspect, picture.values)
            }
        }
        for r in results.compactMap({ $0 }) where r.fine.count == n {
            texts.append(r.text)
            aspects.append(r.aspect)
            colourless.append(!stride(from: 0, to: n, by: 4).contains { max(r.fine[$0], r.fine[$0 + 1], r.fine[$0 + 2]) - min(r.fine[$0], r.fine[$0 + 1], r.fine[$0 + 2]) > 0.25 })
            fine += r.fine.map { UInt8(max(0, min(255, $0 * 255 + 0.5))) }
            rough += Self.shrink(r.fine)
        }
        assert(rough.count == texts.count * m)
        isReady = true
    }

    func release() {
        lock.lock(); defer { lock.unlock() }
        (texts, aspects, colourless, fine, rough, isReady) = ([], [], [], [], [], false)
    }

    fileprivate static let perEmoji = (fine: side * side * 4, rough: coarse * coarse * 4)

    // MARK: The font

    private static func candidates() -> [String] {
        var list: [String] = [], bases: [Unicode.Scalar] = []
        for value in Array(0x203C...0x3299) + Array(0x1F000...0x1FAFF) {
            guard let u = Unicode.Scalar(value), u.properties.isEmoji, !u.properties.isEmojiModifier, !(0x1F1E6...0x1F1FF).contains(u.value) else { continue }
            bases.append(u)
            list.append(u.properties.isEmojiPresentation ? String(u) : String(u) + "\u{FE0F}")
        }
        let tones = (0x1F3FB...0x1F3FF).map { String(Unicode.Scalar($0)!) }
        for u in bases where u.properties.isEmojiModifierBase { list += tones.map { String(u) + $0 } }
        // People at work, and people who are men or women.
        let people = ["\u{1F9D1}", "\u{1F468}", "\u{1F469}"], work = ["⚕️", "⚖️", "✈️", "🌾", "🍳", "🎓", "🎤", "🎨", "🏫", "🏭", "💻", "💼", "🔧", "🔬", "🚀", "🚒", "🦰", "🦱", "🦲", "🦳", "🦯", "🦼", "🦽"]
        for p in people { for t in [""] + tones { list += work.map { p + t + "\u{200D}" + $0 } } }
        for u in bases where u.properties.isEmojiModifierBase { for t in [""] + tones { list += ["♂️", "♀️"].map { String(u) + (t.isEmpty && !u.properties.isEmojiPresentation ? "\u{FE0F}" : t) + "\u{200D}" + $0 } } }
        list += ["❤️‍🔥", "❤️‍🩹", "🏳️‍🌈", "🏳️‍⚧️", "🏴‍☠️", "🐻‍❄️", "🐈‍⬛", "🐕‍🦺", "👁️‍🗨️", "😮‍💨", "😵‍💫", "😶‍🌫️", "🐦‍⬛", "🐦‍🔥", "🍋‍🟩", "🍄‍🟫", "⛓️‍💥", "🙂‍↔️", "🙂‍↕️",
                 "👨‍👩‍👦", "👨‍👩‍👧", "👨‍👩‍👧‍👦", "👩‍❤️‍👨", "🏴󠁧󠁢󠁥󠁮󠁧󠁿", "🏴󠁧󠁢󠁳󠁣󠁴󠁿", "🏴󠁧󠁢󠁷󠁬󠁳󠁿"]
        list += "0123456789#*".map { "\($0)\u{FE0F}\u{20E3}" }
        let sameFlag = ["BV", "CP", "DG", "EA", "HM", "MF", "SJ", "UM"]  // As Norway, France, the Chagos Islands, Spain, Australia and the United States.
        for region in Locale.Region.isoRegions.map(\.identifier) + ["EU", "UN", "XK"] where region.count == 2 && !sameFlag.contains(region) && region.allSatisfy({ $0.isASCII && $0.isLetter }) {
            list.append(String(String.UnicodeScalarView(region.unicodeScalars.map { Unicode.Scalar(0x1F1E6 + $0.value - 65)! })))
        }
        var seen = Set<String>()
        return list.filter { seen.insert($0).inserted }
    }

    private static func line(_ text: String, _ font: CTFont) -> CTLine {
        CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text as CFString, [kCTFontAttributeName: font] as CFDictionary)!)
    }

    private static func isOnePicture(_ text: String, _ font: CTFont) -> Bool {
        let runs = CTLineGetGlyphRuns(line(text, font)) as! [CTRun]
        guard runs.count == 1, CTRunGetGlyphCount(runs[0]) == 1 else { return false }
        let used = (CTRunGetAttributes(runs[0]) as NSDictionary)[kCTFontAttributeName as String] as! CTFont
        return CTFontCopyPostScriptName(used) as String == "AppleColorEmoji"
    }

    private static func draw(_ text: String, _ font: CTFont) -> (aspect: Float, values: [Float])? {
        let size = 64
        var bytes = [UInt8](repeating: 0, count: size * size * 4)
        let drawn = bytes.withUnsafeMutableBytes { b -> Bool in
            guard let c = CGContext(data: b.baseAddress, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                    bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return false }
            c.textPosition = CGPoint(x: 6, y: 16)
            CTLineDraw(line(text, font), c)
            return true
        }
        guard drawn else { return nil }
        var (x0, y0, x1, y1) = (size, size, -1, -1)
        for y in 0..<size { for x in 0..<size where bytes[(y * size + x) * 4 + 3] > 40 { x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y) } }
        guard x1 > x0 + 4, y1 > y0 + 4 else { return nil }
        let values = bytes.withUnsafeBufferPointer { sample($0.baseAddress!, size, size, CGRect(x: x0, y: y0, width: x1 - x0 + 1, height: y1 - y0 + 1)) }
        return (Float(x1 - x0 + 1) / Float(y1 - y0 + 1), values)
    }

    /// Averages a rectangle of four-byte pixels down to side × side.
    private static func sample(_ p: UnsafePointer<UInt8>, _ width: Int, _ height: Int, _ r: CGRect) -> [Float] {
        var out = [Float](repeating: 0, count: side * side * 4)
        // A big one says enough with every second or third pixel.
        let skip = max(1, Int(min(r.width, r.height)) / 60)
        let sx = Float(r.width) / Float(side), sy = Float(r.height) / Float(side), ox = Float(r.minX), oy = Float(r.minY)
        for j in 0..<side {
            let a = oy + Float(j) * sy, b = a + sy
            for i in 0..<side {
                let c = ox + Float(i) * sx, d = c + sx
                var sum = SIMD4<Float>(), weight: Float = 0
                for y in stride(from: max(0, Int(a)), through: min(height - 1, max(Int(a), Int(b.rounded(.up)) - 1)), by: skip) {
                    let wy = min(b, Float(y + 1)) - max(a, Float(y))
                    guard wy > 0 else { continue }
                    for x in stride(from: max(0, Int(c)), through: min(width - 1, max(Int(c), Int(d.rounded(.up)) - 1)), by: skip) {
                        let w = wy * (min(d, Float(x + 1)) - max(c, Float(x)))
                        guard w > 0 else { continue }
                        let q = p + (y * width + x) * 4
                        sum += SIMD4(Float(q[0]), Float(q[1]), Float(q[2]), Float(q[3])) * w
                        weight += w
                    }
                }
                let v = sum / (max(weight, 1e-4) * 255), k = (j * side + i) * 4
                out[k] = v.x; out[k + 1] = v.y; out[k + 2] = v.z; out[k + 3] = v.w
            }
        }
        return out
    }

    private static func shrink(_ v: [Float]) -> [Float] {
        let step = side / coarse
        var out = [Float](repeating: 0, count: coarse * coarse * 4)
        for j in 0..<side { for i in 0..<side { for c in 0..<4 { out[((j / step) * coarse + i / step) * 4 + c] += v[(j * side + i) * 4 + c] / Float(step * step) } } }
        return out
    }

    // MARK: Matching

    /// Finds emoji in and beside the lines of text, and in rows of their own where the text finder saw nothing.
    func find(in image: PixelImage, near boxes: [TextBox]) -> [Match] {
        let sheet = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        let rows = boxes.filter(Self.isRow)
        var strips = rows.filter { $0.height >= 9 }.map { box in
            box.bounds.insetBy(dx: -CGFloat(box.height) * 3, dy: -CGFloat(box.height) * 0.12).intersection(sheet).integral
        }
        strips = strips.flatMap { Self.bands(in: image, $0) }
        strips += Self.colourfulRows(image, outside: rows.map(\.bounds))
        var places = Set<Spot>()
        let spots = Self.each(strips) { Self.spots(in: image, $0) }.flatMap { $0 }.filter { places.insert($0).inserted }
        guard !spots.isEmpty else { return [] }
        prepare()
        lock.lock(); defer { lock.unlock() }
        // Several guesses can cover the same picture. The closest match wins.
        var found: [Match] = []
        for m in Self.each(spots, { self.match(image, $0) }).compactMap({ $0 }).sorted(by: { $0.distance < $1.distance })
        where !found.contains(where: { $0.rect.intersects(m.rect.insetBy(dx: m.rect.width * 0.2, dy: m.rect.height * 0.2)) }) { found.append(m) }
        return found.sorted { $0.rect.minX < $1.rect.minX }
    }

    /// All at once, on as many cores as there are.
    private static func each<A, B>(_ list: [A], _ work: (A) -> B) -> [B] {
        guard list.count > 1 else { return list.map(work) }
        return [B](unsafeUninitializedCapacity: list.count) { out, count in
            nonisolated(unsafe) let base = out.baseAddress!, list = list, work = work
            DispatchQueue.concurrentPerform(iterations: list.count) { (base + $0).initialize(to: work(list[$0])) }
            count = list.count
        }
    }

    /// Emoji stacked in a column are sometimes taken for one tall line. That is no row to put them in.
    static func isRow(_ box: TextBox) -> Bool { box.angle == 0 && box.height < box.width * 1.15 }

    private static func isColourful(_ p: UnsafePointer<UInt8>) -> Bool { max(p[0], p[1], p[2]) - min(p[0], p[1], p[2]) > 60 }

    /// A block of nothing but emoji is taken for one tall line. Cut where whole rows are blank, it is several.
    private static func bands(in image: PixelImage, _ strip: CGRect) -> [CGRect] {
        let (x0, y0, w, h) = (Int(strip.minX), Int(strip.minY), Int(strip.width), Int(strip.height))
        guard h >= 44, w < h * 8 else { return [strip] }
        return image.pixels.withUnsafeBufferPointer { src in
            var bands: [CGRect] = [], start: Int?
            for y in 0...h {
                var isBlank = true
                if y < h {
                    let first = src.baseAddress! + ((y0 + y) * image.width + x0) * 4
                    for x in stride(from: 1, to: w, by: 1) where isBlank { let p = first + x * 4; if abs(Int(p[0]) - Int(first[0])) + abs(Int(p[1]) - Int(first[1])) + abs(Int(p[2]) - Int(first[2])) > 36 { isBlank = false } }
                }
                if !isBlank { if start == nil { start = y }; continue }
                guard let from = start else { continue }
                start = nil
                if y - from >= 12 { bands.append(CGRect(x: x0, y: y0 + max(0, from - 2), width: w, height: min(h, y + 2) - max(0, from - 2))) }
            }
            return bands.count > 1 ? bands : [strip]
        }
    }

    /// Bands of rows that hold strong colour but no text, no taller than an emoji would be.
    private static func colourfulRows(_ image: PixelImage, outside text: [CGRect]) -> [CGRect] {
        image.pixels.withUnsafeBufferPointer { src in
            var covered = [Bool](repeating: false, count: image.height), bands: [CGRect] = [], start: Int?
            for r in text { for y in max(0, Int(r.minY))..<min(image.height, max(0, Int(r.maxY)) + 1) { covered[y] = true } }
            for y in 0...image.height {
                var count = 0
                if y < image.height, !covered[y] {
                    var p = src.baseAddress! + y * image.width * 4
                    for _ in stride(from: 0, to: image.width, by: 2) { if isColourful(p) { count += 1 }; p += 8 }
                }
                if count >= 2 { if start == nil { start = y }; continue }
                guard let from = start else { continue }
                start = nil
                if (10...220).contains(y - from) { bands.append(CGRect(x: 0, y: max(0, from - 3), width: image.width, height: min(image.height, y + 3) - max(0, from - 3))) }
            }
            return bands
        }
    }

    /// Solid, roughly square stretches that look like a picture, between blank columns. Letters are thinner, even in coloured text.
    private static func spots(in image: PixelImage, _ strip: CGRect) -> [Spot] {
        let (x0, y0, w, h) = (Int(strip.minX), Int(strip.minY), Int(strip.width), Int(strip.height))
        guard (10...600).contains(h), w >= 8 else { return [] }
        return image.pixels.withUnsafeBufferPointer { src -> [Spot] in
            let row = image.width * 4, first = src.baseAddress! + y0 * row + x0 * 4
            // The paper and the ink are the two most common colours.
            var counts = [Int32](repeating: 0, count: 4096)
            for y in stride(from: 0, to: h, by: 3) { var p = first + y * row; for _ in stride(from: 0, to: w, by: 3) { counts[Int(p[0] >> 4) | Int(p[1] >> 4) << 4 | Int(p[2] >> 4) << 8] += 1; p += 12 } }
            func usual() -> SIMD3<Int32> {
                let k = counts.indices.max { counts[$0] < counts[$1] }!
                counts[k] = 0
                return SIMD3(Int32(k & 15), Int32(k >> 4 & 15), Int32(k >> 8)) &* 16 &+ 8
            }
            let rough = usual(), ink = usual()
            func off(_ p: UnsafePointer<UInt8>, _ c: SIMD3<Int32>) -> Int32 { abs(Int32(p[0]) - c.x) + abs(Int32(p[1]) - c.y) + abs(Int32(p[2]) - c.z) }
            /// Part of an even area that is neither paper nor ink. Letters have none: between the two they only have edges.
            func isShade(_ p: UnsafePointer<UInt8>) -> Bool {
                func step(_ q: UnsafePointer<UInt8>) -> Int32 { abs(Int32(p[0]) - Int32(q[0])) + abs(Int32(p[1]) - Int32(q[1])) + abs(Int32(p[2]) - Int32(q[2])) }
                return off(p, rough) > 60 && off(p, ink) > 60 && step(p + 4) < 24 && step(p + row) < 24
            }
            var colourful = 0, shades = 0
            for y in stride(from: 0, to: h - 1, by: 2) {
                var p = first + y * row
                for _ in stride(from: 0, to: w - 1, by: 2) { if isColourful(p) { colourful += 1 } else if isShade(p) { shades += 1 }; p += 8 }
            }
            // Most text has neither, and then there is nothing to do.
            let isAmongColour = colourful * 4 >= max(12, h * h / 12)
            guard isAmongColour || (colourful + shades) * 4 >= max(12, h * h / 40) else { return [] }
            var sum = SIMD3<Int>(), count = 0
            for y in stride(from: 0, to: h, by: 3) { var p = first + y * row; for _ in stride(from: 0, to: w, by: 3) {
                if p[0] >> 4 == rough.x >> 4, p[1] >> 4 == rough.y >> 4, p[2] >> 4 == rough.z >> 4 { sum &+= SIMD3(Int(p[0]), Int(p[1]), Int(p[2])); count += 1 }
                p += 12
            } }
            let paper = SIMD3((sum.x + count / 2) / count, (sum.y + count / 2) / count, (sum.z + count / 2) / count)
            return [36, 12, 4].flatMap { spots(in: image, src.baseAddress!, (x0, y0, w, h), contrast: $0, paper, isAmongColour, isShade) }
        }
    }

    private static func spots(in image: PixelImage, _ base: UnsafePointer<UInt8>, _ strip: (Int, Int, Int, Int), contrast: Int, _ paper: SIMD3<Int>, _ isAmongColour: Bool, _ isShade: (UnsafePointer<UInt8>) -> Bool) -> [Spot] {
            let (x0, y0, w, h) = strip
            func pixel(_ x: Int, _ y: Int) -> UnsafePointer<UInt8> { base + (y * image.width + x) * 4 }
            func isInk(_ x: Int, _ y: Int) -> Bool { let p = pixel(x, y); return abs(Int(p[0]) - paper.x) + abs(Int(p[1]) - paper.y) + abs(Int(p[2]) - paper.z) > contrast }
            var columns = [Bool](repeating: false, count: w)
            for y in y0..<(y0 + h) { for x in 0..<w where !columns[x] && isInk(x0 + x, y) { columns[x] = true } }
            var pieces: [Range<Int>] = [], start: Int?
            for x in 0...w {
                if x < w, columns[x] { if start == nil { start = x }; continue }
                if let from = start { pieces.append(from..<x); start = nil }
            }
            var result: [Spot] = []
            func consider(_ first: Int, _ last: Int) {
                let from = pieces[first].lowerBound, to = pieces[last].upperBound, width = to - from
                guard width >= 9, width <= h * 14 else { return }
                var inked = [Int](repeating: 0, count: h), coloured = inked
                for y in 0..<h { for k in from..<to where isInk(x0 + k, y0 + y) {
                    inked[y] += 1
                    let p = pixel(x0 + k, y0 + y)
                    if max(p[0], p[1], p[2]) - min(p[0], p[1], p[2]) > 50 || y0 + y + 1 < image.height && isShade(p) { coloured[y] += 1 }
                } }
                let before = CGFloat(first > 0 ? from - pieces[first - 1].upperBound : 999), after = CGFloat(last + 1 < pieces.count ? pieces[last + 1].lowerBound - to : 999)
                // The strip can hold more than one row of emoji, one above the other.
                var top: Int?
                for y in 0...h {
                    if y < h, inked[y] > 0 { if top == nil { top = y }; continue }
                    guard let start = top else { continue }
                    top = nil
                    let height = y - start, ink = inked[start..<y].reduce(0, +), colour = coloured[start..<y].reduce(0, +)
                    guard height >= 9, height * 10 >= h * 2, ink * 100 >= width * height * 12, colour * 100 >= ink * 2 else { continue }
                    // Emoji set side by side can touch.
                    let n = max(1, Int((Double(width) / Double(height)).rounded()))
                    guard first == last || n == 1 else { continue }
                    for k in 0..<n {
                        let step = CGFloat(width) / CGFloat(n)
                        result.append(Spot(rect: CGRect(x: CGFloat(x0 + from) + step * CGFloat(k), y: CGFloat(y0 + start), width: step, height: CGFloat(height)),
                                           paper: SIMD3<Float>(paper) / 255, before: k == 0 ? before : 0, after: k == n - 1 ? after : 0, isAmongColour: isAmongColour))
                    }
                }
            }
            for i in pieces.indices {
                consider(i, i)
                // White parts of a flag vanish on white paper and leave two or three pieces.
                for j in i + 1..<max(i + 1, min(i + 4, pieces.count)) where pieces[j].upperBound - pieces[i].lowerBound <= h * 3 / 2 { consider(i, j) }
            }
            return result
    }

    private func match(_ image: PixelImage, _ spot: Spot) -> Match? {
        let r = spot.rect, paper = spot.paper
        let seen = image.pixels.withUnsafeBufferPointer { Self.sample($0.baseAddress!, image.width, image.height, r) }
        let small = Self.shrink(seen), aspect = Float(r.width / r.height)
        let m = Self.coarse * Self.coarse, n = Self.side * Self.side
        // The font's picture laid over this paper, against what is on the screen.
        func distance(_ a: UnsafePointer<Float>, _ b: UnsafePointer<Float>, _ count: Int, _ limit: Float) -> Float {
            var sum: Float = 0
            for i in 0..<count {
                let p = a + i * 4, q = b + i * 4, clear = 1 - q[3]
                let d = SIMD3(p[0] - q[0] - clear * paper.x, p[1] - q[1] - clear * paper.y, p[2] - q[2] - clear * paper.z)
                sum += (d * d).sum()
                if sum > limit { return .infinity }
            }
            return (sum / Float(count * 3)).squareRoot()
        }
        var best: [(Int, Float)] = []
        rough.withUnsafeBufferPointer { all in
            small.withUnsafeBufferPointer { s in
                for i in texts.indices where abs(aspects[i] - aspect) < 0.22 { best.append((i, distance(s.baseAddress!, all.baseAddress! + i * m * 4, m, .infinity))) }
            }
        }
        best.sort { $0.1 < $1.1 }
        var mean = SIMD3<Float>(), spread: Float = 0
        for k in 0..<n { mean += SIMD3(seen[k * 4], seen[k * 4 + 1], seen[k * 4 + 2]) / Float(n) }
        for k in 0..<n { let off = SIMD3(seen[k * 4], seen[k * 4 + 1], seen[k * 4 + 2]) - mean; spread += (off * off).sum() }
        spread = (spread / Float(n * 3)).squareRoot()
        // The closest few, then each of them with the edges moved a little: on the screen they seldom fall on whole pixels.
        var close: [(Int, Float, CGRect)] = []
        fine.withUnsafeBufferPointer { all in
            var one = [Float](repeating: 0, count: n * 4)
            func load(_ i: Int) {
                vDSP_vfltu8(all.baseAddress! + i * n * 4, 1, &one, 1, vDSP_Length(n * 4))
                vDSP.multiply(1 / 255, one, result: &one)
            }
            for (i, _) in best.prefix(40) { load(i); close.append((i, distance(seen, one, n, .infinity), r)) }
            close.sort { $0.1 < $1.1 }
            guard let first = close.first?.1, first > 0.03, first < 0.24, first < 0.85 * spread else { return }
            let step = max(0.5, r.height / 60), sheet = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            close = close.prefix(while: { $0.1 < first * 1.8 }).prefix(6).map { i, d, _ in
                load(i)
                var (d, at) = (d, r)
                for _ in 0..<2 {
                    let before = d
                    for edge in 0..<4 { for by in [-2, -1, 1, 2] as [CGFloat] {
                        var to = at
                        switch edge {
                        case 0: to.origin.x += by * step; to.size.width -= by * step
                        case 1: to.size.width += by * step
                        case 2: to.origin.y += by * step; to.size.height -= by * step
                        default: to.size.height += by * step
                        }
                        guard sheet.contains(to), to.width >= 6, to.height >= 6 else { continue }
                        let e = distance(image.pixels.withUnsafeBufferPointer { Self.sample($0.baseAddress!, image.width, image.height, to) }, one, n, d * d * Float(n * 3))
                        if e < d { (d, at) = (e, to) }
                    } }
                    if d == before { break }
                }
                return (i, d, at)
            }.sorted { $0.1 < $1.1 }
        }
        let winner = close.first.map { ($0.0, $0.1) }
        guard let (i, d) = winner, d < 0.16 else { return nil }
        // How far it is off, measured against how much there is to see: letters and patches of a photo have little, and on them a
        // pale picture such as a cobweb is never far off. Measured on 1,246 real ones and 29,449 others, in 222 pictures without any.
        let off = d / max(spread, 1e-4), height = r.height
        if isPlain(i) {
            // Squares, dots and crosses are what windows are made of.
            guard height >= 15, off < 0.25, !colourless[i] || spot.isAmongColour && d < 0.06 else { return nil }
        } else if colourless[i] {
            guard height >= 15, off < (height < 24 ? 0.32 : 0.27) else { return nil }
        } else {
            guard off < (height < 14 ? 0.4 : height < 24 ? 0.43 : 0.46) else { return nil }
        }
        return Match(text: texts[i], rect: r, distance: d, before: spot.before, after: spot.after)
    }
    /// One flat colour in an outline.
    private func isPlain(_ i: Int) -> Bool {
        var count: Float = 0, sum = SIMD3<Float>(), squares = sum
        for k in stride(from: i * Self.perEmoji.fine, to: (i + 1) * Self.perEmoji.fine, by: 4) where fine[k + 3] > 235 {
            let c = SIMD3(Float(fine[k]), Float(fine[k + 1]), Float(fine[k + 2])) / 255
            count += 1; sum += c; squares += c * c
        }
        guard count > 0 else { return true }
        let mean = sum / count
        return (squares / count - mean * mean).max() < 0.004
    }
}

/// The emoji's pictures, small enough to compare, kept in a file. Drawn from this Mac's own font by a second, short-lived
/// Pluck, so that the memory macOS spends on drawing them goes when that one quits. Made again after a macOS update.
public enum EmojiTable {
    struct Contents: Codable {
        var texts: [String], aspects: [Float], colourless: [UInt8], fine: [UInt8], rough: [Float]

        /// Sizes that fit together, and texts that can only be emoji.
        var isSound: Bool {
            let n = texts.count, per = EmojiReader.perEmoji
            return n > 1000 && n < 20_000 && aspects.count == n && colourless.count == n && fine.count == n * per.fine && rough.count == n * per.rough
                && texts.allSatisfy { t in t.count <= 2 && t.unicodeScalars.count <= 12 && t.unicodeScalars.allSatisfy { !$0.isASCII || "0123456789#*".unicodeScalars.contains($0) } }
        }
    }

    /// Where the file is kept and which program makes it. Without them the pictures are drawn on the spot.
    nonisolated(unsafe) public static var folder: URL?
    nonisolated(unsafe) public static var maker: URL?
    private static let lock = NSLock()

    private static var file: URL? {
        var size = 0
        sysctlbyname("kern.osversion", nil, &size, nil, 0)
        var build = [CChar](repeating: 0, count: max(size, 1))
        sysctlbyname("kern.osversion", &build, &size, nil, 0)
        return folder?.appendingPathComponent("emoji-2-\(String(cString: build)).table")
    }

    /// Makes the file if this version of macOS has none yet.
    @discardableResult
    public static func makeIfMissing() -> Bool {
        lock.lock(); defer { lock.unlock() }
        guard let file, let maker, let folder else { return false }
        if FileManager.default.fileExists(atPath: file.path) { return true }
        for old in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where old.pathExtension == "table" { try? FileManager.default.removeItem(at: old) }
        let process = Process()
        process.executableURL = maker
        process.arguments = ["--draw-emoji", file.path]
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0 && FileManager.default.fileExists(atPath: file.path)
    }

    /// What the second Pluck does.
    public static func draw(to file: URL) -> Bool {
        let table = EmojiReader.shared.table(), encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard table.isSound, let data = try? encoder.encode(Packed(table)) else { return false }
        return (try? data.write(to: file, options: .atomic)) != nil
    }

    static func load() -> Contents? {
        guard makeIfMissing(), let file else { return nil }
        if let data = try? Data(contentsOf: file), let table = (try? PropertyListDecoder().decode(Packed.self, from: data))?.contents, table.isSound { return table }
        // Damaged: draw them here this once, and make a new file next time.
        try? FileManager.default.removeItem(at: file)
        return nil
    }

    /// Numbers as plain bytes, which load in a few milliseconds.
    private struct Packed: Codable {
        var texts: [String], aspects: Data, colourless: Data, fine: Data, rough: Data
        init(_ c: Contents) {
            texts = c.texts
            aspects = c.aspects.withUnsafeBytes { Data($0) }
            colourless = Data(c.colourless)
            fine = Data(c.fine)
            rough = c.rough.withUnsafeBytes { Data($0) }
        }
        var contents: Contents {
            func floats(_ d: Data) -> [Float] {
                var out = [Float](repeating: 0, count: d.count / 4)
                _ = out.withUnsafeMutableBytes { d.copyBytes(to: $0) }
                return out
            }
            return Contents(texts: texts, aspects: floats(aspects), colourless: [UInt8](colourless), fine: [UInt8](fine), rough: floats(rough))
        }
    }
}

extension PixelImage {
    /// Fills a rectangle with the colour around it.
    mutating func erase(_ r: CGRect) {
        let (x0, y0) = (max(0, Int(r.minX) - 1), max(0, Int(r.minY) - 1)), (x1, y1) = (min(width, Int(r.maxX.rounded(.up)) + 1), min(height, Int(r.maxY.rounded(.up)) + 1))
        guard x1 > x0, y1 > y0 else { return }
        for y in y0..<y1 {
            // The nearest pixel to the left outside the rectangle, or to the right at the edge of the picture.
            let from = (y * width + (x0 > 0 ? x0 - 1 : min(x1, width - 1))) * 4
            let c = (pixels[from], pixels[from + 1], pixels[from + 2])
            for x in x0..<x1 { let k = (y * width + x) * 4; pixels[k] = c.0; pixels[k + 1] = c.1; pixels[k + 2] = c.2 }
        }
    }
}
