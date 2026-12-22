import AppKit

/// Text drawn by the real macOS text system, so what the bench reads is what the screen shows.
struct Specimen {
    var name: String
    var lines: [String]
    var font: NSFont
    var ink = NSColor.black
    var paper = NSColor.white
    var scale: CGFloat = 2
    var spacing: CGFloat = 1.35

    func render() -> CGImage {
        let line = ceil(font.pointSize * spacing), pad: CGFloat = 12
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
        let width = ceil(lines.map { ($0 as NSString).size(withAttributes: attributes).width }.max()! + pad * 2)
        let height = line * CGFloat(lines.count) + pad * 2
        return draw(width, height, scale, paper) {
            for (i, text) in lines.enumerated() {
                (text as NSString).draw(at: NSPoint(x: pad, y: height - pad - line * CGFloat(i + 1)), withAttributes: attributes)
            }
        }
    }
}

func draw(_ width: CGFloat, _ height: CGFloat, _ scale: CGFloat, _ paper: NSColor, _ body: () -> Void) -> CGImage {
    let context = CGContext(data: nil, width: Int(width * scale), height: Int(height * scale), bitsPerComponent: 8, bytesPerRow: 0,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.scaleBy(x: scale, y: scale)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
    paper.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    body()
    NSGraphicsContext.restoreGraphicsState()
    return context.makeImage()!
}

let prose = [
    "The quick brown fox jumps over the lazy dog, then stops.",
    "Meeting moved to 3:45 PM on Thursday; bring the Q3 report.",
    "Email support@example.com or visit https://example.com/help?id=42",
    "Total: $1,284.50 (incl. 13% HST) — due in 30 days",
    "I'll say it again: \"don't\" isn't the same as 'do not'.",
]
let code = [
    "func render(_ size: CGSize) -> CGImage? {",
    "    guard let ctx = makeContext(size) else { return nil }",
    "    for (i, line) in lines.enumerated() where !line.isEmpty {",
    "        ctx.draw(line, at: CGPoint(x: 0, y: i * 16))",
    "    }",
    "    return ctx.makeImage() // may be nil",
    "}",
    "const re = /^[a-z0-9_-]+$/gi; if (a !== b && c <= 0x1F) x += 1;",
    "npm run build -- --watch | tee ./logs/out_2026-12-22.log",
]
let interface = ["File", "Edit", "View", "Preferences…", "Save As…", "Show in Finder", "Open Recent", "Quit"]

/// Free-form scenes where position matters: (text, x, y from top, font size, rotation in degrees).
func scene(_ w: CGFloat, _ h: CGFloat, scale: CGFloat = 2, paper: NSColor = .white, ink: NSColor = .black, _ items: [(String, CGFloat, CGFloat, CGFloat, CGFloat)]) -> CGImage {
    draw(w, h, scale, paper) {
        for (text, x, y, size, degrees) in items {
            let t = NSAffineTransform()
            t.translateX(by: x, yBy: h - y)
            t.rotate(byDegrees: degrees)
            NSGraphicsContext.saveGraphicsState()
            t.concat()
            (text as NSString).draw(at: .zero, withAttributes: [.font: NSFont.systemFont(ofSize: size), .foregroundColor: ink])
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

let leftColumn = ["The harbour froze early that year and", "the ferries stopped running before the", "end of November, which nobody on the", "island had planned for. Bread ran short", "within a week, then lamp oil."]
let rightColumn = ["By the new year a path had been marked", "across the ice with spruce branches, and", "a man with a sledge went over twice a", "day. He charged for letters by weight and", "for passengers by how much they talked."]

typealias Item = (String, CGFloat, CGFloat, CGFloat, CGFloat)

func columnsScene() -> CGImage {
    var items: [Item] = [("A Winter Crossing, and What It Cost the People Who Lived There", 20, 36, 18, 0)]
    for i in 0..<5 {
        let y = 64 + CGFloat(i) * 19
        items.append((leftColumn[i], 20, y, 13, 0))
        items.append((rightColumn[i], 320, y, 13, 0))
    }
    return scene(620, 170, items)
}
func tableScene() -> CGImage {
    let rows = [["Item", "Qty", "Price"], ["Notebook", "4", "$12.00"], ["Fountain pen", "1", "$48.50"], ["Ink, blue", "2", "$17.25"], ["Total", "7", "$131.00"]]
    var items: [Item] = []
    for (i, row) in rows.enumerated() {
        for (cell, x) in zip(row, [20, 180, 280] as [CGFloat]) { items.append((cell, x, 30 + CGFloat(i) * 24, 13, 0)) }
    }
    return scene(360, 140, items)
}
func gappyTableScene() -> CGImage {
    var items: [Item] = [("Ferries this week", 20, 30, 13, 0), ("Tickets are sold on board.", 20, 190, 13, 0)]
    for (i, row) in [["Island", "Monday", "Friday"], ["Skerry", "09:00", "14:30"], ["Hallan", "", "11:40"], ["Northport", "07:15", ""]].enumerated() {
        for (cell, x) in zip(row, [20, 160, 280] as [CGFloat]) where !cell.isEmpty { items.append((cell, x, 66 + CGFloat(i) * 24, 13, 0)) }
    }
    return scene(400, 210, items)
}
func wrappedTableScene() -> CGImage {
    scene(400, 230, [("Day", 20, 30, 13, 0), ("Plan", 110, 30, 13, 0), ("Who", 310, 30, 13, 0), ("Monday", 20, 66, 13, 0), ("Fix the harbour gate and", 110, 66, 13, 0), ("Ana", 310, 66, 13, 0),
                     ("paint the benches", 110, 83, 13, 0), ("Tuesday", 20, 119, 13, 0), ("Rest", 110, 119, 13, 0), ("Everyone", 310, 119, 13, 0),
                     ("Friday", 20, 155, 13, 0), ("Market in the morning", 110, 155, 13, 0), ("Ben", 310, 155, 13, 0), ("then fish by the boats", 110, 172, 13, 0)])
}
func pageImage(_ count: Int) -> CGImage {
    Specimen(name: "", lines: (0..<count).map { prose[$0 % prose.count] + "  " + prose[($0 + 2) % prose.count] }, font: .systemFont(ofSize: 13)).render()
}
func fullScreen() -> CGImage {
    var items: [Item] = []
    for i in 0..<44 { items.append((prose[i % 5], CGFloat(40 + (i % 4) * 370), CGFloat(40 + (i / 4) * 80), 12, 0)) }
    return scene(1512, 982, paper: NSColor(white: 0.97, alpha: 1), items)
}

func specimens() -> [Specimen] {
    let system = { (s: CGFloat) in NSFont.systemFont(ofSize: s) }
    let mono = { (s: CGFloat) in NSFont.monospacedSystemFont(ofSize: s, weight: .regular) }
    let dark = NSColor(white: 0.11, alpha: 1), light = NSColor(white: 0.88, alpha: 1)
    return [
        Specimen(name: "prose 13pt @2x", lines: prose, font: system(13)),
        Specimen(name: "prose 13pt @2x dark", lines: prose, font: system(13), ink: light, paper: dark),
        Specimen(name: "prose 11pt @2x", lines: prose, font: system(11)),
        Specimen(name: "prose 13pt @1x", lines: prose, font: system(13), scale: 1),
        Specimen(name: "prose 11pt @1x", lines: prose, font: system(11), scale: 1),
        Specimen(name: "prose 16pt serif", lines: prose, font: NSFont(name: "Georgia", size: 16)!),
        Specimen(name: "prose 28pt bold", lines: prose, font: .boldSystemFont(ofSize: 28)),
        Specimen(name: "prose grey on grey", lines: prose, font: system(13), ink: NSColor(white: 0.55, alpha: 1), paper: NSColor(white: 0.95, alpha: 1)),
        Specimen(name: "code 12pt @2x", lines: code, font: mono(12)),
        Specimen(name: "code 12pt dark", lines: code, font: mono(12), ink: light, paper: dark),
        Specimen(name: "code 13pt @1x", lines: code, font: mono(13), scale: 1),
        Specimen(name: "menu 13pt", lines: interface, font: system(13), spacing: 1.8),
    ]
}
