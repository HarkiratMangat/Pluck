import AppKit
import PluckCore
import SwiftUI

/// What a capture brought. The notification says this much and never shows the text itself, which others may see.
enum Copied: Equatable {
    case text, pasted, formula, lastArea, image, document, added, code, program(String?), table(PluckCore.TableStyle), link(URL), email(URL)

    var title: String {
        switch self {
        case .text: "Text copied"
        case .pasted: "Text pasted"
        case .formula: "Formula copied"
        case .lastArea: "Last area copied"
        case .image: "Image text copied"
        case .document: "PDF text copied"
        case .added: "Added to clipboard"
        case .code: "QR code copied"
        case .program: "Code copied"
        case .table: "Table copied"
        case .link: "Link copied"
        case .email: "Email address copied"
        }
    }
    var icon: Icon {
        switch self {
        case .text, .pasted: .text
        case .formula: .formula
        case .lastArea: .again
        case .image, .document: .picture
        case .added: .added
        case .code: .code
        case .program: .upkeep
        case .table: .table
        case .link: .link
        case .email: .email
        }
    }
    /// The colour of the row in the menu it came from.
    var color: NSColor { self == .image || self == .document ? Ink.yellow : Ink.cyan }

    /// Where a link leads is said, so that nobody opens it blindly.
    func detail(_ text: String) -> String {
        switch self {
        case .link(let url): return url.host.map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 } ?? ""
        case .email: return ""
        case .formula: return "As LaTeX"
        case .program(let language?): return language
        case .added where Entry(text: text).link?.host != nil, .pasted where Entry(text: text).link?.host != nil: return Copied.link(Entry(text: text).link!).detail(text)
        case .table(let style): return [.csv: "As CSV", .markdown: "As Markdown", .tabs: "With tabs", .bullets: "As bullets", .json: "As JSON"][style] ?? ""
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
        case failure(String, String)
        case note(String, String, Icon, NSColor)
        /// Found by itself. A click shows what is new.
        case update(String)

        /// What the notification and the menu bar both show. Nothing while it is still reading.
        var icon: Icon? {
            switch self {
            case .working: nil
            case .copied(let entry, let what, _, let isPrivate): isPrivate && entry.link == nil ? .unsaved : what.icon
            case .nothing: .nothing
            case .failure: .failure
            case .note(_, _, let icon, _): icon
            case .update: .update
            }
        }
        var ink: NSColor {
            switch self {
            case .working, .nothing: Ink.grey
            case .copied(_, let what, _, let isPrivate): isPrivate ? Ink.magenta : what.color
            case .failure: Ink.red
            case .note(_, _, _, let ink): ink
            case .update: Ink.teal
            }
        }
        var isProblem: Bool { switch self { case .nothing, .failure: true; default: false } }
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
    var openUpdates: () -> Void = {}
    /// Told of everything that is shown, and of successes that nobody wants to see a notification for.
    var happened: (Message) -> Void = { _ in }

    /// Built ahead of the first capture, which would otherwise wait for it.
    func warm() { if panel == nil { panel = makePanel(); panel?.contentView?.layoutSubtreeIfNeeded() } }

    /// An example only shows how the notification looks.
    #if DEBUG
    private(set) var last: Message?
    #endif
    func show(_ message: Message, near area: CGRect?, isExample: Bool = false) {
        #if DEBUG
        last = message
        #endif
        if !isExample { happened(message); if message.isProblem { Chime.fail() } }
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { Rehearsal.cards.append("\(message)"); return print("card:", String(describing: message).prefix(600)) }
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
        case .update: min(10, max(4, 5 * stay.factor))
        default: 2.2 * stay.factor
        }
    }

    /// Top centre, just under the menu bar and clear of the notch, on the display the text came from.
    private func place(_ size: CGSize, near area: CGRect?) -> CGRect {
        let point = area.map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(point, $0.frame, false) }) ?? NSScreen.main else { return CGRect(origin: .zero, size: size) }
        return Self.place(size, on: screen)
    }

    static func place(_ size: CGSize, on screen: NSScreen) -> CGRect {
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
        }, update: { [weak self] in
            self?.hide()
            self?.openUpdates()
        }, forms: { [weak self] entry, isPrivate, view in
            guard let self else { return }
            // It waits while the menu is open.
            timer?.invalidate()
            let was = state.message
            let forms = CopyAs(parts: entry.made, text: entry.text, isPrivate: isPrivate || entry.isSecret == true, corrected: { [weak self] new in
                History.shared.correct(entry.id, new)
                var other = entry
                other.parts = new
                if case .copied(_, let what, let isKept, _) = was, let self { if case .program = what { show(.copied(other, .program(new.language), isKept: isKept, isPrivate: isPrivate), near: nil, isExample: true) } else { show(.copied(other, what, isKept: isKept, isPrivate: isPrivate), near: nil, isExample: true) } }
            }) { [weak self] said, icon in self?.show(.note(said, isPrivate ? "Not saved" : "", icon, icon == .done ? Ink.green : was.ink), near: nil, isExample: true) }
            CopyAs.open(forms.menu(), at: view)
            if state.message == was { startTimer(for: was) }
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
    var update: () -> Void = {}
    var forms: (Entry, Bool, NSView) -> Void = { _, _, _ in }
    @State private var spot: NSView? = NSView()
    private struct Spot: NSViewRepresentable { var view: NSView?; func makeNSView(context: Context) -> NSView { view ?? NSView() }; func updateNSView(_ v: NSView, context: Context) {} }
    /// Only where there is more than words to choose from, and only for whoever lets the notification stay the longest: nobody reaches it in two seconds.
    private func hasForms(_ entry: Entry, _ what: Copied) -> Bool { Preferences.shared.stay == .long && entry.parts != nil && what != .added && what != .pasted }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        content
            .opacity(state.hasWords ? 1 : 0)
            .frame(maxWidth: 340)
            .fixedSize()
            .modifier(TracingPaper(ink: ink, isSolid: isSolid))
            .onHover(perform: hover)
            .offset(y: state.isShown || reduceMotion ? 0 : -10)
            .opacity(state.isShown ? 1 : 0)
            .padding(Self.margin)
            .frame(width: Self.room.width, height: Self.room.height, alignment: .top)
    }

    private var look: (title: String, detail: String) {
        switch state.message {
        case .working: ("Reading", "")
        case .copied(let entry, let what, _, let isPrivate):
            // A link keeps its name: what can be done with it matters more.
            if !isPrivate { (what.title, what.detail(entry.text)) }
            else if entry.link == nil { ("Copied, not saved", "Kept out of history") }
            else { (what.title, [what.detail(entry.text), "not saved"].filter { !$0.isEmpty }.joined(separator: ", ")) }
        case .nothing: ("No text found", "Try a slightly larger area")
        case .failure(let title, let detail), .note(let title, let detail, _, _): (title, detail)
        case .update(let version): ("Pluck \(version) is ready", "Click to see what’s new")
        }
    }
    private var ink: Color { Color(nsColor: state.message.ink) }

    @ViewBuilder private var content: some View {
        if case .copied(let entry, let what, let isKept, let isPrivate) = state.message {
            HStack(spacing: 0) {
                Button { open(entry) } label: { words.contentShape(Rectangle()) }
                    .buttonStyle(Part(isOn: isKept))
                    .hint(isKept ? "Open in history" : "")
                    .allowsHitTesting(isKept)
                if let link = entry.link {
                    Rectangle().fill(.primary.opacity(0.16)).frame(width: 1)
                    Button { follow(link) } label: {
                        Text(link.scheme == "mailto" ? "Write" : "Open").font(.system(size: 13, weight: .semibold))
                            .padding(.horizontal, 17).frame(maxHeight: .infinity).contentShape(Rectangle())
                    }
                    .foregroundStyle(Color(nsColor: Ink.link))
                    .buttonStyle(Part(ink: ink, over: 0.18, pressed: 0.30))
                    .accessibilityLabel(link.scheme == "mailto" ? "Write email" : "Open link").hint(link.scheme == "mailto" ? "Write to this address" : "Open this link in your browser")
                } else if hasForms(entry, what) {
                    Rectangle().fill(.primary.opacity(0.16)).frame(width: 1)
                    Button { if let v = spot { forms(entry, isPrivate, v) } } label: { ControlIcon(.opensList).frame(width: 38).frame(maxHeight: .infinity).contentShape(Rectangle()) }
                        .foregroundStyle(ink).buttonStyle(Part(ink: ink, over: 0.18, pressed: 0.30)).background(Spot(view: spot))
                        .accessibilityLabel("Copy As").hint("Copy or save it in another form")
                }
            }
        } else if case .update = state.message {
            Button(action: update) { words.contentShape(Rectangle()) }.buttonStyle(Part())
        } else { words }
    }

    /// A part of the notification that can be clicked. Fainter than a tool, since it is so large.
    private struct Part: ButtonStyle {
        var ink = Color.primary, over = 0.06, pressed = 0.12, isOn = true
        @State private var isOver = false
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.background(ink.opacity(!isOn ? 0 : configuration.isPressed ? pressed : isOver ? over : 0)).onHover { isOver = $0 }.hoverFade(isOver)
        }
    }

    /// The crop marks hold the icon, as they do in the menu bar.
    private var words: some View {
        HStack(spacing: 12) {
            ZStack {
                CropMarks(.medium, inset: CGSize(width: 6.75, height: 6.75)).foregroundStyle(ink)
                if let icon = state.message.icon { IconView(icon).foregroundStyle(ink) } else { ProgressView().controlSize(.small).scaleEffect(0.9) }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(look.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                if !look.detail.isEmpty {
                    Text(look.detail).font(.system(size: 11)).foregroundStyle(Ink.detail).lineLimit(3)
                        .frame(width: look.detail.count > 46 ? 250 : nil, alignment: .leading)  // Long ones wrap; short ones keep the card small.
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 10).padding(.trailing, 17).padding(.vertical, 9)
    }
}

/// Frosted, so that the colours behind it come through and their shapes do not. The ink of the icon soaks into it.
struct TracingPaper: ViewModifier {
    var ink: Color
    var isSolid: Bool
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        content
            .clipShape(shape)
            .background {
                ZStack {
                    // Only the shadow outside the card. Under it, it would darken the paper.
                    shape.fill(.black).shadow(color: .black.opacity(0.26), radius: 9, y: 5)
                        .overlay(shape.fill(.black).blendMode(.destinationOut)).compositingGroup()
                    Glass(ink: ink, radius: 16, isSolid: isSolid)
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(scheme == .dark ? 0.30 : 0.85), .white.opacity(scheme == .dark ? 0.10 : 0.25)], startPoint: .top, endPoint: .bottom), lineWidth: 1).allowsHitTesting(false))
            .overlay(shape.stroke(.black.opacity(contrast == .increased ? 0.8 : scheme == .dark ? 0.35 : 0.14), lineWidth: 0.5).allowsHitTesting(false))
    }
}

