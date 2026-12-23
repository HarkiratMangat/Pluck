import CoreGraphics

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
            if row.count > 1 { near.append((Exact.Source(joining: row.map(\.0)), line.bounds)) }
            func settle(_ text: String) -> String? { Exact.settle(text, by: near.map(\.0)) }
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
        init(_ text: String) {
            for c in text {
                if c.isWhitespace { if let last = characters.last, last != " " { characters.append(" ") }; continue }
                if c.isASCII { characters.append(c); continue }
                let seen = c.unicodeScalars.filter { !Self.unseen.contains($0.value) && !(0xE000...0xF8FF).contains($0.value) }
                if !seen.isEmpty { characters.append(Character(String(String.UnicodeScalarView(seen)))) }
            }
            keys = characters.map(Exact.key)
        }
        init(joining sources: [Source]) {
            characters = Array(sources.map(\.characters).joined(separator: [" "]))
            keys = characters.map(Exact.key)
        }
        /// Marks without a shape: soft hyphen, zero width space, marks of direction, and the stand-in for a picture.
        private static let unseen: Set<UInt32> = [0xAD, 0x200B, 0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E, 0x2060, 0x2066, 0x2067, 0x2068, 0x2069, 0xFEFF, 0xFFFC, 0xFFFD]
    }

    /// The same for a letter and its capital, so that lines can be compared by number.
    private static func key(_ c: Character) -> Int {
        if let a = c.asciiValue { return Int(a >= 65 && a <= 90 ? a + 32 : a) }
        let small = c.lowercased().unicodeScalars
        return small.count == 1 ? Int(small.first!.value) : c.lowercased().hashValue
    }

    /// Nil when no source has the line.
    static func settle(_ read: String, by sources: [Source]) -> String? {
        let line = Array(read), keys = line.map(key)
        guard line.contains(where: { $0.isLetter || $0.isNumber }) else { return nil }
        // One slip in seven letters. A short word may differ by one letter, and one of three or less by none.
        let most = max(line.count >= 4 ? 1 : 0, line.count / 7)
        // Nearly every line has no slip or one, and looking for few is much quicker than looking for many.
        for limit in [0, 1, 3].filter({ $0 < most }) + [most] {
            var best: (cost: Int, text: [Character])?
            for source in sources {
                guard let found = closest(line, keys, in: source, most: best.map { $0.cost - 1 } ?? limit) else { continue }
                best = found
                if found.cost == 0 { break }
            }
            if let best { return String(best.text) }
        }
        return nil
    }

    /// With at most `most` slips, one of `most` + 1 pieces of the line has none. Only where one turns up is it worth looking closer.
    private static func closest(_ line: [Character], _ keys: [Int], in source: Source, most: Int) -> (cost: Int, text: [Character])? {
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
            if let found = align(line, keys, source, window, most: best.map { $0.cost - 1 } ?? most) { best = found }
        }
        return best
    }

    /// The stretch of the window closest to the line, and the line written with its letters.
    private static func align(_ line: [Character], _ keys: [Int], _ source: Source, _ window: Range<Int>, most: Int) -> (cost: Int, text: [Character])? {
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
                let a = line[i - 1], b = source.characters[window.lowerBound + j - 1], c = choose(a, b, isLast: i == n)
                if a != b, key(a) == key(b), !lookAlike.contains(a) { restyled = true }
                out.append(c); asRead.append(key(a) == key(b) ? a : c); i -= 1; j -= 1
            } else if j > 0, here == cost[i * wide + j - 1] + 1 {
                out.append(source.characters[window.lowerBound + j - 1]); asRead.append(out.last!); j -= 1
            } else {
                // The line has something the app does not mention, such as an emoji or a tick drawn beside the words.
                let c = line[i - 1]
                if !(c.isLetter || c.isNumber || c.isPunctuation || c == " ") || c == "…" { out.append(c); asRead.append(c) }
                i -= 1
            }
        }
        return (Int(cost[n * wide + end]), (restyled ? asRead : out).reversed())
    }

    /// What was seen, `a`, against what the app says, `b`.
    private static func choose(_ a: Character, _ b: Character, isLast: Bool) -> Character {
        if a == b { return b }
        // The app may hold the whole title where the screen shows its beginning.
        if a == "…", isLast { return a }
        // A figure may have changed since. The screen is what was asked for.
        if a.isNumber, b.isNumber { return a }
        return key(a) == key(b) && !lookAlike.contains(a) ? a : b
    }

    /// Only letters that look the same in both sizes can be taken for one another.
    private static let lookAlike: Set<Character> = Set("cCoOsSvVwWxXzZkKpPuUjJ")
}
