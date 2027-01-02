import CoreGraphics
import Foundation

public struct TextLine {
    public var text: String
    public var confidence: Float
    /// In pixels of the source image, origin top left.
    public var bounds: CGRect
    /// Distance between characters when they sit on a fixed grid, as in code. Nil for ordinary text.
    public var pitch: CGFloat?
    /// The line cut at its wide gaps, when it has any: cells of a table that were found as one.
    public var parts: [(text: String, from: CGFloat, to: CGFloat)] = []
    public init(text: String, confidence: Float, bounds: CGRect, pitch: CGFloat? = nil) {
        self.text = text; self.confidence = confidence; self.bounds = bounds; self.pitch = pitch
    }
}

public final class Engine {
    private let detector: Detector
    private let recognizer: Recognizer
    private let workers: Int
    private let scripts: URL
    /// Loaded the first time a line needs them.
    private var readers: [String: Recognizer] = [:]
    public struct Timing { public var detect = 0.0, read = 0.0, boxes = 0 }
    public private(set) var timing = Timing()
    /// Overrides the detection scale. For measurement only.
    public var forcedScale: Float?
    public var readsEmoji = true

    public init(directory: URL) throws {
        // Performance cores only: a thread on an efficiency core makes every other thread wait for it.
        var cores: Int32 = 0, size = MemoryLayout<Int32>.size
        sysctlbyname("hw.perflevel0.physicalcpu", &cores, &size, nil, 0)
        workers = min(max(Int(cores), 2), 8)
        scripts = directory.deletingLastPathComponent().appendingPathComponent("scripts")
        detector = try Detector(path: directory.appendingPathComponent("det.onnx").path, threads: workers)
        recognizer = try Recognizer(path: directory.appendingPathComponent("rec.onnx").path,
                                    dictionary: directory.appendingPathComponent("dict.txt").path, workers: workers)
    }

    deinit { EmojiReader.shared.release() }

    /// `isCancelled` is asked before every line.
    public func read(_ image: CGImage, language: Language = .automatic, isCancelled: @escaping () -> Bool = { false }) throws -> Page {
        func settled() -> Settled? { PixelImage(image).map { Settled(image: $0) } }
        guard let page = settled() else { return Page([]) }
        return try read(consume page, language, isCancelled, again: settled)
    }

    /// Reads one area of a picture that shows a little more than that, so that a letter cut by the edge can be seen whole.
    /// `shift` is how far the page's own corner lies outside the area.
    public func read(_ image: CGImage, area: CGRect, language: Language = .automatic, isCancelled: @escaping () -> Bool = { false }) throws -> (page: Page, shift: CGPoint) {
        func settled() -> Settled? { PixelImage(image)?.settled(in: area) }
        guard let page = settled() else { return (Page([]), .zero) }
        let shift = page.shift
        return (try read(consume page, language, isCancelled, again: settled), shift)
    }

    /// What is left to read of an area once its edges are settled. For measurement only.
    public static func settledPicture(_ image: CGImage, area: CGRect) -> (picture: CGImage, cuts: String)? {
        guard let s = PixelImage(image)?.settled(in: area) else { return nil }
        var pixels = s.image.pixels
        let context = pixels.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: s.image.width, height: s.image.height, bitsPerComponent: 8, bytesPerRow: s.image.rowBytes, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                              bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)?.makeImage() }
        return context.map { ($0, s.cut.map { "\($0.isLeft ? "left" : "right") \(Int($0.share * 100))% beyond \(Int($0.beyond))" }.joined(separator: ", ")) }
    }

    /// A page is 22 MB, and each copy of it stands beside what the models need. So the picture is let go as soon as it has its margin, and
    /// `again` makes it anew for a page that turns out to be upside down. It is nil for one that was turned already.
    private func read(_ page: consuming Settled, _ language: Language, _ isCancelled: @escaping () -> Bool, again: (() -> Settled?)?) throws -> Page {
        // Text that touches the edge of a tight selection is easily missed, so give it a margin to stand on.
        let size = CGSize(width: page.image.width, height: page.image.height)
        var pixels = page.image.padded(by: Self.margin)
        page.image = PixelImage(width: 0, height: 0)
        let settled = page
        recognizer.isCancelled = isCancelled
        readers.values.forEach { $0.isCancelled = isCancelled }
        defer {
            recognizer.isCancelled = { false }
            readers.values.forEach { $0.isCancelled = { false } }
        }
        let t0 = CFAbsoluteTimeGetCurrent()
        let boxes = try detector.detect(pixels, scale: forcedScale ?? Self.detectionScale(pixels))
        let t1 = CFAbsoluteTimeGetCurrent()
        if isCancelled() { throw CancellationError() }
        // Emoji are read by their picture and taken out, or the letters next to them suffer.
        let emoji = readsEmoji ? EmojiReader.shared.find(in: pixels, near: boxes) : []
        for e in emoji { pixels.erase(e.rect) }
        var readings = try read(boxes, in: pixels, language)
        if let again, try isUpsideDown(pixels, boxes, readings, language), let round = again()?.image.turnedRound {
            var turned = try read(Settled(image: round), language, isCancelled, again: nil)
            turned.turnedIn = size
            return turned
        }
        for (i, box) in boxes.enumerated() where box.angle == 0 { settled.dropCutMarks(from: &readings[i], at: box.bounds.offsetBy(dx: -CGFloat(Self.margin), dy: -CGFloat(Self.margin))) }
        var loose: [TextLine] = []
        for e in emoji.sorted(by: { abs($0.rect.midY - $1.rect.midY) < $0.rect.height / 2 ? $0.rect.minX < $1.rect.minX : $0.rect.midY < $1.rect.midY }) {
            let point = CGPoint(x: e.rect.midX, y: e.rect.midY)
            if let i = boxes.firstIndex(where: { EmojiReader.isRow($0) && $0.bounds.contains(point) && CGFloat($0.height) < e.rect.height * 2 }) {
                let box = boxes[i], unit = 48 / box.height, left = box.center.x - max(box.width, box.height * 1.25) / 2
                readings[i].insert(e.text, at: Int((Float(point.x) - left) * unit), spaceBefore: Float(e.before) > box.height * 0.15, spaceAfter: Float(e.after) > box.height * 0.15)
                readings[i].confidence = max(readings[i].confidence, 0.9)
            } else {
let place = e.rect.offsetBy(dx: -CGFloat(Self.margin), dy: -CGFloat(Self.margin))
                // Emoji in a row of their own make one line.
                if let k = loose.indices.last, abs(loose[k].bounds.midY - place.midY) < place.height * 0.5, place.minX - loose[k].bounds.maxX < place.height * 1.2 {
                    loose[k].text += (e.before > place.height * 0.15 ? " " : "") + e.text
                    loose[k].bounds = loose[k].bounds.union(place)
                } else {
                    loose.append(TextLine(text: e.text, confidence: 1, bounds: place))
                }
            }
        }
        // Only now, or an emoji in an Arabic line would be put in from the wrong end.
        readings = readings.map(Self.inSpokenOrder)
        timing = Timing(detect: t1 - t0, read: CFAbsoluteTimeGetCurrent() - t1, boxes: boxes.count)
        let lines = zip(boxes, readings).compactMap { box, reading -> TextLine? in
            let text = Cleanup.normalise(reading.text)
            guard !text.isEmpty, reading.confidence >= minimumConfidence else { return nil }
            var line = TextLine(text: text, confidence: reading.confidence, bounds: box.bounds.offsetBy(dx: -CGFloat(Self.margin), dy: -CGFloat(Self.margin)),
                                pitch: reading.pitch.map { CGFloat($0 * box.height) })
            line.parts = Self.parts(of: reading, in: box, line.bounds)
            return line
        }
        // Dots confuse the reader, so an unsure page may be a picture made of them.
        if lines.filter({ $0.confidence < 0.8 }).count * 3 >= lines.count, let art = DotArt.read(pixels) {
            let height = art.bounds.height / CGFloat(art.rows.count), place = art.bounds.offsetBy(dx: -CGFloat(Self.margin), dy: -CGFloat(Self.margin))
            let drawn = art.rows.enumerated().map { TextLine(text: $1, confidence: 1, bounds: CGRect(x: place.minX, y: place.minY + height * CGFloat($0), width: place.width, height: height * 0.9)) }
            return Page(drawing: drawn, around: (lines + loose).filter { !$0.bounds.intersects(place.insetBy(dx: height / 2, dy: height / 2)) })
        }
        return Page(Self.withoutIcons(Self.withoutSlivers(lines + loose, height: size.height)))
    }

    /// Upside-down text comes out as unsure nonsense. Then the longest lines are read the other way round too, and win only by far.
    private func isUpsideDown(_ pixels: PixelImage, _ boxes: [TextBox], _ readings: [Reading], _ language: Language) throws -> Bool {
        let lines = boxes.indices.filter { boxes[$0].angle == 0 && boxes[$0].width > boxes[$0].height * 1.5 }
        func sureness(_ list: [(TextBox, Reading)]) -> Float { list.reduce(0) { $0 + $1.0.width * $1.1.confidence } / max(1, list.reduce(0) { $0 + $1.0.width }) }
        guard !lines.isEmpty, sureness(lines.map { (boxes[$0], readings[$0]) }) < 0.88 else { return false }
        let longest = Array(lines.sorted { boxes[$0].width > boxes[$1].width }.prefix(3)), round = pixels.turnedRound
        let turned = longest.map { i in var b = boxes[i]; b.center = SIMD2(Float(pixels.width), Float(pixels.height)) - b.center; return b }
        let other = try read(turned, in: round, language)
        let sure = sureness(Array(zip(turned, other)))
        return sure > 0.88 && sure > sureness(longest.map { (boxes[$0], readings[$0]) }) + 0.12 && other.reduce(0) { $0 + $1.characters.count } > 2
    }

    /// Every line found, cut out the way the reading model gets it. For training only.
    public func crops(_ image: CGImage) throws -> [(bounds: CGRect, width: Int, bytes: [UInt8])] {
        guard let pixels = PixelImage(image)?.padded(by: Self.margin) else { return [] }
        return try detector.detect(pixels, scale: Self.detectionScale(pixels)).map { box in
            let p = recognizer.planes(box, in: pixels)
            return (box.bounds.offsetBy(dx: -CGFloat(Self.margin), dy: -CGFloat(Self.margin)), p.width, p.bytes)
        }
    }

    private func read(_ boxes: [TextBox], in pixels: PixelImage, _ language: Language) throws -> [Reading] {
        if case .script(let script) = language, let reader = try reader(script.model) {
            // The chosen model reads English too, but the main one is better at it, code above all.
            var readings = try reader.read(boxes, in: pixels)
            let others = readings.indices.filter { !Script.appears(script.model, in: readings[$0].text) }
            for (i, reading) in zip(others, try recognizer.read(others.map { boxes[$0] }, in: pixels)) where reading.confidence >= readings[i].confidence { readings[i] = reading }
            return readings
        }
        var readings = try recognizer.read(boxes, in: pixels)
        guard language == .automatic else { return readings }
        var foreign = Dictionary(grouping: readings.indices.filter { readings[$0].model != nil }, by: { readings[$0].model! })
        let others = readings.indices.filter { ![nil, Script.indic].contains(readings[$0].model) }
        var strange = Set<Int>()
        // Short lines say little about their script. Where the main model is unsure, try the one the rest of the page is in.
        if let (usual, _) = foreign.max(by: { $0.value.count < $1.value.count }) {
            foreign[usual]! += readings.indices.filter { readings[$0].model == nil && readings[$0].confidence < 0.93 && !readings[$0].characters.isEmpty }
        }
        for (model, lines) in foreign {
            guard let reader = try reader(model) else { continue }
            for (i, reading) in zip(lines, try reader.read(lines.map { boxes[$0] }, in: pixels)) {
                // This one is poor at English words in a line, which the main model has right. So only its own letters say how sure it is.
                // Handwriting can look like Hebrew, and Gujarati like Georgian: it is sure of less than half of those.
                if model == Script.myna {
                    guard reading.sureness(of: { Script.appears(model, in: $0) }) > 0.8 else { strange.insert(i); continue }
                } else if !Script.appears(model, in: reading.text) || reading.confidence <= min(readings[i].confidence, 0.9) { continue }
                readings[i] = (model == Script.myna ? reading.hyphenated(like: readings[i]) : reading).borrowing(from: readings[i]) { Script.appears(model, in: $0) }
            }
        }
        // The main model never learned some scripts of India and takes them for Georgian or Thai. Their own reader knows better.
        let unsure = others.filter { strange.contains($0) || readings[$0].confidence < 0.9 }
        if !unsure.isEmpty, let reader = try reader(Script.indic) {
            for (i, reading) in zip(unsure, try reader.read(unsure.map { boxes[$0] }, in: pixels))
            where Script.appears(Script.indic, in: reading.text) && reading.confidence > 0.9 && (strange.contains(i) || reading.confidence > readings[i].confidence + 0.1) {
                readings[i] = reading.borrowing(from: readings[i]) { Script.appears(Script.indic, in: $0) }
            }
        }
        return readings
    }

    private static func parts(of r: Reading, in box: TextBox, _ bounds: CGRect) -> [(text: String, from: CGFloat, to: CGFloat)] {
        // An emoji or a borrowed word shifts the characters against their gaps, and Arabic and Hebrew are no longer in the order they were drawn.
        guard box.angle == 0, r.gaps.count == r.characters.count, r.gaps.contains(where: { $0 >= Reading.wideGap }), !Bidi.appears(in: r.text) else { return [] }
        let left = box.center.x - max(box.width, box.height * 1.25) / 2 - Float(margin)
        func x(_ v: Float) -> CGFloat { CGFloat(left + v * box.height / 48) }
        var result: [(text: String, from: CGFloat, to: CGFloat)] = [], start = 0, from = bounds.minX
        for k in r.characters.indices.dropLast() where k > start && r.characters[k] == " " && r.gaps[k] >= Reading.wideGap {
            let middle = Float(r.centers[k - 1] + r.centers[k + 1]) / 2, half = Float(r.gaps[k]) / 2
            result.append((Cleanup.normalise(r.characters[start..<k].joined()), from, x(middle - half)))
            (start, from) = (k + 1, x(middle + half))
        }
        return result.isEmpty ? [] : result + [(Cleanup.normalise(r.characters[start...].joined()), from, bounds.maxX)]
    }

    private static func inSpokenOrder(_ reading: Reading) -> Reading {
        var r = reading
        r.characters = Bidi.spokenOrder(r.characters)
        return r
    }

    private func reader(_ model: String) throws -> Recognizer? {
        if let reader = readers[model] { return reader }
        let folder = scripts.appendingPathComponent(model)
        guard FileManager.default.fileExists(atPath: folder.path) else { return nil }
        let reader = try Recognizer(path: folder.appendingPathComponent("rec.onnx").path, dictionary: folder.appendingPathComponent("dict.txt").path, workers: workers,
                                    room: model == Script.myna ? Self.room : nil)
        readers[model] = reader
        return reader
    }

    /// Small pictures, such as toolbar icons, look like Chinese characters to the reader. One or two of those, unsure
    /// and alone among text in another script, are icons.
    static func withoutIcons(_ lines: [TextLine]) -> [TextLine] {
        func isHan(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x2E80...0x9FFF).contains($0.value) || (0xF900...0xFAFF).contains($0.value) } }
        let suspects = lines.map { $0.text.count <= 3 && $0.confidence < 0.95 && $0.text.allSatisfy { isHan($0) || $0.isWhitespace || $0.isPunctuation } }
        let others = zip(lines, suspects).filter { !$1 }.map(\.0)
        guard !others.isEmpty, !others.contains(where: { $0.text.contains(where: isHan) }) else { return lines }
        return zip(lines, suspects).filter { line, suspect in !suspect || !line.text.contains(where: isHan) }.map(\.0)
    }

    private static let margin = 16
    /// What the reader of Hebrew and Georgian wants to see around a line, measured on 458 pictures.
    private static let room: (above: Float, below: Float, beside: Float) = (0.25, 0.3, 0.2)

    /// A loose selection often clips the tops or tails of the lines next to it. Those read as nonsense, so drop them.
    static func withoutSlivers(_ lines: [TextLine], height: CGFloat) -> [TextLine] {
        let whole = lines.filter { $0.bounds.minY > 0 && $0.bounds.maxY < height }
        guard !whole.isEmpty else { return lines }
        let usual = Page.median(whole.map(\.bounds.height))
        return lines.filter { line in
            let b = line.bounds
            if b.minY > 0, b.maxY < height { return true }
            let visible = min(b.maxY, height) - max(b.minY, 0)
            return visible > usual * 0.72 || line.confidence > 0.93
        }
    }

    /// Finding text needs far less detail than reading it, so big captures are searched at reduced size.
    private static func detectionScale(_ image: PixelImage) -> Float {
        let area = Float(image.width * image.height)
        return min(1, max(0.5, (1_500_000 / area).squareRoot()))
    }

    /// Icons and photographs produce unsure readings. Below this they are noise, not text.
    private let minimumConfidence: Float = 0.4
}
