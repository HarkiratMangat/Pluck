import CoreGraphics
import Foundation

/// The first table among some rows of text: pieces that line up under one another. Empty cells keep their place.
struct Table {
    let range: Range<Int>
    /// The usual distance between two rows.
    let pitch: CGFloat
    private let cells: [[String]]
    private struct Cell { var text: String, from: CGFloat, to: CGFloat }

    /// The columns are found by the empty strips that run down between them. Tried on pieces of 54 web pages, where the page itself says what is a table.
    init?(in rows: [[TextLine]]) {
        let height = Page.median(rows.flatMap { $0.map(\.bounds.height) })
        let lines = rows.map { Self.cells($0, height) }
        let steps = zip(rows, rows.dropFirst()).map { $1[0].bounds.midY - $0[0].bounds.midY }
        var start = 0
        while start < lines.count, let first = lines[start...].firstIndex(where: { $0.count > 1 }) {
            // On to the last row with several cells. Up to two lone ones in between can belong to the table, three are text.
            var last = first, next = first + 1
            while next < lines.count, next - last <= 3, steps[next - 1] < height * 5 {
                if lines[next].count > 1 { last = next }
                next += 1
            }
            // The last row may run on: a lone cell right of the first column, closer than rows are.
            let apart = (first..<last).filter { lines[$0].count > 1 && lines[$0 + 1].count > 1 }.map { steps[$0] }
            let edge = lines[first...last].filter { $0.count > 1 }.map { $0[0].to }.max() ?? 0
            while last + 1 < lines.count, lines[last + 1].count == 1, lines[last + 1][0].from > edge, steps[last] < Page.median(apart) * 0.75 { last += 1 }
            // The first or the last of them may belong to something else: a title with a button, or a line below.
            for (a, b) in [(first, last), (first + 1, last), (first, last - 1)] where b > a {
                if let found = Self.grid(Array(lines[a...b]), Page.median(Array(steps[a..<b])), height) {
                    (range, cells) = (a..<b + 1, Self.unwrapped(found, Array(steps[a..<b])))
                    pitch = Page.median(Array(steps[a..<b]))
                    return
                }
            }
            start = last + 1
        }
        return nil
    }

    /// Text that ran on inside its cell goes back into one row. Its lines are closer together than rows are, and only one of
    /// them has something in the first column.
    private static func unwrapped(_ grid: [[String]], _ steps: [CGFloat]) -> [[String]] {
        let apart = steps.indices.filter { !grid[$0][0].isEmpty && !grid[$0 + 1][0].isEmpty }.map { steps[$0] }
        guard !apart.isEmpty else { return grid }
        let near = Page.median(apart) * 0.75
        var result = [grid[0]]
        for i in 1..<grid.count {
            if steps[i - 1] < near, result[result.count - 1][0].isEmpty || grid[i][0].isEmpty {
                result[result.count - 1] = zip(result[result.count - 1], grid[i]).map { $0 + ($1.isEmpty ? "" : Page.joiner($0, $1)) + $1 }
            } else {
                result.append(grid[i])
            }
        }
        return result
    }

    /// Pieces with no more than a space between them are one cell. So is a bullet or a number with what it stands before, and what a bracket holds.
    private static func cells(_ row: [TextLine], _ height: CGFloat) -> [Cell] {
        var result: [Cell] = []
        let pieces = row.flatMap { line in line.parts.isEmpty ? [Cell(text: line.text.trimmingCharacters(in: .whitespaces), from: line.bounds.minX, to: line.bounds.maxX)] : line.parts.map { Cell(text: $0.text, from: $0.from, to: $0.to) } }
        for piece in pieces.sorted(by: { $0.from < $1.from }) {
            if let end = result.last, case let gap = piece.from - end.to, gap <= height * 0.2 || gap <= height && ("([{“".contains(end.text.last ?? " ") || ")]}.,;:".contains(piece.text.first ?? " ")) || gap <= height * 2.5 && isMark(end.text) {
                result[result.count - 1] = Cell(text: end.text + Page.joiner(end.text, piece.text) + piece.text, from: end.from, to: max(end.to, piece.to))
            } else {
                result.append(piece)
            }
        }
        return result
    }

    private static func isMark(_ s: String) -> Bool {
        s.count == 1 && "•◦▪‣·●○■□–—-*☐☑✓►▸".contains(s) || s.count < 12 && s.range(of: #"^\(?(\d{1,2}(\.\d{1,2})*[.)]|[a-z]\))$"#, options: .regularExpression) != nil
    }

    /// The strips that are empty from top to bottom. One row in eight may cross them, such as a heading over two columns.
    private static func strips(_ lines: [[Cell]], _ height: CGFloat) -> [(from: CGFloat, to: CGFloat)] {
        let ends = lines.joined().flatMap { c in [(at: c.from + height * 0.08, step: 1), (at: max(c.from + height * 0.1, c.to - height * 0.08), step: -1)] }.sorted { ($0.at, $0.step) < ($1.at, $1.step) }
        let allowed = lines.count * 12 / 100
        var covered = 0, start: CGFloat?, found: [(from: CGFloat, to: CGFloat)] = []
        for end in ends {
            let was = covered
            covered += end.step
            if was > allowed, covered <= allowed { start = end.at }
            else if was <= allowed, covered > allowed, let from = start {
                if end.at - from >= height * 0.2 { found.append((from, end.at)) }
                start = nil
            }
        }
        return found
    }

    private static func grid(_ lines: [[Cell]], _ pitch: CGFloat, _ height: CGFloat) -> [[String]]? {
        guard lines.filter({ $0.count > 1 }).count >= 2 else { return nil }
        let strips = strips(lines, height), cuts = strips.map { ($0.from + $0.to) / 2 }, n = cuts.count + 1
        guard n > 1 else { return nil }
        let from = [-CGFloat.infinity] + cuts, to = cuts + [.infinity]
        var crossing = 0
        let grid = lines.map { line -> [String] in
            var row = [String](repeating: "", count: n)
            for cell in line {
                let shared = (0..<n).map { min(cell.to, to[$0]) - max(cell.from, from[$0]) }, k = shared.indices.max { shared[$0] < shared[$1] }!
                if shared.filter({ $0 > height * 0.5 }).count > 1 { crossing += 1 }
                row[k] += Page.joiner(row[k], cell.text) + cell.text
            }
            return row
        }
        let full = grid.filter { $0.filter { !$0.isEmpty }.count > 1 }
        // Two rows are a table only when nothing is missing and there are figures below the headings. Otherwise they are buttons, or an author and his likes.
        if full.count < 3 {
            guard grid.count == 2, full.count == 2, n > 2, !grid.joined().contains(""), grid[1].filter({ $0.contains(where: \.isNumber) }).count * 2 >= n else { return nil }
        }
        guard full.count * 2 >= grid.count, CGFloat(crossing) <= max(1, CGFloat(grid.count) * 0.2) else { return nil }
        // Text that merely has gaps in it doesn't fill a grid. A large one may be emptier.
        let filled = grid.joined().filter { !$0.isEmpty }.count
        guard CGFloat(filled) >= CGFloat(grid.count * n) * (n > 3 && full.count > 4 ? 0.4 : 0.5) else { return nil }
        if pitch < height * 1.4 {
            // Lines as close as in a paragraph. One that goes on beside its neighbours is a paragraph, with a caption or another one next to it.
            func goesOn(_ s: String) -> Bool { s.first { $0.isLetter || $0.isNumber }?.isLowercase == true }
            func length(_ all: [String]) -> CGFloat { Page.median(all.map { CGFloat($0.count) }) }
            for k in 0..<n {
                let mine = full.map { $0[k] }.filter { !$0.isEmpty }
                if mine.count >= 3, mine.filter({ $0.count > 12 && goesOn($0) }).count * 20 >= mine.count * 7, length(mine) >= 18, !mine.dropFirst().allSatisfy(goesOn) { return nil }
            }
            let left = grid.map { $0[0] }.filter { !$0.isEmpty }
            if left.count >= 3, length(left) >= 24, left.filter(goesOn).count * 10 >= left.count * 3 { return nil }
        }
        // A narrow strip between a few rows can be chance. Then the cells right of it have to stand in line as well.
        if full.count < 6 {
            for (k, strip) in strips.enumerated() where strip.to - strip.from < height * 0.6 {
                guard full.count >= 4 else { return nil }
                let mine = lines.joined().filter { ($0.from + $0.to) / 2 > from[k + 1] && ($0.from + $0.to) / 2 < to[k + 1] }
                let isInLine = mine.count > 2 && [mine.map(\.from), mine.map(\.to), mine.map { ($0.from + $0.to) / 2 }].contains { edge in let m = Page.median(edge); return edge.filter { abs($0 - m) < height * 0.3 }.count * 4 >= edge.count * 3 }
                guard isInLine else { return nil }
            }
        }
        return grid
    }

    func written(as style: TableStyle, isLeftwards: Bool, tidy: (String) -> String) -> String { style.written(rows(isLeftwards: isLeftwards, tidy: tidy)) }

    func rows(isLeftwards: Bool, tidy: (String) -> String) -> [[String]] { cells.map { row in (isLeftwards ? row.reversed() : row).map(tidy) } }
}

extension TableStyle {
    public func written(_ rows: [[String]]) -> String {
        switch self {
        case .text, .tabs: return rows.map { $0.joined(separator: "\t") }.joined(separator: "\n")
        case .csv:
            return rows.map { $0.map { cell in
                cell.contains { ",;\"\n\t".contains($0) } ? "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : cell
            }.joined(separator: ",") }.joined(separator: "\n")
        case .markdown:
            func line(_ row: [String]) -> String { "| " + row.joined(separator: " | ") + " |" }
            let safe = rows.map { $0.map { $0.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "|", with: "\\|") } }
            return ([line(safe[0]), line(safe[0].map { _ in "---" })] + safe.dropFirst().map(line)).joined(separator: "\n")
        case .bullets: return Bullet.rows(rows).map { $0.written("- ") }.joined(separator: "\n")
        case .json: return [Part.table(rows)].written(as: .json)?.text ?? ""
        }
    }
}
