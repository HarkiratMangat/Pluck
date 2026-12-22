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

    func show() { orderFrontRegardless(); inkPanel.orderFrontRegardless() }
    func hide() { orderOut(nil); inkPanel.orderOut(nil) }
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
    private var modifiersArmed = false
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

    override func cursorUpdate(with event: NSEvent) { if !finished { Ink.crosshair.set() } }
    override func resetCursorRects() { addCursorRect(bounds, cursor: Ink.crosshair) }

    override func mouseEntered(with event: NSEvent) {
        guard !finished else { return }
        // Keys go to the display the pointer is on. A drag stays with the display it began on.
        if anchor == nil { window?.makeKey() }
        Ink.crosshair.set()
    }

    override func mouseMoved(with event: NSEvent) {
        guard !finished else { return }
        pointer = convert(event.locationInWindow, from: nil)
        if NSCursor.current != Ink.crosshair { Ink.crosshair.set() }
        ink.placeHint(at: pointer)
    }

    override func mouseExited(with event: NSEvent) { if anchor == nil { ink.showHint(nil, at: pointer) } }

    override func mouseDown(with event: NSEvent) {
        guard !finished else { return }
        pointer = clamped(convert(event.locationInWindow, from: nil))
        anchor = pointer
        ink.showHint(nil, at: pointer)
    }

    override func mouseDragged(with event: NSEvent) {
        guard !finished, let from = anchor else { return }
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
        let held = event.modifierFlags.intersection([.shift, .option, .command, .control])
        if held.isEmpty { modifiersArmed = true }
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
    private let veils = (0..<4).map { _ in CALayer() }
    private let casing = CAShapeLayer(), frameLine = CAShapeLayer()
    private let hint = HintLayer()

    private static let restingVeil: Float = 0.16, drawingVeil: Float = 0.34

    override var isFlipped: Bool { true }

    init(frame: CGRect, scale: CGFloat, frozen: CGImage?) {
        super.init(frame: frame)
        wantsLayer = true
        layer!.actions = Self.still
        if let frozen {
            let picture = CALayer()
            picture.frame = bounds
            picture.contents = frozen
            picture.actions = Self.still
            layer!.addSublayer(picture)
        }
        for veil in veils {
            veil.backgroundColor = NSColor.black.cgColor
            veil.opacity = Self.restingVeil
            veil.actions = Self.still
            layer!.addSublayer(veil)
        }
        veils[0].frame = bounds
        for (line, color, width) in [(casing, Ink.casing, 2.5), (frameLine, Ink.pencil, 1.5)] {
            line.fillColor = nil
            line.strokeColor = color.cgColor
            line.lineWidth = width
            line.actions = Self.still
            line.contentsScale = scale
            layer!.addSublayer(line)
        }
        hint.scale(to: scale)
        layer!.addSublayer(hint)
    }

    required init?(coder: NSCoder) { fatalError() }

    private static let still: [String: CAAction] = ["bounds": NSNull(), "position": NSNull(), "path": NSNull(), "opacity": NSNull(), "sublayers": NSNull(), "contents": NSNull(), "hidden": NSNull(), "frame": NSNull()]

    func showHint(_ text: String?, at pointer: CGPoint) {
        if let text { hint.show(text); placeHint(at: pointer) } else { hint.isHidden = true }
    }

    func show(_ s: CGRect) {
        veils[0].frame = CGRect(x: 0, y: 0, width: bounds.width, height: s.minY)
        veils[1].frame = CGRect(x: 0, y: s.maxY, width: bounds.width, height: bounds.height - s.maxY)
        veils[2].frame = CGRect(x: 0, y: s.minY, width: s.minX, height: s.height)
        veils[3].frame = CGRect(x: s.maxX, y: s.minY, width: bounds.width - s.maxX, height: s.height)
        for veil in veils { veil.opacity = Self.drawingVeil }
        let path = CGMutablePath()
        path.addRect(s.insetBy(dx: -0.75, dy: -0.75))
        path.addPath(Ink.cropMarks(around: s, gap: 5, length: 9))
        casing.path = path
        frameLine.path = path
        frameLine.isHidden = false
        casing.isHidden = false
    }

    func clear() {
        for (i, veil) in veils.enumerated() { veil.frame = i == 0 ? bounds : .zero; veil.opacity = Self.restingVeil }
        frameLine.isHidden = true
        casing.isHidden = true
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

    // MARK: After release

    /// Shows an area that was not drawn by hand.
    func outline(_ rect: CGRect) {
        show(rect)
        for veil in veils { veil.opacity = 0 }
    }

    /// The rest of the screen comes back at once; the frame waits for the reading.
    func settle() {
        for veil in veils { fade(veil, to: 0, over: 0.14) }
    }

    /// Lights up exactly the lines that were read, then lets go of them.
    func reveal(_ lines: [CGRect], then done: @escaping () -> Void) {
        for veil in veils { veil.opacity = 0 }
        fade(frameLine, to: 0, over: 0.2)
        fade(casing, to: 0, over: 0.2)
        CATransaction.begin()
        CATransaction.setCompletionBlock(done)
        for rect in lines {
            let bar = CALayer()
            bar.frame = rect
            bar.cornerRadius = min(4, rect.height * 0.18)
            bar.backgroundColor = Ink.pencil.cgColor
            bar.opacity = 0
            layer!.addSublayer(bar)
            let glow = CAKeyframeAnimation(keyPath: "opacity")
            glow.values = [0, 0.45, 0.45, 0]
            glow.keyTimes = [0, 0.12, 0.45, 1]
            glow.duration = 0.62
            glow.timingFunctions = [.init(name: .easeOut), .init(name: .linear), .init(name: .easeOut)]
            bar.add(glow, forKey: "glow")
        }
        if lines.isEmpty {
            let wait = CABasicAnimation(keyPath: "opacity")
            wait.duration = 0.2
            hint.add(wait, forKey: "wait")
        }
        CATransaction.commit()
    }

    private func fade(_ target: CALayer, to value: Float, over duration: Double) {
        let animation = CABasicAnimation(keyPath: "opacity")
        animation.fromValue = target.presentation()?.opacity ?? target.opacity
        animation.toValue = value
        animation.duration = duration
        animation.timingFunction = CAMediaTimingFunction(name: .easeOut)
        target.opacity = value
        target.add(animation, forKey: "fade")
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
        actions = ["position": NSNull(), "bounds": NSNull(), "hidden": NSNull()]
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
