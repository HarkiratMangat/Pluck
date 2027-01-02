import SwiftUI

/// Every icon in Pluck, in two versions. A place chooses one of them and never its own shape or weight: see Icons in docs/design.md.
/// The two are one drawing. Condensed leaves out what nobody would see at its size, and nothing else.
enum Icon: String, CaseIterable {
    case text, picture, again, unsaved, history, added, table, code, sidebar, update, stay, cleanUp, delete, copy, failure, done, shortcuts, terminal, capture
    case formula, link, email, nothing, tip, gear, info, writingTools, open, allowed, missing, remove, becomes, elsewhere, opensList, select, online, offline
    // What kind of change a line of the changelog is.
    case fresh, better, faster, fixed, safe, upkeep
    // The tools of History.
    case bold, italic, underline, format, bullets, pin, pinned, unpin, strikethrough, highlight, sentenceCase, titleCase, upperCase, lowerCase, clearFormat, numbers, indent, outdent, joinLines, blankLines, extraSpaces, quotes, plainText, markdown, paragraph, share, csv, json, word, pdf

    enum Version {
        /// About 14.5 points, lines 1.5: nearly everywhere.
        case regular
        /// About 9 points, lines 1.25: the menu bar, and Capture Text in the menu.
        case condensed
        fileprivate var isCondensed: Bool { self == .condensed }
        fileprivate var line: CGFloat { isCondensed ? 1.25 : 1.5 }
        fileprivate var z: CGFloat { isCondensed ? 9 / 14.5 : 1 }
        fileprivate var side: CGFloat { isCondensed ? 20 : 26 }
    }

    /// In the middle of a canvas. Without a colour it takes that of the text around it.
    func image(_ version: Version = .regular, _ color: NSColor? = nil, canvas: NSSize = NSSize(width: 26, height: 22), marks: CropMarks.Size? = nil) -> NSImage {
        let image = NSImage(size: canvas, flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            (color ?? .black).set()
            if let marks { let side = marks.box; CropMarks.stroke(around: CGRect(x: r.midX - side / 2, y: r.midY - side / 2, width: side, height: side), marks) }
            draw(in: c, at: CGPoint(x: r.midX, y: r.midY), version)
            return true
        }
        image.isTemplate = color == nil
        return image
    }

    /// Fills the shape of the icon with the colour that is set.
    func draw(in c: CGContext, at middle: CGPoint, _ version: Version, scale: CGSize = CGSize(width: 1, height: 1)) {
        let side = version.side, r = CGRect(x: middle.x - side / 2 * scale.width, y: middle.y - side / 2 * scale.height, width: side * scale.width, height: side * scale.height)
        c.saveGState()
        c.interpolationQuality = .high
        c.clip(to: r, mask: Self.stencil(self, version))
        c.fill(r)
        c.restoreGState()
    }

    /// Draws the ones a capture usually ends with ahead of time. Only Pluck's own: Apple's would bring 2 MB of symbols along, and
    /// take 2 ms when they are first needed.
    static func warm() { for icon in [text, picture, again] { _ = stencil(icon, .regular); _ = stencil(icon, .condensed) } }

    /// Each is drawn once, large, and kept: 24 KB, and only those that were needed.
    private static let kept = NSCache<NSString, CGImage>()
    private static func stencil(_ icon: Icon, _ v: Version) -> CGImage {
        let key = "\(icon.rawValue)\(v.isCondensed)" as NSString
        if let ready = kept.object(forKey: key) { return ready }
        let scale: CGFloat = 6, side = Int(v.side * scale), old = NSGraphicsContext.current
        let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        c.scaleBy(x: scale, y: scale)
        c.translateBy(x: v.side / 2, y: v.side / 2)
        c.interpolationQuality = .high
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        NSColor.white.set()
        drawing(icon, v)
        NSGraphicsContext.current = old
        let image = c.makeImage()!
        kept.setObject(image, forKey: key)
        return image
    }
}

/// The small ones that belong to a control, such as the arrow of a list: the regular drawing, 8 to 12 points large.
struct ControlIcon: View {
    var icon: Icon
    init(_ icon: Icon) { self.icon = icon }
    private var scale: CGFloat { [.opensList: 0.7, .becomes: 0.72, .done: 0.73, .elsewhere: 0.8, .nothing: 0.86][icon] ?? 0.9 }
    private var size: CGSize { icon == .opensList ? CGSize(width: 9, height: 12) : CGSize(width: 16, height: 16) }
    var body: some View {
        let image = NSImage(size: size, flipped: false) { r in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            NSColor.black.set()
            icon.draw(in: c, at: CGPoint(x: r.midX, y: r.midY), .regular, scale: CGSize(width: scale, height: scale))
            return true
        }
        Image(nsImage: image).renderingMode(.template).accessibilityHidden(true)
    }
}

/// An icon among words, in the colour of its place.
struct IconView: View {
    var icon: Icon, version = Icon.Version.regular
    init(_ icon: Icon, _ version: Icon.Version = .regular) { (self.icon, self.version) = (icon, version) }
    var body: some View { Image(nsImage: icon.image(version, canvas: version == .regular ? NSSize(width: 26, height: 22) : NSSize(width: 20, height: 20))).renderingMode(.template).accessibilityHidden(true) }
}

// MARK: The drawings, round the middle of the canvas

private func drawing(_ icon: Icon, _ s: Icon.Version) {
    switch icon {
    case .text: text(s)
    case .picture: picture(s)
    case .again: again(s)
    case .unsaved: clock(s, badge: true)
    case .history: clock(s, badge: false)
    case .added: plus(s)
    case .table: table(s, 2, s.isCondensed ? 2 : 3)
    case .code: code(s)
    case .sidebar: sidebar(s)
    case .update: update(s)
    case .stay: duration(s)
    case .cleanUp: wand(s)
    case .delete: trash(s)
    case .copy: copies(s)
    case .failure: problem(s)
    case .done: tick(s)
    case .shortcuts: command(s)
    case .terminal: terminal(s)
    case .capture: capture(s)
    case .formula: apple("x.squareroot", 16, 13.5, s, s.isCondensed ? .heavy : .semibold)
    case .link: apple("link", 14.5, 14.5, s, .heavy)
    case .email: apple("at", 14.5, 14.5, s, s.isCondensed ? .heavy : .bold)
    case .nothing: apple("magnifyingglass", 14, 14, s, s.isCondensed ? .bold : .medium)
    case .tip: apple("lightbulb", 11.5, 16, s, s.isCondensed ? .heavy : .semibold)
    case .gear: apple("gearshape", 15.5, 15.5, s, s.isCondensed ? .heavy : .bold)
    case .info: apple("info.circle", 14.5, 14.5, s, s.isCondensed ? .heavy : .semibold)
    case .writingTools: apple("apple.writing.tools", 16, 16, s, s.isCondensed ? .heavy : .semibold)
    case .open: apple("safari", 14.5, 14.5, s, s.isCondensed ? .heavy : .semibold)
    case .allowed: apple("checkmark.shield", 14.5, 16, s, s.isCondensed ? .heavy : .medium)
    case .missing: apple("xmark.shield", 14.5, 16, s, s.isCondensed ? .heavy : .medium)
    case .remove: apple("minus.circle", 14.5, 14.5, s, s.isCondensed ? .heavy : .semibold)
    case .becomes: apple("arrow.right", 14, 12, s, s.isCondensed ? .bold : .medium)
    case .elsewhere: apple("arrow.up.right", 11.5, 11.5, s, s.isCondensed ? .bold : .regular)
    case .opensList: apple("chevron.down", 11.5, 7, s, s.isCondensed ? .heavy : .semibold)
    case .select: apple("checkmark.circle", 14.5, 14.5, s, s.isCondensed ? .heavy : .semibold)
    case .online: apple("wifi", 15.5, 11.5, s, s.isCondensed ? .heavy : .bold)
    case .offline: apple("wifi.slash", 15.5, 13.5, s, s.isCondensed ? .heavy : .bold)
    case .fresh: sparkles(s)
    case .better: chevrons(s)
    case .faster: bolt(s)
    case .fixed: apple("ladybug", 14.1, 14.6, s, s.isCondensed ? .heavy : .bold)
    case .safe: keyhole(s)
    case .upkeep: brackets(s)
    case .bold: apple("bold", 10.5, 13, s, .light)
    case .italic: apple("italic", 9, 13, s, s.isCondensed ? .semibold : .regular)
    case .underline: apple("underline", 10.5, 15, s, s.isCondensed ? .semibold : .regular)
    case .format: apple("textformat", 17, 11.5, s, s.isCondensed ? .bold : .medium)
    case .bullets: apple("list.bullet", 15, 12, s, s.isCondensed ? .heavy : .semibold)
    case .pin: apple("pin", 10.5, 15, s, .heavy)
    case .pinned: apple("pin.fill", 10.5, 15, s, .light)
    case .unpin: apple("pin.slash", 12.5, 15, s, .heavy)
    case .strikethrough: apple("strikethrough", 13, 14, s, s.isCondensed ? .bold : .medium)
    case .highlight: apple("highlighter", 14.5, 15, s, s.isCondensed ? .heavy : .bold)
    case .sentenceCase: apple("textformat.abc", 18, 11, s, .heavy)
    case .titleCase: apple("textformat.alt", 15.5, 11.5, s, s.isCondensed ? .heavy : .semibold)
    case .upperCase: apple("characters.uppercase", 18.5, 10, s, .heavy)
    case .lowerCase: apple("characters.lowercase", 17, 11, s, .heavy)
    case .clearFormat: apple("eraser", 15, 14, s, s.isCondensed ? .heavy : .bold)
    case .numbers: apple("list.number", 15, 13, s, .heavy)
    case .indent: apple("increase.indent", 15, 12, s, s.isCondensed ? .heavy : .bold)
    case .outdent: apple("decrease.indent", 15, 12, s, s.isCondensed ? .heavy : .bold)
    case .joinLines: apple("text.justify", 14.5, 12, s, s.isCondensed ? .heavy : .medium)
    case .blankLines: apple("arrow.down.and.line.horizontal.and.arrow.up", 13, 16, s, s.isCondensed ? .bold : .semibold)
    case .extraSpaces: apple("arrow.right.and.line.vertical.and.arrow.left", 16.5, 13, s, s.isCondensed ? .heavy : .bold)
    case .quotes: apple("quote.closing", 14, 11, s, .light)
    case .plainText: apple("doc.plaintext", 12.5, 15.5, s, s.isCondensed ? .heavy : .medium)
    case .markdown: apple("number", 13.5, 13.5, s, s.isCondensed ? .semibold : .regular)
    case .csv: apple("rectangle.split.3x1", 16, 12.5, s, s.isCondensed ? .heavy : .medium)
    case .json: apple("curlybraces", 14.5, 14, s, s.isCondensed ? .heavy : .semibold)
    case .word: apple("doc.richtext", 12.5, 15.5, s, s.isCondensed ? .heavy : .medium)
    case .pdf: apple("doc", 12.5, 15.5, s, s.isCondensed ? .heavy : .medium)
    case .paragraph: apple("paragraphsign", 11, 13.5, s, .light)
    case .share: apple("square.and.arrow.up", 13, 16.5, s, s.isCondensed ? .heavy : .medium)
    }
}

private func stroke(_ p: NSBezierPath, _ w: CGFloat, _ cap: NSBezierPath.LineCapStyle = .round) { p.lineWidth = w; p.lineCapStyle = cap; p.lineJoinStyle = .round; p.stroke() }
private func path(_ q: [(CGFloat, CGFloat)]) -> NSBezierPath { let p = NSBezierPath(); for (i, a) in q.enumerated() { let n = NSPoint(x: a.0, y: a.1); i == 0 ? p.move(to: n) : p.line(to: n) }; return p }
private func box(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ r: CGFloat = 0) -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), xRadius: r, yRadius: r) }
private func circle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> NSBezierPath { NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)) }
private func arc(_ o: NSPoint, _ r: CGFloat, _ a: CGFloat, _ b: CGFloat) -> NSBezierPath { let p = NSBezierPath(); p.appendArc(withCenter: o, radius: r, startAngle: a, endAngle: b, clockwise: true); return p }
private func frame(_ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat, _ r: CGFloat, _ w: CGFloat) { stroke(box(x0 + w / 2, y0 + w / 2, x1 - w / 2, y1 - w / 2, r - w / 2), w) }
private func inside(_ p: NSBezierPath, _ body: () -> Void) { NSGraphicsContext.saveGraphicsState(); p.addClip(); body(); NSGraphicsContext.restoreGraphicsState() }
private func clear(_ body: () -> Void) { NSColor.black.set(); body(); NSColor.white.set() }

/// A symbol of Apple's, as large as fits, what is really drawn of it in the middle: macOS leaves uneven room around each. It is
/// drawn at 100 points and made smaller, since macOS stretches a small one to whole points, by up to an eighth. The weights are
/// the ones whose lines come closest to those of the version, measured.
private func apple(_ name: String, _ w: CGFloat, _ h: CGFloat, _ s: Icon.Version, _ weight: NSFont.Weight, lift: CGFloat = 0) {
    let k: CGFloat = 2, white = NSImage.SymbolConfiguration(paletteColors: [.white])
    guard let here = NSGraphicsContext.current else { return }
    if #unavailable(macOS 15), name == "textformat.abc" { return words(name, w * s.z, h * s.z) }
    guard let i = NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(.init(pointSize: 100, weight: weight).applying(white)) else { return words(name, w * s.z, h * s.z) }
    let across = Int((i.size.width + 8) * k), high = Int((i.size.height + 8) * k)
    guard let c = CGContext(data: nil, width: across, height: high, bitsPerComponent: 8, bytesPerRow: across * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
    c.scaleBy(x: k, y: k)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
    i.draw(in: NSRect(x: 4, y: 4, width: i.size.width, height: i.size.height))
    NSGraphicsContext.current = here
    let d = c.data!.assumingMemoryBound(to: UInt8.self)
    var x0 = across, x1 = 0, y0 = high, y1 = 0
    for y in 0..<high { for x in 0..<across where d[(y * across + x) * 4 + 3] > 100 { x0 = min(x0, x); x1 = max(x1, x + 1); y0 = min(y0, y); y1 = max(y1, y + 1) } }
    guard x1 > x0, let drawn = c.makeImage() else { return }
    let z = min(w / CGFloat(x1 - x0), h / CGFloat(y1 - y0)) * s.z
    here.cgContext.draw(drawn, in: CGRect(x: -CGFloat(x0 + x1) / 2 * z, y: lift * s.z - (CGFloat(high) - CGFloat(y0 + y1) / 2) * z, width: CGFloat(across) * z, height: CGFloat(high) * z))
}
/// macOS 14 has no symbols for upper and lower case, and draws the one for sentences just like lower case.
private func words(_ name: String, _ w: CGFloat, _ h: CGFloat) {
    guard let says = ["characters.uppercase": "ABC", "characters.lowercase": "abc", "textformat.abc": "Abc"][name] else { return }
    let t = NSAttributedString(string: says, attributes: [.font: NSFont.systemFont(ofSize: h, weight: .bold), .foregroundColor: NSColor.white]), size = t.size()
    t.draw(at: NSPoint(x: -size.width / 2, y: -size.height / 2))
}

/// A paragraph, as on the slip in the logo: its last line is short.
/// Filled bars are a little thicker than outlines, or they look thinner: 2 and 1.5. Between small marks the three stand a
/// quarter point low, on whole pixels, which also suits a drawing whose lower right is empty.
private func text(_ s: Icon.Version) {
    let w: CGFloat = s.isCondensed ? 9 : 15, short: CGFloat = s.isCondensed ? 5.5 : 9, step: CGFloat = s.isCondensed ? 3 : 4.5, t: CGFloat = s.isCondensed ? 1.5 : 2, y0: CGFloat = s.isCondensed ? -0.25 : 0
    for i in 0..<3 { let y = y0 + step * CGFloat(1 - i); box(-w / 2, y - t / 2, -w / 2 + (i == 2 ? short : w), y + t / 2, t / 2).fill() } }
/// Condensed is a little squarer, which leaves the two mountains more height.
private func picture(_ s: Icon.Version) {
    let w: CGFloat = s.isCondensed ? 10 : 16, h: CGFloat = s.isCondensed ? 9 : 13, r: CGFloat = s.isCondensed ? 2 : 2.75, x = -w / 2, y = -h / 2
    frame(x, y, -x, -y, r, s.line); circle(x + w * 0.32, y + h * 0.67, s.isCondensed ? 1.05 : 1.5).fill()
    let p = path([(x, y), (x, y + h * 0.24), (x + w * 0.27, y + h * 0.44), (x + w * 0.42, y + h * 0.31), (x + w * 0.66, y + h * 0.60), (-x, y + h * 0.28), (-x, y)]); p.close()
    inside(box(x, y, -x, -y, r)) { p.fill() } }
/// A header and cells that are all equally large.
private func table(_ s: Icon.Version, _ across: Int, _ down: Int) {
    let w: CGFloat = s.isCondensed ? 10 : 16, h: CGFloat = s.isCondensed ? 8.5 : 13, r: CGFloat = s.isCondensed ? 1.75 : 2.75, head: CGFloat = s.isCondensed ? 2.1 : 3.25, x = w / 2, y = h / 2
    frame(-x, -y, x, y, r, s.line); let cw = (w - 2 * s.line - CGFloat(across - 1)) / CGFloat(across), ch = (h - s.line - head - CGFloat(down - 1)) / CGFloat(down)
    inside(box(-x, -y, x, y, r)) { box(-x, y - head, x, y).fill(); for i in 1..<across { let k = CGFloat(i), a = -x + s.line + k * cw + k - 1; box(a, -y, a + 1, y - head).fill() }; for i in 1..<down { let k = CGFloat(i), b = -y + s.line + k * ch + k - 1; box(-x, b, x, b + 1).fill() } } }
private func code(_ s: Icon.Version) {
    let e: CGFloat = s.isCondensed ? 4 : 6.5, k: CGFloat = s.isCondensed ? 0.5 : 1, line: CGFloat = s.isCondensed ? 1 : 1.5, dot: CGFloat = s.isCondensed ? 1 : 1.5, m = (e - dot) / 2
    for (x, y) in [(-k - e, k), (k, k), (-k - e, -k - e)] { frame(x, y, x + e, y + e, s.isCondensed ? 1.1 : 1.75, line); box(x + m, y + m, x + m + dot, y + m + dot).fill() }
    // The fourth corner is a chequerboard of five squares that touch.
    let q: CGFloat = s.isCondensed ? 1.5 : 2, step: CGFloat = s.isCondensed ? 1.25 : 2, top = s.isCondensed ? -k - 1.5 : -3
    for (i, j) in [(0.0, 0.0), (2, 0), (1, 1), (0, 2), (2, 2)] { let x = k + CGFloat(i) * step, y = top - CGFloat(j) * step; box(x, y, x + q, y + q, s.isCondensed ? 0.25 : 0.4).fill() } }
private func plus(_ s: Icon.Version) { let l: CGFloat = s.isCondensed ? 4 : 6.5, t: CGFloat = s.isCondensed ? 0.75 : 1; box(-l, -t, l, t, t).fill(); box(-t, -l, t, l, t).fill() }
private func sidebar(_ s: Icon.Version) { if s.isCondensed { frame(-5, -4, 5, 4, 1.75, s.line); box(-1.75, -4, -0.75, 4).fill(); return }  // Condensed: no lines in the sidebar.
    frame(-8, -6.5, 8, 6.5, 2.75, s.line); box(-2.5, -6.5, -1.5, 6.5).fill(); for y in [-3.5, -1, 1.5] { box(-5.5, y, -4, y + 1.5).fill() } }
/// The tip of every round arrow: a triangle with soft corners that lies along the ring, as in Apple's two arrows for an update.
/// Its middle is at `a` degrees. Half a line outside the ring's own middle, or it looks as if it leans inwards.
private func tip(_ s: Icon.Version, _ o: NSPoint, _ r: CGFloat, _ a: CGFloat, clockwise: Bool = true) {
    let w: CGFloat = s.isCondensed ? 3.5 : 4.25, h: CGFloat = s.isCondensed ? 2.5 : 3, soft: CGFloat = s.isCondensed ? 0.3 : 0.38, t = a * .pi / 180, out = r + (s.isCondensed ? 0.1 : 0.2)
    let p = NSPoint(x: o.x + cos(t) * out, y: o.y + sin(t) * out), k: CGFloat = clockwise ? 1 : -1, d = NSPoint(x: sin(t) * k, y: -cos(t) * k), n = NSPoint(x: cos(t), y: sin(t))
    func q(_ along: CGFloat, _ side: CGFloat) -> (CGFloat, CGFloat) { (p.x + d.x * along + n.x * side, p.y + d.y * along + n.y * side) }
    let back = -h * 0.37 + soft, front = h * 0.63 - soft * 1.55, side = w / 2 - soft * 1.75
    let shape = path([q(back, -side), q(back, side), q(front, 0)]); shape.close(); shape.fill(); stroke(shape, soft * 2)
}
/// How many degrees of a ring some points are.
private func degrees(_ l: CGFloat, _ r: CGFloat) -> CGFloat { l / r * 180 / .pi }
/// Once more: a round arrow whose way back is broken up, into three dashes, or two where it is condensed.
private func again(_ s: Icon.Version) {
    let r: CGFloat = s.isCondensed ? 3.6 : 5.8, a: CGFloat = 90, o = NSPoint(x: 0, y: s.isCondensed ? -0.6 : -0.75), dash: CGFloat = s.isCondensed ? 1.05 : 1.45, n = s.isCondensed ? 2 : 3
    let half = degrees(dash / 2, r), room = degrees(s.line * 1.05, r), cap = degrees(s.line / 2, r), first = a - degrees(s.isCondensed ? 1.6 : 1.95, r) - room - cap - half, step = 2 * half + 2 * cap + room
    for i in 0..<n { let c = first - CGFloat(i) * step; stroke(arc(o, r, c + half, c - half), s.line) }
    stroke(arc(o, r, first - CGFloat(n) * step + half + 360, a + degrees(0.9, r)), s.line); tip(s, o, r, a) }
private func hands(_ s: Icon.Version, _ o: NSPoint, _ r: CGFloat, both: Bool = true) { stroke(path([(o.x, o.y + 0.55 * r), (o.x, o.y), (o.x + 0.38 * r, o.y - 0.22 * r)]), s.line * 0.95) }
/// The clock that runs backwards. With a badge: this one leaves no history.
private func clock(_ s: Icon.Version, badge: Bool) {
    let r: CGFloat = s.isCondensed ? (badge ? 3.4 : 3.7) : (badge ? 5.7 : 6.1), o = badge ? NSPoint(x: s.isCondensed ? -0.55 : -0.7, y: s.isCondensed ? 0.8 : 1) : NSPoint(x: s.isCondensed ? 0.45 : 0.6, y: 0)
    // Condensed, with a badge, the room before the tail is smaller, or nothing of the tail would be left.
    stroke(arc(o, r, 180 - degrees(0.9, r), -180 + degrees(s.isCondensed && badge ? 1.6 + s.line * 1.25 : (s.isCondensed ? 1.6 : 1.9) + s.line * 2, r)), s.line); tip(s, o, r, 180, clockwise: false); hands(s, o, r)
    if badge { let R: CGFloat = s.isCondensed ? 2.4 : 3.5, b = NSPoint(x: o.x + r * (s.isCondensed ? 1 : 0.93), y: o.y - r * (s.isCondensed ? 1.02 : 0.93)), x = R * 0.36; clear { circle(b.x, b.y, R + s.line * 0.6).fill() }; circle(b.x, b.y, R).fill(); clear { for k in [-1.0, 1.0] { stroke(path([(b.x - x, b.y - x * k), (b.x + x, b.y + x * k)]), s.line * 0.8) } } } }
/// Two round arrows after each other.
private func update(_ s: Icon.Version) { let r: CGFloat = s.isCondensed ? 3.7 : 5.9, o = NSPoint(x: 0, y: 0)
    for a in [0.0, 180] { stroke(arc(o, r, a + (s.isCondensed ? 128 : 133), a + degrees(0.9, r)), s.line); tip(s, o, r, a) } }
/// How long: a clock with the same hands as History.
private func duration(_ s: Icon.Version) { let r: CGFloat = s.isCondensed ? 3.9 : 6.5; stroke(circle(0, 0, r), s.line); hands(s, NSPoint(x: 0, y: 0), r) }
/// A star as in Apple's wand: four points that curve in, with soft ends.
private func star(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) { let p = NSBezierPath(), soft = r * 0.1, e = r - soft, k = r * 0.17; p.move(to: .init(x: x, y: y + e))
    for (a, b) in [(NSPoint(x: x + e, y: y), NSPoint(x: x + k, y: y + k)), (NSPoint(x: x, y: y - e), NSPoint(x: x + k, y: y - k)), (NSPoint(x: x - e, y: y), NSPoint(x: x - k, y: y - k)), (NSPoint(x: x, y: y + e), NSPoint(x: x - k, y: y + k))] { p.curve(to: a, controlPoint1: b, controlPoint2: b) }; p.close(); p.fill(); stroke(p, soft * 2) }
/// Something new: a large star on the left and two small ones on the right, with soft tips.
private func sparkles(_ s: Icon.Version) { let k = 0.9554 * s.z
    for (x, y, r, soft, c) in [(-1.5, -0.35, 6.85, 0.75, 1.25), (5.65, 4.1, 2.25, 0.7, 0.2), (5.65, -5.2, 2.7, 0.75, 0.25)] as [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] {
        let p = NSBezierPath(), e = r - soft
        func at(_ dx: CGFloat, _ dy: CGFloat) -> NSPoint { NSPoint(x: (x + dx) * k, y: (y + dy) * k) }
        p.move(to: at(0, e)); p.curve(to: at(e, 0), controlPoint: at(c, c)); p.curve(to: at(0, -e), controlPoint: at(c, -c)); p.curve(to: at(-e, 0), controlPoint: at(-c, -c)); p.curve(to: at(0, e), controlPoint: at(-c, c))
        p.close(); p.fill(); stroke(p, soft * 2 * k) } }
private func bolt(_ s: Icon.Version) { let p = path([(1.6, 8), (-5.4, -1.2), (-0.8, -1.2), (-1.6, -8), (5.4, 1.2), (0.8, 1.2)].map { ($0.0 * s.z, $0.1 * s.z) }); p.close(); stroke(p, s.line) }
/// A shield as in Apple's, with a keyhole, which Apple has only for locks.
private func keyhole(_ s: Icon.Version) { let k = 1.0301 * s.z, p = NSBezierPath()
    func at(_ x: CGFloat, _ y: CGFloat) -> NSPoint { NSPoint(x: x * k, y: y * k) }
    p.move(to: at(0, 7.1)); p.line(to: at(5.6, 5)); p.line(to: at(5.6, 0.4)); p.curve(to: at(0, -7.1), controlPoint1: at(5.6, -3.3), controlPoint2: at(3.3, -5.7))
    p.curve(to: at(-5.6, 0.4), controlPoint1: at(-3.3, -5.7), controlPoint2: at(-5.6, -3.3)); p.line(to: at(-5.6, 5)); p.close(); stroke(p, s.line)
    circle(0, 1.6 * k, 1.65 * k).fill()
    let foot = path([(-0.4 * k, k), (0.4 * k, k), (0.94 * k, -2.4 * k), (-0.94 * k, -2.4 * k)]); foot.close(); foot.fill(); stroke(foot, 0.3 * k) }
/// Two chevrons, line for line as in Apple's chevron.up.2, which macOS 14 doesn't have.
private func chevrons(_ s: Icon.Version) { for y in [6.77, -0.43] as [CGFloat] { stroke(path([(-6.25, y - 6.39), (0, y), (6.25, y - 6.39)].map { ($0.0 * s.z, $0.1 * s.z) }), s.line) } }
private func brackets(_ s: Icon.Version) { for q in [[(-4.4, 3.7), (-8, 0), (-4.4, -3.7)], [(4.4, 3.7), (8, 0), (4.4, -3.7)], [(1.35, 5.4), (-1.35, -5.4)]] as [[(CGFloat, CGFloat)]] { stroke(path(q.map { ($0.0 * s.z, $0.1 * s.z) }), s.line) } }
/// Condensed: as in Apple's, the handle is hollow and the tip is solid, and there are three stars.
private func wand(_ s: Icon.Version) { if s.isCondensed { stroke(path([(-2.75, 3.35), (3.65, -3.7)]), 2.35); clear { stroke(path([(-0.35, 0.71), (3.65, -3.7)]), 0.75) }; star(2.7, 2.8, 2.15); star(-3.3, -1.2, 1.6); star(-1.6, -3.75, 1.1) } else { apple("wand.and.stars", 15, 15, s, .heavy) } }
/// Condensed: two pairs of lines that cross, and three quarters of a ring at each end, so that nothing fills up.
private func command(_ s: Icon.Version) { if s.isCondensed { let c: CGFloat = 1.35, r: CGFloat = 1.26, l = c + r, p = NSBezierPath()
    for k in [-c, c] { p.move(to: .init(x: k, y: -l)); p.line(to: .init(x: k, y: l)); p.move(to: .init(x: -l, y: k)); p.line(to: .init(x: l, y: k)) }
    for (x, y, a) in [(1.0, 1.0, 180.0), (-1, 1, 270), (-1, -1, 0), (1, -1, 90)] { let q = NSBezierPath(); q.appendArc(withCenter: .init(x: x * l, y: y * l), radius: r, startAngle: a, endAngle: a - 270, clockwise: true); p.append(q) }
    stroke(p, 1.15, .butt) } else { apple("command", 13.5, 13.5, s, .medium) } }
/// A window with the sign that waits for words, and a line for them.
private func terminal(_ s: Icon.Version) { let z: CGFloat = s.isCondensed ? 0.62 : 1
    s.isCondensed ? frame(-5, -4.25, 5, 4.25, 2, s.line) : frame(-8, -6.5, 8, 6.5, 2.75, s.line)
    stroke(path([(-4.4 * z, 2.6 * z), (-1.7 * z, 0), (-4.4 * z, -2.6 * z)]), s.line); stroke(path([(0.2 * z, -2.7 * z), (3.8 * z, -2.7 * z)]), s.line) }
/// The corners of a selection round two lines of text. Crop marks would need more room than the icons beside it have.
private func capture(_ s: Icon.Version) { let z = s.z, x: CGFloat = 7.25, y: CGFloat = 6.75, l: CGFloat = 3.4, r: CGFloat = 2
    for (a, b) in [(1.0, 1.0), (1, -1), (-1, -1), (-1, 1)] as [(CGFloat, CGFloat)] { let p = NSBezierPath(); p.move(to: .init(x: a * x * z, y: b * (y - l) * z)); p.line(to: .init(x: a * x * z, y: b * (y - r) * z))
        p.curve(to: .init(x: a * (x - r) * z, y: b * y * z), controlPoint1: .init(x: a * x * z, y: b * (y - r * 0.45) * z), controlPoint2: .init(x: a * (x - r * 0.45) * z, y: b * y * z)); p.line(to: .init(x: a * (x - l) * z, y: b * y * z)); stroke(p, s.line) }
    stroke(path([(-3.4 * z, 1.7 * z), (3.4 * z, 1.7 * z)]), s.line); stroke(path([(-3.4 * z, -1.9 * z), (1.2 * z, -1.9 * z)]), s.line) }
/// A tick. Its arms have the same angles in both versions, 57.3 and 50.8 degrees: those of Apple's heavier one, which feel natural.
private func tick(_ s: Icon.Version) { let l: CGFloat = s.isCondensed ? 7.9 : 13, k: CGFloat = s.isCondensed ? 4 : 6.7, a = 57.3 * CGFloat.pi / 180, b = 50.8 * CGFloat.pi / 180, w = l * cos(a) + k * cos(b), h = l * sin(a), x = -w / 2 + k * cos(b), y = -h / 2
    stroke(path([(x - k * cos(b), y + k * sin(b)), (x, y), (x + l * cos(a), y + h)]), s.isCondensed ? 1.35 : 1.6) }
/// Condensed: as tall as the regular one, with thinner lines than Apple's heavy weight has.
private func problem(_ s: Icon.Version) { if s.isCondensed { let a = NSPoint(x: 0, y: 5.2), b = NSPoint(x: 4.75, y: -3.55), c = NSPoint(x: -4.75, y: -3.55), p = NSBezierPath(); p.move(to: .init(x: 0, y: -3.55))
    p.appendArc(from: b, to: a, radius: 0.95); p.appendArc(from: a, to: c, radius: 0.95); p.appendArc(from: c, to: b, radius: 0.95); p.close(); stroke(p, 1.25)
    stroke(path([(0, 1.75), (0, -0.3)]), 1.2); circle(0, -1.8, 0.72).fill() } else { apple("exclamationmark.triangle", 16, 14.5, s, .semibold, lift: 0.5) } }
/// Condensed: no lines inside.
private func trash(_ s: Icon.Version) { if s.isCondensed { stroke(path([(-4, 2.6), (4, 2.6)]), s.line); stroke(path([(-1.4, 3.9), (1.4, 3.9)]), s.line); stroke(path([(-3, 2.6), (-2.5, -4), (2.5, -4), (3, 2.6)]), s.line) } else { apple("trash", 14.5, 16, s, .semibold) } }
/// Condensed: the same two sheets without their folded corners.
private func copies(_ s: Icon.Version) { if s.isCondensed { let p = NSBezierPath(), x: CGFloat = 3.6, y: CGFloat = 4.4; p.move(to: .init(x: -0.4, y: y)); p.line(to: .init(x: x - 1.3, y: y)); p.curve(to: .init(x: x, y: y - 1.3), controlPoint1: .init(x: x - 0.55, y: y), controlPoint2: .init(x: x, y: y - 0.55)); p.line(to: .init(x: x, y: -1.4)); stroke(p, s.line); frame(-4.2, -5, 1.7, 2.6, 1.7, s.line) } else { apple("doc.on.doc", 14.5, 16, s, .medium) } }
