import AppKit
import SwiftUI

/// Pluck borrows from the paste-up desk: type held between crop marks, marked in the pale blue pencil that printers'
/// cameras could not see. The blue appears only where Pluck touches the screen or its own mark, never on ordinary controls.
enum Ink {
    static let pencil = NSColor(srgbRed: 0.55, green: 0.85, blue: 0.96, alpha: 1)
    /// Printing inks for the menu and the notification, deeper on light surfaces.
    static let cyan = tone((0, 0.52, 0.75), (0.36, 0.80, 0.97)), magenta = tone((0.80, 0.13, 0.43), (1, 0.48, 0.70)), yellow = tone((0.76, 0.49, 0), (1, 0.80, 0.28))
    static let red = tone((0.80, 0.23, 0.17), (1, 0.55, 0.50)), green = tone((0.11, 0.54, 0.26), (0.44, 0.86, 0.55)), grey = tone((0.40, 0.40, 0.43), (0.72, 0.72, 0.75)), violet = tone((0.42, 0.31, 0.82), (0.73, 0.64, 1))
    /// The words of the way out, in the menu and in Settings.
    static let quit = tone((0.68, 0.13, 0.10), (1, 0.62, 0.59))
    /// Small words that explain, on see-through ground, where the system's own grey is too faint.
    static let detail = Color.primary.opacity(0.72)
    /// Headings of a group, on see-through ground.
    static let heading = tone((0.20, 0.20, 0.22), (0.80, 0.80, 0.82))

    /// Small coloured words need more contrast than icons do.
    static let link = tone((0, 0.35, 0.55), (0.48, 0.86, 1))

    static func tone(_ light: (CGFloat, CGFloat, CGFloat), _ dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { look in
            let c = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        }
    }

    static let casing = NSColor(srgbRed: 0.02, green: 0.10, blue: 0.16, alpha: 0.55)

    /// Four corner marks that point outwards and stop short of the area they trim, as on a printed sheet.
    static func cropMarks(around r: CGRect, gap: CGFloat, length: CGFloat) -> CGPath {
        let path = CGMutablePath()
        for (x, dx) in [(r.minX, -1.0), (r.maxX, 1.0)] {
            for (y, dy) in [(r.minY, -1.0), (r.maxY, 1.0)] {
                path.move(to: CGPoint(x: x + dx * gap, y: y)); path.addLine(to: CGPoint(x: x + dx * (gap + length), y: y))
                path.move(to: CGPoint(x: x, y: y + dy * gap)); path.addLine(to: CGPoint(x: x, y: y + dy * (gap + length)))
            }
        }
        return path
    }

    /// The menu bar mark: a letter between crop marks.
    static let menuIcon = menuIcon(grip: 0, tick: 0, letter: 1)

    /// `grip` pulls the marks in. `tick` is how much of the tick is drawn, from its short end, and `letter` how much of the letter shows.
    static func menuIcon(grip: CGFloat, tick: CGFloat, letter shown: CGFloat = 1) -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            NSColor.black.setStroke()
            let area = CGRect(x: 4.25, y: 4.25, width: 9.5, height: 9.5).insetBy(dx: 1.6 * grip, dy: 1.6 * grip)
            let marks = NSBezierPath(cgPath: cropMarks(around: area, gap: 1, length: 3.25))
            marks.lineWidth = 1.5
            marks.stroke()
            if tick > 0 {
                let a = CGPoint(x: 5.6, y: 9.1), b = CGPoint(x: 8.0, y: 6.7), c = CGPoint(x: 12.4, y: 11.6), bend: CGFloat = 0.34
                func between(_ p: CGPoint, _ q: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
                let path = NSBezierPath()
                path.move(to: a)
                path.line(to: between(a, b, min(1, tick / bend)))
                if tick > bend { path.line(to: between(b, c, (tick - bend) / (1 - bend))) }
                (path.lineWidth, path.lineCapStyle, path.lineJoinStyle) = (1.9, .round, .round)
                NSColor.black.withAlphaComponent(shown > 0 ? 1 - shown : 1).setStroke()
                path.stroke()
            }
            guard shown > 0 else { return true }
            let font = NSFont.systemFont(ofSize: 11.5, weight: .heavy)
            let letter = NSAttributedString(string: "a", attributes: [.font: font, .foregroundColor: NSColor.black.withAlphaComponent(shown)])
            let size = letter.size()
            letter.draw(at: NSPoint(x: 9 - size.width / 2, y: 9 - font.xHeight / 2 + font.descender))
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Pluck"
        return image
    }

    /// A cross with an open centre, so the exact point stays visible. White cased in black to read on anything.
    static let crosshair: NSCursor = {
        let side: CGFloat = 33, c = side / 2
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            let path = NSBezierPath()
            for (dx, dy) in [(1.0, 0.0), (-1, 0), (0, 1), (0, -1)] {
                path.move(to: NSPoint(x: c + dx * 4, y: c + dy * 4))
                path.line(to: NSPoint(x: c + dx * 14, y: c + dy * 14))
            }
            path.lineCapStyle = .round
            NSColor(white: 0, alpha: 0.6).setStroke(); path.lineWidth = 3; path.stroke()
            NSColor.white.setStroke(); path.lineWidth = 1.25; path.stroke()
            NSColor(white: 0, alpha: 0.6).setFill(); NSBezierPath(ovalIn: NSRect(x: c - 1.5, y: c - 1.5, width: 3, height: 3)).fill()
            NSColor.white.setFill(); NSBezierPath(ovalIn: NSRect(x: c - 0.75, y: c - 0.75, width: 1.5, height: 1.5)).fill()
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: c, y: c))
    }()
}

/// Pluck's crop marks as a shape. The area they trim is `inset` from the edge; the marks stand outside it.
struct CropMarks: Shape {
    var gap: CGFloat, length: CGFloat, inset: CGSize
    func path(in rect: CGRect) -> Path { Path(Ink.cropMarks(around: rect.insetBy(dx: inset.width, dy: inset.height), gap: gap, length: length)) }
}
