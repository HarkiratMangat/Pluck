// Draws the app icon: a letter on a paste-up sheet, held between crop marks. Usage: swift scripts/icon.swift <out.iconset>
import AppKit

func render(_ pixels: Int) -> Data {
    let s = CGFloat(pixels) / 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                               isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let g = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = g
    let c = g.cgContext
    c.scaleBy(x: s, y: s)

    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a) }
    let sheet = CGRect(x: 100, y: 100, width: 824, height: 824)
    let outline = NSBezierPath(roundedRect: sheet, xRadius: 186, yRadius: 186).cgPath

    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -10 * s), blur: 26 * s, color: color(0, 20, 40, 0.32))
    c.addPath(outline); c.setFillColor(color(255, 255, 255)); c.fillPath()
    c.restoreGState()

    c.saveGState()
    c.addPath(outline); c.clip()
    let paper = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB)!, colors: [color(255, 255, 255), color(232, 242, 247)] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(paper, start: CGPoint(x: 0, y: 924), end: CGPoint(x: 0, y: 100), options: [])
    if pixels >= 128 {
        c.setStrokeColor(color(126, 205, 235, 0.26)); c.setLineWidth(4)
        // Ruled so that the crop marks fall on its lines.
        for i in -4...10 {
            let p = 312 + CGFloat(i) * 400 / 6
            c.move(to: CGPoint(x: p, y: 100)); c.addLine(to: CGPoint(x: p, y: 924))
            c.move(to: CGPoint(x: 100, y: p)); c.addLine(to: CGPoint(x: 924, y: p))
        }
        c.strokePath()
    }

    // The trimmed area is clean paper with the letter on it.
    let area = CGRect(x: 312, y: 312, width: 400, height: 400)
    c.setFillColor(color(255, 255, 255)); c.fill(area)
    let small = pixels <= 32
    c.setStrokeColor(color(28, 146, 194)); c.setLineWidth(small ? 44 : 17); c.setLineCap(.butt)
    let gap: CGFloat = small ? 0 : 34, length: CGFloat = small ? 120 : 112
    for (x, dx) in [(area.minX, -1.0), (area.maxX, 1.0)] {
        for (y, dy) in [(area.minY, -1.0), (area.maxY, 1.0)] {
            c.move(to: CGPoint(x: x + dx * gap, y: y)); c.addLine(to: CGPoint(x: x + dx * (gap + length), y: y))
            c.move(to: CGPoint(x: x, y: y + dy * gap)); c.addLine(to: CGPoint(x: x, y: y + dy * (gap + length)))
        }
    }
    c.strokePath()

    // Centred on its drawn shape, not on its line box.
    let font = NSFont(descriptor: NSFont.systemFont(ofSize: 560, weight: .bold).fontDescriptor.withDesign(.serif)!, size: 560)!
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: "a", attributes: [.font: font, .foregroundColor: NSColor(cgColor: color(14, 22, 30))!]))
    let ink = CTLineGetBoundsWithOptions(line, .useGlyphPathBounds)
    c.textPosition = CGPoint(x: 512 - ink.midX, y: 512 - ink.midY)
    CTLineDraw(line, c)
    c.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(size).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
