import AppKit
import SwiftUI

/// During the first captures: which keys can be held, where notifications appear and looking like one. It never stands in the way:
/// the mouse goes through it, it leaves when the drag begins, and it makes room for the pointer. The welcome says the same, so it
/// waits until that is closed.
@MainActor
final class KeysTip {
    static let shared = KeysTip()
    static let times = 3
    private var panel: NSPanel?
    private var waiting: DispatchWorkItem?
    private var isAway = false
    var windowID: CGWindowID? { panel.map { CGWindowID($0.windowNumber) } }

    private static var shown: Int { get { Place.defaults.integer(forKey: "keysTipShown") } set { Place.defaults.set(newValue, forKey: "keysTipShown") } }

    /// Whoever is quicker than this doesn't need it, and it doesn't count as shown.
    func offer(on screen: NSScreen, after delay: Double = 0.4) {
        guard Self.shown < Self.times, Preferences.shared.showsResult, !Windows.shared.isWelcoming else { return }
        let work = DispatchWorkItem { [weak self] in MainActor.assumeIsolated { self?.show(on: screen) } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func show(on screen: NSScreen) {
        waiting = nil
        Self.shown += 1
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return print("tip: \(Self.shown) of \(Self.times)") }
        #endif
        let host = NSHostingView(rootView: KeysTipView(joins: Preferences.shared.keepLineBreaks).padding(CardView.margin)), size = host.fittingSize
        let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        // Above the shade.
        p.level = NSWindow.Level(NSWindow.Level.screenSaver.rawValue + 1)
        (p.isOpaque, p.backgroundColor, p.hasShadow, p.animationBehavior, p.isReleasedWhenClosed, p.hidesOnDeactivate, p.ignoresMouseEvents) = (false, .clear, false, .none, false, false, true)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.contentView = host
        p.setFrame(ResultCard.place(size, on: screen), display: true)
        p.alphaValue = 0
        p.orderFrontRegardless()
        panel = p
        isAway = false
        pointer(at: NSEvent.mouseLocation)
        if !isAway { fade(p, to: 1, over: 0.18) }
    }

    /// What lies below it can be selected too.
    func pointer(at point: CGPoint) {
        guard let panel else { return }
        let near = panel.frame.insetBy(dx: CardView.margin - 28, dy: CardView.margin - 28).contains(point)
        guard near != isAway else { return }
        isAway = near
        fade(panel, to: near ? 0 : 1, over: 0.14)
    }

    func hide() {
        waiting?.cancel()
        waiting = nil
        guard let p = panel else { return }
        panel = nil
        fade(p, to: 0, over: 0.1) { p.orderOut(nil) }
    }

    private func fade(_ p: NSPanel, to alpha: CGFloat, over time: Double, then done: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ $0.duration = time; p.animator().alphaValue = alpha }, completionHandler: done)
    }
}

/// The words for the two keys, the same wherever they are named.
enum HeldKeys {
    static let shift = "Add to what you copied before"
    static func option(joins: Bool) -> String { joins ? "Copy without line breaks" : "Keep the line breaks" }
}

struct KeysTipView: View {
    /// What ⌥ does depends on Keep Line Breaks in Settings.
    var joins: Bool

    var body: some View {
        let ink = Color(nsColor: Ink.cyan)
        HStack(spacing: 12) {
            ZStack {
                CropMarks(.medium, inset: CGSize(width: 6.75, height: 6.75)).foregroundStyle(ink)
                IconView(.tip).foregroundStyle(ink)
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 5) {
                Text("Tip: hold a key while you select").font(.system(size: 13, weight: .semibold))
                VStack(alignment: .leading, spacing: 4) {
                    row("⇧", HeldKeys.shift)
                    row("⌥", HeldKeys.option(joins: joins))
                }
            }
        }
        .padding(.leading, 10).padding(.trailing, 17).padding(.vertical, 9)
        .fixedSize()
        .modifier(TracingPaper(ink: ink, isSolid: false))
        .accessibilityElement(children: .combine)
    }

    private func row(_ key: String, _ does: String) -> some View {
        HStack(spacing: 7) {
            Text(key).font(.system(size: 11.5, weight: .semibold)).frame(width: 19, height: 17)
                .background(.primary.opacity(0.11), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
            Text(does).font(.system(size: 11)).foregroundStyle(Ink.detail)
        }
    }
}
