import AppKit
import SwiftUI

/// Pluck borrows from the paste-up desk: type held between crop marks, marked in the pale blue pencil that printers'
/// cameras could not see. The blue appears only where Pluck touches the screen or its own mark, never on ordinary controls.
enum Ink {
    static let pencil = NSColor(srgbRed: 0.55, green: 0.85, blue: 0.96, alpha: 1)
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
