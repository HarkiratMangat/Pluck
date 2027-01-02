import CoreText
import Foundation
import ImageIO

/// Draws an equation, as a picture for wherever nothing else will do. With the math letters that come with every Mac.
extension Equation {
    /// Black on white, sharp in print. An M is as high as in text of 24.
    public func picture(scale: CGFloat = 4) -> CGImage? {
        let box = Self.box(whole, 24, true), edge: CGFloat = 12
        let w = Int(((box.width + edge * 2) * scale).rounded(.up)), h = Int(((box.up + box.down + edge * 2) * scale).rounded(.up))
        guard box.width > 0, w < 16_000, h < 16_000, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(CGColor(gray: 1, alpha: 1)); c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.scaleBy(x: scale, y: scale)
        c.setFillColor(CGColor(gray: 0, alpha: 1)); c.setStrokeColor(CGColor(gray: 0, alpha: 1))
        box.draw(c, CGPoint(x: edge, y: edge + box.down))
        return c.makeImage()
    }

    /// For a page of a PDF, where it stays sharp at every size.
    func drawn(_ size: CGFloat) -> Box { Self.box(whole, size, true) }

    /// Says how large it is meant to be, or it would fill a page.
    public func png(scale: CGFloat = 4) -> Data? {
        let data = NSMutableData()
        guard let image = picture(scale: scale), let file = CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, [kCGImagePropertyDPIWidth: 72 * scale, kCGImagePropertyDPIHeight: 72 * scale] as CFDictionary)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }

    // MARK: Boxes

    /// Something drawn from its left end on the line that the letters stand on.
    struct Box {
        var width: CGFloat, up: CGFloat, down: CGFloat
        /// Where the ink of a single sign begins, which for a hat is far above the line.
        var foot: CGFloat = 0
        var draw: (CGContext, CGPoint) -> Void = { _, _ in }
        static func gap(_ w: CGFloat) -> Box { Box(width: w, up: 0, down: 0) }
        func moved(_ x: CGFloat, _ y: CGFloat) -> (CGContext, CGPoint) -> Void { { c, p in draw(c, CGPoint(x: p.x + x, y: p.y + y)) } }
        static func row(_ all: [Box]) -> Box {
            Box(width: all.reduce(0) { $0 + $1.width }, up: all.map(\.up).max() ?? 0, down: all.map(\.down).max() ?? 0) { c, p in
                var x = p.x
                for b in all { b.draw(c, CGPoint(x: x, y: p.y)); x += b.width }
            }
        }
    }

    /// Where the line of a fraction and the middle of a plus stand.
    private static func axis(_ size: CGFloat) -> CGFloat { size * 0.258 }
    private static func line(_ size: CGFloat) -> CGFloat { max(0.6, size * 0.055) }

    private static func letters(_ s: String, _ size: CGFloat) -> Box {
        let font = CTFontCreateWithName("STIXTwoMath-Regular" as CFString, size, nil)
        let text = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font, NSAttributedString.Key(kCTForegroundColorFromContextAttributeName as String): true]))
        let ink = CTLineGetBoundsWithOptions(text, .useGlyphPathBounds), w = CTLineGetTypographicBounds(text, nil, nil, nil)
        return Box(width: max(w, ink.maxX), up: max(0, ink.maxY), down: max(0, -ink.minY), foot: ink.minY) { c, p in c.textPosition = p; CTLineDraw(text, c) }
    }

    /// Names are slanted in an equation, numbers and words are not.
    private static func slanted(_ s: String) -> String {
        guard s.unicodeScalars.count == 1, let u = s.unicodeScalars.first?.value else { return s }
        func at(_ v: UInt32) -> String { String(Character(Unicode.Scalar(v)!)) }
        switch u {
        case 0x68: return "\u{210E}"
        case 0x61...0x7A: return at(0x1D44E + u - 0x61)
        case 0x41...0x5A: return at(0x1D434 + u - 0x41)
        case 0x3B1...0x3C9: return at(0x1D6FC + u - 0x3B1)
        default: return s
        }
    }

    /// As high as what it stands beside, and less wide than it would be if it only grew.
    private static func tall(_ s: String, _ size: CGFloat, _ up: CGFloat, _ down: CGFloat) -> Box {
        let plain = letters(s, size), middle = axis(size), half = max(up - middle, down + middle), need = half * 2, has = plain.up + plain.down
        guard has > 0, need > has * 1.05 else { return plain }
        let y = need / has, x = 1 + (min(y, 4) - 1) * 0.22
        return Box(width: plain.width * x, up: half + middle, down: half - middle) { c, p in
            c.saveGState()
            c.translateBy(x: p.x, y: p.y + middle - half)
            c.scaleBy(x: x, y: y)
            plain.draw(c, CGPoint(x: 0, y: plain.down))
            c.restoreGState()
        }
    }

    private static func box(_ n: Node, _ size: CGFloat, _ isLarge: Bool) -> Box {
        switch n {
        case .name(let s): return letters(slanted(s), size)
        case .number(let s), .words(let s): return letters(s, size)
        case .space: return .gap(size * 0.3)
        case .sign(let s):
            if s == " " { return .gap(size * 0.3) }
            guard isLarge, large.contains(s) || "∫∬∭∮".contains(s) else { return letters(s, size) }
            let big = letters(s, size * ("∫∬∭∮".contains(s) ? 1.9 : 1.4)), lift = axis(size) - (big.up - big.down) / 2
            return Box(width: big.width, up: big.up + lift, down: big.down - lift, draw: big.moved(0, lift))
        case .row(let r): return .row(spacedOut(r, size, isLarge))
        case .fraction(let a, let b, let hasLine):
            let small = isLarge ? size : size * 0.8, top = box(a, small, false), low = box(b, small, false), t = line(size), gap = size * 0.16, middle = axis(size), w = max(top.width, low.width) + size * 0.16, pad = size * 0.06
            let above = middle + t / 2 + gap + top.down, below = middle - t / 2 - gap - low.up
            return Box(width: w + pad * 2, up: above + top.up, down: low.down - below) { c, p in
                top.draw(c, CGPoint(x: p.x + pad + (w - top.width) / 2, y: p.y + above))
                low.draw(c, CGPoint(x: p.x + pad + (w - low.width) / 2, y: p.y + below))
                if hasLine { c.fill(CGRect(x: p.x + pad, y: p.y + middle - t / 2, width: w, height: t)) }
            }
        case .root(let a, let d):
            let inner = box(a, size, isLarge), t = line(size), up = max(inner.up, size * 0.5) + size * 0.14, down = inner.down + size * 0.06, sign = size * 0.56, degree = d.map { box($0, size * 0.55, false) }
            let before = max(0, (degree?.width ?? 0) - sign * 0.42)
            let middle = -down + (up + down) * 0.52
            return Box(width: before + sign + inner.width + size * 0.08, up: max(up + t, degree.map { middle + size * 0.12 + $0.up + $0.down } ?? 0), down: down) { c, p in
                let x = p.x + before
                c.saveGState()
                c.setLineWidth(t); c.setLineJoin(.miter); c.setLineCap(.butt)
                c.move(to: CGPoint(x: x + sign * 0.06, y: p.y + middle - size * 0.07)); c.addLine(to: CGPoint(x: x + sign * 0.24, y: p.y + middle))
                c.addLine(to: CGPoint(x: x + sign * 0.52, y: p.y - down + t)); c.addLine(to: CGPoint(x: x + sign * 0.96, y: p.y + up)); c.addLine(to: CGPoint(x: x + sign + inner.width + size * 0.06, y: p.y + up))
                c.strokePath()
                // The stroke down is the heavy one, as a pen would draw it.
                c.setLineWidth(t * 1.9)
                c.move(to: CGPoint(x: x + sign * 0.24, y: p.y + middle)); c.addLine(to: CGPoint(x: x + sign * 0.5, y: p.y - down + t * 1.6)); c.strokePath()
                c.restoreGState()
                inner.draw(c, CGPoint(x: x + sign, y: p.y))
                if let degree { degree.draw(c, CGPoint(x: p.x + max(0, sign * 0.42 - degree.width), y: p.y + middle + size * 0.12 + degree.down)) }
            }
        case .scripts(let base, let low, let high):
            let b = box(base, size, isLarge), l = low.map { box($0, size * 0.7, false) }, h = high.map { box($0, size * 0.7, false) }
            var isOver = false
            switch base {
            case .sign(let s): isOver = isLarge && large.contains(s)
            case .words(let s): isOver = isLarge && limits.contains(s)
            case .over: isOver = true
            default: break
            }
            let gap = size * 0.12
            if isOver {
                let w = max(b.width, l?.width ?? 0, h?.width ?? 0), lowAt = -b.down - gap - (l?.up ?? 0), highAt = b.up + gap + (h?.down ?? 0)
                return Box(width: w, up: h.map { highAt + $0.up } ?? b.up, down: l.map { $0.down - lowAt } ?? b.down) { c, p in
                    b.draw(c, CGPoint(x: p.x + (w - b.width) / 2, y: p.y))
                    if let l { l.draw(c, CGPoint(x: p.x + (w - l.width) / 2, y: p.y + lowAt)) }
                    if let h { h.draw(c, CGPoint(x: p.x + (w - h.width) / 2, y: p.y + highAt)) }
                }
            }
            var highAt = max(size * 0.36, b.up - size * 0.3), lowAt = -max(size * 0.17, b.down + size * 0.1)
            if let l, let h { let free = (highAt - h.down) - (lowAt + l.up); if free < size * 0.1 { highAt += (size * 0.1 - free) / 2; lowAt -= (size * 0.1 - free) / 2 } }
            // What stands below an integral is set back along its slant.
            var back: CGFloat = 0
            if case .sign(let s) = base, "∫∬∭∮".contains(s) { back = b.width * 0.32 }
            let x = b.width + size * 0.04, (up, down) = (highAt, lowAt)
            return Box(width: x + max((l?.width ?? 0) - back, h?.width ?? 0) + size * 0.04, up: max(b.up, h.map { up + $0.up } ?? 0), down: max(b.down, l.map { $0.down - down } ?? 0)) { c, p in
                b.draw(c, p)
                if let l { l.draw(c, CGPoint(x: p.x + x - back, y: p.y + down)) }
                if let h { h.draw(c, CGPoint(x: p.x + x, y: p.y + up)) }
            }
        case .over(let a, let mark, let isBelow):
            let inner = box(a, size, isLarge), gap = size * 0.08, t = line(size)
            guard !mark.isEmpty else { return inner }
            if "¯‾_̲̅".contains(mark) {
                let y = isBelow ? -inner.down - gap - t : inner.up + gap
                return Box(width: inner.width, up: isBelow ? inner.up : y + t, down: isBelow ? -y : inner.down) { c, p in inner.draw(c, p); c.fill(CGRect(x: p.x, y: p.y + y, width: inner.width, height: t)) }
            }
            let sign = letters(mark, size * 0.8), isWide = "→←↔⏞⏟︷︸⏜⏝".contains(mark), high = sign.up - sign.foot, w = max(inner.width, isWide ? size * 0.6 : sign.width), k = isWide ? w / max(1, sign.width) : 1
            let y = isBelow ? -inner.down - gap - high : inner.up + gap
            return Box(width: w, up: isBelow ? inner.up : y + high, down: isBelow ? -y : inner.down) { c, p in
                inner.draw(c, CGPoint(x: p.x + (w - inner.width) / 2, y: p.y))
                c.saveGState()
                c.translateBy(x: p.x + (w - sign.width * k) / 2, y: p.y + y); c.scaleBy(x: k, y: 1)
                sign.draw(c, CGPoint(x: 0, y: -sign.foot))
                c.restoreGState()
            }
        case .fenced(let a, let inner, let b):
            let i = box(inner, size, isLarge), up = max(i.up, size * 0.6), down = max(i.down, size * 0.12), pad = size * 0.03
            return .row([a].filter { !$0.isEmpty }.map { tall($0, size, up, down) } + [.gap(pad), i, .gap(pad)] + [b].filter { !$0.isEmpty }.map { tall($0, size, up, down) })
        case .grid(let rows):
            let all = rows.map { $0.map { box($0, size, false) } }, n = all.map(\.count).max() ?? 0
            guard n > 0 else { return .gap(0) }
            let widths = (0..<n).map { k in all.map { k < $0.count ? $0[k].width : 0 }.max() ?? 0 }
            // Lines set below each other at their equals sign, and not a matrix.
            let isAligned = n == 2 && rows.contains { $0.count == 2 && starts($0[1]) }
            let between = isAligned ? size * 0.05 : size * 0.8, apart = size * 0.35
            let heights = all.map { r in (up: max(size * 0.6, r.map(\.up).max() ?? 0), down: max(size * 0.15, r.map(\.down).max() ?? 0)) }
            let high = heights.reduce(0) { $0 + $1.up + $1.down } + apart * CGFloat(all.count - 1), top = axis(size) + high / 2
            return Box(width: widths.reduce(0, +) + between * CGFloat(n - 1), up: top, down: high - top) { c, p in
                var y = p.y + top
                for (r, h) in zip(all, heights) {
                    var x = p.x
                    for (k, cell) in r.enumerated() { cell.draw(c, CGPoint(x: x + (isAligned ? k == 0 ? widths[0] - cell.width : 0 : (widths[k] - cell.width) / 2), y: y - h.up)); x += widths[k] + between }
                    y -= h.up + h.down + apart
                }
            }
        }
    }

    private static func starts(_ n: Node) -> Bool { switch n { case .sign(let s): spaced.contains(s); case .row(let r): r.first.map(starts) ?? false; default: false } }

    /// Room round an equals sign or a plus, but not where a minus only belongs to its number, and none in small print.
    private static func spacedOut(_ r: [Node], _ size: CGFloat, _ isLarge: Bool) -> [Box] {
        func sign(_ n: Node) -> String? { switch n { case .sign(let s): s; case .scripts(.sign(let s), _, _): s; default: nil } }
        var out: [Box] = []
        for (i, n) in r.enumerated() {
            let b = box(n, size, isLarge), s = sign(n), before = i > 0 ? sign(r[i - 1]) : nil
            if let s, spaced.contains(s), size > 17 {
                let isOwn = "+−-±∓".contains(s) && (i == 0 || before.map { spaced.contains($0) || "([{,".contains($0) } == true)
                let room = isOwn ? 0 : size * ("+−±∓×÷∧∨∩∪".contains(s) ? 0.2 : 0.27)
                out += [.gap(i == 0 && isOwn ? 0 : room), b, .gap(room)]
            } else if s == "," || s == ";" { out += [b, .gap(size * 0.17)] }
            else if case .words(let w) = n, w.count > 1, i + 1 < r.count { if case .fenced = r[i + 1] { out.append(b) } else if sign(r[i + 1]) == "(" { out.append(b) } else { out += [b, .gap(size * 0.16)] } }
            else if case .scripts(.words(let w), _, _) = n, w.count > 1 { out += [b, .gap(size * 0.16)] }
            else if let s, large.contains(s) || "∫∬∭∮".contains(s) { out += [b, .gap(size * 0.12)] }
            else { out.append(b) }
        }
        return out
    }
}
