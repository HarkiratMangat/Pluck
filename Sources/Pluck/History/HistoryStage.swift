import AppKit
import QuartzCore
import SwiftUI

/// The whole of the History window. Its parts are laid out once and then only moved, by numbers that each follow a spring:
/// laying out the text anew in every frame is what makes a sidebar stutter. See History in docs/design.md.
@MainActor
final class HistoryStage: NSView, NSPopoverDelegate {
    static let smallest = NSSize(width: 720, height: 360), usual = NSSize(width: 758, height: 586)
    private static let sidebar: CGFloat = 240, bar: CGFloat = 52, footHeight: CGFloat = 26
    /// How far the middle of the words at the foot is from the edge, on both sides of the line.
    static let footLine: CGFloat = 17.5
    /// How much of the hidden sidebar is in sight: at rest, with the pointer near, and out.
    private static let edge: CGFloat = 11, near: CGFloat = 25, full: CGFloat = 248

    let desk: HistoryDesk
    let text = Writing()
    private let scroll = NSScrollView()
    private let glass: NSView, tools: NSView, actions: NSView, list: NSView, button: NSView, note: NSView
    private let ground = Sheet(Ink.tone(NSColor(white: 1, alpha: 0.32), NSColor(white: 0, alpha: 0.18)))
    private let side = Sheet(Ink.tone(NSColor(white: 0, alpha: 0.10), NSColor(white: 1, alpha: 0.10))), ledge = Sheet(Ink.tone(NSColor(white: 0, alpha: 0.10), NSColor(white: 1, alpha: 0.10)))
    private let measure = HistoryStage.small(), date = HistoryStage.small(), nothing = HistoryStage.small()
    /// The sidebar: its ground, and its words cut to the same shape.
    private let panel = Flipped(), cut = Flipped()
    private let stand = Stand()
    final class Stand: ObservableObject { @Published var isTucked = false }

    /// Kept after quitting too.
    private var isTucked = Place.defaults.bool(forKey: "historySidebarHidden") { didSet { stand.isTucked = isTucked; Place.defaults.set(isTucked, forKey: "historySidebarHidden") } }
    /// The panel floats, or only its edge looks out. False while the sidebar is in its place or on its way.
    private var floats = false
    private var isOut = false
    /// It was out when the button was pressed, and settles from there.
    private var settles = false
    private var docked = Spring(1), seen = Spring(HistoryStage.edge)
    private var clock: CADisplayLink?, last: CFTimeInterval = 0
    private var late: DispatchWorkItem?
    private var monitor: Any?

    var under: UUID?
    weak var linkAnchor: NSView?, shareAnchor: NSView?
    private var asking: NSPopover?
    var isAsking: Bool { asking != nil }

    init(desk: HistoryDesk) {
        self.desk = desk
        func host(_ view: some View) -> NSView { let h = NSHostingView(rootView: view); h.safeAreaRegions = []; h.sizingOptions = []; return h }
        glass = host(Glass(ink: Color(nsColor: Ink.violet), from: .topLeading, reach: 330, isWindow: true))
        tools = host(HistoryTools(desk: desk))
        actions = host(HistoryActions(desk: desk).frame(maxWidth: .infinity, alignment: .trailing))
        list = host(HistorySidebar(desk: desk))
        let doors = Doors()
        button = host(StageButton(stand: stand, act: { doors.stage?.toggleSidebar() }))
        note = host(HistoryNote(desk: desk))
        super.init(frame: NSRect(origin: .zero, size: Self.usual))
        doors.stage = self
        stand.isTucked = isTucked
        wantsLayer = true
        layer?.masksToBounds = true
        scroll.documentView = text
        (scroll.drawsBackground, scroll.hasVerticalScroller, scroll.autohidesScrollers, scroll.scrollerStyle, scroll.automaticallyAdjustsContentInsets) = (false, true, true, .overlay, false)
        cut.wantsLayer = true
        cut.layer?.masksToBounds = true
        cut.layer?.cornerCurve = .continuous
        panel.wantsLayer = true
        panel.layer?.cornerCurve = .continuous
        cut.addSubview(list)
        panel.addSubview(cut)
        nothing.alignment = .center
        nothing.font = .systemFont(ofSize: 13)
        for v in [glass, ground, side, ledge, scroll, nothing, measure, date, tools, actions, panel, button, note] { addSubview(v) }
        for v in subviews { v.wantsLayer = true; v.layerContentsRedrawPolicy = .onSetNeedsDisplay }
        text.changed = { [weak self] in self?.save() }
        text.selected = { [weak self] in self?.tell() }
        text.clicked = { [weak self] in self?.float(false) }
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow, .inVisibleRect], owner: self))
        rest()
        desk.stage = self
        showText()
    }
    required init?(coder: NSCoder) { fatalError("not used") }
    private final class Doors { weak var stage: HistoryStage? }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { false }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        guard window != nil else { stop(); return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel, .rightMouseDown, .leftMouseDown]) { [weak self] e in MainActor.assumeIsolated { self?.watch(e) ?? e } }
    }

    /// The window is closing. What still runs or listens would keep all of it.
    func close() {
        stop()
        late?.cancel()
        asking?.close()
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        desk.settle(nil)
    }

    // MARK: Where everything stands

    override func setFrameSize(_ new: NSSize) { super.setFrameSize(new); arrange() }

    /// Sizes. Only when the window changes its own, or the sidebar changes its way of being there.
    private func arrange() {
        let W = bounds.width, H = bounds.height
        guard W > 0, H > 0 else { return }
        glass.frame = bounds
        note.frame = NSRect(x: W - 340, y: 46, width: 340, height: 60)
        actions.frame = NSRect(x: W - 12 - 260, y: 0, width: 260, height: Self.bar)
        tools.frame.size = NSSize(width: 262, height: Self.bar)
        // Glass has a soft edge that needs room.
        button.frame.size = NSSize(width: 36, height: 36)
        text.left = isTucked ? 44 : 14
        let from = isTucked ? 0 : Self.sidebar, room = max(100, W - from)
        scroll.frame.size = NSSize(width: room, height: max(0, H - Self.bar - Self.footHeight))
        nothing.frame.size = NSSize(width: room, height: 18)
        measure.sizeToFit(); date.sizeToFit()
        date.frame.origin = NSPoint(x: W - 12 - date.frame.width, y: H - Self.footLine - date.frame.height / 2)
        panel.frame.size = NSSize(width: Self.sidebar, height: floats ? max(0, H - 62 - 10) : H)
        cut.frame = panel.bounds
        list.frame = NSRect(x: 0, y: floats ? 14 : 46, width: Self.sidebar, height: max(0, cut.bounds.height - (floats ? 14 : 46)))
        move()
    }

    /// Places. In every frame, and nothing here lays anything out.
    private func move() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        let W = bounds.width, H = bounds.height, e = docked.at, v = seen.at, x = Self.sidebar * e, isDark = effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        ground.frame = NSRect(x: x, y: 0, width: max(0, W - x), height: H)
        side.frame = NSRect(x: x, y: 0, width: 1, height: H)
        side.alphaValue = min(1, e * 6)
        ledge.frame = NSRect(x: x, y: Self.bar, width: max(0, W - x), height: 1)
        tools.frame.origin = NSPoint(x: 122 + 130 * e, y: 0)
        button.frame.origin = NSPoint(x: 90 + 110 * e, y: 8)
        // How far the text still is from where it was laid out.
        let away = isTucked ? 210 * e : 210 * (e - 1), from = isTucked ? 0 : Self.sidebar
        scroll.frame.origin = NSPoint(x: from + away, y: Self.bar + 1)
        measure.frame.origin = NSPoint(x: from + text.left + away - 2, y: H - Self.footLine - measure.frame.height / 2)
        nothing.frame.origin = NSPoint(x: from + away * 0.57, y: (H - Self.bar) / 2 + Self.bar - 9)
        // The panel.
        guard let sheet = panel.layer, let hole = cut.layer else { return CATransaction.commit() }
        if floats {
            let p = min(1, max(0, (v - Self.near) / (Self.full - Self.near)))
            panel.frame.origin = NSPoint(x: v - Self.sidebar, y: 62)
            let solid = bubble, faint = NSColor(white: isDark ? 1 : 0, alpha: 0.09 + v * 0.002)
            sheet.backgroundColor = (faint.blended(withFraction: min(1, p * 7), of: solid) ?? solid).withAlphaComponent(max(faint.alphaComponent, min(1, p * 7))).cgColor
            (sheet.cornerRadius, hole.cornerRadius) = (12, 12)
            sheet.borderWidth = 0.5
            sheet.borderColor = NSColor(white: isDark ? 1 : 0, alpha: 0.10).cgColor
            sheet.shadowPath = CGPath(roundedRect: panel.bounds, cornerWidth: 12, cornerHeight: 12, transform: nil)
            (sheet.shadowColor, sheet.shadowOpacity, sheet.shadowRadius, sheet.shadowOffset) = (NSColor.black.cgColor, Float(p) * (isDark ? 0.5 : 0.28), 20, CGSize(width: 0, height: 14))
            list.alphaValue = min(1, max(0, p * 1.7 - 0.15))
            list.frame.origin = NSPoint(x: 0, y: 14)
        } else {
            panel.frame.origin = NSPoint(x: settles ? 0 : Self.sidebar * (e - 1), y: 0)
            sheet.backgroundColor = settles ? bubble.withAlphaComponent(min(1, max(0, (1 - e) * 5))).cgColor : nil
            (sheet.cornerRadius, hole.cornerRadius) = (settles ? 12 * (1 - e) : 0, 0)
            (sheet.borderWidth, sheet.shadowOpacity) = (0, 0)
            list.alphaValue = settles ? 1 : min(1, max(0, e * 1.6))
            list.frame.origin = NSPoint(x: settles ? 8 * (1 - e) : 0, y: 46 + (settles ? 30 * (1 - e) : 0))
        }
        list.isHidden = list.alphaValue <= 0
        CATransaction.commit()
    }

    override func viewDidChangeEffectiveAppearance() { super.viewDidChangeEffectiveAppearance(); move() }

    // MARK: Motion

    private var isCalm: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private func run() {
        if isCalm || window == nil { docked.finish(); seen.finish(); return settle() }
        guard clock == nil else { return }
        last = CACurrentMediaTime()
        let link = displayLink(target: self, selector: #selector(frame(_:)))
        link.add(to: .main, forMode: .common)
        clock = link
    }
    private func stop() { clock?.invalidate(); clock = nil }

    @objc private func frame(_ link: CADisplayLink) {
        let now = CACurrentMediaTime(), dt = min(0.2, max(0, now - last))
        last = now
        docked.step(dt, still: 0.001)
        seen.step(dt, still: 0.2)
        if docked.isStill, seen.isStill { settle() } else { move() }
    }

    /// Everything has arrived. Nothing runs from here on.
    private func settle() {
        stop()
        settles = false
        if isTucked, !floats {
            // Only now does the edge of the panel look out.
            floats = true
            seen = Spring(isCalm ? Self.edge : 0)
            arrange()
            if !isCalm { seen.go(Self.edge, 16); run() }
        } else { move() }
    }
    /// At once, without any motion.
    private func rest() { docked = Spring(isTucked ? 0 : 1); seen = Spring(Self.edge); floats = isTucked; settles = false; arrange() }

    func toggleSidebar() {
        late?.cancel()
        settles = isTucked && isOut && seen.at > 120
        isOut = false
        floats = false
        isTucked.toggle()
        // The text is laid out here, once, for where it will be in the end.
        docked.go(isTucked ? 0 : 1, 19)
        arrange()
        run()
        if window?.firstResponder !== text { desk.wantsKeys += isTucked ? 0 : 1 }
        if isTucked, window?.firstResponder !== text { window?.makeFirstResponder(desk.current == nil ? nil : text) }
    }

    private func float(_ on: Bool, after wait: Double = 0) {
        if wait > 0, late != nil { return }
        late?.cancel()
        late = nil
        let work = { [weak self] in
            guard let self else { return }
            late = nil
            guard floats, isOut != on else { return }
            isOut = on
            seen.go(on ? Self.full : Self.edge, on ? 10.5 : 11.5)
            run()
        }
        guard wait > 0 else { return work() }
        let item = DispatchWorkItem { MainActor.assumeIsolated(work) }
        late = item
        DispatchQueue.main.asyncAfter(deadline: .now() + wait, execute: item)
    }
    private func calm() { late?.cancel(); late = nil }
    func tuckAway() { if floats { float(false); window?.makeFirstResponder(desk.current == nil ? nil : text) } }
    func find() { if floats { float(true) }; list.isHidden = false; desk.wantsSearch += 1 }

    /// In use, it stays: someone types in its field, or a question is open.
    private var isBusy: Bool {
        if isAsking { return true }
        guard let first = window?.firstResponder as? NSView, first !== text else { return false }
        return first is NSText && first.isDescendant(of: panel)
    }

    override func mouseMoved(with event: NSEvent) {
        guard floats else { return }
        let p = convert(event.locationInWindow, from: nil)
        if isOut {
            if p.x > Self.full + 20 || p.y < 40 { if !isBusy { float(false, after: 0.22) } } else { calm() }
        } else if p.y > Self.bar, NSEvent.pressedMouseButtons == 0 {
            // All of it happens left of the text, so that the start of a line can be reached, and missed by a little.
            let k = min(1, max(0, (36 - p.x) / 24))
            seen.go(Self.edge + (Self.near - Self.edge) * k * k * (3 - 2 * k), 16)
            run()
            if p.x <= 12 { float(true, after: 0.13) } else { calm() }
        } else { peekNoMore() }
    }
    private func peekNoMore() { calm(); if floats, !isOut { seen.go(Self.edge, 16); run() } }
    override func mouseEntered(with event: NSEvent) { mouseMoved(with: event) }
    override func mouseExited(with event: NSEvent) { if isOut { calm(); if !isBusy { float(false, after: 0.32) } } else { peekNoMore() } }

    // MARK: Swipes and clicks in the list

    private var swiping: UUID?, isScroll = false, along: CGFloat = 0
    private func watch(_ e: NSEvent) -> NSEvent? {
        guard e.window === window else { return e }
        let p = convert(e.locationInWindow, from: nil)
        if e.type == .leftMouseDown {
            if floats, !isOut, p.x <= Self.near, p.x <= seen.at + 2, p.y > 62 { float(true); return nil }
            return e
        }
        guard panel.frame.contains(p), !list.isHidden else { return e }
        if e.type == .rightMouseDown {
            guard let under else { return e }
            NSMenu.popUpContextMenu(desk.rowMenu(under), with: e, for: list)
            return nil
        }
        // A trackpad says when a swipe begins and ends. What rolls on afterwards is not for the list either.
        if e.phase == .began || e.phase == .mayBegin { swiping = nil; isScroll = false }
        if e.momentumPhase != [] { return swiping == nil && along == 0 ? e : nil }
        guard e.hasPreciseScrollingDeltas, e.phase != [] else { return e }
        if swiping == nil, !isScroll, e.scrollingDeltaX != 0 || e.scrollingDeltaY != 0 {
            if abs(e.scrollingDeltaX) > abs(e.scrollingDeltaY), let under { swiping = under; along = desk.aside == under ? HistoryDesk.wide : 0 } else { isScroll = true; along = 0; if desk.aside != nil { desk.settle(nil) } }
        }
        guard let swiping else { return e }
        if e.phase == .ended || e.phase == .cancelled { desk.let_go(swiping); self.swiping = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self.along = 0 } } else {
            along = min(HistoryDesk.wide + 14, max(0, along - e.scrollingDeltaX))
            desk.drag(swiping, to: along)
        }
        return nil
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool { event.type == .keyDown && desk.answers(event) || super.performKeyEquivalent(with: event) }

    // MARK: The text

    func showText() {
        let now = desk.current
        if text.entry != now?.id || now?.text != text.string { text.show(now) }
        scroll.isHidden = now == nil
        lookForLinks()
        // Where the words are that were looked for.
        if let now, !desk.search.isEmpty, let place = HistoryDesk.place(of: desk.search, in: now.text) {
            text.scrollRangeToVisible(place)
            DispatchQueue.main.async { [weak self] in if self?.text.entry == now.id, self?.desk.search.isEmpty == false { self?.text.showFindIndicator(for: place) } }
        }
        nothing.isHidden = now != nil
        nothing.stringValue = desk.ids.count > 1 ? "\(desk.ids.count) captures selected" : "Select a capture to read or correct it."
        date.stringValue = now.map { Self.dates.string(from: $0.date) } ?? ""
        let when = HintView(frame: date.bounds)
        when.hint = Hint(text: "When it was captured")
        when.autoresizingMask = [.width, .height]
        date.addSubview(when)
        date.sizeToFit()
        date.frame.origin.x = bounds.width - 12 - date.frame.width
        tell()
    }
    private static let dates: DateFormatter = { let f = DateFormatter(); f.dateStyle = .long; f.timeStyle = .short; return f }()

    private func tell() {
        measure.stringValue = text.entry == nil ? "" : text.measure
        measure.sizeToFit()
        let on = Set(Look.Kind.allCases.filter(text.isOn))
        if on != desk.on { desk.on = on }
    }
    private func lookForLinks() {
        let found = desk.current?.links ?? []
        if found != desk.links { desk.links = found }
    }
    private func save() {
        guard let id = text.entry else { return }
        defer { lookForLinks() }
        desk.hasCopied = false
        History.shared.update(id, text: text.string, looks: text.looks)
        tell()
    }
    var canUndoText: Bool { window?.firstResponder === text && text.undoManager?.canUndo == true }

    // MARK: Asking

    func askForLink() {
        guard asking == nil, let anchor = linkAnchor else { return }
        let place = text.place, pop = NSPopover()
        pop.behavior = .transient
        pop.delegate = self
        let sheet = NSHostingController(rootView: LinkSheet(words: place.words.trimmingCharacters(in: .whitespacesAndNewlines), old: place.address, done: { [weak self, weak pop] address in
            pop?.close()
            guard let self else { return }
            window?.makeFirstResponder(text)
            text.link(place.range, to: address, typed: address?.replacingOccurrences(of: "mailto:", with: "").replacingOccurrences(of: "https://", with: "") ?? "")
        }, close: { [weak self, weak pop] in pop?.close(); self?.window?.makeFirstResponder(self?.text) }))
        // Its size has to be known before it opens, or it is placed for another one and stands far from its button.
        sheet.view.layoutSubtreeIfNeeded()
        (pop.contentViewController, pop.contentSize) = (sheet, sheet.view.fittingSize)
        asking = pop
        pop.show(relativeTo: anchor.bounds, of: anchor, preferredEdge: anchor.isFlipped ? .maxY : .minY)
    }
    func popoverDidClose(_ notification: Notification) { asking = nil }

    func share() {
        guard let anchor = shareAnchor, !desk.chosen.isEmpty else { return }
        NSSharingServicePicker(items: [desk.chosen.map(\.text).joined(separator: "\n")]).show(relativeTo: anchor.bounds, of: anchor, preferredEdge: .minY)
    }

    /// The ground of the floating panel, in the look of this window.
    private var bubble: NSColor { var c = Ink.bubble; effectiveAppearance.performAsCurrentDrawingAppearance { c = Ink.bubble.usingColorSpace(.sRGB) ?? c }; return c }

    private static func small() -> NSTextField {
        let l = NSTextField(labelWithString: "")
        l.font = .systemFont(ofSize: 11)
        l.textColor = Ink.detailText
        l.lineBreakMode = .byTruncatingTail
        return l
    }

    #if DEBUG
    /// Runs the motion by hand and says how much is in sight, for the tests.
    func rehearse(_ seconds: Double) -> String { for _ in 0..<Int(seconds * 120) { docked.step(1 / 120, still: 0.001); seen.step(1 / 120, still: 0.2); if docked.isStill, seen.isStill { settle(); stop() } else { move() } }; stop(); return String(format: "sidebar %.2f, in sight %.0f, text at %.0f", docked.at, floats ? seen.at : 0, scroll.frame.minX + text.left) }
    func pointer(at p: NSPoint) { mouseMoved(with: NSEvent.mouseEvent(with: .mouseMoved, location: convert(p, to: nil), modifierFlags: [], timestamp: 0, windowNumber: window?.windowNumber ?? 0, context: nil, eventNumber: 0, clickCount: 0, pressure: 0)!) }
    #endif
}

/// Hides the sidebar, and follows whether it is hidden.
private struct StageButton: View {
    @ObservedObject var stand: HistoryStage.Stand
    var act: () -> Void
    var body: some View { SidebarButton(isCollapsed: stand.isTucked, hidden: "Show Sidebar", shown: "Hide Sidebar", act: act) }
}

/// A plain colour that follows light and dark.
private final class Sheet: NSView {
    private let color: NSColor
    init(_ color: NSColor) { self.color = color; super.init(frame: .zero); wantsLayer = true }
    required init?(coder: NSCoder) { fatalError("not used") }
    override var wantsUpdateLayer: Bool { true }
    override func updateLayer() { layer?.backgroundColor = color.cgColor }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
private final class Flipped: NSView { override var isFlipped: Bool { true } }

/// Goes where it is told, softly and without a bounce, and can be turned round at any moment: it keeps the speed it has.
struct Spring {
    private(set) var at: CGFloat, to: CGFloat, speed: CGFloat = 0, stiffness: CGFloat = 10
    init(_ at: CGFloat) { (self.at, to) = (at, at) }
    var isStill: Bool { at == to && speed == 0 }
    mutating func go(_ to: CGFloat, _ stiffness: CGFloat) { (self.to, self.stiffness) = (to, stiffness) }
    mutating func finish() { (at, speed) = (to, 0) }
    /// Worked out exactly for any length of time, so a late frame changes nothing.
    mutating func step(_ dt: CGFloat, still: CGFloat) {
        guard !isStill else { return }
        let d = at - to, c = speed + stiffness * d, k = exp(-stiffness * dt)
        at = to + (d + c * dt) * k
        speed = (speed - stiffness * c * dt) * k
        if abs(at - to) < still, abs(speed) < still * 20 { finish() }
    }
}
