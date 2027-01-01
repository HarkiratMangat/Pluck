import SwiftUI

/// The small pictures of the guide: what goes in, and what comes out. All on a canvas of 74 by 80, lines 1.6, and what matters in lime.
enum GuideArt: Equatable {
    case note, text, pages(Set<Int>), folder, watch, clipboard(_ isAdded: Bool), web, file(String), files, added, table, json, code, formula, latex
    case screen, again, history, found, pin, bin, sliders, slider, keys(_ signs: [String]), app, mac, back, news, reader, ticks, languages, window, quit, terminal
}

/// One or two of them, with an arrow between and their names below.
struct GuidePicture: View {
    var parts: [(art: GuideArt, name: String)]
    private static let side = CGSize(width: 64, height: 69)
    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            ForEach(Array(parts.enumerated()), id: \.offset) { i, part in
                if i > 0 { ControlIcon(.becomes).foregroundStyle(Ink.detail).frame(height: Self.side.height) }
                VStack(spacing: 5) {
                    Canvas { c, size in
                        c.scaleBy(x: size.width / 74, y: size.height / 80)
                        Pen(c: c).draw(part.art)
                    }
                    .frame(width: Self.side.width, height: Self.side.height)
                    if !part.name.isEmpty { Text(part.name).font(.system(size: 11)).foregroundStyle(Ink.detail).lineLimit(1).truncationMode(.middle) }
                }
                .frame(width: 84)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct Pen {
    var c: GraphicsContext
    private let ink = Color.primary, lit = Color(nsColor: Ink.lime), words = Color(nsColor: Ink.limeWords), paper = Color(nsColor: Ink.paper)

    private func stroke(_ p: Path, _ color: Color? = nil, _ strength: Double = 1) { c.stroke(p, with: .color((color ?? ink).opacity(strength)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round)) }
    private func sheet(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat = 4, isLit: Bool = false) { shape(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), isLit: isLit) }
    private func shape(_ p: Path, isLit: Bool = false) {
        c.fill(p, with: .color(paper))
        if isLit { c.fill(p, with: .color(lit.opacity(0.20))) }
        stroke(p, isLit ? lit : nil)
    }
    private func ring(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, isLit: Bool = false, isFull: Bool = true) { let p = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)); isFull ? shape(p, isLit: isLit) : stroke(p, isLit ? lit : nil) }
    private func line(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, isLit: Bool = false) { stroke(lines([(x, y), (x + w, y)]), isLit ? lit : nil, isLit ? 1 : 0.45) }
    private func lines(_ points: [(CGFloat, CGFloat)], isClosed: Bool = false) -> Path {
        Path { p in
            for (i, q) in points.enumerated() { let n = CGPoint(x: q.0, y: q.1); i == 0 ? p.move(to: n) : p.addLine(to: n) }
            if isClosed { p.closeSubpath() }
        }
    }
    /// In the middle of x and y.
    private func type(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ weight: Font.Weight = .semibold, _ design: Font.Design = .monospaced, _ color: Color? = nil, isItalic: Bool = false) {
        let font = Font.system(size: size, weight: weight, design: design)
        c.draw(Text(s).font(isItalic ? font.italic() : font).foregroundColor(color ?? ink), at: CGPoint(x: x, y: y))
    }
    private func file(_ ending: String, _ x: CGFloat = 18, _ y: CGFloat = 16) {
        var p = Path()
        p.move(to: CGPoint(x: x + 4, y: y)); p.addLine(to: CGPoint(x: x + 25, y: y)); p.addLine(to: CGPoint(x: x + 38, y: y + 13))
        for (a, b) in [((38, 48), (34, 48)), ((0, 48), (0, 44)), ((0, 0), (4, 0))] as [((CGFloat, CGFloat), (CGFloat, CGFloat))] { p.addArc(tangent1End: CGPoint(x: x + a.0, y: y + a.1), tangent2End: CGPoint(x: x + b.0, y: y + b.1), radius: 4) }
        p.closeSubpath()
        shape(p)
        stroke(lines([(x + 25, y), (x + 25, y + 13), (x + 38, y + 13)]))
        c.fill(Path(roundedRect: CGRect(x: x - 8, y: y + 23, width: 36, height: 16), cornerRadius: 4), with: .color(words))
        type(ending, x + 10, y + 31, 10, .bold, .monospaced, paper)
    }
    private func folder() {
        var p = Path()
        p.move(to: CGPoint(x: 12, y: 28)); p.addLine(to: CGPoint(x: 26, y: 28)); p.addLine(to: CGPoint(x: 31, y: 34))
        for (a, b) in [((66, 34), (66, 38)), ((66, 66), (62, 66)), ((8, 66), (8, 62)), ((8, 28), (12, 28))] as [((CGFloat, CGFloat), (CGFloat, CGFloat))] { p.addArc(tangent1End: CGPoint(x: a.0, y: a.1), tangent2End: CGPoint(x: b.0, y: b.1), radius: 4) }
        p.closeSubpath()
        shape(p)
    }
    private func screen() { sheet(5, 14, 64, 44, 5); stroke(lines([(28, 68), (46, 68)])); stroke(lines([(37, 58), (37, 68)])) }
    /// An arrow that turns back on itself.
    private func turn(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) {
        stroke(Path { $0.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(-40), endAngle: .degrees(-320), clockwise: true) }, lit)
        let a = -40 * Double.pi / 180, p = (x + r * CGFloat(cos(a)), y + r * CGFloat(sin(a)))
        stroke(lines([(p.0, p.1 - 7), p, (p.0 - 7, p.1)]), lit)
    }
    private func arrow(_ x: CGFloat, _ y: CGFloat, _ l: CGFloat) { stroke(lines([(x, y), (x, y + l)]), lit); stroke(lines([(x - 6, y + l - 6), (x, y + l), (x + 6, y + l - 6)]), lit) }

    func draw(_ art: GuideArt) {
        switch art {
        // The same words as in the answer, so that nobody wonders where those come from.
        case .note: sheet(1, 10, 72, 60); for (i, w) in ["Milk, eggs,", "bread", "Call Anna", "at 5"].enumerated() { c.draw(Text(w).font(.system(size: 10, weight: .medium)).foregroundColor(ink), at: CGPoint(x: 10, y: 21.5 + 12.5 * CGFloat(i)), anchor: .leading) }
        case .text: for (i, w) in [42, 34, 46, 24].enumerated() { line(14, 25 + 10 * CGFloat(i), CGFloat(w), isLit: true) }
        case .pages(let chosen):
            // Six of them, and those that are read have to be among them.
            let least = chosen.min() ?? 1, start = least <= 6 ? 1 : least - 1
            for i in 0..<6 {
                let isOn = chosen.contains(i + start), x = 5 + CGFloat(i % 3) * 22, y = 8 + CGFloat(i / 3) * 33
                sheet(x, y, 18, 27, isLit: isOn); type("\(i + start)", x + 9, y + 13.5, i + start > 99 ? 7 : 9, .semibold, .monospaced, isOn ? words : nil)
            }
        case .folder: sheet(20, 14, 34, 30); line(26, 22, 20); folder()
        case .watch: folder(); sheet(27, 4, 20, 17, isLit: true); arrow(37, 42, 14)
        case .clipboard(let isAdded):
            sheet(14, 14, 46, 56, 6); sheet(26, 8, 22, 12)
            if isAdded { line(22, 32, 30); line(22, 41, 22); line(22, 52, 28, isLit: true); line(22, 61, 18, isLit: true) } else { line(22, 34, 30, isLit: true); line(22, 44, 22, isLit: true); line(22, 54, 28, isLit: true) }
        case .web: ring(37, 40, 26); stroke(Path(ellipseIn: CGRect(x: 25, y: 14, width: 24, height: 52))); stroke(lines([(11, 40), (63, 40)]))
        case .file(let ending): file(ending)
        case .files: file("txt", 27, 8); file("txt", 12, 22)
        case .added: sheet(12, 10, 48, 60, 5); line(20, 24, 32); line(20, 33, 24); line(20, 47, 30, isLit: true); line(20, 56, 22, isLit: true)
        case .table:
            sheet(8, 16, 58, 48, 5); for y in [32, 48] as [CGFloat] { stroke(lines([(8, y), (66, y)])) }; stroke(lines([(40, 16), (40, 64)]))
            line(15, 24, 16, isLit: true); line(47, 24, 12, isLit: true); line(15, 40, 18); line(47, 40, 9); line(15, 56, 13); line(47, 56, 10)
        case .json: type("{", 18, 39, 46, .light, .monospaced, lit); type("}", 56, 39, 46, .light, .monospaced, lit); line(30, 32, 14); line(30, 40, 14); line(30, 48, 10)
        case .code:
            sheet(12, 15, 50, 50, 5); for (x, y) in [(19, 22), (43, 22), (19, 46)] as [(CGFloat, CGFloat)] { sheet(x, y, 12, 12, 2, isLit: true) }
            for (x, y) in [(43, 46), (51, 46), (47, 50), (43, 54), (51, 54)] as [(CGFloat, CGFloat)] { c.fill(Path(CGRect(x: x, y: y, width: 4, height: 4)), with: .color(ink)) }
        case .formula: sheet(4, 20, 66, 40); type("E=mc²", 37, 40, 20, .medium, .serif, isItalic: true)
        case .latex: type("E=mc^{2}", 37, 40, 14, .semibold, .monospaced, words)
        case .screen: screen(); stroke(Path(CropMarks.path(around: CGRect(x: 19, y: 25, width: 36, height: 22), line: 1.6, squares: 3)), lit); line(24, 33, 26); line(24, 40, 18)
        case .again: screen(); turn(36, 36, 11.5)
        case .history: history(nil)
        case .found: history(1)
        case .pin: shape(lines([(28, 12), (46, 12), (43, 32), (52, 41), (22, 41), (31, 32)], isClosed: true), isLit: true); stroke(lines([(37, 41), (37, 67)]), lit)
        case .bin: shape(lines([(18, 26), (56, 26), (52, 69), (22, 69)], isClosed: true)); stroke(lines([(13, 26), (61, 26)])); stroke(lines([(29, 26), (29, 16), (45, 16), (45, 26)])); stroke(lines([(31, 38), (32.5, 58)])); stroke(lines([(43, 38), (41.5, 58)]))
        case .sliders: for (y, x) in [(24, 26), (40, 48), (56, 34)] as [(CGFloat, CGFloat)] { stroke(lines([(10, y), (64, y)])); ring(x, y, 6, isLit: true) }
        case .slider: stroke(lines([(10, 40), (64, 40)])); ring(48, 40, 8, isLit: true)
        case .keys(let signs):
            // In the middle, and narrower from the fourth on.
            let w = min(21, (70 - 2 * CGFloat(signs.count - 1)) / CGFloat(signs.count)), left = 37 - ((w + 2) * CGFloat(signs.count) - 2) / 2
            for (i, k) in signs.enumerated() { let x = left + (w + 2) * CGFloat(i); sheet(x, 29, w, 22, min(5, w / 4)); type(k, x + w / 2, 40, k.count > 1 ? 9 : min(12, w * 0.7), .medium, .default) }
        case .app: sheet(14, 17, 46, 46, 11); stroke(lines([(27, 30), (47, 50)]), lit); stroke(lines([(47, 30), (27, 50)]), lit)
        case .mac: sheet(12, 18, 50, 34); stroke(lines([(5, 60), (69, 60)])); arrow(37, 27, 15)
        case .back: ring(37, 40, 25); stroke(lines([(26, 40), (48, 40)]), lit); stroke(lines([(34, 31), (25.5, 40), (34, 49)]), lit)
        case .news: sheet(12, 10, 50, 60); for (i, w) in [22, 16, 20].enumerated() { let y = 25 + 15 * CGFloat(i); c.fill(Path(ellipseIn: CGRect(x: 19, y: y - 3, width: 6, height: 6)), with: .color(lit)); line(31, y, CGFloat(w)) }
        case .reader:
            for k in [28, 37, 46] as [CGFloat] { for (a, b) in [((k, 13), (k, 67)), ((10, k + 3), (64, k + 3))] as [((CGFloat, CGFloat), (CGFloat, CGFloat))] { stroke(lines([a, b])) } }
            sheet(17, 20, 40, 40, 8); stroke(lines([(29, 48), (37, 31), (45, 48)]), lit); stroke(lines([(32, 42), (42, 42)]), lit)
        case .ticks: sheet(9, 12, 56, 56); for (i, w) in [24, 18, 22].enumerated() { let y = 25 + 15 * CGFloat(i); stroke(lines([(17, y), (20, y + 3), (25.5, y - 3.5)]), lit); line(33, y, CGFloat(w)) }
        case .languages: type("Aa", 20, 27, 19, .semibold, .default, words); type("अ", 54, 27, 20, .semibold, .default); type("文", 20, 54, 20, .semibold, .default); type("ع", 54, 52, 21, .semibold, .default, words)
        case .window: sheet(7, 15, 60, 50, 7); stroke(lines([(25, 15), (25, 65)])); for x in [13, 19] as [CGFloat] { c.fill(Path(ellipseIn: CGRect(x: x - 1.5, y: 20.5, width: 3, height: 3)), with: .color(ink)) }; line(33, 30, 24, isLit: true); line(33, 40, 18); line(33, 50, 22)
        case .quit: ring(37, 40, 25); stroke(lines([(37, 26), (37, 39)]), lit); stroke(Path { $0.addArc(center: CGPoint(x: 37, y: 41), radius: 12.5, startAngle: .degrees(-45), endAngle: .degrees(225), clockwise: false) }, lit)
        case .terminal: sheet(5, 16, 64, 48, 7); stroke(lines([(15, 31), (22, 37), (15, 43)]), lit); line(28, 43, 16)
        }
    }
    private func history(_ hit: Int?) {
        sheet(8, 12, 58, 56, 6)
        for (i, w) in [28, 20, 25].enumerated() {
            let y = 21.5 + 18.6 * CGFloat(i)
            if hit == i { c.fill(Path(CGRect(x: 8, y: 30.7, width: 58, height: 18.6)), with: .color(lit.opacity(0.20))) }
            if i > 0 { stroke(lines([(8, y - 9.3), (66, y - 9.3)])) }
            ring(18, y, 2.6, isLit: true, isFull: false); line(27, y, CGFloat(w), isLit: hit == i)
        }
    }
}
