import CoreGraphics
import Foundation

public struct TextOptions: Equatable {
    /// Off: lines of a paragraph are joined into one, and only paragraphs are kept apart.
    public var keepLineBreaks = true
    public var keepIndentation = true
    public var tables = TableStyle.text
    public var polish = Polish()
    /// For a Markdown file: code goes between two lines of ```.
    public var fencesCode = false
    public init() {}
}

/// How a table is written down.
public enum TableStyle: String, CaseIterable, Sendable {
    /// `tabs` pastes into the cells of a spreadsheet.
    case text, tabs, csv, markdown, bullets, json
}

/// Everything found in one image, in reading order.
public struct Page {
    public private(set) var lines: [TextLine]
    /// The size of the picture, when it was upside down. The lines then lie on it as if it had been turned round.
    public internal(set) var turnedIn: CGSize?
    private(set) var blocks: [[[TextLine]]] = []  // block > row > pieces, left to right

    public init(_ found: [TextLine]) {
        lines = found
        blocks = Self.split(found).map(Self.rows)
        lines = blocks.flatMap { $0.flatMap { $0 } }
    }

    /// A picture made of characters keeps every line and blank as it is, whatever the options say.
    init(drawing: [TextLine], around others: [TextLine]) {
        self.init(others)
        drawn = drawing.map(\.text).joined(separator: "\n")
        lines = drawing + lines
    }
    private var drawn: String?
    var drawing: String? { drawn }
    var isDrawing: Bool { drawn != nil }

    /// The pages of one document, one after the other.
    public init(joining pages: [Page]) {
        lines = pages.flatMap(\.lines)
        blocks = pages.flatMap(\.blocks)
        let drawings = pages.compactMap(\.drawn)
        drawn = drawings.isEmpty ? nil : drawings.joined(separator: "\n")
    }

    public var isEmpty: Bool { lines.isEmpty }

    // MARK: Reading order

    /// Side-by-side columns of prose are read one after the other. Tables, menus and forms are read across.
    private static func split(_ lines: [TextLine]) -> [[TextLine]] {
        guard lines.count >= 6 else { return [lines] }
        if let (left, right) = columns(lines) { return split(left) + split(right) }
        // A heading across the top hides the gap between columns below it, so try again under each full-width line.
        let sorted = lines.sorted { $0.bounds.minY < $1.bounds.minY }
        var bottom = -CGFloat.infinity
        for i in sorted.indices.dropLast(5) {
            bottom = max(bottom, sorted[i].bounds.maxY)
            guard sorted[i + 1].bounds.midY > bottom else { continue }
            let rest = Array(sorted[(i + 1)...])
            if let (left, right) = columns(rest) { return [Array(sorted[...i])] + split(left) + split(right) }
        }
        return [lines]
    }

    private static func columns(_ lines: [TextLine]) -> ([TextLine], [TextLine])? {
        let sorted = lines.sorted { $0.bounds.minX < $1.bounds.minX }
        let height = median(lines.map(\.bounds.height))
        var edge = -CGFloat.infinity
        for i in sorted.indices.dropLast(3) {
            edge = max(edge, sorted[i].bounds.maxX)
            guard i >= 2, sorted[i + 1].bounds.minX - edge > height * 0.5 else { continue }
            let left = Array(sorted[...i]), right = Array(sorted[(i + 1)...])
            if isProse(left), isProse(right) { return (left, right) }
        }
        return nil
    }

    private static func isProse(_ lines: [TextLine]) -> Bool {
        lines.count >= 3 && median(lines.map { CGFloat($0.text.count) }) >= 20 && runsOn(lines.sorted { $0.bounds.minY < $1.bounds.minY }.map(\.text)) != false
    }

    /// Whether lines go on from one to the next, as in a paragraph: then some begin with a small letter. In a column of a table hardly any do.
    /// Nil when nobody can tell, because there are too few, or the writing has no capitals.
    static func runsOn(_ texts: [String]) -> Bool? {
        let starts = texts.dropFirst().compactMap { t in t.first { $0.isLetter || $0.isNumber } }.filter { $0.isNumber || $0.isUppercase || $0.isLowercase }
        guard starts.count >= 2, starts.count * 2 >= texts.count - 1, texts.contains(where: { $0.contains(where: \.isUppercase) }) else { return nil }
        return starts.filter(\.isLowercase).count * 4 >= starts.count
    }

    private static func rows(_ lines: [TextLine]) -> [[TextLine]] {
        var rows: [(minY: CGFloat, maxY: CGFloat, items: [TextLine])] = []
        for line in lines.sorted(by: { $0.bounds.midY < $1.bounds.midY }) {
            let b = line.bounds
            if let k = rows.lastIndex(where: { row in
                let overlap = min(row.maxY, b.maxY) - max(row.minY, b.minY)
                return overlap > 0.5 * min(row.maxY - row.minY, b.height)
                    && !row.items.contains { min($0.bounds.maxX, b.maxX) - max($0.bounds.minX, b.minX) > 0.4 * min($0.bounds.width, b.width) }
            }) {
                rows[k].items.append(line)
            } else {
                rows.append((b.minY, b.maxY, [line]))
            }
        }
        return rows.map { $0.items.sorted { $0.bounds.minX < $1.bounds.minX } }
    }

    // MARK: Text

    public func text(_ options: TextOptions = TextOptions()) -> String {
        ([drawn.map { options.fencesCode ? Self.fenced($0) : $0 }] + blocks.map { Self.written($0, options) }).compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: options.keepLineBreaks ? "\n" : "\n\n")
    }

    /// Whether `text` writes any of this down as a table.
    public func holdsTable(_ options: TextOptions) -> Bool {
        options.tables != .text && blocks.contains { !($0.count > 1 && Self.monospacedAdvance($0) != nil) && Table(in: $0) != nil }
    }

    /// Only the tables: each one row by row, cell by cell.
    public func tables(_ polish: Polish) -> [[[String]]] {
        func all(_ rows: [[TextLine]]) -> [[[String]]] {
            guard !(rows.count > 1 && Self.monospacedAdvance(rows) != nil), let table = Table(in: rows) else { return [] }
            return [table.rows(isLeftwards: Self.readsLeftwards(rows)) { polish.apply(toCell: $0) }] + all(Array(rows[table.range.upperBound...]))
        }
        return blocks.flatMap(all)
    }

    static func fenced(_ code: String, _ language: String = "") -> String {
        // As many as it takes to be more than in the code itself.
        var fence = "```"
        while code.contains(fence) { fence += "`" }
        return "\(fence)\(language)\n\(code)\n\(fence)"
    }

    /// Code that has its lines counted beside it: the code alone, each line where it stood, and for each row its number. Nil for everything else.
    static func counted(_ rows: [[TextLine]]) -> (code: [[TextLine]], numbers: [String?])? {
        let texts = rows.map { $0[0].text.trimmingCharacters(in: .whitespaces) }
        guard rows.count > 2, let counts = Polish.counts(texts) else { return nil }
        let pitches = rows.flatMap { $0.compactMap(\.pitch) }
        guard !pitches.isEmpty else { return nil }
        let pitch = median(pitches)
        let code = zip(rows, counts).map { row, n -> [TextLine] in
            guard n != nil else { return row }
            var first = row[0]
            let rest = first.text.trimmingCharacters(in: .whitespaces).drop(while: \.isASCIIDigit).drop { $0 == " " }
            if rest.isEmpty { return Array(row.dropFirst()) }
            // Read in one go with its number. Its end is where it was, and every letter is as wide as the next.
            let width = CGFloat(rest.count) * pitch
            (first.text, first.pitch, first.bounds) = (String(rest), pitch, CGRect(x: first.bounds.maxX - width, y: first.bounds.minY, width: width, height: first.bounds.height))
            return [first] + row.dropFirst()
        }
        guard code.filter({ !$0.isEmpty }).count > 1, monospacedAdvance(code.filter { !$0.isEmpty }) != nil else { return nil }
        return (code, counts.map { $0.map(String.init) })
    }

    /// With its numbers, and still set in behind them. Without them it is code like any other.
    static func numbered(_ code: [[TextLine]], _ numbers: [String?], _ options: TextOptions) -> String {
        let full = code.filter { !$0.isEmpty }, advance = monospacedAdvance(full) ?? 1, left = full.map { $0[0].bounds.minX }.min() ?? 0, wide = numbers.map { $0?.count ?? 0 }.max() ?? 0
        return zip(code, numbers).map { row, n in
            let n = n ?? "", start = String(repeating: " ", count: wide - n.count) + n
            guard let first = row.first else { return start }
            let indent = options.keepIndentation ? max(0, Int(((first.bounds.minX - left) / advance).rounded())) : 0
            return start + "  " + String(repeating: " ", count: indent) + row.map { $0.text.trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
        }.joined(separator: "\n")
    }

    static func written(_ rows: [[TextLine]], _ options: TextOptions) -> String {
        if let (code, numbers) = counted(rows) {
            if options.polish.removesLineNumbers { return written(code.filter { !$0.isEmpty }, options) }
            let t = options.polish.apply(to: numbered(code, numbers, options), isCode: true)
            return options.fencesCode ? fenced(t) : t
        }
        let isCode = rows.count > 1 && monospacedAdvance(rows) != nil, isLeftwards = readsLeftwards(rows)
        func plain(_ rows: [[TextLine]]) -> String { options.polish.apply(to: text(isLeftwards ? rows.map { $0.reversed() } : rows, options), isCode: isCode) }
        guard options.tables != .text, !isCode, let table = Table(in: rows) else { return isCode && options.fencesCode ? fenced(plain(rows)) : plain(rows) }
        // There may be a heading above the table, and more below it.
        let above = Array(rows[..<table.range.lowerBound]), below = Array(rows[table.range.upperBound...])
        func gap(at i: Int) -> String {
            let isWide = options.tables == .markdown || !options.keepLineBreaks || !options.polish.removesBlankLines && rows[i][0].bounds.midY - rows[i - 1][0].bounds.midY > table.pitch * 1.55
            return isWide ? "\n\n" : "\n"
        }
        var result = table.written(as: options.tables, isLeftwards: isLeftwards) { options.polish.apply(toCell: $0) }
        let before = above.isEmpty ? "" : plain(above), after = below.isEmpty ? "" : written(below, options)
        if !before.isEmpty { result = before + gap(at: table.range.lowerBound) + result }
        if !after.isEmpty { result += gap(at: table.range.upperBound) + after }
        return result
    }

    private static func text(_ rows: [[TextLine]], _ options: TextOptions) -> String {
        let height = median(rows.flatMap { $0.map(\.bounds.height) })
        let strings = rows.map { row -> String in
            var s = "", edge: CGFloat = 0, start: CGFloat = 0
            for (i, piece) in row.enumerated() {
                if i > 0 {
                    let gap = max(piece.bounds.minX - edge, start - piece.bounds.maxX)
                    s += options.tables == .tabs && gap > height * 0.6 ? "\t" : joiner(s, piece.text)
                }
                s += piece.text.trimmingCharacters(in: .whitespaces)
                edge = piece.bounds.maxX
                start = piece.bounds.minX
            }
            return s
        }
        let advance = monospacedAdvance(rows)
        let gaps = zip(rows, rows.dropFirst()).map { $1[0].bounds.midY - $0[0].bounds.midY }

        if options.keepLineBreaks || advance != nil && rows.count > 1 {
            var lines = strings
            if options.keepIndentation, let advance, let left = rows.map({ $0[0].bounds.minX }).min() {
                for (i, row) in rows.enumerated() { lines[i] = String(repeating: " ", count: max(0, Int(((row[0].bounds.minX - left) / advance).rounded()))) + lines[i] }
            }
            // A gap that would have fitted another line was a blank line.
            let pitch = gaps.count >= 2 ? gaps.sorted()[(gaps.count - 1) / 3] : .infinity
            return lines.indices.map { i in (i > 0 && gaps[i - 1] > pitch * 1.55 ? "\n" : "") + lines[i] }.joined(separator: "\n")
        }

        let right = rows.map { $0.last!.bounds.maxX }.max() ?? 0
        let usual = median(gaps)
        var result = strings.first ?? ""
        for i in rows.indices.dropFirst() {
            let previous = strings[i - 1], next = strings[i]
            let endedEarly = right - rows[i - 1].last!.bounds.maxX > height * 6 && ".!?:。！？：".contains(previous.last ?? " ")
            if gaps[i - 1] > usual * 1.35 || startsItem(next) || endedEarly {
                result += (gaps[i - 1] > usual * 1.35 ? "\n\n" : "\n") + next
            } else if let mended = Split.mended(previous, next) {
                result = String(result.dropLast(previous.count)) + mended
            } else {
                result += joiner(previous, next) + next
            }
        }
        return result
    }

    /// The width of one character when the text is set in a single fixed-width font, otherwise nil.
    static func monospacedAdvance(_ rows: [[TextLine]]) -> CGFloat? {
        let long = rows.compactMap { $0.count == 1 && $0[0].text.count >= 8 ? $0[0] : nil }
        let pitches = long.compactMap(\.pitch)
        guard pitches.count >= 2, pitches.count * 4 >= long.count * 3 else { return nil }
        let middle = median(pitches)
        return pitches.filter { abs($0 - middle) < middle * 0.06 }.count * 4 >= pitches.count * 3 ? middle : nil
    }

    private static func startsItem(_ s: String) -> Bool {
        if let c = s.first, "•◦▪‣●○–—*·☐☑✓".contains(c) { return true }
        return s.range(of: #"^(\(?\d{1,3}[.)]|[-+]) "#, options: .regularExpression) != nil
    }

    static func joiner(_ a: String, _ b: String) -> String {
        func wide(_ c: Character?) -> Bool { (c?.unicodeScalars.first?.value ?? 0) >= 0x2E80 }
        return a.isEmpty || wide(a.last) && wide(b.first) ? "" : " "
    }

    /// Arabic and Hebrew pages run from right to left: the first piece of a row is the rightmost.
    static func readsLeftwards(_ rows: [[TextLine]]) -> Bool {
        let all = rows.flatMap { $0 }
        return all.filter { Bidi.appears(in: $0.text) }.count * 2 > all.count
    }

    static func median(_ values: [CGFloat]) -> CGFloat {
        values.isEmpty ? 0 : values.sorted()[values.count / 2]
    }
}
