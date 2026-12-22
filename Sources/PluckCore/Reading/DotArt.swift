import CoreGraphics
import Foundation

/// Reads pictures made of Braille characters. Every character is a grid of two by four dots, so once the grid is known
/// each one follows from which dots are there. Nothing is guessed.
enum DotArt {
    struct Drawing { var rows: [String], bounds: CGRect }

    static func read(_ image: PixelImage) -> Drawing? {
        guard image.width * image.height <= 16_000_000, let dots = dots(in: image) else { return nil }
        // Neighbouring dots inside a character are the closest two dots ever get.
        var gaps: [Float] = []
        let sorted = dots.sorted { $0.y < $1.y }
        for (i, a) in sorted.enumerated() {
            var best = Float.infinity
            for step in [1, -1] {
                var j = i + step
                while j >= 0, j < sorted.count, abs(sorted[j].y - a.y) < best { best = min(best, hypot(sorted[j].x - a.x, sorted[j].y - a.y)); j += step }
            }
            gaps.append(best)
        }
        gaps.sort()
        let pitch = gaps[gaps.count / 3]
        guard pitch >= 3, let across = grid(dots.map(\.x), lanes: 2, pitch, 1.9...3.4), let down = grid(dots.map(\.y), lanes: 4, pitch, 3.9...7.5) else { return nil }

        var cells: [SIMD2<Int>: UInt32] = [:]
        let bits: [[UInt32]] = [[0, 1, 2, 6], [3, 4, 5, 7]]
        for d in dots {
            let (column, side) = across.place(d.x), (row, level) = down.place(d.y)
            cells[[column, row], default: 0] |= 1 << bits[side][level]
        }
        let columns = cells.keys.map(\.x), lines = cells.keys.map(\.y), left = columns.min()!
        guard columns.max()! - left < 400, lines.max()! - lines.min()! < 400 else { return nil }
        let rows = (lines.min()!...lines.max()!).map { y -> String in
            guard let last = cells.keys.filter({ $0.y == y }).map(\.x).max() else { return "" }
            // Blanks are Braille blanks, which are as wide as the rest and keep the picture straight.
            return String(String.UnicodeScalarView((left...last).map { Unicode.Scalar(0x2800 + (cells[[$0, y]] ?? 0))! }))
        }
        let xs = dots.map { CGFloat($0.x) }, ys = dots.map { CGFloat($0.y) }
        return Drawing(rows: rows, bounds: CGRect(x: xs.min()!, y: ys.min()!, width: xs.max()! - xs.min()!, height: ys.max()! - ys.min()!).insetBy(dx: -CGFloat(pitch), dy: -CGFloat(pitch)))
    }

    /// Centres of the small round specks, if there are many and they are all alike.
    private static func dots(in image: PixelImage) -> [SIMD2<Float>]? {
        let (w, h) = (image.width, image.height)
        return image.pixels.withUnsafeBufferPointer { p -> [SIMD2<Float>]? in
            var counts: [UInt32: Int] = [:]
            for i in stride(from: 0, to: w * h, by: 7) { counts[UInt32(p[i * 4]) | UInt32(p[i * 4 + 1]) << 8 | UInt32(p[i * 4 + 2]) << 16, default: 0] += 1 }
            let paper = counts.max { $0.value < $1.value }!.key
            let (b, g, r) = (Int(paper & 255), Int(paper >> 8 & 255), Int(paper >> 16 & 255))
            func ink(_ i: Int) -> Int { abs(Int(p[i * 4]) - b) + abs(Int(p[i * 4 + 1]) - g) + abs(Int(p[i * 4 + 2]) - r) }
            var seen = [Bool](repeating: false, count: w * h), stack: [Int] = []
            var specks: [(center: SIMD2<Float>, size: Float)] = []
            for start in 0..<(w * h) where !seen[start] && ink(start) > 150 {
                seen[start] = true
                stack = [start]
                var (x0, x1, y0, y1, n) = (w, 0, h, 0, 0), sum = SIMD2<Float>(), weight: Float = 0
                while let i = stack.popLast() {
                    let x = i % w, y = i / w, k = Float(ink(i))
                    x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y); n += 1
                    sum += SIMD2(Float(x), Float(y)) * k; weight += k
                    for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] where x + dx >= 0 && x + dx < w && y + dy >= 0 && y + dy < h {
                        let j = (y + dy) * w + x + dx
                        if !seen[j], ink(j) > 150 { seen[j] = true; stack.append(j) }
                    }
                }
                let (sw, sh) = (x1 - x0 + 1, y1 - y0 + 1)
                if sw <= 24, sh <= 24, abs(sw - sh) <= max(1, sw / 4), n * 10 >= sw * sh * 6 { specks.append((sum / weight, Float(sw + sh) / 2)) }
            }
            guard specks.count >= 24 else { return nil }
            let usual = specks.map(\.size).sorted()[specks.count / 2]
            let alike = specks.filter { abs($0.size - usual) <= max(1, usual * 0.3) }
            return alike.count >= 24 && alike.count * 10 >= specks.count * 8 ? alike.map(\.center) : nil
        }
    }

    private struct Grid {
        var origin: Float, period: Float, step: Float, lanes: Int
        func place(_ v: Float) -> (cell: Int, lane: Int) {
            let cell = Int(((v - origin + step / 2) / period).rounded(.down))
            return (cell, max(0, min(lanes - 1, Int(((v - origin - Float(cell) * period) / step).rounded()))))
        }
    }

    /// Characters repeat every `period`, and inside one the dots sit on `lanes` evenly spaced lines.
    private static func grid(_ values: [Float], lanes: Int, _ pitch: Float, _ range: ClosedRange<Float>) -> Grid? {
        let low = values.min()!, enough = pitch * pitch * 0.07 * Float(values.count)
        func error(_ g: Grid, stopAt limit: Float) -> Float {
            var sum: Float = 0
            for v in values {
                let (cell, lane) = g.place(v), d = v - g.origin - Float(cell) * g.period - Float(lane) * g.step
                sum += d * d
                if sum > limit { return .infinity }
            }
            return sum
        }
        func search(_ periods: [Float], _ steps: [Float], _ origins: [Float]) -> (error: Float, grid: Grid)? {
            var best: (error: Float, grid: Grid)?
            for step in steps { for period in periods where period >= step * Float(lanes) * 0.98 { for origin in origins {
                let g = Grid(origin: origin, period: period, step: step, lanes: lanes), e = error(g, stopAt: best?.error ?? enough)
                if e < best?.error ?? enough { best = (e, g) }
            } } }
            return best
        }
        func around(_ v: Float, _ reach: Float, _ step: Float) -> [Float] { Array(stride(from: v - reach, through: v + reach, by: step)) }
        // A finer grid always fits too, with characters left half empty, so take the coarsest one that fits about as well as any.
        var fits: [(error: Float, grid: Grid)] = []
        for period in stride(from: range.lowerBound * pitch, through: range.upperBound * pitch, by: pitch * 0.02) {
            if let f = search([period], around(pitch * 1.02, pitch * 0.12, pitch * 0.04), Array(stride(from: low - pitch * Float(lanes - 1) * 1.1, through: low + pitch * 0.1, by: pitch * 0.12))) { fits.append(f) }
        }
        fits = fits.compactMap { f in
            let g = f.grid
            return search(around(g.period, pitch * 0.02, pitch * 0.002), around(g.step, pitch * 0.04, pitch * 0.01), around(g.origin, pitch * 0.12, pitch * 0.03)) ?? f
        }
        guard let least = fits.map(\.error).min(), let best = fits.filter({ $0.error <= max(least * 2, pitch * pitch * 0.004 * Float(values.count)) }).max(by: { $0.grid.period < $1.grid.period }),
              (best.error / Float(values.count)).squareRoot() < pitch * 0.16 else { return nil }
        return best.grid
    }
}
