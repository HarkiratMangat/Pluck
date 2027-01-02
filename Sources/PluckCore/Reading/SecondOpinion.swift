import CoreGraphics
import Foundation

/// A line as another reader saw it. Some readers tell where it lies, in the pixels of the page, and others only what it says.
public struct Sighting: Sendable {
    public var text: String
    public var confidence: Float
    public var bounds: CGRect?
    public init(_ text: String, confidence: Float = 1, bounds: CGRect? = nil) { self.text = text; self.confidence = confidence; self.bounds = bounds }
}

/// Pluck's own model reads what is on a screen better than anything macOS has. macOS reads handwriting, photos and Arabic
/// better. So its word counts only where Pluck's own model was in doubt, or saw nothing.
/// The limits come from 470 pictures: docs/comparison.md, "Together with macOS".
extension Page {
    enum Doubt {
        static let line: Float = 0.9       // below it, a line goes to the other reader if it saw one there
        static let nothing: Float = 0.7    // below it, a line that the other reader didn't see is taken for no text at all
        static let theirs: Float = 0.5     // what the other reader has to reach for a line that only it saw
    }

    /// Whether a second reader could make this page better. False for ordinary text, which then costs no time.
    public var isDoubtful: Bool {
        guard turnedIn == nil else { return false }
        guard !isDrawing else { return false }
        return lines.isEmpty || Self.isArabic(whole) || share(below: Doubt.line) > 0.5
    }

    /// Whether this is something for the extra reader: handwriting, or Persian in doubt.
    /// A sign is read with doubt too, but has a word or two to a line, and there the extra reader makes things up.
    /// `limit` is what the model reaches on ordinary text: on handwriting, more than half stays below it.
    public func wantsExtraReader(below limit: Float) -> Bool {
        guard turnedIn == nil else { return false }
        guard !isDrawing, !lines.isEmpty else { return false }
        // macOS reads Arabic as well, and at once.
        guard !Self.isArabic(whole), share(below: limit) > 0.5 else { return false }
        return Double(whole.split(whereSeparator: \.isWhitespace).count) >= 2.5 * Double(lines.count)
    }

    /// The page as the extra reader read it. Nil when that can't be right.
    public func replaced(by text: String) -> Page? {
        var seen: [Sighting] = [], y: CGFloat = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            // It writes headings the way Markdown does.
            let words = line.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"^#{1,6} "#, with: "", options: .regularExpression)
            if !words.isEmpty { seen.append(Sighting(words, bounds: CGRect(x: 0, y: y, width: CGFloat(words.count) * 10, height: 20))) }
            y += 30
        }
        let length = seen.reduce(0) { $0 + $1.text.count }
        guard length > 0, length <= 3 * whole.count + 20 else { return nil }
        return Page(Self.placed(seen))
    }

    private var whole: String { lines.map(\.text).joined(separator: "\n") }

    /// How much of the text was read with less confidence than this.
    private func share(below limit: Float) -> Double {
        let all = lines.reduce(0) { $0 + $1.text.count }
        return all == 0 ? 1 : Double(lines.reduce(0) { $0 + ($1.confidence < limit ? $1.text.count : 0) }) / Double(all)
    }

    public func joined(with seen: [Sighting]) -> Page {
        guard let size = turnedIn else { return joined(upright: seen) }
        // macOS tells where a line lies on the picture as it is, and this page lies as if it had been turned.
        var page = joined(upright: seen.map { s in Sighting(s.text, confidence: s.confidence, bounds: s.bounds.map { CGRect(x: size.width - $0.maxX, y: size.height - $0.maxY, width: $0.width, height: $0.height) }) })
        page.turnedIn = size
        return page
    }

    private func joined(upright seen: [Sighting]) -> Page {
        let seen = seen.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !isDrawing, !seen.isEmpty else { return self }
        let theirs = seen.map(\.text).joined(separator: "\n")
        if lines.isEmpty || (Self.isArabic(whole) && Self.isArabic(theirs)) { return Page(Self.placed(seen)) }
        // The other scripts are read as well or better here, Greek and Persian by far.
        guard Self.isLatin(whole), Self.isLatin(theirs) else { return self }
        return seen.allSatisfy { $0.bounds != nil } ? joined(byPlace: seen) : joined(byText: seen)
    }

    // MARK: With places

    private func joined(byPlace seen: [Sighting]) -> Page {
        // Whatever covers the same spot belongs together: two pieces of a line here can be one there.
        var group = Array(0..<lines.count + seen.count)
        func root(_ i: Int) -> Int { var i = i; while group[i] != i { i = group[i] }; return i }
        for (i, line) in lines.enumerated() {
            for (j, other) in seen.enumerated() where Self.overlap(line.bounds, other.bounds!) > 0.5 { group[root(i)] = root(lines.count + j) }
        }
        var ours: [Int: [TextLine]] = [:], theirs: [Int: [Sighting]] = [:]
        for (i, line) in lines.enumerated() { ours[root(i), default: []].append(line) }
        for (j, other) in seen.enumerated() { theirs[root(lines.count + j), default: []].append(other) }
        var result: [TextLine] = []
        for key in Set(group.indices.map(root)).sorted() {
            switch (ours[key], theirs[key]) {
            case let (mine?, other?):
                let doubt = Page(mine).share(below: Doubt.line) > 0.5
                // Said with little confidence, theirs is no help. Nor is it for ⌘ and ⇧, which only Pluck's model knows.
                let isBetter = other.contains { $0.confidence >= Doubt.theirs } && Self.symbols(mine.map(\.text)).isSubset(of: Self.symbols(other.map(\.text)))
                result += doubt && isBetter ? Self.placed(other) : mine
            case let (mine?, nil): result += mine.filter { $0.confidence >= Doubt.nothing }
            case let (nil, other?): result += Self.placed(other.filter { $0.confidence >= Doubt.theirs && Self.plain($0.text).count >= 2 })
            default: break
            }
        }
        return Page(result)
    }

    /// 1 when the smaller of the two lies within the other.
    private static func overlap(_ a: CGRect, _ b: CGRect) -> CGFloat {
        let both = a.intersection(b)
        guard !both.isNull, both.width > 0, both.height > 0 else { return 0 }
        return both.width / min(a.width, b.width) * both.height / min(a.height, b.height)
    }

    // MARK: Without places

    /// The page of whoever read it better, and under it the lines that only the other one saw.
    private func joined(byText seen: [Sighting]) -> Page {
        func missing(_ text: String, in parts: Set<String>) -> Bool {
            let own = Self.parts(of: text)
            return own.count >= 1 && Self.isLatin(text) && Double(own.intersection(parts).count) < 0.5 * Double(own.count)
        }
        if share(below: Doubt.line) > 0.5 {
            let known = Self.parts(of: seen.map(\.text).joined(separator: " "))
            return Page(Self.placed(seen)).followed(by: lines.filter { $0.confidence >= Doubt.line && missing($0.text, in: known) })
        }
        let known = Self.parts(of: whole)
        return followed(by: Self.placed(seen.filter { missing($0.text, in: known) }))
    }

    private func followed(by more: [TextLine]) -> Page { more.isEmpty ? self : Page(joining: [self, Page(more)]) }

    /// Groups of three letters, enough to find a line again that was read a little differently.
    private static func parts(of text: String) -> Set<String> {
        let all = Array(plain(text))
        return all.count < 3 ? [] : Set((0...all.count - 3).map { String(all[$0..<$0 + 3]) })
    }

    // MARK: Text

    /// Lines without a place are put one under the other, as they came.
    private static func placed(_ seen: [Sighting]) -> [TextLine] {
        seen.enumerated().map { i, s in
            TextLine(text: s.text, confidence: s.confidence, bounds: s.bounds ?? CGRect(x: 0, y: CGFloat(i) * 30, width: CGFloat(s.text.count) * 10, height: 20))
        }
    }

    private static func plain(_ text: String) -> String {
        String(text.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).unicodeScalars.filter { ("a"..."z").contains($0) || ("0"..."9").contains($0) }.map(Character.init))
    }

    private static func symbols(_ lines: [String]) -> Set<Unicode.Scalar> {
        Set(lines.joined().unicodeScalars.filter { !$0.isASCII && [.otherSymbol, .mathSymbol].contains($0.properties.generalCategory) })
    }

    private static func isLatin(_ text: String) -> Bool { plain(text).count * 2 > text.filter { !$0.isWhitespace }.count }

    /// Persian and Urdu use the same script, and there macOS is the worse reader. Their extra letters give them away.
    private static func isArabic(_ text: String) -> Bool {
        let letters = text.unicodeScalars.filter { !$0.properties.isWhitespace }
        return letters.filter { (0x600...0x6FF).contains($0.value) }.count * 2 > letters.count && !letters.contains { "پچژگکیٹڈڑںے".unicodeScalars.contains($0) }
    }
}
