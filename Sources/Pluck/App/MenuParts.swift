import AppKit

/// The icons of the menu, all centred in one column so that every title starts at the same place.
enum MenuIcon {
    /// Without a colour the menu tints it like its own text.
    static func image(_ symbol: String, _ color: NSColor? = nil, isBig: Bool = false) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: isBig ? 18 : 13.5, weight: .medium)
        guard let mark = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(configuration) else { return nil }
        let image = NSImage(size: NSSize(width: 24, height: isBig ? 22 : 18), flipped: false) { r in
            let place = NSRect(x: r.midX - mark.size.width / 2, y: r.midY - mark.size.height / 2, width: mark.size.width, height: mark.size.height)
            mark.draw(in: place)
            if let color { color.set(); place.insetBy(dx: -1, dy: -1).fill(using: .sourceAtop) }
            return true
        }
        image.isTemplate = color == nil
        return image
    }
}

/// The list macOS keeps of iPhones and iPads nearby, each with Take Photo and Scan Documents.
@MainActor
enum PhoneMenu {
    private static var row: NSMenuItem?

    /// Always there: without a device it says what is missing, or nobody would find it.
    static func add(to menu: NSMenu) {
        if let row, menu.items.contains(row) { return }
        let row = NSMenuItem(title: "From iPhone or iPad", action: nil, keyEquivalent: "")
        row.submenu = devices() ?? help()
        menu.addItem(row)
        Self.row = row
    }

    /// macOS makes its list only for a menu of the main menu bar, at the moment that becomes the main one. Pluck never shows
    /// its own, so another takes its place for an instant, and the list moves here.
    private static func devices() -> NSMenu? {
        let main = NSApp.mainMenu, stand = NSMenu(), host = NSMenuItem(), lender = NSMenu(), item = NSMenuItem(title: "From iPhone or iPad", action: nil, keyEquivalent: "")
        item.identifier = NSMenuItem.importFromDeviceIdentifier
        lender.addItem(item)
        host.submenu = lender
        stand.addItem(NSMenuItem())
        stand.addItem(host)
        NSApp.mainMenu = stand
        defer { NSApp.mainMenu = main }
        guard let list = item.submenu else { return nil }
        list.update()
        // Without a device nearby macOS lists the same actions, all of them off.
        guard list.items.contains(where: { ($0.target as? NSMenuItemValidation)?.validateMenuItem($0) == true }) else { return nil }
        item.submenu = nil
        return list
    }

    private static func help() -> NSMenu {
        let menu = NSMenu()
        for line in ["No iPhone or iPad found", "Turn on Bluetooth and Wi-Fi on both"] { menu.addItem(NSMenuItem(title: line, action: nil, keyEquivalent: "")) }
        menu.addItem(.separator())
        let open = NSMenuItem(title: "Bluetooth Settings…", action: #selector(AppDelegate.openBluetooth), keyEquivalent: "")
        open.target = NSApp.delegate
        menu.addItem(open)
        return menu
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
        let red = Ink.tone((0.68, 0.13, 0.10), (1, 0.62, 0.59))
        let text = NSMutableAttributedString(string: "Quit", attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: red])
        text.append(NSAttributedString(string: "  ⌘Q", attributes: [.font: NSFont.systemFont(ofSize: 12), .foregroundColor: red.withAlphaComponent(isLit ? 0.95 : 0.72)]))
        return text
    }
    private var pill: NSRect {
        let width = ceil(pillText(false).size().width) + 20
        return NSRect(x: bounds.maxX - Self.inset - width, y: bounds.midY - 11, width: width, height: 22)
    }

    /// The pointer has to be on the pill, since a click beside it does nothing. The arrow keys can only mean the pill.
    var isLit: Bool { isOver || isChosen && isByKeys }
    private var isByKeys = false

    override func draw(_ dirtyRect: NSRect) {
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
    /// Takes the keys only while it is chosen. macOS chooses a view that always wants them as soon as the menu opens,
    /// and Return would then quit.
    override var acceptsFirstResponder: Bool { isChosen }
    var isChosen = false {
        didSet {
            guard isChosen != oldValue else { return }
            needsDisplay = true
            isByKeys = NSApp.currentEvent?.type == .keyDown
            if isChosen { window?.makeFirstResponder(self) } else if window?.firstResponder === self { window?.makeFirstResponder(nil) }
        }
    }
    override func keyDown(with event: NSEvent) {
        if isChosen, ["\r", "\u{3}", " "].contains(event.charactersIgnoringModifiers ?? "") { leave() } else { super.keyDown(with: event) }
    }
    override func accessibilityPerformPress() -> Bool { leave(); return true }

    private func leave() {
        enclosingMenuItem?.menu?.cancelTracking()
        DispatchQueue.main.async(execute: quit)
    }
}
