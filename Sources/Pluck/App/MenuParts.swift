import AppKit

/// The icons of the menu, all centred in one column so that every title starts at the same place.
enum MenuIcon {
    private static func ink(_ light: (CGFloat, CGFloat, CGFloat), _ dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { look in
            let c = look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: 1)
        }
    }
    /// Printing inks, a little deeper on light menus.
    static let cyan = ink((0, 0.58, 0.82), (0.36, 0.80, 0.97)), magenta = ink((0.86, 0.16, 0.48), (1, 0.46, 0.68)), yellow = ink((0.87, 0.58, 0), (1, 0.80, 0.28))
    static let grey = ink((0.42, 0.42, 0.45), (0.69, 0.69, 0.71))

    /// Without a colour the menu tints it like its own text.
    static func image(_ symbol: String, _ color: NSColor? = nil, isBig: Bool = false) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: isBig ? 18 : 13.5, weight: .medium)
        guard let mark = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return nil }
        // The height of the big one makes its row taller.
        let image = NSImage(size: NSSize(width: 24, height: isBig ? 34 : 18), flipped: false) { r in
            let place = NSRect(x: r.midX - mark.size.width / 2, y: r.midY - mark.size.height / 2, width: mark.size.width, height: mark.size.height)
            mark.draw(in: place)
            if let color { color.set(); place.insetBy(dx: -1, dy: -1).fill(using: .sourceAtop) }
            return true
        }
        image.isTemplate = color == nil
        return image
    }
}

/// The last row: which Pluck this is, and the way out.
final class MenuFooter: NSView {
    private let quit: () -> Void
    private var isOver = false { didSet { if isOver != oldValue { needsDisplay = true } } }
    private let version = "Pluck \(Updater.version)"
    private static let inset: CGFloat = { if #available(macOS 26, *) { 15 } else { 14 } }()

    init(quit: @escaping () -> Void) {
        self.quit = quit
        super.init(frame: NSRect(x: 0, y: 0, width: 220, height: 32))
        autoresizingMask = .width
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("Quit Pluck")
        setAccessibilityHelp(version)
    }
    required init?(coder: NSCoder) { fatalError("not used") }

    private func pillText(_ isLit: Bool) -> NSAttributedString {
        let red = NSColor(name: nil) { look in
            look.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? NSColor(srgbRed: 1, green: 0.62, blue: 0.59, alpha: 1) : NSColor(srgbRed: 0.68, green: 0.13, blue: 0.10, alpha: 1)
        }
        let text = NSMutableAttributedString(string: "Quit", attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: red])
        text.append(NSAttributedString(string: "  ⌘Q", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: red.withAlphaComponent(isLit ? 0.95 : 0.72)]))
        return text
    }
    private var pill: NSRect {
        let width = ceil(pillText(false).size().width) + 20
        return NSRect(x: bounds.maxX - Self.inset - width, y: bounds.midY - 11, width: width, height: 22)
    }

    override func draw(_ dirtyRect: NSRect) {
        let isLit = isOver || enclosingMenuItem?.isHighlighted == true
        let label = NSAttributedString(string: version, attributes: [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.secondaryLabelColor])
        label.draw(at: NSPoint(x: Self.inset, y: bounds.midY - label.size().height / 2))
        NSColor.systemRed.withAlphaComponent(isLit ? 0.30 : 0.15).setFill()
        NSBezierPath(roundedRect: pill, xRadius: 11, yRadius: 11).fill()
        let text = pillText(isLit), size = text.size()
        text.draw(at: NSPoint(x: pill.midX - size.width / 2, y: pill.midY - size.height / 2))
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: pill, options: [.mouseEnteredAndExited, .activeAlways], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { isOver = true }
    override func mouseExited(with event: NSEvent) { isOver = false }
    override func mouseUp(with event: NSEvent) { if pill.insetBy(dx: -4, dy: -4).contains(convert(event.locationInWindow, from: nil)) { leave() } }
    override var acceptsFirstResponder: Bool { true }
    override func keyDown(with event: NSEvent) {
        if enclosingMenuItem?.isHighlighted == true, ["\r", "\u{3}", " "].contains(event.charactersIgnoringModifiers ?? "") { leave() } else { super.keyDown(with: event) }
    }
    override func accessibilityPerformPress() -> Bool { leave(); return true }

    private func leave() {
        enclosingMenuItem?.menu?.cancelTracking()
        DispatchQueue.main.async(execute: quit)
    }
}
