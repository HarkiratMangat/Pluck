import AppKit
import Carbon.HIToolbox

@MainActor
protocol OverlayDelegate: AnyObject {
    func overlay(_ view: OverlayView, didSelect rect: CGRect, modifiers: NSEvent.ModifierFlags)
    func overlay(_ view: OverlayView, isResting rect: CGRect)
    func overlayDidCancel()
    func overlayHint(for modifiers: NSEvent.ModifierFlags) -> String?
}

/// Two windows cover each display. The catcher takes the mouse and keyboard; the ink above it only draws and can never
/// take either. On release the catcher goes away at once, so ⌘V already reaches the app below while the ink fades out.
class CoverPanel: NSPanel {
    let displayID: CGDirectDisplayID

    init(screen: NSScreen, view: NSView) {
        displayID = screen.displayID
        // Non-activating: the app underneath keeps its focus, its selection and its open popovers.
        super.init(contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .screenSaver
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        animationBehavior = .none
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        contentView = view
        setFrame(screen.frame, display: false)
    }

    override var canBecomeMain: Bool { false }
}

final class InkPanel: CoverPanel {
    let ink: InkView
    init(screen: NSScreen, frozen: CGImage?) {
        ink = InkView(frame: CGRect(origin: .zero, size: screen.frame.size), scale: screen.backingScaleFactor, frozen: frozen)
        super.init(screen: screen, view: ink)
        ignoresMouseEvents = true
    }
    override var canBecomeKey: Bool { false }
}

final class OverlayPanel: CoverPanel {
    let surface: OverlayView
    let inkPanel: InkPanel
    init(screen: NSScreen, frozen: CGImage?) {
        inkPanel = InkPanel(screen: screen, frozen: frozen)
        surface = OverlayView(frame: CGRect(origin: .zero, size: screen.frame.size), scale: screen.backingScaleFactor, ink: inkPanel.ink)
        super.init(screen: screen, view: surface)
        acceptsMouseMovedEvents = true
        // Said outright, or a clear window lets clicks fall through.
        ignoresMouseEvents = false
    }
    override var canBecomeKey: Bool { true }

    func show() { orderFrontRegardless(); inkPanel.orderFrontRegardless(); inkPanel.ink.dim() }
    /// The mouse and the keyboard go back to the app below at once. Only the shade takes a moment to lift.
    func hide(then done: @escaping () -> Void) {
        orderOut(nil)
        inkPanel.ink.lift { [inkPanel] in inkPanel.orderOut(nil); done() }
    }
    var windowIDs: [CGWindowID] { [CGWindowID(windowNumber), CGWindowID(inkPanel.windowNumber)] }
}

/// Follows the pointer and the keys.
final class OverlayView: NSView {
    weak var delegate: OverlayDelegate?
    private(set) var selection: CGRect?

    private let ink: InkView
    private let scale: CGFloat

    private var anchor: CGPoint?
    private var pointer = CGPoint.zero
    private var spaceHeld = false
    private var restTimer: Timer?
    /// The shortcut's own keys are usually still down when the overlay appears. They mean nothing until let go once.
    private var modifiersArmed = NSEvent.modifierFlags.isDisjoint(with: Shortcut.allowed)
    private var finished = false

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    init(frame: CGRect, scale: CGFloat, ink: InkView) {
        self.scale = scale
        self.ink = ink
        super.init(frame: frame)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.activeAlways, .inVisibleRect, .mouseMoved, .mouseEnteredAndExited, .cursorUpdate], owner: self))
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("Drag across the text to capture. Press Escape to cancel.")
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Pointer

    override func cursorUpdate(with event: NSEvent) { if !finished { cursor.set() } }
    /// The pointer is made of the marks, and so is the selection: while one is there the other is not.
    private var cursor: NSCursor { anchor == nil ? Ink.crosshair : Ink.nothing }
    override func resetCursorRects() { addCursorRect(bounds, cursor: Ink.crosshair) }

    override func mouseEntered(with event: NSEvent) {
        guard !finished else { return }
        // Keys go to the display the pointer is on. A drag stays with the display it began on.
        if anchor == nil { window?.makeKey() }
        cursor.set()
    }

    /// Another display may have been the one listening when the keys came up.
    private func arm(_ event: NSEvent) { if event.modifierFlags.isDisjoint(with: Shortcut.allowed) { modifiersArmed = true } }

    override func mouseMoved(with event: NSEvent) {
        guard !finished else { return }
        arm(event)
        pointer = convert(event.locationInWindow, from: nil)
        if NSCursor.current != Ink.crosshair { Ink.crosshair.set() }
        ink.placeHint(at: pointer)
        KeysTip.shared.pointer(at: NSEvent.mouseLocation)
    }

    override func mouseExited(with event: NSEvent) { if anchor == nil { ink.showHint(nil, at: pointer) } }

    override func mouseDown(with event: NSEvent) {
        guard !finished else { return }
        arm(event)
        pointer = clamped(convert(event.locationInWindow, from: nil))
        anchor = pointer
        KeysTip.shared.hide()
        ink.showHint(nil, at: pointer)
        // From here the marks lie where the pointer was, and part as it moves.
        ink.show(CGRect(origin: pointer, size: .zero))
        cursor.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard !finished, let from = anchor else { return }
        arm(event)
        let next = clamped(convert(event.locationInWindow, from: nil))
        if spaceHeld, let s = selection {
            // Slide the whole selection, stopping at the edges without changing its size.
            let dx = min(max(next.x - pointer.x, -s.minX), bounds.maxX - s.maxX)
            let dy = min(max(next.y - pointer.y, -s.minY), bounds.maxY - s.maxY)
            anchor = CGPoint(x: from.x + dx, y: from.y + dy)
            pointer = CGPoint(x: pointer.x + dx, y: pointer.y + dy)
        } else {
            pointer = next
        }
        select(from: anchor!, to: pointer)
        ink.placeHint(at: pointer)
    }

    override func mouseUp(with event: NSEvent) {
        guard !finished, anchor != nil else { return }
        restTimer?.invalidate()
        anchor = nil
        spaceHeld = false
        guard let s = selection, s.width >= 5, s.height >= 5 else {
            selection = nil
            ink.clear()
            cursor.set()
            ink.showHint("Drag across the text. Esc cancels.", at: pointer)
            return
        }
        finished = true
        ink.showHint(nil, at: pointer)
        delegate?.overlay(self, didSelect: s, modifiers: modifiersArmed ? event.modifierFlags : [])
    }

    override func rightMouseDown(with event: NSEvent) { cancel() }
    override func otherMouseDown(with event: NSEvent) { cancel() }

    // MARK: Keys

    override func keyDown(with event: NSEvent) {
        switch Int(event.keyCode) {
        case kVK_Escape: cancel()
        case kVK_Space: if anchor != nil { spaceHeld = true }
        case kVK_ANSI_Period where event.modifierFlags.contains(.command): cancel()
        default: break  // Swallowed: a stray key must not reach the app below or beep.
        }
    }

    override func keyUp(with event: NSEvent) { if Int(event.keyCode) == kVK_Space { spaceHeld = false } }
    override func performKeyEquivalent(with event: NSEvent) -> Bool { keyDown(with: event); return true }

    override func flagsChanged(with event: NSEvent) {
        guard !finished else { return }
        arm(event)
        let held = event.modifierFlags.intersection(Shortcut.allowed)
        ink.showHint(modifiersArmed ? delegate?.overlayHint(for: held) : nil, at: pointer)
    }

    private func cancel() {
        guard !finished else { return }
        finished = true
        restTimer?.invalidate()
        delegate?.overlayDidCancel()
    }

    // MARK: Drawing

    private func clamped(_ p: CGPoint) -> CGPoint { CGPoint(x: min(max(p.x, 0), bounds.maxX), y: min(max(p.y, 0), bounds.maxY)) }

    private func select(from a: CGPoint, to b: CGPoint) {
        func snap(_ v: CGFloat) -> CGFloat { (v * scale).rounded() / scale }
        let s = CGRect(x: snap(min(a.x, b.x)), y: snap(min(a.y, b.y)), width: snap(abs(a.x - b.x)), height: snap(abs(a.y - b.y)))
        guard s != selection else { return }
        selection = s
        ink.show(s)
        restTimer?.invalidate()
        // People slow down before they let go. That pause is enough to have the text ready on release.
        let timer = Timer(timeInterval: 0.09, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, !self.finished, self.anchor != nil, let s = self.selection, s.width >= 5, s.height >= 5 else { return }
                self.delegate?.overlay(self, isResting: s)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        restTimer = timer
    }
}

/// Draws the selection. Everything here is a plain layer whose geometry changes, so nothing is redrawn while dragging.
final class InkView: NSView {
    /// Everything, so that it can fade as one.
    private let stage = CALayer()
    /// Four sheets around the selection, dimmed as one.
    private let shade = CALayer()
    private let veils = (0..<4).map { _ in CALayer() }
    /// What the round corners leave over of the four sheets.
    private let corners = (0..<4).map { _ in CAShapeLayer() }
    private let tint = CALayer(), rim = CALayer(), marks = CAShapeLayer()
    private var drawn = Rim()
    private let hint = HintLayer()

    /// One level, from the shortcut to the release. Low, so that the area never looks like a white box laid on the page.
    private static let dimness: Float = 0.24
    private static let wash = 0.02, radius: CGFloat = 4

    override var isFlipped: Bool { true }

    init(frame: CGRect, scale: CGFloat, frozen: CGImage?) {
        super.init(frame: frame)
        wantsLayer = true
        layer!.actions = Self.still
        for l in [stage, shade] { l.frame = bounds; l.actions = Self.still }
        layer!.addSublayer(stage)
        if let frozen {
            let picture = CALayer()
            picture.frame = bounds
            picture.contents = frozen
            picture.actions = Self.still
            stage.addSublayer(picture)
        }
        shade.opacity = 0
        stage.addSublayer(shade)
        for veil in veils {
            veil.backgroundColor = NSColor.black.cgColor
            veil.actions = Self.still
            shade.addSublayer(veil)
        }
        veils[0].frame = bounds
        let r = Self.radius, piece = CGMutablePath()
        piece.move(to: .zero)
        piece.addLine(to: CGPoint(x: r, y: 0))
        piece.addArc(center: CGPoint(x: r, y: r), radius: r, startAngle: -.pi / 2, endAngle: .pi, clockwise: true)
        piece.closeSubpath()
        for corner in corners {
            (corner.path, corner.fillColor, corner.contentsScale, corner.anchorPoint, corner.isHidden) = (piece, .black, scale, .zero, true)
            corner.bounds = CGRect(x: 0, y: 0, width: r, height: r)
            corner.actions = Self.still
            shade.addSublayer(corner)
        }
        for l in [tint, rim] { l.actions = Self.still; stage.addSublayer(l) }
        rim.contentsScale = scale
        marks.fillColor = nil
        marks.actions = Self.still
        marks.contentsScale = scale
        // The pointer's own, which goes as the marks turn white.
        (marks.shadowColor, marks.shadowRadius, marks.shadowOffset) = (.black, Ink.pointerShadow.blur / 2, .zero)
        stage.addSublayer(marks)
        hint.scale(to: scale)
        stage.addSublayer(hint)
    }

    required init?(coder: NSCoder) { fatalError() }

    private static let still: [String: CAAction] = ["bounds": NSNull(), "position": NSNull(), "path": NSNull(), "opacity": NSNull(), "sublayers": NSNull(), "contents": NSNull(), "hidden": NSNull(), "frame": NSNull(), "shadowOpacity": NSNull(), "transform": NSNull(), "cornerRadius": NSNull(), "contentsCenter": NSNull(), "backgroundColor": NSNull(), "strokeColor": NSNull(), "lineWidth": NSNull()]

    func showHint(_ text: String?, at pointer: CGPoint) {
        guard let text else { return hint.isHidden = true }
        let isNew = hint.isHidden
        hint.show(text)
        placeHint(at: pointer)
        if isNew {
            hint.opacity = 0
            fade(hint, to: 1, over: 0.12)
        }
    }

    /// Over the first 14 points of the drag the pointer's marks, large and blue, become those of a selection, medium and white.
    /// It follows the hand: whoever goes back sees it go back.
    func show(_ s: CGRect, isWhole: Bool = false) {
        veils[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: s.minY)
        veils[1].frame = CGRect(x: 0, y: s.maxY, width: bounds.width, height: bounds.height - s.maxY)
        veils[2].frame = CGRect(x: 0, y: s.minY, width: s.minX, height: s.height)
        veils[3].frame = CGRect(x: s.maxX, y: s.minY, width: bounds.width - s.maxX, height: s.height)
        let k = isWhole ? 1 : min(1, hypot(s.width, s.height) / 14), done = k * k * (3 - 2 * k)
        let from = CropMarks.Size.large, to = CropMarks.Size.medium, line = from.line + (to.line - from.line) * done
        marks.path = CropMarks.path(around: s, line: line, squares: from.squares + (to.squares - from.squares) * done)
        marks.lineWidth = line
        marks.strokeColor = (Ink.pointer.blended(withFraction: done, of: .white) ?? .white).cgColor
        marks.shadowOpacity = Float(Ink.pointerShadow.strength * (1 - done))
        let r = min(Self.radius, s.width / 2, s.height / 2)
        for (corner, (x, y)) in zip(corners, [(s.minX, s.minY), (s.maxX, s.minY), (s.minX, s.maxY), (s.maxX, s.maxY)]) {
            corner.position = CGPoint(x: x, y: y)
            corner.setAffineTransform(CGAffineTransform(scaleX: (x == s.minX ? r : -r) / Self.radius, y: (y == s.minY ? r : -r) / Self.radius))
        }
        tint.frame = s
        tint.cornerRadius = r
        tint.backgroundColor = Ink.ice.withAlphaComponent(Self.wash * done).cgColor
        rim.frame = s.insetBy(dx: -Rim.room, dy: -Rim.room)
        if let (image, center) = drawn.around(s.size, scale: rim.contentsScale, radius: Self.radius) { rim.contents = image; rim.contentsCenter = center }
        rim.opacity = Float(done)
        for l in [tint, rim, marks] + corners { l.isHidden = false }
    }

    func clear() {
        for (i, veil) in veils.enumerated() { veil.frame = i == 0 ? bounds : .zero }
        for l in [tint, rim, marks] + corners { l.isHidden = true }
    }

    /// Beside the pointer, on whichever side has room.
    func placeHint(at pointer: CGPoint) {
        guard !hint.isHidden else { return }
        let size = hint.bounds.size
        var origin = CGPoint(x: pointer.x + 18, y: pointer.y + 18)
        if origin.x + size.width > bounds.maxX - 8 { origin.x = pointer.x - 18 - size.width }
        if origin.y + size.height > bounds.maxY - 8 { origin.y = pointer.y - 18 - size.height }
        hint.frame = CGRect(origin: origin, size: size)
    }

    // MARK: Coming and going

    func dim() { fade(shade, to: Self.dimness, over: 0.24) }

    /// The marks go at once, the shade right behind them.
    func lift(then done: @escaping () -> Void) {
        for l in [tint, rim, marks, hint] { l.isHidden = true }
        CATransaction.begin()
        CATransaction.setCompletionBlock(done)
        fade(stage, to: 0, over: 0.2)
        CATransaction.commit()
    }

    #if DEBUG
    var fades: (shade: Float, stage: Float) { (shade.presentation()?.opacity ?? -1, stage.presentation()?.opacity ?? -1) }
    #endif

    // MARK: The last area

    /// Shows an area that was not drawn by hand.
    func outline(_ rect: CGRect) {
        show(rect, isWhole: true)
    }

    /// A glance at where the last area was, then gone.
    func fadeAway(then done: @escaping () -> Void) {
        CATransaction.begin()
        CATransaction.setCompletionBlock(done)
        for l in [tint, rim, marks] { fade(l, to: 0, over: 0.35) }
        CATransaction.commit()
    }

    private func fade(_ target: CALayer, to value: Float, over duration: Double) {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = target.presentation()?.opacity ?? target.opacity
        animation.toValue = value
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(controlPoints: 0.3, 0.6, 0.3, 1)
        target.opacity = value
        target.add(animation, forKey: "fade")
    }
}

/// The line along the edge of the selection and the soft shadow around it, none of which falls on the words. One small picture whose
/// middle is stretched, so that it costs the same for any size. Only an area too small for that is drawn anew as it grows.
private struct Rim {
    static let room: CGFloat = 32, line = 0.10, shadow = (strength: 0.10, blur: 18.0, drop: 3.0)
    private var size = CGSize.zero

    /// Nil while the last one still fits.
    mutating func around(_ area: CGSize, scale: CGFloat, radius: CGFloat) -> (CGImage, CGRect)? {
        let room = Self.room, most = 2 * room + 1, inner = CGSize(width: min(area.width, most), height: min(area.height, most))
        guard inner != size else { return nil }
        size = inner
        let whole = CGSize(width: inner.width + 2 * room, height: inner.height + 2 * room), hole = CGRect(origin: CGPoint(x: room, y: room), size: inner)
        guard let c = CGContext(data: nil, width: max(1, Int((whole.width * scale).rounded())), height: max(1, Int((whole.height * scale).rounded())), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        c.scaleBy(x: scale, y: scale)
        func shape(_ r: CGRect, _ radius: CGFloat) -> CGPath { let k = max(0, min(radius, r.width / 2, r.height / 2)); return CGPath(roundedRect: r, cornerWidth: k, cornerHeight: k, transform: nil) }
        c.saveGState()
        c.addRect(CGRect(origin: .zero, size: whole)); c.addPath(shape(hole, radius)); c.clip(using: .evenOdd)
        // Only the shadow is wanted, so what casts it stands far to the side.
        let far = whole.width + 100
        c.setShadow(offset: CGSize(width: far * scale, height: -Self.shadow.drop * scale), blur: Self.shadow.blur * scale, color: CGColor(gray: 0, alpha: Self.shadow.strength))
        c.addPath(shape(hole.offsetBy(dx: -far, dy: 0), radius)); c.fillPath()
        c.restoreGState()
        if inner.width > 1, inner.height > 1 {
            c.setStrokeColor(Ink.ice.withAlphaComponent(Self.line).cgColor); c.setLineWidth(1)
            c.addPath(shape(hole.insetBy(dx: 0.5, dy: 0.5), radius - 0.5)); c.strokePath()
        }
        guard let image = c.makeImage() else { return nil }
        // Along a side that is long enough, the one point in the middle is what stretches.
        func middle(_ inner: CGFloat, _ whole: CGFloat) -> (CGFloat, CGFloat) { inner < most ? (0, 1) : ((whole - 1) / 2 / whole, 1 / whole) }
        let (x, w) = middle(inner.width, whole.width), (y, h) = middle(inner.height, whole.height)
        return (image, CGRect(x: x, y: y, width: w, height: h))
    }
}

/// A small label that follows the pointer while a modifier key changes what the capture will do.
private final class HintLayer: CALayer {
    private let label = CATextLayer()

    override init() {
        super.init()
        backgroundColor = NSColor(white: 0.08, alpha: 0.9).cgColor
        cornerRadius = 6
        isHidden = true
        actions = ["position": NSNull(), "bounds": NSNull(), "hidden": NSNull(), "opacity": NSNull()]
        label.actions = ["contents": NSNull(), "position": NSNull(), "bounds": NSNull()]
        label.foregroundColor = NSColor.white.cgColor
        addSublayer(label)
    }

    override init(layer: Any) { super.init(layer: layer) }
    required init?(coder: NSCoder) { fatalError() }

    func scale(to scale: CGFloat) { label.contentsScale = scale; contentsScale = scale }

    func show(_ text: String) {
        let string = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white])
        let size = string.size()
        label.string = string
        label.frame = CGRect(x: 8, y: 5, width: ceil(size.width), height: ceil(size.height))
        bounds.size = CGSize(width: ceil(size.width) + 16, height: ceil(size.height) + 10)
        isHidden = false
    }
}
