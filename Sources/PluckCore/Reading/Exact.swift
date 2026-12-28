import CoreGraphics
import Foundation

/// Many apps can say what they show. Their words are never taken as they come: they may be scrolled away, covered or
/// cut short. They only settle what a line that was read off the picture says exactly.
public struct SharedText: Sendable {
    public var text: String
    /// Where the app says it is, in the pixels of the page. Generous is fine.
    public var bounds: CGRect
    public init(_ text: String, _ bounds: CGRect) { self.text = text; self.bounds = bounds }
}

public extension Page {
    /// The same page, each line in the app's own letters where the app has a line that is almost the same.
    func settled(by shared: [SharedText]) -> Page {
        guard !shared.isEmpty, !isDrawing else { return self }
        let sources = shared.map { (Exact.Source($0.text), $0.bounds) }.filter { !$0.0.keys.isEmpty }
        var page = Page(lines.map { line in
            var near = sources.filter { $0.1.insetBy(dx: -8, dy: -8).intersects(line.bounds) }
            // Labels side by side may have been found as one line.
            let row = near.filter { min($0.1.maxY, line.bounds.maxY) - max($0.1.minY, line.bounds.minY) > line.bounds.height / 2 && $0.1.height < line.bounds.height * 2.5 }.sorted { $0.1.minX < $1.1.minX }
            if row.count > 1 { near.append((Exact.Source(joining: row, height: line.bounds.height), line.bounds)) }
            func settle(_ text: String) -> String? { Exact.settle(text, by: near.map(\.0), isUnsure: line.confidence < 0.9) }
            var better = line
            if line.parts.isEmpty {
                guard let text = settle(line.text) else { return line }
                better.text = text
            } else {
                // A row of a table: each cell is a text of its own.
                better.parts = line.parts.map { (settle($0.text) ?? $0.text, $0.from, $0.to) }
                better.text = better.parts.map(\.text).joined(separator: " ")
            }
            return better
        })
        page.unreadable = unreadable
        return page
    }
}

enum Exact {
    /// An app's words, with what nobody sees taken out and every kind of space made one.
    struct Source {
        var characters: [Character] = [], keys: [Int] = []
        /// Where one piece touches the next.
        var seams: Set<Int> = []
        init(_ text: String) {
            for c in text {
                if c.isWhitespace { if let last = characters.last, last != " " { characters.append(" ") }; continue }
                if let plain = Self.visible(c) { characters.append(plain) }
            }
            keys = characters.map(Exact.key)
        }
        /// Pieces that touch are one text, such as words around a link. Labels with room between them are not.
        init(joining pieces: [(source: Source, bounds: CGRect)], height: CGFloat) {
            for (i, piece) in pieces.enumerated() {
                if i > 0, piece.bounds.minX - pieces[i - 1].bounds.maxX > height * 0.15, characters.last != " " { characters.append(" ") }
                if i > 0 { seams.insert(characters.count) }
                characters += characters.last == " " ? Array(piece.source.characters.drop { $0 == " " }) : piece.source.characters
            }
            keys = characters.map(Exact.key)
        }
        /// The character with nothing in it that can't be seen: hidden marks could carry words of their own onto the clipboard.
        private static func visible(_ c: Character) -> Character? {
            let all = c.unicodeScalars
            if all.count == 1, let one = all.first, one.isASCII { return one.value >= 0x20 && one.value != 0x7F ? c : nil }
            // Emoji are held together by such marks, and so are letters in the scripts of India and Arabia. After any other letter they mean nothing.
            let first = all.first!, joins = !first.isASCII && (first.properties.isEmoji || (0x0600...0x0DFF).contains(first.value))
            let seen = all.filter { s in
                if joins, [0x200C, 0x200D, 0xFE0E, 0xFE0F].contains(s.value) { return true }
                if s.properties.isDefaultIgnorableCodePoint { return false }
                return ![.format, .control, .privateUse, .unassigned, .surrogate, .lineSeparator, .paragraphSeparator].contains(s.properties.generalCategory)
            }
            // No letter is made of this many parts. The largest family of emoji has eleven.
            guard let start = seen.first, !start.properties.isGraphemeExtend, start.value != 0xFFFC, start.value != 0xFFFD, seen.count <= 11 else { return nil }
            return Character(String(String.UnicodeScalarView(seen)))
        }
    }

    /// The same for characters that are drawn much the same: a letter, its capital and its accents, 0 and O, 1 and l, all
    /// kinds of quotes and of dashes. Lines are compared by it, so that only real differences count as slips.
    private static func key(_ c: Character) -> Int {
        if let a = c.asciiValue { return Int(plain[Int(a)]) }
        if let k = drawnAs[c] { return k }
        let small = bare(c).unicodeScalars
        guard small.count == 1, let one = small.first else { return bare(c).hashValue }
        return one.isASCII ? Int(plain[Int(one.value)]) : Int(one.value)
    }
    private static let plain: [UInt8] = (0..<128).map { a in
        switch Character(Unicode.Scalar(UInt8(a))) {
        case "0", "O", "o", "Q": UInt8(ascii: "o")
        case "1", "l", "L", "I", "i", "|": UInt8(ascii: "l")
        case "`": UInt8(ascii: "'")
        default: UInt8(a >= 65 && a <= 90 ? a + 32 : a)
        }
    }
    private static let drawnAs: [Character: Int] = {
        var result: [Character: Int] = [:]
        for (group, sign) in [("’‘´ʼ′", "'"), ("“”„″", "\""), ("–—−‐‑", "-"), ("·•∙", "."), ("×✕", "x")] as [(String, Character)] { for c in group { result[c] = Int(sign.asciiValue!) } }
        return result
    }()
    private static func isSameLetter(_ a: Character, _ b: Character) -> Bool { a == b || a.lowercased() == b.lowercased() }

    /// Nil when no source has the line.
    static func settle(_ read: String, by sources: [Source], isUnsure: Bool = false) -> String? {
        let line = Array(read), keys = line.map(key)
        guard line.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        if line.count < 8 { return short(line, keys, by: sources, isUnsure) }
        // One slip in seven letters.
        let most = line.count / 7
        // Nearly every line has no slip or one, and looking for few is much quicker than looking for many.
        for limit in [0, 1, 3].filter({ $0 < most }) + [most] {
            var best: (cost: Int, text: [Character])?
            for source in sources {
                guard let found = closest(line, keys, in: source, most: best.map { $0.cost - 1 } ?? limit, isUnsure) else { continue }
                best = found
                if found.cost == 0 { break }
            }
            if let best { return String(best.text) }
        }
        return nil
    }

    /// Few letters turn up inside other words by chance: 10 looks like the "io" of "Notification". So they have to be words
    /// of their own there, and a number has to be all that the app says.
    private static func short(_ line: [Character], _ keys: [Int], by sources: [Source], _ isUnsure: Bool) -> String? {
        let n = line.count, isNumber = line.allSatisfy(\.isNumber)
        var best: (cost: Int, text: [Character])?
        for source in sources where source.keys.count >= n && (!isNumber || source.keys.count == n) {
            let c = source.characters
            func isEdge(_ j: Int) -> Bool { j == 0 || j == c.count || !isWord(c[j - 1]) || !isWord(c[j]) }
            for j in 0...(c.count - n) where isEdge(j) && isEdge(j + n) {
                let slips = (0..<n).count { keys[$0] != source.keys[j + $0] }
                // The very same words end the search: nothing is to be put right.
                if slips == 0, c[j..<(j + n)].elementsEqual(line) { return String(line) }
                guard slips <= min(n >= 4 ? 1 : 0, best.map { $0.cost - 1 } ?? 1) else { continue }
                if let found = align(line, keys, source, j..<(j + n), most: slips, isUnsure) { best = found }
            }
        }
        return best.map { String($0.text) }
    }
    private static func isWord(_ c: Character) -> Bool { c.isLetter || c.isNumber }

    /// With at most `most` slips, one of `most` + 1 pieces of the line has none. Only where one turns up is it worth looking closer.
    private static func closest(_ line: [Character], _ keys: [Int], in source: Source, most: Int, _ isUnsure: Bool) -> (cost: Int, text: [Character])? {
        let n = keys.count, m = source.keys.count
        guard most >= 0, n > most, m + most >= n else { return nil }
        var starts = Set<Int>()
        for k in 0...most {
            let from = n * k / (most + 1), to = n * (k + 1) / (most + 1), length = to - from
            guard length > 0, m >= length else { continue }
            source.keys.withUnsafeBufferPointer { s in
                keys.withUnsafeBufferPointer { l in
                    for j in 0...(m - length) where s[j] == l[from] {
                        var i = 1
                        while i < length, s[j + i] == l[from + i] { i += 1 }
                        // Places next to each other are looked at together.
                        if i == length { starts.insert(max(0, j - from) / 16 * 16) }
                    }
                }
            }
            // A piece that is everywhere, such as a run of dots, says nothing.
            if starts.count > 200 { return nil }
        }
        var best: (cost: Int, text: [Character])?
        for start in starts.sorted() {
            let window = max(0, start - most)..<min(m, start + 16 + n + most)
            if let found = align(line, keys, source, window, most: best.map { $0.cost - 1 } ?? most, isUnsure) { best = found }
        }
        return best
    }

    /// The stretch of the window closest to the line, and the line written with its letters.
    private static func align(_ line: [Character], _ keys: [Int], _ source: Source, _ window: Range<Int>, most: Int, _ isUnsure: Bool) -> (cost: Int, text: [Character])? {
        guard most >= 0 else { return nil }
        let n = keys.count, m = window.count, wide = m + 1
        // Row by row over the line; the match may start and end anywhere in the window.
        var cost = [Int32](repeating: 0, count: (n + 1) * wide)
        func differs(_ i: Int, _ j: Int) -> Int32 { keys[i - 1] == source.keys[window.lowerBound + j - 1] ? 0 : 1 }
        for i in 1...n {
            cost[i * wide] = Int32(i)
            var lowest = Int32(i)
            for j in 1...m {
                let c = min(cost[(i - 1) * wide + j - 1] + differs(i, j), cost[(i - 1) * wide + j] + 1, cost[i * wide + j - 1] + 1)
                cost[i * wide + j] = c
                lowest = min(lowest, c)
            }
            if lowest > most { return nil }
        }
        guard let end = (0...m).min(by: { cost[n * wide + $0] < cost[n * wide + $1] }), cost[n * wide + end] <= most else { return nil }
        var out: [Character] = [], i = n, j = end
        // A page may show "SEND" for "Send". Then its own capitals count, all through the line.
        var restyled = false, asRead: [Character] = []
        while i > 0 {
            let here = cost[i * wide + j]
            if j > 0, here == cost[(i - 1) * wide + j - 1] + differs(i, j) {
                let a = line[i - 1], b = source.characters[window.lowerBound + j - 1], c = choose(a, b, isLast: i == n, isUnsure)
                let isCase = isSameLetter(a, b)
                if a != b, isCase, !lookAlike.contains(a) { restyled = true }
                out.append(c); asRead.append(isCase ? a : c); i -= 1; j -= 1
            } else if j > 0, here == cost[i * wide + j - 1] + 1 {
                // A letter that was not seen comes in only where the reading was poor, and a figure never.
                let b = source.characters[window.lowerBound + j - 1]
                if !b.isNumber, isUnsure || !b.isLetter { out.append(b); asRead.append(b) }
                j -= 1
            } else {
                // Seen, but not mentioned: an emoji drawn beside the words, the dot of a list, or a figure that is new. Only a poor reading invents letters.
                let c = line[i - 1], at = window.lowerBound + j
                // Browsers leave out the space beside a link, so between two pieces the eye is right.
                let isGap = c == " " && source.seams.contains(at) && at < source.characters.count && isWord(source.characters[at - 1]) && isWord(source.characters[at])
                if isGap || !(c == " " || (c.isLetter || c.isPunctuation) && c != "…" && isUnsure) { out.append(c); asRead.append(c) }
                i -= 1
            }
        }
        return (Int(cost[n * wide + end]), (restyled ? asRead : out).reversed())
    }

    /// What was seen, `a`, against what the app says, `b`. The app is believed only where the eye could have been wrong:
    /// what it says may be out of date, or not what it shows.
    private static func choose(_ a: Character, _ b: Character, isLast: Bool, _ isUnsure: Bool) -> Character {
        if a == b { return b }
        // The app may hold the whole title where the screen shows its beginning.
        if a == "…", isLast { return a }
        if isSameLetter(a, b) { return lookAlike.contains(a) ? b : a }
        // Dashes that only say where a line may not break are plain ones to whoever pastes them.
        if a == "-", "−‐‑".contains(b) { return a }
        if alike[a]?.contains(b) == true { return b }
        // A figure may have changed since. The screen is what was asked for.
        if a.isNumber || b.isNumber { return a }
        // Letters from two alphabets that look the same: nobody could tell, so the one that fits the line stays.
        if a.isLetter, b.isLetter, isLatin(a) != isLatin(b) { return a }
        // The same letter with another accent, or none.
        if a.isLetter, b.isLetter, bare(a) == bare(b) { return b }
        return isUnsure ? b : a
    }

    private static func isLatin(_ c: Character) -> Bool { c.unicodeScalars.first.map { $0.value < 0x250 || (0x1E00...0x1EFF).contains($0.value) } ?? false }
    private static func bare(_ c: Character) -> String { String(c).folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil) }

    /// Only letters that look the same in both sizes can be taken for one another.
    private static let lookAlike: Set<Character> = Set("cCoOsSvVwWxXzZkKpPuUjJ")

    /// Signs that are drawn almost the same.
    private static let alike: [Character: Set<Character>] = {
        var result: [Character: Set<Character>] = [:]
        for group in ["0OoQD", "1lI|i!j", "5Ss", "8B", "2Zz", "6bG", "9gq", "ce", "uv", "UV", "hbn", "nr", "'’‘`´ʼ′", "\"“”„″", "-–—−‐‑", ".,·•∙", ":;", "({[", ")}]", "*×x✕", "~∼˜", "/|"] {
            for c in group { result[c, default: []].formUnion(group.filter { $0 != c }) }
        }
        return result
    }()
}
