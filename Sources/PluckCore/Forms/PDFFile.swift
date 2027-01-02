import CoreGraphics
import CoreText
import Foundation

/// A PDF of a capture, with its words in it as words. Its pages are as large as paper is where the Mac is.
public enum PDFFile {
    private static let edge: CGFloat = 64, words: CGFloat = 12, gap: CGFloat = 12

    public static func data(_ parts: [Part], paper: CGSize? = nil) -> Data? {
        let size = paper ?? (Locale.current.measurementSystem == .us ? CGSize(width: 612, height: 792) : CGSize(width: 595, height: 842)), out = NSMutableData()
        var box = CGRect(origin: .zero, size: size)
        guard let to = CGDataConsumer(data: out), let c = CGContext(consumer: to, mediaBox: &box, [kCGPDFContextCreator: "Pluck"] as CFDictionary) else { return nil }
        let wide = size.width - 2 * edge, top = size.height - edge
        var y = top
        func turn() { c.endPDFPage(); c.beginPDFPage(nil); y = top }
        c.beginPDFPage(nil)
        for part in parts {
            switch part {
            case .text(let t): flow(styled(t))
            case .code(let t, _): flow(styled(t, isCode: true))
            case .formula(let f):
                guard let e = Equation(f) else { flow(styled(f, isCode: true)); continue }
                let b = e.drawn(20), z = min(1, wide / max(1, b.width)), high = (b.up + b.down) * z
                if y - high < edge, y < top { turn() }
                c.saveGState()
                c.translateBy(x: size.width / 2 - b.width * z / 2, y: y - b.up * z); c.scaleBy(x: z, y: z)
                b.draw(c, .zero)
                c.restoreGState()
                y -= high + gap
            case .table(let rows): table(rows)
            }
        }
        c.endPDFPage()
        c.closePDF()
        return out as Data

        /// As much as fits on this page, and the rest on the next.
        func flow(_ s: NSAttributedString) {
            guard s.length > 0 else { return }
            let maker = CTFramesetterCreateWithAttributedString(s)
            var at = 0
            while at < s.length {
                var fits = CFRange()
                let used = CTFramesetterSuggestFrameSizeWithConstraints(maker, CFRange(location: at, length: 0), nil, CGSize(width: wide, height: y - edge), &fits)
                guard fits.length > 0 else { if y == top { return }; turn(); continue }
                let high = used.height.rounded(.up) + 1
                CTFrameDraw(CTFramesetterCreateFrame(maker, fits, CGPath(rect: CGRect(x: edge, y: y - high, width: wide, height: high), transform: nil), nil), c)
                at = fits.location + fits.length
                y -= high
                if at < s.length { turn() }
            }
            y -= gap
        }

        /// With its heading again on every page.
        func table(_ rows: [[String]]) {
            let n = rows.map(\.count).max() ?? 0, pad: CGFloat = 6
            guard n > 0 else { return }
            let cells = rows.enumerated().map { i, r in (0..<n).map { k in styled(k < r.count ? r[k] : "", isBold: i == 0) } }
            // As wide as its words. What doesn't fit then is shared among those that want more than their part.
            let natural = (0..<n).map { k in (cells.map { ceil(CTLineGetTypographicBounds(CTLineCreateWithAttributedString($0[k]), nil, nil, nil)) }.max() ?? 0) + 2 * pad + 1 }
            var widths = natural, left = wide
            for (i, k) in natural.indices.sorted(by: { natural[$0] < natural[$1] }).enumerated() { widths[k] = min(natural[k], left / CGFloat(n - i)); left -= widths[k] }
            func high(_ r: [NSAttributedString]) -> CGFloat {
                (zip(r, widths).map { s, w in CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterCreateWithAttributedString(s), CFRange(), nil, CGSize(width: w - 2 * pad, height: 10_000), nil).height }.max() ?? 0).rounded(.up) + 2 * pad
            }
            func row(_ r: [NSAttributedString], _ h: CGFloat) {
                var x = edge
                c.setLineWidth(0.5); c.setStrokeColor(CGColor(gray: 0.72, alpha: 1))
                for (s, w) in zip(r, widths) {
                    let cell = CGRect(x: x, y: y - h, width: w, height: h)
                    c.stroke(cell)
                    if s.length > 0 { CTFrameDraw(CTFramesetterCreateFrame(CTFramesetterCreateWithAttributedString(s), CFRange(), CGPath(rect: CGRect(x: x + pad, y: cell.minY, width: w - 2 * pad + 1, height: h - pad), transform: nil), nil), c) }
                    x += w
                }
                y -= h
            }
            let head = high(cells[0])
            for (i, r) in cells.enumerated() {
                let h = min(high(r), top - edge - head)
                if y - h < edge, y < top { turn(); if i > 0 { row(cells[0], head) } }
                row(r, h)
            }
            y -= gap
        }
    }

    private static func styled(_ text: String, isCode: Bool = false, isBold: Bool = false) -> NSAttributedString {
        let font = CTFontCreateUIFontForLanguage(isCode ? .userFixedPitch : isBold ? .emphasizedSystem : .system, isCode ? 10.5 : words, nil)!
        var lead: CGFloat = isCode ? 2.5 : 3
        let look = withUnsafeBytes(of: &lead) { CTParagraphStyleCreate([CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: $0.baseAddress!)], 1) }
        return NSAttributedString(string: text, attributes: [.init(kCTFontAttributeName as String): font, .init(kCTParagraphStyleAttributeName as String): look])
    }
}
