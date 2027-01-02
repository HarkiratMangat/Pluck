import CoreGraphics
import Foundation

/// The first table among some rows of text: pieces that line up under one another. Empty cells keep their place.
struct Table {
    let range: Range<Int>
    /// The usual distance between two rows.
    let pitch: CGFloat
    private let cells: [[String]]
    private struct Cell { var text: String, from: CGFloat, to: CGFloat }

    init?(in rows: [[TextLine]]) {
        let height = Page.median(rows.flatMap { $0.map(\.bounds.height) })
        let lines = rows.map { Self.cells($0, height) }
        let steps = zip(rows, rows.dropFirst()).map { $1[0].bounds.midY - $0[0].bounds.midY }
        var start = 0
        while let first = lines[start...].firstIndex(where: { $0.count > 1 }) {
            // On to the last row with several cells. One lone cell in between can belong to the table, two are text.
            var last = first, next = first + 1
            while next < lines.count, next - last <= 2, steps[next - 1] < height * 5 {
                if lines[next].count > 1 { last = next }
                next += 1
            }
            // The last row may run on: a lone cell right of the first column, closer than rows are.
            let apart = (first..<last).filter { lines[$0].count > 1 && lines[$0 + 1].count > 1 }.map { steps[$0] }
            let edge = lines[first...last].filter { $0.count > 1 }.map { $0[0].to }.max() ?? 0
            while last + 1 < lines.count, lines[last + 1].count == 1, lines[last + 1][0].from > edge, steps[last] < Page.median(apart) * 0.75 { last += 1 }
            if let found = Self.grid(Array(lines[first...last]), height) {
                (range, cells) = (first..<last + 1, Self.unwrapped(found, Array(steps[first..<last])))
                pitch = Page.median(Array(steps[first..<last]))
                return
            }
            start = last + 1
            if start >= lines.count { break }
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

    /// Pieces with no more than a space between them are one cell.
    private static func cells(_ row: [TextLine], _ height: CGFloat) -> [Cell] {
        var result: [Cell] = []
        let pieces = row.flatMap { line in line.parts.isEmpty ? [Cell(text: line.text.trimmingCharacters(in: .whitespaces), from: line.bounds.minX, to: line.bounds.maxX)] : line.parts.map { Cell(text: $0.text, from: $0.from, to: $0.to) } }
        for piece in pieces.sorted(by: { $0.from < $1.from }) {
            if let end = result.last, piece.from - end.to <= height * 0.6 {
                result[result.count - 1] = Cell(text: end.text + Page.joiner(end.text, piece.text) + piece.text, from: end.from, to: max(end.to, piece.to))
            } else {
                result.append(piece)
            }
        }
        return result
    }

    private static func grid(_ lines: [[Cell]], _ height: CGFloat) -> [[String]]? {
        let several = lines.filter { $0.count > 1 }, most = several.map(\.count).max() ?? 0
        guard several.count >= 2, most >= 3 || several.count >= 3 else { return nil }
        // The fullest rows show where the columns are. A heading over two of them would only blur that.
        let full = several.filter { $0.count == most }
        var columns: [(from: CGFloat, to: CGFloat)] = []
        for cell in (full.count > 1 ? full : several).flatMap({ $0 }).sorted(by: { $0.from < $1.from }) {
            if let end = columns.last, cell.from < end.to - height * 0.3 { columns[columns.count - 1].to = max(end.to, cell.to) } else { columns.append((cell.from, cell.to)) }
        }
        guard columns.count > 1 else { return nil }
        var clashes = 0
        let grid = lines.map { line -> [String] in
            var row = [String](repeating: "", count: columns.count)
            for cell in line {
                // The column it shares the most width with, or else the nearest.
                let k = columns.indices.max { a, b in
                    func shared(_ i: Int) -> CGFloat { min(cell.to, columns[i].to) - max(cell.from, columns[i].from) }
                    return shared(a) < shared(b)
                }!
                if !row[k].isEmpty { clashes += 1 }
                row[k] += Page.joiner(row[k], cell.text) + cell.text
            }
            return row
        }
        // Text that merely has gaps in it doesn't fill a grid.
        let filled = grid.joined().filter { !$0.isEmpty }.count
        return clashes * 8 <= lines.count && filled * 2 >= lines.count * columns.count ? grid : nil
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
