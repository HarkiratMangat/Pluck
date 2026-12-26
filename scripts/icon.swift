// Draws the app icon the way macOS draws its own: a plain, softly lit ground, and layers of glass on it. A slip with
// lines of text on it, lifted out from between crop marks. Usage: swift scripts/icon.swift <out.iconset> paper|night
// Paper is Pluck. Night is the test build, so that nobody takes one for the other.
import AppKit
import CoreImage
import SwiftUI

func rgb(_ h: Int, _ a: CGFloat = 1) -> NSColor { NSColor(srgbRed: CGFloat(h >> 16 & 255) / 255, green: CGFloat(h >> 8 & 255) / 255, blue: CGFloat(h & 255) / 255, alpha: a) }
let space = CGColorSpace(name: CGColorSpace.sRGB)!, filters = CIContext(options: [.workingColorSpace: space])

/// How a piece of glass looks. `frost` blurs what is below it, `rim` is the light on its edge.
struct Glass { var top: NSColor, foot: NSColor, shadow: NSColor, frost: CGFloat = 0, rim: CGFloat, edge: CGFloat, lift: CGFloat, blur: CGFloat }
struct Look { var top: Int, foot: Int, mark: Glass, slip: Glass, hole: (NSColor, NSColor), ink: (NSColor, NSColor), trim: NSColor?, edge: CGFloat }
let looks = [
    "paper": Look(top: 0xFFFFFF, foot: 0xEAEEF1,
        mark: Glass(top: rgb(0x23A9EC), foot: rgb(0x0679BE), shadow: rgb(0x0A86C8, 0.38), rim: 0.4, edge: 2.5, lift: 8, blur: 16),
        slip: Glass(top: rgb(0xFFFFFF, 0.70), foot: rgb(0xD6F0FC, 0.65), shadow: rgb(0x064068, 0.52), frost: 10, rim: 0.95, edge: 4, lift: 18, blur: 40),
        hole: (rgb(0x0873B4), rgb(0x149BE0)), ink: (rgb(0x17334A), rgb(0x081A29)), trim: rgb(0x2E9FD6, 0.5), edge: 1),
    "night": Look(top: 0x2C3947, foot: 0x0D141B,
        mark: Glass(top: rgb(0x7ADAFB), foot: rgb(0x2FA9E0), shadow: rgb(0x2FB4F0, 0.34), rim: 0.85, edge: 3, lift: 4, blur: 22),
        slip: Glass(top: rgb(0xE3F6FF, 0.70), foot: rgb(0xA9DDF6, 0.65), shadow: rgb(0x000000, 0.6), frost: 10, rim: 0.95, edge: 4, lift: 24, blur: 46),
        hole: (rgb(0x0A4E78), rgb(0x0B6AA3)), ink: (rgb(0x0C2E45), rgb(0x05192A)), trim: nil, edge: 0.45)]

func rounded(_ r: CGRect, _ corner: CGFloat) -> CGPath { RoundedRectangle(cornerRadius: corner, style: .continuous).path(in: r).cgPath }
func shade(_ c: CGContext, _ colors: [NSColor], _ at: [CGFloat], _ from: CGPoint, _ to: CGPoint) {
    c.drawLinearGradient(CGGradient(colorsSpace: space, colors: colors.map(\.cgColor) as CFArray, locations: at)!, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
/// Light along the edge, strongest where it comes from, at the top left, and where it leaves, at the bottom right.
func rim(_ c: CGContext, _ path: CGPath, _ width: CGFloat, _ strength: CGFloat, soft: CGFloat = 0) {
    let b = path.boundingBoxOfPath
    c.saveGState(); c.addPath(path); c.clip(); c.beginTransparencyLayer(auxiliaryInfo: nil)
    if soft > 0 { c.setShadow(offset: .zero, blur: soft * c.ctm.d, color: NSColor.white.cgColor) }
    c.addPath(path); c.setLineWidth(width * 2); c.setStrokeColor(NSColor.white.cgColor); c.strokePath(); c.setShadow(offset: .zero, blur: 0, color: nil)
    c.setBlendMode(.destinationIn)
    shade(c, [NSColor(white: 1, alpha: strength), NSColor(white: 1, alpha: strength * 0.12), NSColor(white: 1, alpha: strength * 0.7)], [0, 0.52, 1],
          CGPoint(x: b.minX + b.width * 0.2, y: b.maxY), CGPoint(x: b.maxX - b.width * 0.2, y: b.minY))
    c.endTransparencyLayer(); c.restoreGState()
}
func glass(_ c: CGContext, _ path: CGPath, _ g: Glass) {
    let s = c.ctm.d, b = path.boundingBoxOfPath
    // The shadow falls beside the glass, not through it.
    let beside = CGMutablePath(); beside.addRect(CGRect(x: -2000, y: -2000, width: 6000, height: 6000)); beside.addPath(path)
    c.saveGState(); c.addPath(beside); c.clip(using: .evenOdd)
    c.setShadow(offset: CGSize(width: 0, height: -g.lift * s), blur: g.blur * s, color: g.shadow.cgColor); c.addPath(path); c.setFillColor(NSColor.black.cgColor); c.fillPath(); c.restoreGState()
    if g.frost > 0 {
        let under = c.makeImage()!, all = CGRect(x: 0, y: 0, width: under.width, height: under.height)
        let blurred = CIImage(cgImage: under).clampedToExtent().applyingGaussianBlur(sigma: g.frost * s).cropped(to: all)
        c.saveGState(); c.addPath(path); c.clip(); c.concatenate(c.ctm.inverted()); c.draw(filters.createCGImage(blurred, from: all, format: .RGBA8, colorSpace: space)!, in: all); c.restoreGState()
    }
    c.saveGState(); c.addPath(path); c.clip(); shade(c, [g.top, g.foot], [0, 1], CGPoint(x: b.midX, y: b.maxY), CGPoint(x: b.midX, y: b.minY)); c.restoreGState()
    rim(c, path, g.edge * 2.4, g.rim * 0.3, soft: g.edge * 4); rim(c, path, g.edge, g.rim)
}
/// One proportion, as everywhere in Pluck: gap one and a half lines, length four where the marks stand alone.
func cropMarks(_ r: CGRect, _ width: CGFloat, gap: CGFloat = 1.5, length: CGFloat = 4) -> CGPath {
    let p = CGMutablePath(), corner = width * 0.2, gap = width * gap, length = width * length
    for (x, dx) in [(r.minX, -1.0), (r.maxX, 1.0)] { for (y, dy) in [(r.minY, -1.0), (r.maxY, 1.0)] {
        p.addPath(rounded(CGRect(x: dx < 0 ? x - gap - length : x + gap, y: y - width / 2, width: length, height: width), corner))
        p.addPath(rounded(CGRect(x: x - width / 2, y: dy < 0 ? y - gap - length : y + gap, width: width, height: length), corner))
    } }
    return p
}

func render(_ pixels: Int, _ look: Look) -> Data {
    let c = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let s = CGFloat(pixels) / 1024
    c.scaleBy(x: s, y: s)
    // In a list the icon is as small as a letter: thicker marks, and a larger slip.
    let isSmall = pixels <= 32, isTiny = pixels <= 16, sheet = rounded(CGRect(x: 100, y: 100, width: 824, height: 824), 212)
    c.saveGState(); c.setShadow(offset: CGSize(width: 0, height: -8 * s), blur: 22 * s, color: rgb(0x001428, 0.30).cgColor); c.addPath(sheet); c.setFillColor(rgb(look.foot).cgColor); c.fillPath(); c.restoreGState()
    c.saveGState(); c.addPath(sheet); c.clip()
    shade(c, [rgb(look.top), rgb(look.foot)], [0, 1], CGPoint(x: 512, y: 924), CGPoint(x: 512, y: 100))

    let hole = isSmall ? CGRect(x: 288, y: 268, width: 444, height: 444) : CGRect(x: 318, y: 298, width: 384, height: 384), cut = rounded(hole, 40)
    glass(c, isSmall ? cropMarks(hole, 56, gap: 0.6, length: 2) : cropMarks(hole, 28), look.mark)
    // Cut into the ground: its shadow lies inside. Sixteen pixels have no room for it.
    if !isTiny { c.saveGState(); c.addPath(cut); c.clip(); shade(c, [look.hole.0, look.hole.1], [0, 1], CGPoint(x: 512, y: hole.maxY), CGPoint(x: 512, y: hole.minY))
    let around = CGMutablePath(); around.addRect(hole.insetBy(dx: -200, dy: -200)); around.addPath(cut)
    c.setShadow(offset: CGSize(width: 0, height: -14 * s), blur: 30 * s, color: rgb(0x00182B, 0.55).cgColor); c.addPath(around); c.setFillColor(NSColor.black.cgColor); c.fillPath(using: .evenOdd); c.restoreGState() }

    var lifted = CGAffineTransform(translationX: isSmall ? 550 : 558, y: isSmall ? 550 : 562).rotated(by: -0.17)
    let half: CGFloat = isTiny ? 262 : isSmall ? 236 : 194
    let slip = rounded(CGRect(x: -half, y: -half, width: half * 2, height: half * 2), 52).copy(using: &lifted)!
    glass(c, slip, look.slip)
    // White on white needs an edge of its own.
    if let trim = look.trim { c.saveGState(); c.addPath(slip); c.clip(); c.addPath(slip); c.setLineWidth(6); c.setStrokeColor(trim.cgColor); c.strokePath(); c.restoreGState() }
    // Four lines of text, or as many as there are pixels for.
    let lines: [CGFloat] = isTiny ? [330, 220] : isSmall ? [320, 320, 200] : [270, 270, 270, 160], thick: CGFloat = isTiny ? 88 : isSmall ? 62 : 38, step: CGFloat = isTiny ? 170 : isSmall ? 122 : 72
    for (i, width) in lines.enumerated() {
        let y = step * (CGFloat(lines.count - 1) / 2 - CGFloat(i))
        glass(c, rounded(CGRect(x: -lines[0] / 2, y: y - thick / 2, width: width, height: thick), thick / 2).copy(using: &lifted)!,
              Glass(top: look.ink.0, foot: look.ink.1, shadow: rgb(0x06314E, 0.22), rim: isSmall ? 0 : 0.35, edge: 2.5, lift: 4, blur: 8))
    }
    c.restoreGState()
    rim(c, sheet, 5, look.edge); rim(c, sheet, 14, look.edge * 0.35, soft: 22)
    return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 3, let look = looks[CommandLine.arguments[2]] else { print("usage: swift scripts/icon.swift <out.iconset> paper|night"); exit(1) }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    try render(size, look).write(to: out.appendingPathComponent("icon_\(size)x\(size).png"))
    try render(size * 2, look).write(to: out.appendingPathComponent("icon_\(size)x\(size)@2x.png"))
}
