import SwiftUI

/// What a control does, for whoever rests the pointer on it. Alone a sentence, or with a name and how things stand above it.
struct Hint: Equatable {
    var name = "", state = "", ink = NSColor.labelColor
    var text: String
    /// What a click does, in fainter words below.
    var click = ""
    /// Where it stands. Above by default, where the hand doesn't cover it; to the side in a list, below along the top of a window.
    var edge = Edge.top
    /// The ink of the whole bubble, for the name of an icon that has one: the kind of a change.
    var tint: NSColor?
    var isNote: Bool { !name.isEmpty }
}

extension View {
    /// In place of `.help`, whose yellow slip macOS puts wherever the pointer happens to be. `isSpoken` is off where the words are
    /// only the name of an icon, which VoiceOver says already.
    func hint(_ text: String, _ edge: Edge = .top, isSpoken: Bool = true) -> some View { hint(Hint(text: text, edge: edge), isSpoken: isSpoken) }
    func hint(_ hint: Hint, isSpoken: Bool = true) -> some View {
        background(HintAnchor(hint: hint)).accessibilityHint(isSpoken ? [hint.text, hint.click].filter { !$0.isEmpty }.joined(separator: " ") : "")
    }
}

private struct HintAnchor: NSViewRepresentable {
    var hint: Hint
    func makeNSView(context: Context) -> HintView { let v = HintView(); v.hint = hint; return v }
    func updateNSView(_ v: HintView, context: Context) { if v.hint != hint { v.hint = hint } }
}

/// Lies behind a control, as large as it, and only notices the pointer. That way it works for controls that can't be used, too.
final class HintView: NSView {
    var hint = Hint(text: "") { didSet { HintPanel.shared.changed(self) } }
    override init(frame: NSRect) {
        super.init(frame: frame)
        // Without it a view counts as visible far beyond its edges, and the hint of a button would answer to the whole pane.
        clipsToBounds = true
    }
    required init?(coder: NSCoder) { fatalError() }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with event: NSEvent) { HintPanel.shared.enter(self) }
    override func mouseExited(with event: NSEvent) { HintPanel.shared.leave(self) }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window == nil { HintPanel.shared.leave(self) } }
}

/// The one bubble there is. It comes when the pointer has rested for half a second, and from one control to the next at once.
@MainActor
private final class HintPanel {
    static let shared = HintPanel()
    private static let wait = 0.5, gap: CGFloat = 7
    private weak var over: HintView?
    private var panel: NSPanel?
    private var due: DispatchWorkItem?
    private var left = 0.0
    private var watch: Any?
    private var isUp: Bool { panel?.isVisible == true && over != nil }

    func enter(_ view: HintView) {
        guard !view.hint.text.isEmpty else { return }
        let isNext = isUp || CFAbsoluteTimeGetCurrent() - left < 0.25
        due?.cancel()
        over = view
        let work = DispatchWorkItem { [weak self, weak view] in if let view, self?.over === view { self?.show(view, isNext: isNext) } }
        due = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (isNext ? 0.05 : Self.wait), execute: work)
        // Whoever has clicked, typed or scrolled doesn't need it any more, or it would come up over the menu they have just opened.
        if watch == nil {
            watch = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown, .scrollWheel]) { event in
                MainActor.assumeIsolated { HintPanel.shared.hide() }
                return event
            }
        }
    }

    func leave(_ view: HintView) {
        guard over === view else { return }
        if panel?.isVisible == true { left = CFAbsoluteTimeGetCurrent() }
        hide()
    }

    func changed(_ view: HintView) { if over === view, isUp { view.hint.text.isEmpty ? hide() : show(view, isNext: true) } }

    private func hide() {
        due?.cancel()
        (due, over) = (nil, nil)
        if let watch { NSEvent.removeMonitor(watch) }
        watch = nil
        guard let panel, panel.isVisible else { return }
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.08; panel.animator().alphaValue = 0 }, completionHandler: {
            MainActor.assumeIsolated { if self.over == nil { panel.orderOut(nil); self.panel = nil } }
        })
    }

    private func show(_ view: HintView, isNext: Bool) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return }
        #endif
        // Another window may lie over this one.
        guard let window = view.window, window.isVisible, NSWindow.windowNumber(at: NSEvent.mouseLocation, belowWindowWithWindowNumber: 0) == window.windowNumber, let screen = window.screen else { return }
        let panel = panel ?? make(), host = NSHostingView(rootView: HintBubble(hint: view.hint)), m = HintBubble.margin
        panel.appearance = window.effectiveAppearance
        host.layoutSubtreeIfNeeded()
        let size = host.fittingSize, inner = NSSize(width: size.width - 2 * m, height: size.height - 2 * m)
        let anchor = window.convertToScreen(view.convert(view.visibleRect, to: nil)), room = screen.visibleFrame.insetBy(dx: 6, dy: 6)
        var at = NSPoint(x: anchor.midX - inner.width / 2, y: anchor.maxY + Self.gap)
        switch view.hint.edge {
        case .top: if at.y + inner.height > room.maxY { at.y = anchor.minY - Self.gap - inner.height }
        case .bottom: at.y = anchor.minY - Self.gap - inner.height; if at.y < room.minY { at.y = anchor.maxY + Self.gap }
        case .trailing, .leading:
            at = NSPoint(x: anchor.maxX + Self.gap, y: anchor.midY - inner.height / 2)
            if view.hint.edge == .leading || at.x + inner.width > room.maxX { at.x = anchor.minX - Self.gap - inner.width }
        }
        at.x = max(room.minX, min(at.x, room.maxX - inner.width))
        panel.contentView = host
        panel.setFrame(NSRect(x: (at.x - m).rounded(), y: (at.y - m).rounded(), width: size.width, height: size.height), display: true)
        self.panel = panel
        if !panel.isVisible { panel.alphaValue = 0 }
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = isNext ? 0.06 : 0.12; panel.animator().alphaValue = 1 }
    }

    private func make() -> NSPanel {
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        (p.isOpaque, p.backgroundColor, p.hasShadow, p.animationBehavior, p.isReleasedWhenClosed, p.ignoresMouseEvents, p.level) = (false, .clear, false, .none, false, true, .popUpMenu)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        return p
    }
}

private struct HintBubble: View {
    static let margin: CGFloat = 20
    private static let widest: CGFloat = 212
    var hint: Hint
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: hint.isNote ? 10 : 8, style: .continuous), tint = hint.tint.map { Color(nsColor: $0) }
        VStack(alignment: .leading, spacing: 5) {
            if hint.isNote { HStack(spacing: 7) { Text(hint.name).fontWeight(.semibold); StatePill(hint.state, hint.ink) }.font(.system(size: 12)) }
            if let ink = hint.tint { Text(hint.text).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.words(ink))).fixedSize() }
            else { Text(hint.text).font(.system(size: 11)).frame(width: hint.isNote ? Self.widest : Self.width(of: hint.text), alignment: .leading).fixedSize(horizontal: false, vertical: true) }
            if !hint.click.isEmpty { Text(hint.click).font(.system(size: 11)).foregroundStyle(Ink.detail) }
        }
        .padding(.horizontal, hint.isNote ? 12 : 10).padding(.vertical, hint.isNote ? 12 : 7)
        // Less of it in dark mode, or the words would be hard to read.
        .background { if let tint { shape.fill(tint.opacity(scheme == .dark ? 0.16 : 0.24)) } }
        .background(shape.fill(Color(nsColor: Ink.bubble)).shadow(color: .black.opacity(hint.isNote ? 0.28 : 0.22), radius: hint.isNote ? 10 : 7, y: hint.isNote ? 5 : 3))
        .overlay(shape.strokeBorder(tint?.opacity(0.55) ?? .primary.opacity(0.12), lineWidth: 0.5))
        .padding(Self.margin).accessibilityHidden(true)
    }

    /// As narrow as the same number of lines allows, so that no word is left alone on the last one.
    static func width(of text: String) -> CGFloat {
        let words = NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: 11)])
        func height(_ w: CGFloat) -> CGFloat { words.boundingRect(with: NSSize(width: w, height: 1000), options: [.usesLineFragmentOrigin, .usesFontLeading]).height }
        let whole = ceil(words.size().width) + 1
        guard whole > widest else { return whole }
        let least = height(widest)
        var low = widest / 2, high = widest
        while high - low > 1 { let middle = (low + high) / 2; if height(middle) <= least { high = middle } else { low = middle } }
        return ceil(high) + 2
    }
}
