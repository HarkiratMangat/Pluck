import CoreGraphics

/// A selected area, ready to read: what its edges cut through is either whole or gone.
struct Settled {
    var image: PixelImage
    /// How far the corner of `image` lies outside the area.
    var shift = CGPoint.zero
    /// Letters and marks that the left or right edge cut and that were made whole.
    var cut: [Cut] = []
    struct Cut {
        var place: CGRect, isLeft: Bool
        /// How much of it was inside.
        var share: Double
        /// The blank beyond it, outside the area.
        var beyond: CGFloat
    }

    init(image: PixelImage) { self.image = image }

    /// Marks that stand between words. Whoever cuts one of these was after the word beside it.
    private static let separators = Set("/\\|.,:;-–—_'\"`“”‘’()[]{}<>=•·…".map(String.init))

    /// "username" in "user/username" is easily selected with most of the "/" still inside. A mark that was not cut stays,
    /// and so does the full stop at the end of a line.
    func dropCutMarks(from reading: inout Reading, at box: CGRect) {
        guard !cut.isEmpty, reading.scores.count == reading.characters.count, !Script.arabic.appears(in: reading.text) else { return }
        for c in cut where c.share < 0.85 && c.place.midY > box.minY && c.place.midY < box.maxY {
            guard abs(c.isLeft ? c.place.minX - box.minX : box.maxX - c.place.maxX) < box.height * 0.6, reading.characters.count > 1,
                  let mark = c.isLeft ? reading.characters.first : reading.characters.last else { continue }
            // Something follows straight on, so the mark stood between two words.
            let isBetween = c.beyond < box.height * 0.12
            guard Self.separators.contains(mark) && (c.isLeft || isBetween || !Self.stops.contains(mark)) || Self.signs.contains(mark) && isBetween && c.share < 0.75 else { continue }
            repeat { reading.remove(at: c.isLeft ? 0 : reading.characters.count - 1) } while reading.characters.count > 1 && (c.isLeft ? reading.characters.first : reading.characters.last) == " "
        }
    }
    private static let stops: Set<String> = [".", ",", ";", ":", "…"]
    private static let signs = Set("@#&*+?!%~^$".map(String.init))
}

extension Reading {
    mutating func remove(at i: Int) {
        characters.remove(at: i); scores.remove(at: i)
        if centers.count > i { centers.remove(at: i) }
        if gaps.count > i { gaps.remove(at: i); if i == 0, !gaps.isEmpty { gaps[0] = 0 } }
    }
}

extension PixelImage {
    private typealias Pixel = SIMD3<Int32>
    private enum Side { case left, right, top, bottom }

    /// One connected piece of ink that an edge runs through.
    private struct Piece {
        var spots: [(x: Int, y: Int)]
        var x0: Int, x1: Int, y0: Int, y1: Int  // Up to and including.
        var paper: Pixel, sides: Set<Side>
        var width: Int { x1 - x0 + 1 }
        var height: Int { y1 - y0 + 1 }
        var share = 1.0, beyond = 0, isEndless = false
    }

    private func pixel(_ x: Int, _ y: Int) -> Pixel {
        let i = (y * width + x) * 4
        return Pixel(Int32(pixels[i]), Int32(pixels[i + 1]), Int32(pixels[i + 2]))
    }
    private static func apart(_ a: Pixel, _ b: Pixel) -> Int32 { let d = a &- b; return max(abs(d.x), abs(d.y), abs(d.z)) }

    /// The area, cut out of a picture that shows a little more. Where nothing crosses its edge that is all there is to it.
    ///
    /// A hand is seldom exact, so a letter that is well inside was meant and is made whole, and one that barely shows was
    /// not and is taken out. Lines above and below are judged as lines, since only their tall letters or tails may reach
    /// across. Anything that is not clearly a letter on an even ground stays the way it was cut.
    func settled(in area: CGRect) -> Settled? {
        let area = area.integral.intersection(CGRect(x: 0, y: 0, width: width, height: height))
        guard area.width >= 1, area.height >= 1 else { return nil }
        let asked = Frame(x0: Int(area.minX), y0: Int(area.minY), x1: Int(area.maxX), y1: Int(area.maxY))
        var plain = Settled(image: resampled((asked.x0, asked.y0, asked.x1 - asked.x0, asked.y1 - asked.y0), to: (asked.x1 - asked.x0, asked.y1 - asked.y0)))
        guard asked.x1 - asked.x0 >= 8, asked.y1 - asked.y0 >= 8 else { return plain }

        // Above and below: line by line.
        var frame = asked, papers: [Side: [Pixel]] = [:], dropped: [Piece] = [], strips: [(x: Range<Int>, y: Range<Int>)] = []
        for side in [Side.top, .bottom] {
            var line: [Piece] = []
            func settle() {
                guard !line.isEmpty else { return }
                let top = line.map(\.y0).min()!, bottom = line.map(\.y1).max()!, tall = bottom - top + 1
                let l = max(0, line.map(\.x0).min()! - tall * 2), r = min(width, line.map(\.x1).max()! + tall * 2)
                // Where the line stands that these belong to, and how much of it is inside.
                let whole = Frame(x0: 0, y0: 0, x1: width, y1: height), rows = line.map { row(of: $0, in: whole) }.max { $0.count < $1.count }!
                var isInside = side == .top ? Double(rows.upperBound - asked.y0) : Double(asked.y1 - rows.lowerBound)
                isInside /= Double(rows.count)
                let isAlone = asked.y1 - asked.y0 < rows.count * 8 / 5
                var isOurs = isInside > (isAlone ? 0.4 : 0.72)
                let isLoose = rows.count < tall * 4 / 3 && tall * 2 < asked.y1 - asked.y0
                if isLoose {
                    // A dot or an apostrophe with nothing beside it goes with the ink that is nearest.
                    func far(_ step: Int) -> Int { var n = 0, y = step < 0 ? top - 2 : bottom + 2; while n < tall * 4, y >= 0, y < height, ink(l..<r, y..<y + 1, line[0].paper) == 0 { n += 1; y += step }; return n }
                    let (up, down) = (far(-1), far(1))
                    isOurs = side == .top ? down <= up : up <= down
                }
                // Lines set so close that they overlap can only be told apart by where the ink is.
                let out = side == .top ? ink(l..<r, top..<asked.y0, line[0].paper) : ink(l..<r, asked.y1..<bottom + 1, line[0].paper)
                let within = side == .top ? ink(l..<r, asked.y0..<bottom + 1, line[0].paper) : ink(l..<r, top..<asked.y1, line[0].paper)
                if isOurs, isLoose || within * 2 > out {
                    // All along the line, and up to the accents and dots that stand clear of the letters.
                    let along = stretch(l..<r, max(rows.lowerBound, asked.y0)..<min(rows.upperBound, asked.y1), line[0].paper, gap: rows.count * 3 / 2).clamped(to: asked.x0..<asked.x1)
                    var far = side == .top ? top : bottom, blank = 0
                    for n in 1...max(1, rows.count / 3) {
                        let y = side == .top ? top - n : bottom + n
                        guard y > 0, y < height - 1, blank <= rows.count / 8 else { break }
                        if ink(along, y..<y + 1, line[0].paper) > 0 { (far, blank) = (y, 0) } else { blank += 1 }
                    }
                    let more = side == .top ? max(0, far - 1)..<asked.y0 : asked.y1..<min(height, far + 2)
                    strips.append((along, more))
                    if side == .top { frame.y0 = min(frame.y0, more.lowerBound) } else { frame.y1 = max(frame.y1, more.upperBound) }
                } else if !isOurs, !isAlone || out > within { dropped += line }
                line = []
            }
            guard let found = pieces(across: side, of: asked, &papers) else { return plain }
            for p in found.sorted(by: { $0.x0 < $1.x0 }) {
                if let last = line.last, p.x0 - last.x1 > 2 * max(p.height, last.height) { settle() }
                line.append(p)
            }
            settle()
            // The dot of an i may stand a little higher than the line. What reaches in from further off belongs next door.
            guard side == .top ? frame.y0 < asked.y0 : frame.y1 > asked.y1 else { continue }
            var ignored: [Side: [Pixel]] = [:]
            for p in pieces(across: side, of: frame, &ignored, endless: true) ?? [] {
                let inside = p.spots.reduce(0) { $0 + ((side == .top ? $1.y >= frame.y0 : $1.y < frame.y1) ? 1 : 0) }
                if !p.isEndless, inside * 2 > p.spots.count {
                    let more = side == .top ? max(0, p.y0 - 1)..<asked.y0 : asked.y1..<min(height, p.y1 + 2), l = max(p.x0 - 1, asked.x0), r = min(p.x1 + 2, asked.x1)
                    if l < r { strips.append((l..<r, more)) }
                    if side == .top { frame.y0 = min(frame.y0, more.lowerBound) } else { frame.y1 = max(frame.y1, more.upperBound) }
                } else {
                    var stranger = p
                    if p.isEndless { stranger.spots.removeAll { side == .top ? $0.y >= asked.y0 : $0.y < asked.y1 } }
                    dropped.append(stranger)
                }
            }
        }

        // Left and right: letter by letter. Dots and accents go with the letter they belong to.
        var kept: [Piece] = []
        for side in [Side.left, .right] {
            guard var mine = pieces(across: side, of: frame, &papers) else { return plain }
            mine.removeAll { p in dropped.contains { $0.x0 == p.x0 && $0.y0 == p.y0 && $0.x1 == p.x1 } }
            func isInside(_ x: Int) -> Bool { side == .left ? x >= frame.x0 : x < frame.x1 }
            for i in mine.indices {
                var family = [mine[i]]
                for j in mine.indices where j != i {
                    let (a, b) = mine[i].height >= mine[j].height ? (mine[i], mine[j]) : (mine[j], mine[i])
                    let gap = max(a.y0 - b.y1, b.y0 - a.y1)
                    if b.height * 2 < a.height, gap * 4 < a.height, min(a.x1, b.x1) >= max(a.x0, b.x0) { family.append(mine[j]) }
                }
                let inside = family.reduce(0) { $0 + $1.spots.reduce(0) { $0 + (isInside($1.x) ? 1 : 0) } }
                let share = Double(inside) / Double(family.reduce(0) { $0 + $1.spots.count })
                let rows = row(of: mine[i], in: frame), tall = rows.count
                // The first ink on either side of it, looking away from it.
                func blank(_ from: Int, _ step: Int) -> Int {
                    var n = 0, x = from + 2 * step  // Past its own soft edge.
                    while n < tall, x >= 0, x < width, ink(x..<x + 1, rows, mine[i].paper) == 0 { n += 1; x += step }
                    return x < 0 || x >= width ? tall : n
                }
                let isJoined = (side == .left ? blank(mine[i].x1, 1) : blank(mine[i].x0, -1)) * 100 < tall * 26
                mine[i].beyond = side == .left ? blank(mine[i].x0, -1) : blank(mine[i].x1, 1)
                mine[i].share = share
                // Cut where two letters only just touch: that is the way between them, and whoever took it was careful.
                if mine[i].width * 10 > tall * 6 {
                    var columns = [Int](repeating: 0, count: mine[i].width)
                    for s in mine[i].spots { columns[s.x - mine[i].x0] += 1 }
                    let cut = (side == .left ? frame.x0 : frame.x1) - mine[i].x0, reach = max(3, tall * 2 / 5)
                    let neck = columns[max(0, cut - 2)..<min(columns.count, cut + 2)].min() ?? 0
                    let before = columns[max(0, cut - reach)..<max(0, min(cut, columns.count))].max() ?? 0, after = columns[min(max(0, cut), columns.count)..<min(columns.count, cut + reach)].max() ?? 0
                    if neck * 3 <= min(before, after) { continue }
                }
                // The end of a word that is otherwise inside was meant, however little of it shows. In the middle of a word
                // about a third has to show, and the next word along has to show most of its first letter.
                // Two letters that touch make one wide piece. Then only a clear case counts.
                let isWide = mine[i].width * 10 > family.map(\.height).max()! * 12
                let isLast = mine[i].beyond * 100 > tall * 26
                let isSmall = family.map(\.height).max()! * 5 < tall * 2
                let least = isJoined ? (isLast ? 0.1 : 0.3) : isLast && isSmall ? 0.3 : 0.65
                if share >= (isWide ? max(least, 0.75) : least) { kept.append(mine[i]) } else if !isWide || share < 0.25 { dropped.append(mine[i]) }
            }
        }
        guard !kept.isEmpty || !dropped.isEmpty || frame != asked else { return plain }

        let left = min(frame.x0, max(0, (kept.map(\.x0).min() ?? width) - 1)), right = max(frame.x1, min(width, (kept.map(\.x1).max() ?? 0) + 2))
        let top = min(frame.y0, max(0, (kept.map(\.y0).min() ?? height) - 1)), bottom = max(frame.y1, min(height, (kept.map(\.y1).max() ?? 0) + 2))
        var out = PixelImage(width: right - left, height: bottom - top)
        func set(_ x: Int, _ y: Int, _ p: Pixel) {
            guard x >= left, x < right, y >= top, y < bottom else { return }
            let i = ((y - top) * out.width + x - left) * 4
            out.pixels[i] = UInt8(p.x); out.pixels[i + 1] = UInt8(p.y); out.pixels[i + 2] = UInt8(p.z); out.pixels[i + 3] = 255
        }
        let anyPaper = papers.values.first?.first ?? pixel(asked.x0, asked.y0)
        func paper(_ side: Side, _ i: Int) -> Pixel { papers[side].map { $0[min(max(i, 0), $0.count - 1)] } ?? anyPaper }
        for y in top..<bottom {
            let isMiddle = y >= asked.y0 && y < asked.y1
            if isMiddle {
                let from = (y * width + asked.x0) * 4, to = ((y - top) * out.width + asked.x0 - left) * 4, bytes = (asked.x1 - asked.x0) * 4
                out.pixels.withUnsafeMutableBytes { target in pixels.withUnsafeBytes { source in _ = memcpy(target.baseAddress! + to, source.baseAddress! + from, bytes) } }
            }
            for x in isMiddle ? Array(left..<asked.x0) + Array(asked.x1..<right) : Array(left..<right) {
                set(x, y, x < asked.x0 ? paper(.left, y - frame.y0) : x >= asked.x1 ? paper(.right, y - frame.y0) : y < asked.y0 ? paper(.top, x - asked.x0) : paper(.bottom, x - asked.x0))
            }
        }
        for strip in strips { for y in strip.y { for x in strip.x { set(x, y, pixel(x, y)) } } }
        for piece in dropped {
            for s in piece.spots {
                for (dx, dy) in Self.around where (dx, dy) == (0, 0) || Self.apart(pixel(clampX(s.x + dx), clampY(s.y + dy)), piece.paper) <= 64 { set(s.x + dx, s.y + dy, piece.paper) }
            }
        }
        for piece in kept { for s in piece.spots { for (dx, dy) in Self.around { set(s.x + dx, s.y + dy, pixel(clampX(s.x + dx), clampY(s.y + dy))) } } }
        plain.image = out
        plain.shift = CGPoint(x: asked.x0 - left, y: asked.y0 - top)
        plain.cut = kept.map { .init(place: CGRect(x: $0.x0 - left, y: $0.y0 - top, width: $0.width, height: $0.height), isLeft: $0.sides.contains(.left), share: $0.share, beyond: CGFloat($0.beyond)) }
        return plain
    }

    private struct Frame: Equatable { var x0, y0, x1, y1: Int }

    private func ink(_ columns: Range<Int>, _ rows: Range<Int>, _ paper: Pixel) -> Int {
        var n = 0
        for y in rows.clamped(to: 0..<height) { for x in columns.clamped(to: 0..<width) where Self.apart(pixel(x, y), paper) > 60 { n += 1 } }
        return n
    }

    /// How far a line goes on to either side before a gap too wide for a space.
    private func stretch(_ from: Range<Int>, _ rows: Range<Int>, _ paper: Pixel, gap: Int) -> Range<Int> {
        var (left, right) = (from.lowerBound, from.upperBound), n = 0
        while n <= gap, left - n > 0 { if ink(left - n - 1..<left - n, rows, paper) > 0 { left -= n + 1; n = 0 } else { n += 1 } }
        n = 0
        while n <= gap, right + n < width { if ink(right + n..<right + n + 1, rows, paper) > 0 { right += n + 1; n = 0 } else { n += 1 } }
        return max(0, left - 1)..<min(width, right + 1)
    }

    /// From the top to the bottom of the line that a piece belongs to, looking a little way along it.
    private func row(of piece: Piece, in frame: Frame) -> Range<Int> {
        let columns = max(0, max(frame.x0, piece.x0 - 96))..<min(width, min(frame.x1, piece.x1 + 97))
        var (top, bottom) = (piece.y0, piece.y1)
        while top > frame.y0, piece.y0 - top < 160, ink(columns, top - 1..<top, piece.paper) > 0 { top -= 1 }
        while bottom < frame.y1 - 1, bottom - piece.y1 < 160, ink(columns, bottom + 1..<bottom + 2, piece.paper) > 0 { bottom += 1 }
        return top..<bottom + 1
    }

    private func isPaper(_ colour: Pixel, _ columns: Range<Int>, _ rows: Range<Int>) -> Bool {
        var same = 0, all = 0
        for y in rows.clamped(to: 0..<height) where y % 2 == 0 { for x in columns.clamped(to: 0..<width) where x % 2 == 0 { all += 1; if Self.apart(pixel(x, y), colour) <= 8 { same += 1 } } }
        return same * 10 > all * 3
    }

    /// The ink that crosses one edge. Nil when there is far too much for that to be text.
    private func pieces(across side: Side, of frame: Frame, _ papers: inout [Side: [Pixel]], endless: Bool = false) -> [Piece]? {
        let isUpright = side == .left || side == .right
        let (inner, outer) = switch side { case .left: (frame.x0, frame.x0 - 1); case .right: (frame.x1 - 1, frame.x1); case .top: (frame.y0, frame.y0 - 1); case .bottom: (frame.y1 - 1, frame.y1) }
        guard outer >= 0, outer < (isUpright ? width : height) else { return [] }
        let from = isUpright ? frame.y0 : frame.x0, count = isUpright ? frame.y1 - frame.y0 : frame.x1 - frame.x0
        func pair(_ i: Int) -> (Pixel, Pixel) { isUpright ? (pixel(inner, from + i), pixel(outer, from + i)) : (pixel(from + i, inner), pixel(from + i, outer)) }

        // Stretches where the colour stays the same on both sides of the edge are paper.
        var runs: [(from: Int, to: Int, paper: Pixel)] = [], i = 0
        while i < count {
            let (a, b) = pair(i)
            guard Self.apart(a, b) <= 8 else { i += 1; continue }
            var j = i + 1
            while j < count { let (c, d) = pair(j); if Self.apart(c, a) > 8 || Self.apart(d, a) > 8 { break }; j += 1 }
            // A thick letter is one colour too, but paper is what much of the neighbourhood is made of.
            if j - i >= 3 {
                let middle = from + (i + j) / 2, isKnown = runs.last.map { Self.apart($0.paper, a) <= 8 && i - $0.to < 32 } ?? false
                if isKnown || isPaper(a, isUpright ? inner - 32..<inner + 33 : middle - 32..<middle + 33, isUpright ? max(frame.y0, middle - 32)..<min(frame.y1, middle + 33) : inner - 12..<inner + 13) { runs.append((i, j, a)) }
            }
            i = j
        }
        guard !runs.isEmpty else { return [] }
        var paper = [Pixel](repeating: runs[0].paper, count: count)
        for (k, run) in runs.enumerated() where k > 0 { for p in run.from..<count { paper[p] = run.paper } }
        papers[side] = paper

        // Between two stretches of the same paper lies ink.
        var found: [Piece] = [], seen = Set<Int>()
        for k in 0...runs.count {
            let before = k > 0 ? runs[k - 1] : nil, after = k < runs.count ? runs[k] : nil
            let start = before?.to ?? 0, end = after?.from ?? count
            guard end > start, let ground = before?.paper ?? after?.paper else { continue }
            if let a = before?.paper, let b = after?.paper, Self.apart(a, b) > 12 { continue }
            var contrast: Int32 = 0
            for p in start..<end { let (a, b) = pair(p); contrast = max(contrast, Self.apart(a, ground), Self.apart(b, ground)) }
            guard contrast >= 40 else { continue }
            let least = max(24, contrast * 2 / 5)
            for p in start..<end {
                let (a, b) = pair(p), spot = isUpright ? (x: inner, y: from + p) : (x: from + p, y: inner)
                guard Self.apart(a, ground) > least, Self.apart(b, ground) > least, !seen.contains(spot.y * width + spot.x) else { continue }
                // A photograph has no end of these, and nothing in it is worth the wait.
                guard found.count < 600, seen.count < 120_000 else { return nil }
                var piece = piece(from: spot, on: ground, least, &seen)
                piece.sides = [side]
                if !piece.isEndless || endless { found.append(piece) }
            }
        }
        return found
    }

    private static let around = [(0, 0), (1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)]
    private func clampX(_ x: Int) -> Int { min(max(x, 0), width - 1) }
    private func clampY(_ y: Int) -> Int { min(max(y, 0), height - 1) }

    /// All the ink connected to a spot. Endless when it runs on and on, as a line, a frame or a photograph does.
    private func piece(from start: (x: Int, y: Int), on paper: Pixel, _ least: Int32, _ seen: inout Set<Int>) -> Piece {
        var piece = Piece(spots: [], x0: start.x, x1: start.x, y0: start.y, y1: start.y, paper: paper, sides: [])
        var next = [start]
        seen.insert(start.y * width + start.x)
        while let s = next.popLast() {
            piece.spots.append(s)
            (piece.x0, piece.x1, piece.y0, piece.y1) = (min(piece.x0, s.x), max(piece.x1, s.x), min(piece.y0, s.y), max(piece.y1, s.y))
            if s.x == 0 || s.y == 0 || s.x == width - 1 || s.y == height - 1 || piece.width > 160 || piece.height > 160 { piece.isEndless = true }
            if piece.isEndless, piece.spots.count > 6000 { return piece }
            for (dx, dy) in Self.around.dropFirst() {
                let (x, y) = (s.x + dx, s.y + dy)
                guard x >= 0, y >= 0, x < width, y < height, !seen.contains(y * width + x), Self.apart(pixel(x, y), paper) > least else { continue }
                seen.insert(y * width + x)
                next.append((x, y))
            }
        }
        return piece
    }
}
