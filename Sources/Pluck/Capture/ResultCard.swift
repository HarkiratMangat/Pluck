import AppKit
import SwiftUI

/// The small notification at the top of the screen that says what was copied.
/// Drawn by Pluck, not by Notification Centre: it needs no permission, piles up nowhere and is there at once.
@MainActor
final class ResultCard {
    static let shared = ResultCard()

    enum Message: Equatable {
        case working
        case text(Entry, added: Bool, isKept: Bool)
        case nothing
        case failure(String, String)
        case note(String, String)
    }

    final class State: ObservableObject {
        @Published var message: Message = .working
        @Published var isShown = false
        /// Out of the way while the card changes size.
        @Published var hasWords = true
    }

    private let state = State()
    private var panel: NSPanel?
    private var timer: Timer?
    private var isHovered = false
    /// Counts the changes, so that a late one gives way to a newer one.
    private var turn = 0
    var windowID: CGWindowID? { panel.flatMap { $0.isVisible ? CGWindowID($0.windowNumber) : nil } }
    var openEntry: (Entry) -> Void = { _ in }

    /// Built ahead of the first capture, which would otherwise wait for it.
    func warm() { if panel == nil { panel = makePanel(); panel?.contentView?.layoutSubtreeIfNeeded() } }

    func show(_ message: Message, near area: CGRect?) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return print("card:", String(describing: message).prefix(230)) }
        #endif
        let panel = panel ?? makePanel()
        self.panel = panel
        // Already there, saying it is reading: the card turns into the answer instead of jumping to it.
        if state.isShown, panel.isVisible, place(panel.frame.size, near: area) == panel.frame {
            // The old words go, the card makes room, the new words come.
            withAnimation(.easeOut(duration: 0.06)) { state.hasWords = false }
            turn += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [turn] in
                guard turn == self.turn else { return }
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.24)) { self.state.message = message }
                withAnimation(.easeOut(duration: 0.14).delay(0.07)) { self.state.hasWords = true }
            }
        } else {
            turn += 1
            state.hasWords = true
            state.message = message
            panel.setFrame(place(CardView.room, near: area), display: true)
            panel.contentView?.layoutSubtreeIfNeeded()
        }
        panel.orderFrontRegardless()
        if !state.isShown {
            DispatchQueue.main.async { withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.18)) { self.state.isShown = true } }
        }
        timer?.invalidate()
        if message != .working { startTimer(for: message) }
    }

    func hide() {
        timer?.invalidate()
        guard state.isShown else { panel?.orderOut(nil); return }
        withAnimation(.easeOut(duration: 0.14)) { state.isShown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { if !self.state.isShown { self.panel?.orderOut(nil) } }
    }

    private func startTimer(for message: Message) {
        timer?.invalidate()
        guard !isHovered else { return }
        let t = Timer(timeInterval: Self.seconds(for: message, Preferences.shared.stay), repeats: false) { _ in MainActor.assumeIsolated { self.hide() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Long enough to read. A link gets time for its button, and a problem never leaves early.
    static func seconds(for message: Message, _ stay: Stay) -> Double {
        switch message {
        case .text(let entry, _, _): entry.link == nil ? min(3.5, 1.8 + Double(entry.text.count) / 120) * stay.factor : min(8, max(3, 4 * stay.factor))
        case .failure: min(10, 5 * max(1, stay.factor))
        default: 2.2 * stay.factor
        }
    }

    /// Top centre, just under the menu bar and clear of the notch, on the display the text came from.
    private func place(_ size: CGSize, near area: CGRect?) -> CGRect {
        let point = area.map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) ?? NSScreen.main else { return CGRect(origin: .zero, size: size) }
        let top = min(screen.visibleFrame.maxY, screen.frame.maxY - screen.safeAreaInsets.top)
        return CGRect(x: (screen.frame.midX - size.width / 2).rounded(), y: (top - 8 + CardView.margin - size.height).rounded(), width: size.width, height: size.height)
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.animationBehavior = .none
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.contentView = CardHost(rootView: CardView(state: state, hover: { [weak self] inside in
            guard let self else { return }
            isHovered = inside
            if inside { timer?.invalidate() } else if state.isShown, state.message != .working { startTimer(for: state.message) }
        }, open: { [weak self] entry in
            self?.hide()
            self?.openEntry(entry)
        }, follow: { [weak self] url in
            self?.hide()
            NSWorkspace.shared.open(url)
        }))
        return panel
    }
}

/// Pluck is never the active app here, so a click on the card has to count the first time.
private final class CardHost: NSHostingView<CardView> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

struct CardView: View {
    /// Room for the shadow.
    static let margin: CGFloat = 18
    /// The window is as big as a card can get. What is clear lets clicks through.
    static let room = CGSize(width: 340 + margin * 2, height: 110 + margin * 2)

    @ObservedObject var state: ResultCard.State
    var hover: (Bool) -> Void
    var open: (Entry) -> Void
    var follow: (URL) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOver = false

    var body: some View {
        content
            .opacity(state.hasWords ? 1 : 0)
            .frame(maxWidth: 340)
            .fixedSize()
            .modifier(CardSurface(isLit: isOver))
            .onHover(perform: hover)
            .offset(y: state.isShown || reduceMotion ? 0 : -10)
            .opacity(state.isShown ? 1 : 0)
            .padding(Self.margin)
            .frame(width: Self.room.width, height: Self.room.height, alignment: .top)
    }

    @ViewBuilder private var content: some View {
        switch state.message {
        case .working:
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text("Reading").font(.system(size: 13, weight: .medium))
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        case .text(let entry, let added, let isKept):
            HStack(alignment: .center, spacing: 12) {
                Button { open(entry) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.preview).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Text(summary(entry, added) + (isKept || Preferences.shared.historyLimit == 0 ? "" : ", not saved")).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { isOver = $0 && isKept }
                .help(isKept ? "Open in history" : "")
                .allowsHitTesting(isKept)
                if let link = entry.link {
                    Button(link.scheme == "mailto" ? "Write Email" : "Open Link") { follow(link) }.controlSize(.small)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
        case .nothing:
            note("No text found", "Try drawing a slightly larger area.")
        case .failure(let title, let detail), .note(let title, let detail):
            note(title, detail)
        }
    }

    private func note(_ title: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.system(size: 13, weight: .medium))
            Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3)
                .frame(width: detail.count > 54 ? 300 : nil, alignment: .leading)  // Long ones wrap; short ones keep the card small.
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
    }

    private func summary(_ entry: Entry, _ added: Bool) -> String {
        let lines = entry.text.split(separator: "\n").count
        let size = lines > 1 ? "\(lines) lines" : entry.text.count > 60 ? "\(entry.text.split(separator: " ").count) words" : ""
        return (added ? "Added to clipboard" : "Copied") + (size.isEmpty ? "" : ", \(size)")
    }
}

private struct CardSurface: ViewModifier {
    /// The pointer is on something that opens.
    var isLit = false
    /// Solid on purpose. The card lands on whatever was just captured, and glass over black type on white can't be read.
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        content
            .clipShape(shape)
            .background { shape.fill(Color(nsColor: .windowBackgroundColor)).shadow(color: .black.opacity(0.24), radius: 8, y: 4) }
            .overlay(shape.fill(.primary.opacity(isLit ? 0.05 : 0)).allowsHitTesting(false))
            .overlay(shape.strokeBorder(.primary.opacity(0.14), lineWidth: 0.5))
            .animation(.easeOut(duration: 0.12), value: isLit)
    }
}
