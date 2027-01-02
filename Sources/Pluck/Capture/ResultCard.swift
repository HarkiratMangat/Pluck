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
        case failure(String, String, Act? = nil)
        case note(String, String, Icon, NSColor, Act? = nil)
        /// The same capture once more, after something was done with it: what, and with which icon.
        case done(Entry, String, Icon, NSColor, isKept: Bool, isPrivate: Bool)
        /// Found by itself. A click shows what is new.
        case update(String)

        /// What the button at its right end does, wherever the notification says what there is to do.
        enum Act: Equatable {
            case allow, again, browse, news, find(URL)
            var title: String { switch self { case .allow: "Allow…"; case .again: "Try Again"; case .browse: "Browse…"; case .news: "What’s New"; case .find: "Show" } }
            var says: String { switch self { case .allow: "Opens the permission in System Settings"; case .again: "Select an area again"; case .browse: "Choose a picture or a PDF"; case .news: "Shows what changed"; case .find: "Shows it in the Finder" } }
        }
        var act: Act? { switch self { case .failure(_, _, let a), .note(_, _, _, _, let a): a; case .nothing: .again; default: nil } }
        /// What can be turned into another form. Not what was added or pasted: it would replace more than it, or comes too late.
        var forms: (entry: Entry, isPrivate: Bool, isKept: Bool)? {
            switch self {
            case .copied(let e, let what, let isKept, let isPrivate) where e.link == nil && what != .added && what != .pasted: (e, isPrivate || e.isSecret == true, isKept)
            case .done(let e, _, _, _, let isKept, let isPrivate): (e, isPrivate, isKept)
            default: nil
            }
        }

        /// What the notification and the menu bar both show. Nothing while it is still reading.
        var icon: Icon? {
            switch self {
            case .working: nil
            case .copied(let entry, let what, _, let isPrivate): isPrivate && entry.link == nil ? .unsaved : what.icon
            case .nothing: .nothing
            case .failure: .failure
            case .note(_, _, let icon, _, _), .done(_, _, let icon, _, _, _): icon
            case .update: .update
            }
        }
        var ink: NSColor {
            switch self {
            case .working, .nothing: Ink.grey
            case .copied(_, let what, _, let isPrivate): isPrivate ? Ink.magenta : what.color
            case .failure: Ink.red
            case .note(_, _, _, let ink, _), .done(_, _, _, let ink, _, _): ink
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
        @Published var isOver = false
        /// The tile is unfolded, and shows these. They stay until the next time, since they are still seen while it folds.
        @Published var isOpen = false
        var shelves: [CopyAs.Shelf] = [], language: String?
    }

    private let state = State()
    private var panel: NSPanel?
    private var timer: Timer?
    private var isHovered = false
    /// Folds the tile up when someone clicks elsewhere, in another app or in a window of Pluck.
    private var watches: [Any] = []
    /// The list of the Mac hangs on it, and would go with it.
    private var isHeld = false
    /// Counts the changes, so that a late one gives way to a newer one.
    private var turn = 0
    var windowID: CGWindowID? { panel.flatMap { $0.isVisible ? CGWindowID($0.windowNumber) : nil } }
    var openEntry: (Entry) -> Void = { _ in }
    var openUpdates: () -> Void = {}
    var perform: (Message.Act) -> Void = { _ in }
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
            unwatch()
            turn += 1
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [turn] in
                guard turn == self.turn else { return }
                withAnimation(.timingCurve(0.23, 1, 0.32, 1, duration: 0.24)) { (self.state.message, self.state.isOpen) = (message, false) }
                withAnimation(.easeOut(duration: 0.14).delay(0.07)) { self.state.hasWords = true }
            }
        } else {
            turn += 1
            unwatch()
            state.hasWords = true
            (state.message, state.isOpen) = (message, false)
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
        unwatch()
        guard state.isShown else { panel?.orderOut(nil); return }
        withAnimation(.easeOut(duration: 0.14)) { state.isShown = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { if !self.state.isShown { self.panel?.orderOut(nil) } }
    }

    private func startTimer(for message: Message) {
        timer?.invalidate()
        guard !isHovered, !isHeld else { return }
        // Open, it holds more than can be read at a glance, and the pointer may only have slipped off.
        let t = Timer(timeInterval: max(state.isOpen ? 4 : 0, Self.seconds(for: message, Preferences.shared.stay)), repeats: false) { _ in MainActor.assumeIsolated { self.hide() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    /// Long enough to read. A link gets time for its button, and a problem never leaves early.
    static func seconds(for message: Message, _ stay: Stay) -> Double {
        switch message {
        case .done: 2 * stay.factor
        case .copied(let entry, _, _, _): entry.link == nil ? 2 * stay.factor : min(8, max(3, 4 * stay.factor))
        case .failure: min(10, 5 * max(1, stay.factor))
        case .update: min(10, max(4, 5 * stay.factor))
        default: 2.2 * stay.factor
        }
    }

    // MARK: The tile

    private func toggle() { state.isOpen ? fold() : unfold() }

    private func unfold() {
        guard let panel, let screen = panel.screen ?? NSScreen.main, let forms = forms() else { return }
        timer?.invalidate()
        state.shelves = forms.shelves
        state.language = forms.parts.kind == .code ? forms.parts.language ?? "Not sure" : nil
        // The window grows first, all of it clear, and the tile then unfolds inside it.
        panel.setFrame(Self.place(CardView.openRoom, on: screen), display: true)
        withAnimation(CardView.turn) { state.isOpen = true }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        watches = [NSEvent.addGlobalMonitorForEvents(matching: clicks) { _ in MainActor.assumeIsolated { ResultCard.shared.fold() } },
                   NSEvent.addLocalMonitorForEvents(matching: clicks) { event in MainActor.assumeIsolated { if event.window !== ResultCard.shared.panel { ResultCard.shared.fold() } }; return event }].compactMap { $0 }
    }

    private func fold() {
        if isHeld { return }
        unwatch()
        guard state.isOpen else { return }
        withAnimation(CardView.turn) { state.isOpen = false }
        startTimer(for: state.message)
    }

    private func unwatch() { watches.forEach(NSEvent.removeMonitor); watches = [] }

    /// What the tile offers for what is shown now.
    func forms() -> CopyAs? {
        #if DEBUG
        let was = ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil ? last ?? .working : state.message
        #else
        let was = state.message
        #endif
        guard let (entry, isPrivate, isKept) = was.forms else { return nil }
        func say(_ said: String, _ icon: Icon, _ entry: Entry, _ isPrivate: Bool, _ isKept: Bool) { show(.done(entry, said, icon, icon == .done ? Ink.green : isPrivate ? Ink.magenta : was.ink == Ink.yellow ? Ink.yellow : Ink.cyan, isKept: isKept, isPrivate: isPrivate), near: nil, isExample: true) }
        var made = CopyAs(parts: entry.made, text: entry.text, isPrivate: isPrivate, corrected: { new in
            History.shared.correct(entry.id, new)
            var other = entry
            other.parts = new
            say("\(new.language ?? "Code") from now on", .upkeep, other, isPrivate, isKept)
        }, share: { [weak self] in self?.share(entry.text) }) { [weak self] said, icon, url in
            if let url { self?.show(.note(said, "", .done, Ink.green, .find(url)), near: nil, isExample: true) } else { say(said, icon, entry, isPrivate, isKept) }
        }
        // Pluck can be wrong about what is private. With history off there is nothing to keep it in.
        if isPrivate, !isKept, Preferences.shared.historyLimit > 0 {
            made.more = CopyAs.Shelf(title: "Keep in", choices: [.init(title: "History", says: "Saves it after all", icon: .history) {
                var kept = entry
                (kept.id, kept.isSecret) = (History.shared.add(entry.text, parts: entry.parts).id, nil)
                say("Kept in History", .done, kept, false, true)
            }])
        }
        return made
    }

    /// macOS shows its list where the pointer is, and asks which app.
    private func share(_ text: String) {
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return print("shares \(text.count) characters") }
        #endif
        guard let panel, let view = panel.contentView else { return }
        timer?.invalidate()
        let at = view.convert(panel.convertPoint(fromScreen: NSEvent.mouseLocation), from: nil)
        isHeld = true
        SendTo.share(text, at: NSRect(x: at.x - 1, y: at.y - 1, width: 2, height: 2), of: view) { [weak self] in self?.isHeld = false; self?.fold() }
    }

    private func speak(from view: NSView) {
        guard let forms = forms(), let list = forms.languages else { return }
        timer?.invalidate()
        CopyAs.open(list, at: view)
        if state.isOpen, !isHovered { startTimer(for: state.message) }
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
            withAnimation(CardView.turn) { self.state.isOver = inside }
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
        }, act: { [weak self] act in
            self?.hide()
            self?.perform(act)
        }, toggle: { [weak self] in self?.toggle() }, speak: { [weak self] in self?.speak(from: $0) }))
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
    /// As wide as its six formats, the most there are, and always the same. Its right end stays where it was, so the window has room at the left for all of it.
    static let wide: CGFloat = 482, line: CGFloat = 52, arrow: CGFloat = 52
    /// What it adds to the card, since the words end a little before the edge.
    static let arrowRoom: CGFloat = 41
    static let openRoom = CGSize(width: 840, height: 210 + margin * 2)
    static let turn = Animation.timingCurve(0.23, 1, 0.32, 1, duration: 0.24)

    @ObservedObject var state: ResultCard.State
    /// For pictures, where nothing lies behind the card.
    var isSolid = false
    var hover: (Bool) -> Void
    var open: (Entry) -> Void
    var follow: (URL) -> Void
    var update: () -> Void = {}
    var act: (ResultCard.Message.Act) -> Void = { _ in }
    var toggle: () -> Void = {}
    var speak: (NSView) -> Void = { _ in }
    /// How wide the card is when it is folded.
    @State private var folded: CGFloat = 0
    /// With the two shorter delays nobody reaches the arrow in time, so it only comes to whoever holds the notification with the pointer.
    private var isBrief: Bool { [.quick, .normal].contains(Preferences.shared.stay) }
    private var hasArrow: Bool { state.message.forms != nil && (!isBrief || state.isOver || state.isOpen) }
    /// When the arrow comes or the tile unfolds, nothing under the pointer may move.
    private var aside: CGFloat {
        let beside = hasArrow && isBrief ? Self.arrowRoom / 2 : 0
        return state.isOpen ? beside + (folded - Self.wide) / 2 : beside
    }
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .topTrailing) {
            content
                .padding(.trailing, hasArrow ? Self.arrowRoom : 0)
                .frame(maxWidth: 340).fixedSize()
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { folded = $0 }
                .modifier(Flip(turns: !reduceMotion, angle: state.isOpen ? 85 : 0, strength: state.isOpen ? 0 : 1))
                .allowsHitTesting(!state.isOpen)
                .accessibilityHidden(state.isOpen)
            if state.isOpen { Tile(state: state, ink: ink, turns: !reduceMotion, speak: speak).frame(width: Self.wide) }
            if hasArrow {
                Button(action: toggle) { ControlIcon(.opensList).rotationEffect(.degrees(state.isOpen ? 180 : 0)).frame(width: Self.arrow, height: 50).contentShape(Rectangle()) }
                    .foregroundStyle(ink).buttonStyle(Inner(ink: ink))
                    .accessibilityLabel(state.isOpen ? "Close" : "Copy As").hint(state.isOpen ? "" : "Copy, save or send it in another form")
                    .transition(.opacity)
            }
        }
        .opacity(state.hasWords ? 1 : 0)
        .modifier(TracingPaper(ink: ink, isSolid: isSolid))
        .onHover(perform: hover)
        .offset(x: aside, y: state.isShown || reduceMotion ? 0 : -10)
        .opacity(state.isShown ? 1 : 0)
        .padding(Self.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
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
        case .failure(let title, let detail, _), .note(let title, let detail, _, _, _): (title, detail)
        case .done(_, let title, _, _, _, let isPrivate): (title, isPrivate ? "Not saved" : "")
        case .update(let version): ("Pluck \(version) is ready", "")
        }
    }
    private var ink: Color { Color(nsColor: state.message.ink) }

    @ViewBuilder private var content: some View {
        HStack(spacing: 0) {
            switch state.message {
            case .copied(let entry, _, let isKept, _), .done(let entry, _, _, _, let isKept, _):
                Button { open(entry) } label: { words.contentShape(Rectangle()) }
                    .buttonStyle(Part(isOn: isKept))
                    .hint(isKept && !state.isOpen ? "Open in history" : "")
                    .allowsHitTesting(isKept)
                if let link = entry.link {
                    let isMail = link.scheme == "mailto"
                    button(isMail ? "Write" : "Open", isMail ? "Write to this address" : "Open this link in your browser", spoken: isMail ? "Write email" : "Open link") { follow(link) }
                }
            case .update:
                Button(action: update) { words.contentShape(Rectangle()) }.buttonStyle(Part())
                button("See", "Shows what’s new", action: update)
            default:
                words
                if let a = state.message.act { button(a.title, a.says) { act(a) } }
            }
        }
    }

    private func button(_ title: String, _ says: String, spoken: String? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(title).font(.system(size: 13, weight: .semibold)).fixedSize().padding(.horizontal, 18).frame(maxHeight: .infinity).contentShape(Rectangle()) }
            .foregroundStyle(Color(nsColor: Ink.link)).buttonStyle(Inner(ink: ink)).padding(.leading, -11)
            .accessibilityLabel(spoken ?? title).hint(says)
    }

    /// A part of the notification that can be clicked. Fainter than a tool, since it is so large.
    private struct Part: ButtonStyle {
        var ink = Color.primary, over = 0.06, pressed = 0.12, isOn = true
        @State private var isOver = false
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.background(ink.opacity(!isOn ? 0 : configuration.isPressed ? pressed : isOver ? over : 0)).onHover { isOver = $0 }.hoverFade(isOver)
        }
    }

    /// Its whole end takes the click, and only a slip inside it lights up.
    private struct Inner: ButtonStyle {
        var ink: Color
        @State private var isOver = false
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(ink.opacity(configuration.isPressed ? 0.26 : isOver ? 0.15 : 0)).padding(5)).onHover { isOver = $0 }.hoverFade(isOver)
        }
    }

    /// Turned over like a card, or only faded for whoever asked macOS for less motion.
    fileprivate struct Flip: ViewModifier, Animatable {
        var turns: Bool, angle: Double, strength: Double
        var animatableData: AnimatablePair<Double, Double> { get { .init(angle, strength) } set { (angle, strength) = (newValue.first, newValue.second) } }
        func body(content: Content) -> some View { content.rotation3DEffect(.degrees(turns ? angle : 0), axis: (1, 0, 0), perspective: 0.3).opacity(strength) }
    }

    /// The crop marks hold the icon, as they do in the menu bar.
    private var words: some View {
        // A file can have a long name, and its button has to stay on the card.
        let widest: CGFloat? = state.message.act == nil ? nil : (look.title as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width > 200 ? 200 : nil
        return wordsOf(widest)
    }
    private func wordsOf(_ widest: CGFloat?) -> some View {
        HStack(spacing: 12) {
            ZStack {
                CropMarks(.medium, inset: CGSize(width: 6.75, height: 6.75)).foregroundStyle(ink)
                if let icon = state.message.icon { IconView(icon).foregroundStyle(ink) } else { ProgressView().controlSize(.small).scaleEffect(0.9) }
            }
            .frame(width: 32, height: 32)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(look.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle).frame(maxWidth: widest, alignment: .leading)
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


/// What the notification turns into: a row for each thing that can be done with a capture, and what fits it.
private struct Tile: View {
    @ObservedObject var state: ResultCard.State
    var ink: Color, turns: Bool
    var speak: (NSView) -> Void
    @State private var spot = NSView()
    private struct Spot: NSViewRepresentable { var view: NSView; func makeNSView(context: Context) -> NSView { view }; func updateNSView(_ v: NSView, context: Context) {} }
    private static let top: CGFloat = 3, foot: CGFloat = 5, speech: CGFloat = 34
    private var high: CGFloat { Self.top + CGFloat(state.shelves.count) * CardView.line + (state.language == nil ? 0 : Self.speech) + Self.foot }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(state.shelves.enumerated()), id: \.offset) { i, shelf in
                row(shelf.title) {
                    HStack(spacing: 2) {
                        // What a format is for stands below the tile, where it covers none of the others.
                        ForEach(Array(shelf.choices.enumerated()), id: \.offset) { _, c in Cell(choice: c, ink: ink, away: high - Self.top - CGFloat(i + 1) * CardView.line + 2) }
                    }
                }
                .frame(height: CardView.line)
                .transition(i == 0 ? .modifier(active: CardView.Flip(turns: turns, angle: -85, strength: 0), identity: CardView.Flip(turns: turns, angle: 0, strength: 1)) : later)
            }
            if let language = state.language {
                row("Language") {
                    Button { speak(spot) } label: {
                        HStack(spacing: 6) { Text(language).font(.system(size: 12, weight: .medium)); ControlIcon(.opensList) }.padding(.horizontal, 9).frame(height: 24).contentShape(Rectangle())
                    }
                    .buttonStyle(Slip(ink: ink, isOnGround: true)).background(Spot(view: spot)).padding(.leading, 8).hint("For its file, and for Markdown", .bottom).accessibilityLabel("Language: \(language)")
                }
                .frame(height: Self.speech).transition(later)
            }
        }
        .padding(.top, Self.top).padding(.bottom, Self.foot)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The other rows come when the first is nearly over, and go at once.
    private var later: AnyTransition { .asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.16).delay(0.09)), removal: .opacity.animation(.easeOut(duration: 0.08))) }

    private func row(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 0) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.detail).fixedSize().padding(.leading, 16).frame(width: 68, alignment: .leading).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    /// An icon above its name, which both turn blue under the pointer.
    private struct Cell: View {
        var choice: CopyAs.Choice, ink: Color, away: CGFloat
        var body: some View {
            Button(action: choice.act) {
                VStack(spacing: 5) {
                    Group { if let image = choice.image { Image(nsImage: image).resizable().frame(width: 20, height: 20) } else { ControlIcon(choice.icon ?? .open) } }.frame(width: 20, height: 16)
                    Text(choice.title).font(.system(size: 11, weight: .medium)).lineLimit(1).frame(maxWidth: 56)
                }
                .frame(width: 58, height: 48).contentShape(Rectangle())
            }
            .buttonStyle(Slip(ink: ink)).hint(Hint(text: choice.says, edge: .bottom, away: away)).accessibilityLabel(choice.title)
        }
    }

    private struct Slip: ButtonStyle {
        var ink: Color, isOnGround = false
        @State private var isOver = false
        func makeBody(configuration: Configuration) -> some View {
            let strength = configuration.isPressed ? 0.26 : isOver ? 0.15 : 0
            configuration.label.foregroundStyle(isOver || configuration.isPressed ? Color(nsColor: Ink.link) : .primary)
                .background(RoundedRectangle(cornerRadius: isOnGround ? 7 : 9, style: .continuous).fill(ink.opacity(strength + (isOnGround ? 0.12 : 0))))
                .onHover { isOver = $0 }.hoverFade(isOver)
        }
    }
}
