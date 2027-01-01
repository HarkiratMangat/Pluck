import AppKit
import SwiftUI

/// Pluck borrows from the paste-up desk: type held between crop marks, marked in the pale blue pencil that printers'
/// cameras could not see. The blue appears only where Pluck touches the screen or its own mark, never on ordinary controls.
enum Ink {
    static let pencil = NSColor(srgbRed: 0.55, green: 0.85, blue: 0.96, alpha: 1)
    /// Printing inks for icons and marks, deeper on light surfaces: about 3.6 to 1 on white, and no more.
    static let cyan = tone((0.110, 0.561, 0.788), (0.36, 0.80, 0.97)), magenta = tone((0.898, 0.314, 0.533), (1, 0.48, 0.70)), yellow = tone((0.733, 0.475, 0.012), (1, 0.80, 0.28))
    static let red = tone((0.906, 0.337, 0.263), (1, 0.55, 0.50)), green = tone((0.196, 0.600, 0.314), (0.44, 0.86, 0.55)), grey = tone((0.40, 0.40, 0.43), (0.72, 0.72, 0.75)), violet = tone((0.537, 0.447, 0.965), (0.73, 0.64, 1))
    static let teal = tone((0, 0.584, 0.553), (0.251, 0.816, 0.776)), orange = tone((0.949, 0.478, 0.122), (1, 0.627, 0.341)), lime = tone((0.455, 0.549, 0), (0.784, 0.886, 0.235))
    /// The words of what is wrong.
    static let redWords = tone((0.68, 0.13, 0.10), (1, 0.62, 0.59))
    /// The minus under the pointer, and Quit. A fuller red than the words of a warning, whose pale one looks pink on a red ground.
    static let remove = tone((0.68, 0.13, 0.10), (1, 0.44, 0.40))
    /// Behind it: at rest, under the pointer and pressed, as in docs/design.md, States. Glass adds light of its own, which turns a see-through
    /// red pale in dark mode. There it is a deep one, nearly solid. The menu is glass too.
    static let quitGround = [red((0.27, 0.10, 0.11), 0.65, 0.10), red((0.37, 0.12, 0.13), 0.65, 0.18), red((0.44, 0.13, 0.15), 0.80, 0.26)]
    static let removeOnGlass = [NSColor.clear, red((0.37, 0.12, 0.13), 0.65, 0.14), quitGround[2]]
    static let removeGround = [NSColor.clear, red(nil, 0.20, 0.30), red(nil, 0.34, 0.44)]
    /// In dark mode this shade, or macOS's red, at `dark`. In light mode macOS's red at `light`.
    private static func red(_ deep: (CGFloat, CGFloat, CGFloat)?, _ dark: CGFloat, _ light: CGFloat) -> NSColor {
        NSColor(name: nil) {
            guard $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua else { return .systemRed.withAlphaComponent(light) }
            return deep.map { NSColor(srgbRed: $0.0, green: $0.1, blue: $0.2, alpha: dark) } ?? .systemRed.withAlphaComponent(dark)
        }
    }
    /// Behind white words, on the button that removes something for good.
    static let removal = tone((0.741, 0.200, 0.161), (0.741, 0.200, 0.161))
    /// Small words that explain, on see-through ground, where the system's own grey is too faint.
    static let detail = Color.primary.opacity(0.72)
    static let detailText = NSColor(name: nil) { look in var c = NSColor.labelColor; look.performAsCurrentDrawingAppearance { c = NSColor(cgColor: NSColor.labelColor.cgColor) ?? c }; return c.withAlphaComponent(c.alphaComponent * 0.72) }
    /// Headings of a group, on see-through ground.
    static let heading = tone((0.20, 0.20, 0.22), (0.80, 0.80, 0.82))

    /// Small coloured words need more contrast than icons do.
    static let link = tone((0, 0.35, 0.55), (0.48, 0.86, 1))

    /// Words in the colour of an icon: deeper in light mode, or they can't be read. 4.5 to 1 at least, on a pill of the icon's ink too.
    static let greenWords = tone((0.137, 0.424, 0.224), (0.44, 0.86, 0.55)), yellowWords = tone((0.518, 0.333, 0.008), (1, 0.80, 0.28)), greyWords = tone((0.353, 0.353, 0.384), (0.72, 0.72, 0.75))
    static let tealWords = tone((0, 0.40, 0.376), (0.251, 0.816, 0.776)), orangeWords = tone((0.541, 0.239, 0), (1, 0.627, 0.341)), violetWords = tone((0.353, 0.255, 0.741), (0.73, 0.64, 1)), limeWords = tone((0.337, 0.408, 0), (0.784, 0.886, 0.235))
    static func words(_ ink: NSColor) -> NSColor { ink === green ? greenWords : ink === yellow ? yellowWords : ink === grey ? greyWords : ink === red ? redWords : ink === cyan ? link : ink === teal ? tealWords : ink === orange ? orangeWords : ink === violet ? violetWords : ink === lime ? limeWords : ink }

    /// The ground of something that lies on top of a window, such as History's sidebar when it floats: solid, or words below would show.
    static let bubble = tone((0.957, 0.961, 0.965), (0.169, 0.169, 0.184))
    /// The sheet the pictures of the welcome lie on.
    static let paper = tone((0.985, 0.99, 0.995), (0.13, 0.14, 0.155))
    /// A window of Terminal, in the guide. Dark in light mode too.
    static let terminal = NSColor(srgbRed: 0.114, green: 0.141, blue: 0.188, alpha: 1)
    /// A highlighter over the text of a capture.
    static let marker = NSColor(srgbRed: 1, green: 0.8, blue: 0.28, alpha: 0.35)
    /// Behind a capture that is swiped aside, under white icons.
    static let swipeCopy = NSColor(srgbRed: 0.102, green: 0.514, blue: 0.722, alpha: 1), swipePin = NSColor(srgbRed: 0.478, green: 0.384, blue: 0.918, alpha: 1), swipeDelete = NSColor(srgbRed: 0.847, green: 0.271, blue: 0.227, alpha: 1)

    static func tone(_ light: (CGFloat, CGFloat, CGFloat), _ dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { look in
            let c = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        }
    }

    static func tone(_ light: NSColor, _ dark: NSColor) -> NSColor { NSColor(name: nil) { $0.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light } }

    /// The pointer, on white as well as on black.
    static let pointer = NSColor(srgbRed: 0.039, green: 0.525, blue: 0.784, alpha: 1)

    /// The menu bar icon at rest: the app icon in one colour. The slip is large and lies on the marks at the top right.
    static let menuIcon = menuIcon(.init())

    /// One moment of it. `icon` is what happened, on the other side of the slip.
    static func menuIcon(_ p: MenuMark.Pose, _ icon: Icon? = nil, _ ink: NSColor = .black) -> NSImage {
        let image = NSImage(size: NSSize(width: 22, height: 22), flipped: false) { _ in
            guard let c = NSGraphicsContext.current?.cgContext else { return false }
            func between(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) -> CGFloat { a + (b - a) * k }
            // While it is coloured macOS no longer picks the colour, so the one it would pick is mixed in by hand.
            (p.tint > 0 ? tone((0, 0, 0), (1, 1, 1)).usingColorSpace(.sRGB)?.blended(withFraction: p.tint, of: ink.usingColorSpace(.sRGB) ?? ink) ?? ink : .black).set()
            c.beginTransparencyLayer(auxiliaryInfo: nil)
            let half = between(4.375, CropMarks.Size.small.box / 2, p.room) - 1.25 * p.near
            CropMarks.stroke(around: CGRect(x: 11 - half, y: 11 - half, width: 2 * half, height: 2 * half), .small)
            if p.slip > 0.02 {
                c.saveGState()
                c.translateBy(x: between(12.5, 11, p.level), y: between(13, 11, p.level))
                c.rotate(by: -0.17 * (1 - p.level))
                c.scaleBy(x: p.slip, y: 1)
                let h = between(5, 4, p.level), r = between(1.35, 0.8, p.level), edge = between(0.75, 0, p.level)
                func slip(_ e: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: NSRect(x: -h - e, y: -h - e, width: 2 * (h + e), height: 2 * (h + e)), xRadius: r + e, yRadius: r + e) }
                if edge > 0 { c.setBlendMode(.clear); slip(edge).fill(); c.setBlendMode(.normal) }
                slip(0).fill()
                c.restoreGState()
            }
            if p.sign > 0 { icon?.draw(in: c, at: CGPoint(x: 11, y: 11), .condensed, scale: CGSize(width: p.sign, height: 1)) }
            c.endTransparencyLayer()
            return true
        }
        image.isTemplate = p.tint == 0
        image.accessibilityDescription = "Pluck"
        return image
    }

    /// Soft and dark under the pointer, so that its blue stands out from bright pages. On dark ones it can't be seen.
    static let pointerShadow = (strength: 0.25, blur: 2.0)

    /// The four crop marks of one corner, all round the point. The middle is empty, so the letter below stays visible.
    static let crosshair: NSCursor = {
        let side: CGFloat = 32, c = side / 2
        let image = NSImage(size: NSSize(width: side, height: side), flipped: false) { _ in
            if let context = NSGraphicsContext.current?.cgContext {
                let scale = abs(context.convertToDeviceSpace(CGSize(width: 1, height: 1)).height)  // Shadows are measured in pixels.
                context.setShadow(offset: .zero, blur: pointerShadow.blur * scale, color: CGColor(gray: 0, alpha: pointerShadow.strength))
                context.beginTransparencyLayer(auxiliaryInfo: nil)
                defer { context.endTransparencyLayer() }
                pointer.set()
                CropMarks.stroke(around: CGRect(x: c, y: c, width: 0, height: 0), .large)
            }
            return true
        }
        return NSCursor(image: image, hotSpot: NSPoint(x: c, y: c))
    }()
    /// While an area is drawn, when the marks themselves are what the hand moves.
    static let nothing = NSCursor(image: NSImage(size: NSSize(width: 16, height: 16), flipped: false) { _ in true }, hotSpot: NSPoint(x: 8, y: 8))
}

/// Pluck's crop marks: at each corner two rows of squares that point outwards and stop short of it, as on a printed sheet. There
/// are three sizes and nothing in between, so there is no gap, length or thickness to choose. See Crop marks in docs/design.md.
struct CropMarks: View {
    enum Size {
        /// Inside an icon, round something in the interface, and alone.
        case small, medium, large
        /// A square is as wide as the mark is thick.
        var line: CGFloat { switch self { case .small: 1.25; case .medium: 1.5; case .large: 1.75 } }
        var squares: CGFloat { self == .large ? 4 : 3 }
        /// The box they stand round when they hold an icon.
        var box: CGFloat { self == .small ? 10.75 : 18.5 }
    }
    var size: Size, inset: CGSize
    init(_ size: Size, inset: CGSize = .zero) { (self.size, self.inset) = (size, inset) }
    /// Round its frame, or a little inside it, in the colour of its place.
    var body: some View {
        Shape(size: size, inset: inset).stroke(style: StrokeStyle(lineWidth: size.line)).accessibilityHidden(true)
    }
    private struct Shape: SwiftUI.Shape {
        var size: Size, inset: CGSize
        var animatableData: CGSize.AnimatableData { get { inset.animatableData } set { inset.animatableData = newValue } }
        func path(in r: CGRect) -> Path { Path(CropMarks.path(around: r.insetBy(dx: inset.width, dy: inset.height), size)) }
    }

    /// From the point where two marks would cross, one begins after a square and a half.
    static func path(around r: CGRect, line: CGFloat, squares: CGFloat) -> CGPath {
        let path = CGMutablePath(), gap = line * 1.5, length = line * squares
        for (x, dx) in [(r.minX, -1.0), (r.maxX, 1.0)] {
            for (y, dy) in [(r.minY, -1.0), (r.maxY, 1.0)] {
                path.move(to: CGPoint(x: x + dx * gap, y: y)); path.addLine(to: CGPoint(x: x + dx * (gap + length), y: y))
                path.move(to: CGPoint(x: x, y: y + dy * gap)); path.addLine(to: CGPoint(x: x, y: y + dy * (gap + length)))
            }
        }
        return path
    }
    static func path(around r: CGRect, _ size: Size) -> CGPath { path(around: r, line: size.line, squares: size.squares) }

    /// Into the current context, in the colour that is set.
    static func stroke(around r: CGRect, _ size: Size) {
        let p = NSBezierPath(cgPath: path(around: r, size))
        p.lineWidth = size.line
        p.stroke()
    }
}

extension NSAlert {
    /// The button for what can't be taken back: white on red. macOS 27 makes its own in a strong red on red, hard to read, and allows no other words on it.
    /// Return doesn't press it.
    func addRemoval(_ title: String) {
        let button = addButton(withTitle: title), middle = NSMutableParagraphStyle()
        button.keyEquivalent = ""
        button.bezelColor = Ink.removal
        middle.alignment = .center
        button.attributedTitle = NSAttributedString(string: title, attributes: [.foregroundColor: NSColor.white, .font: button.font ?? .systemFont(ofSize: 13), .paragraphStyle: middle])
    }

    /// Asks on the window in front before something is removed.
    static func ask(_ question: String, _ detail: String, _ title: String, then act: @escaping () -> Void) {
        let alert = NSAlert()
        alert.messageText = question
        alert.informativeText = detail
        alert.addRemoval(title)
        alert.addButton(withTitle: "Cancel")
        let answer: (NSApplication.ModalResponse) -> Void = { if $0 == .alertFirstButtonReturn { act() } }
        if let window = NSApp.keyWindow { alert.beginSheetModal(for: window, completionHandler: answer) } else { answer(alert.runModal()) }
    }
}
