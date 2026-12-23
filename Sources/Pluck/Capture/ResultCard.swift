import AppKit
import PluckCore
import SwiftUI

/// What a capture brought. The notification says this much and never shows the text itself, which others may see.
enum Copied: Equatable {
    case text, lastArea, image, added, code, table(PluckCore.TableStyle), link(URL), email(URL)

    var title: String {
        switch self {
        case .text: "Text copied"
        case .lastArea: "Last area copied"
        case .image: "Image text copied"
        case .added: "Added to clipboard"
        case .code: "QR code copied"
        case .table: "Table copied"
        case .link: "Link copied"
        case .email: "Email address copied"
        }
    }
    var symbol: String {
        switch self {
        case .text: "text.alignleft"
        case .lastArea: "arrow.counterclockwise"
        case .image: "photo"
        case .added: "plus"
        case .code: "qrcode"
        case .table: "tablecells"
        case .link: "link"
        case .email: "envelope"
        }
    }
    /// The colour of the row in the menu it came from.
    var color: NSColor { self == .image ? Ink.yellow : Ink.cyan }

    /// Where a link leads is said, so that nobody opens it blindly.
    func detail(_ text: String) -> String {
        switch self {
        case .link(let url): return url.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? ""
        case .email: return ""
        case .added where Entry(text: text).link?.host != nil: return Copied.link(Entry(text: text).link!).detail(text)
        case .table(let style): return [.csv: "As CSV", .markdown: "As Markdown", .tabs: "With tabs"][style] ?? ""
        default:
            let lines = text.split(separator: "\n").count, words = text.split(whereSeparator: \.isWhitespace).count
            // Chinese and Japanese put no spaces between words.
            let isRun = words == 1 && text.count > 24
            return lines > 1 ? "\(lines) lines" : isRun ? "\(text.count) characters" : words == 1 ? "1 word" : "\(words) words"
        }
    }
}

/// The small notification at the top of the screen that says what was copied.
/// Drawn by Pluck, not by Notification Centre: it needs no permission, piles up nowhere and is there at once.
@MainActor
final class ResultCard {
    static let shared = ResultCard()

    enum Message: Equatable {
        case working
        case copied(Entry, Copied, isKept: Bool, isPrivate: Bool = false)
        case nothing
        case failure(String, String, symbol: String = "exclamationmark")
        case note(String, String, symbol: String, NSColor)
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
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return print("card:", String(describing: message).prefix(600)) }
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
        case .copied(let entry, _, _, _): entry.link == nil ? 2 * stay.factor : min(8, max(3, 4 * stay.factor))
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
    /// For pictures, where nothing lies behind the card.
    var isSolid = false
    var hover: (Bool) -> Void
    var open: (Entry) -> Void
    var follow: (URL) -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOver = false
    @State private var isOverLink = false

    var body: some View {
        content
            .opacity(state.hasWords ? 1 : 0)
            .frame(maxWidth: 340)
            .fixedSize()
            .modifier(TracingPaper(ink: Color(nsColor: look.color), isSolid: isSolid))
            .onHover(perform: hover)
            .offset(y: state.isShown || reduceMotion ? 0 : -10)
            .opacity(state.isShown ? 1 : 0)
            .padding(Self.margin)
            .frame(width: Self.room.width, height: Self.room.height, alignment: .top)
    }

    private struct Look { var title: String, detail: String, symbol: String?, color: NSColor }
    private var look: Look {
        switch state.message {
        case .working: Look(title: "Reading", detail: "", symbol: nil, color: Ink.grey)
        case .copied(let entry, let what, _, let isPrivate):
            // A link keeps its name: what can be done with it matters more.
            if !isPrivate { Look(title: what.title, detail: what.detail(entry.text), symbol: what.symbol, color: what.color) }
            else if entry.link == nil { Look(title: "Copied, not saved", detail: "Kept out of history", symbol: "eye.slash", color: Ink.magenta) }
            else { Look(title: what.title, detail: [what.detail(entry.text), "not saved"].filter { !$0.isEmpty }.joined(separator: ", "), symbol: what.symbol, color: Ink.magenta) }
        case .nothing: Look(title: "No text found", detail: "Try a slightly larger area", symbol: "magnifyingglass", color: Ink.grey)
        case .failure(let title, let detail, let symbol): Look(title: title, detail: detail, symbol: symbol, color: Ink.red)
        case .note(let title, let detail, let symbol, let color): Look(title: title, detail: detail, symbol: symbol, color: color)
        }
    }

    @ViewBuilder private var content: some View {
        if case .copied(let entry, _, let isKept, _) = state.message {
            HStack(spacing: 0) {
                Button { open(entry) } label: { words.contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .background(.primary.opacity(isOver ? 0.06 : 0))
                    .onHover { isOver = $0 && isKept }
                    .help(isKept ? "Open in history" : "")
                    .allowsHitTesting(isKept)
                if let link = entry.link {
                    Rectangle().fill(.primary.opacity(0.16)).frame(width: 1)
                    Button { follow(link) } label: {
                        Text(link.scheme == "mailto" ? "Write" : "Open").font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 17).frame(maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color(nsColor: Ink.link))
                    .background(Color(nsColor: look.color).opacity(isOverLink ? 0.18 : 0))
                    .onHover { isOverLink = $0 }
                    .accessibilityLabel(link.scheme == "mailto" ? "Write email" : "Open link")
                }
            }
            .animation(.easeOut(duration: 0.12), value: [isOver, isOverLink])
        } else { words }
    }

    /// The crop marks hold the icon, as they do in the menu bar.
    private var words: some View {
        HStack(spacing: 12) {
            ZStack {
                CropMarks().stroke(Color(nsColor: look.color), lineWidth: 1.5)
                if let symbol = look.symbol { Image(systemName: symbol).font(.system(size: 13.5, weight: .medium)).foregroundStyle(Color(nsColor: look.color)) } else { ProgressView().controlSize(.small).scaleEffect(0.9) }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(look.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !look.detail.isEmpty {
                    Text(look.detail).font(.system(size: 11)).foregroundStyle(.primary.opacity(0.72)).lineLimit(3)
                        .frame(width: look.detail.count > 46 ? 250 : nil, alignment: .leading)  // Long ones wrap; short ones keep the card small.
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 10).padding(.trailing, 17).padding(.vertical, 9)
    }
}

private struct CropMarks: Shape {
    func path(in rect: CGRect) -> Path { Path(Ink.cropMarks(around: rect.insetBy(dx: 6.5, dy: 6.5), gap: 1, length: 5)) }
}

/// Frosted, so that the colours behind it come through and their shapes do not. The ink of the icon soaks into it.
private struct TracingPaper: ViewModifier {
    var ink: Color
    var isSolid: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous), sheet = Color(nsColor: .windowBackgroundColor)
        content
            .clipShape(shape)
            .background {
                ZStack {
                    // Only the shadow outside the card. Under it, it would darken the paper.
                    shape.fill(.black).shadow(color: .black.opacity(0.26), radius: 9, y: 5)
                        .overlay(shape.fill(.black).blendMode(.destinationOut)).compositingGroup()
                    if isSolid || reduceTransparency { shape.fill(sheet) } else {
                        Frost(radius: 16)
                        shape.fill(scheme == .dark ? sheet.opacity(0.25) : .white.opacity(0.25))
                    }
                    shape.fill(RadialGradient(colors: [ink.opacity(0.26), ink.opacity(0)], center: .leading, startRadius: 0, endRadius: 170))
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.30 : 0.85), .white.opacity(scheme == .dark ? 0.10 : 0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 1).allowsHitTesting(false))
            .overlay(shape.stroke(.black.opacity(contrast == .increased ? 0.8 : scheme == .dark ? 0.35 : 0.14), lineWidth: 0.5).allowsHitTesting(false))
    }
}

/// The blur of what lies behind the window, which macOS draws.
private struct Frost: NSViewRepresentable {
    var radius: CGFloat
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        (v.material, v.blendingMode, v.state) = (.popover, .behindWindow, .active)
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { r in
            Path(roundedRect: r, cornerRadius: radius, style: .continuous).cgPath.fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        v.maskImage = mask
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

private extension CGPath {
    func fill() {
        guard let c = NSGraphicsContext.current?.cgContext else { return }
        c.setFillColor(.black); c.addPath(self); c.fillPath()
    }
}
