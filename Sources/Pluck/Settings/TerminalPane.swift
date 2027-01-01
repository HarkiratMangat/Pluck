import SwiftUI

/// Puts the command in place. The command itself is Resources/pluck.
enum InTerminal {
    #if DEBUG
    static let link = ProcessInfo.processInfo.environment["PLUCK_LINK"] ?? "/usr/local/bin/pluck"
    #else
    static let link = "/usr/local/bin/pluck"
    #endif
    static let undo = "sudo rm /usr/local/bin/pluck"

    enum State: String {
        case none, ready
        /// It opens a Pluck that isn't there any more, or another copy of it.
        case gone, other
        /// Somebody else's command has the same name.
        case taken
        /// macOS runs a Pluck that was never moved out of Downloads from a place that is gone after it quits.
        case homeless
    }
    static var state: State { state(of: Bundle.main.bundlePath) }
    static func state(of app: String) -> State {
        let files = FileManager.default, end = "/Contents/Resources/pluck"
        if app.contains("/AppTranslocation/") { return .homeless }
        guard (try? files.attributesOfItem(atPath: link)) != nil else { return .none }
        guard let to = try? files.destinationOfSymbolicLink(atPath: link), to.hasSuffix(end) else { return .taken }
        return to == app + end ? .ready : files.fileExists(atPath: to) ? .other : .gone
    }

    /// Links to this very app, wherever it is.
    static var setup: String { setup(for: Bundle.main.bundlePath) }
    static func setup(for app: String) -> String {
        let file = app + "/Contents/Resources/pluck", isPlain = Guide.isPlain(file)
        return "sudo mkdir -p /usr/local/bin && sudo ln -sf \(isPlain ? file : quoted(file)) /usr/local/bin/pluck"
    }
    private static func quoted(_ s: String) -> String { "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'" }

    /// What Terminal runs: the command, shown first, and then it stays open to try it.
    static func script(for app: String) -> String {
        script(setup(for: app), "Ready. Type pluck and a space, then drag a picture here. pluck help shows the rest.", "Not set up yet. Press Set Up in Pluck to try again.")
    }
    static let undoScript = script(undo, "Unlinked. Set Up in Pluck links it again.", "Still linked. Press Unlink in Pluck to try again.")
    private static func script(_ command: String, _ done: String, _ failed: String) -> String {
        """
        #!/bin/zsh
        rm -f -- "$0"
        clear
        print -r -- \(quoted("% " + command))
        if \(command); then
          print '\\n\(done)'
        else
          print '\\n\(failed)'
        fi
        exec "${SHELL:-/bin/zsh}" -l

        """
    }
    /// Opens it in Terminal, or in whatever opens such files on this Mac. No permission is needed for that.
    static func open(unlinks: Bool = false) -> Bool {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(unlinks ? "Unlink Pluck.command" : "Set Up Pluck.command")
        do {
            try? FileManager.default.removeItem(at: file)
            try Data((unlinks ? undoScript : script(for: Bundle.main.bundlePath)).utf8).write(to: file, options: .withoutOverwriting)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        } catch { return false }
        return NSWorkspace.shared.open(file)
    }

    /// A command, and the same with more to it. What stands in [ ] is a name to put one's own in place of.
    struct Example: Identifiable {
        var title: String, command: String, more: [Example] = []
        var id: String { command + title }
        var typed: String { command.filter { $0 != "[" && $0 != "]" } }
        init(_ title: String, _ command: String, _ more: [Example] = []) { (self.title, self.command, self.more) = (title, command, more) }
    }
    static let groups: [(title: String, examples: [Example])] = [
        ("Read", [
            Example("A picture", "pluck [picture.png]", [
                Example("Several pictures", "pluck [first.png] [second.jpg]"), Example("One you copied", "pluck clipboard"), Example("One from the web", "curl -s [address] | pluck"),
                Example("A formula, as LaTeX", "pluck [picture.png] --formula"), Example("Only its QR code", "pluck [picture.png] --codes")]),
            Example("A PDF", "pluck [document.pdf]", [
                Example("One page", "pluck [document.pdf] --pages [3]"), Example("Some pages", "pluck [document.pdf] --pages [2-5,9]"), Example("The last page", "pluck [document.pdf] --pages last")]),
            Example("A folder", "pluck [folder]", [
                Example("Folders inside it too", "pluck [folder] --subfolders"), Example("New pictures as they arrive", "pluck watch [folder]")]),
            Example("With other settings, this time", "pluck [picture.png] --accurate", [
                Example("Faster", "pluck [picture.png] --fast"), Example("In one language", "pluck [picture.png] --language [hindi]"), Example("Without line breaks", "pluck [picture.png] --no-line-breaks"),
                Example("Without emoji", "pluck [picture.png] --no-emoji"), Example("Tables as Markdown", "pluck [picture.png] --tables markdown")])]),
        ("Keep the text", [
            Example("In a file", "pluck [picture.png] -o [text.txt]", [
                Example("Markdown", "pluck [picture.png] -o [text.md]"), Example("A spreadsheet", "pluck [picture.png] -o [table.csv]"), Example("A PDF you can search", "pluck [scan.pdf] -o [searchable.pdf]"),
                Example("With places, for programs", "pluck [picture.png] -o [text.json]"), Example("One file for each picture", "pluck [folder] -o [texts]/"),
                Example("At the end of a file", "pluck [picture.png] -o [notes.txt] --add"), Example("Over the old file", "pluck [picture.png] -o [notes.txt] --replace")]),
            Example("On the clipboard", "pluck [picture.png] --copy", [Example("Added to what you copied", "pluck [picture.png] --copy --add")]),
            Example("In History", "pluck [picture.png] --save", [Example("And on the clipboard", "pluck [picture.png] --save --copy")])]),
        ("Use Pluck", [
            Example("Capture from the screen", "pluck capture", [
                Example("The same area as last time", "pluck capture --last"), Example("Without line breaks", "pluck capture --no-line-breaks"), Example("A formula, as LaTeX", "pluck capture --formula"),
                Example("Not kept in History", "pluck capture --no-save"), Example("Added to what you copied", "pluck capture --add")]),
            Example("History", "pluck history", [
                Example("With a word", "pluck history [word]"), Example("Copy one", "pluck history copy [2]"), Example("Pin one", "pluck history pin [2]"), Example("Delete one", "pluck history delete [2]"),
                Example("All of it in a file", "pluck history -o [captures.md]"), Example("Clear it", "pluck history clear")]),
            Example("Settings", "pluck settings", [
                Example("One of them", "pluck settings tables"), Example("Change it", "pluck settings tables [markdown]"), Example("A shortcut", "pluck settings shortcut capture [cmd+shift+2]"),
                Example("Save them all", "pluck settings export [mac.plucksettings]"), Example("Bring them in", "pluck settings import [mac.plucksettings]"), Example("Back to how it came", "pluck settings reset tables")]),
            Example("Updates", "pluck update", [
                Example("Only look", "pluck update --check"), Example("One version back", "pluck update --back"), Example("What changed", "pluck changelog")]),
            Example("Optional readers", "pluck models", [Example("Get one", "pluck models get [handwriting]"), Example("Remove one", "pluck models remove [handwriting]")]),
            Example("Help in Terminal", "pluck help", [
                Example("About one command", "pluck help [capture]"), Example("Every command and option", "pluck help all"),
                Example("How Pluck is doing", "pluck status"), Example("Languages it reads", "pluck languages"), Example("Open a window", "pluck open settings"), Example("Quit", "pluck quit")])]),
    ]
}

struct TerminalPane: View {
    @State private var state = InTerminal.state
    @State private var hasFailed = false
    #if DEBUG
    /// For the tests: every row open.
    @State private var open = ProcessInfo.processInfo.environment["PLUCK_OPEN"] == nil ? Set<String>() : Set(InTerminal.groups.flatMap { $0.examples.map(\.id) } + ["setup"])
    #else
    @State private var open = Set<String>()
    #endif
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Pane {
            if state == .ready {
                Card(isBare: true) {
                    Fold("the setup command", height: 52, isOpen: isOpen("setup"), options: [.init("What Unlink runs", InTerminal.undo)], base: "") {
                        VStack(alignment: .leading, spacing: 2) {
                            SetupName(state: state)
                            Text(hasFailed ? "Terminal didn’t open. Copy the command and paste it there." : "The commands below work now.").font(.system(size: 11)).foregroundStyle(Ink.detail)
                        }
                    } thing: { Button("Unlink") { hasFailed = !InTerminal.open(unlinks: true); if hasFailed { open.insert("setup") } }.hint("Opens Terminal and takes the link away. Pluck itself stays.") }
                }
            } else { Card { Setup(state: state) } }
            Card { LabeledContent { Button("Open Guide") { Windows.shared.showGuide() } } label: { Labelled("Guide", "Say what you want, and get the command for it.") } }
            ForEach(InTerminal.groups, id: \.title) { group in
                Card(group.title, isBare: true) {
                    ForEach(group.examples) { e in
                        Fold(e.title, isOpen: isOpen(e.id), options: e.more, base: e.command) { Text(e.title) } thing: { CommandWords(e) }
                    }
                }
            }
            Text("The colored words are examples. Type your own file instead, or drag it into Terminal.").font(.system(size: 11)).foregroundStyle(Ink.detail).padding(.horizontal, 12).padding(.top, -9)
        }
        .onReceive(tick) { _ in state = InTerminal.state }
    }

    private func isOpen(_ id: String) -> Binding<Bool> { Binding { open.contains(id) } set: { if $0 { open.insert(id) } else { open.remove(id) } } }
}

/// How the command stands, beside its name, in every state.
private struct SetupName: View {
    var state: InTerminal.State
    var body: some View {
        let said: (String, NSColor) = switch state {
        case .none: ("Pending setup", Ink.grey)
        case .ready: ("Linked", Ink.green)
        case .gone: ("Link broken", Ink.yellow)
        case .other: ("Linked to another copy", Ink.yellow)
        case .taken: ("Name in use", Ink.yellow)
        case .homeless: ("Move Pluck first", Ink.yellow)
        }
        HStack(spacing: 8) { Text("Use Pluck in Terminal"); StatePill(said.0, said.1) }
    }
}

/// The setup: what it is for, the button, and the command in plain sight.
private struct Setup: View {
    var state: InTerminal.State
    @State private var hasFailed = false
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            LabeledContent {
                Button("Set Up") { hasFailed = !InTerminal.open() }.disabled(state == .homeless).hint("Opens Terminal and runs the command below.")
            } label: { VStack(alignment: .leading, spacing: 2) { SetupName(state: state); if let what { Text(what).font(.system(size: 11)).foregroundStyle(Ink.detail) } } }
            if state != .homeless {
                ZStack(alignment: .topTrailing) {
                    Text(InTerminal.setup).font(.system(size: 11, design: .monospaced)).lineSpacing(3).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 10).padding(.trailing, 40).padding(.vertical, 8)
                    CopyIcon(text: InTerminal.setup, name: "the setup").padding(5)
                }
                .recessed(7)
                Text(hasFailed ? "Terminal didn’t open. Copy the command and paste it there." : "Set Up runs this in Terminal to link it with Pluck. Your Mac will ask for your password.").font(.system(size: 11)).foregroundStyle(Ink.detail).padding(.top, -2)
            }
        }
        .padding(.vertical, 2)
    }
    /// Only what is unusual. The line below the command says what the setup does.
    private var what: String? {
        switch state {
        case .none, .ready: nil
        case .gone: "Pluck has moved since it was set up. Set it up again."
        case .other: "It opens another copy of Pluck. Set it up again for this one."
        case .taken: "Another command is called pluck already. Setting this up replaces it."
        case .homeless: "Move Pluck to your Applications folder first, and open it again."
        }
    }
}

/// A row that opens to show more of its kind. One chevron says so, and turns.
private struct Fold<Words: View, Thing: View>: View {
    var name: String, height: CGFloat = 36
    @Binding var isOpen: Bool
    var options: [InTerminal.Example], base: String
    @ViewBuilder var words: Words
    @ViewBuilder var thing: Thing
    @State private var isOver = false
    /// Made when it is first opened, and there from then on.
    @State private var isMade = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var isCalm
    private static var line: CGFloat { 31 }

    init(_ name: String, height: CGFloat = 36, isOpen: Binding<Bool>, options: [InTerminal.Example], base: String, @ViewBuilder words: () -> Words, @ViewBuilder thing: () -> Thing) {
        (self.name, self.height, _isOpen, self.options, self.base, self.words, self.thing) = (name, height, isOpen, options, base, words(), thing())
    }

    var body: some View {
        let isDark = scheme == .dark, edge: Color = isDark ? .white.opacity(0.10) : .black.opacity(0.10)
        VStack(spacing: 0) {
            HStack(spacing: 4) {
                words.font(.system(size: 13)).layoutPriority(1)
                Spacer(minLength: 10)
                thing
                Button(action: turn) { ControlIcon(.opensList).foregroundStyle(Ink.detail).rotationEffect(.degrees(isOpen ? 180 : 0)).frame(width: 24, height: 24) }
                    .buttonStyle(ToolStyle()).accessibilityLabel("More for \(name)").accessibilityValue(isOpen ? "Open" : "Closed")
            }
            .padding(.leading, 12).padding(.trailing, 7).frame(height: height)
            .background((isDark ? Color.white : .black).opacity(isOver ? (isDark ? 0.04 : 0.03) : 0))
            .contentShape(Rectangle()).onTapGesture(perform: turn).onHover { isOver = $0 }.hoverFade(isOver)
            VStack(spacing: 0) {
                if isMade || isOpen {
                    ForEach(options) { o in
                        HStack(spacing: 6) {
                            Text(o.title).font(.system(size: 12)).foregroundStyle(Color(nsColor: Ink.heading)).lineLimit(1).layoutPriority(1)
                            Spacer(minLength: 10)
                            CommandWords(o, after: base)
                        }
                        .padding(.leading, 24).padding(.trailing, 35).frame(height: Self.line - 1).padding(.top, 1).overlay(alignment: .top) { edge.frame(height: 1) }
                    }
                    .transition(.identity)
                }
            }
            .frame(height: isOpen ? Self.line * CGFloat(options.count) : 0, alignment: .top).clipped()
            .background(.black.opacity(isDark ? 0.15 : 0.03)).disabled(!isOpen).accessibilityHidden(!isOpen)
        }
    }

    private func turn() {
        isMade = true
        withAnimation(isCalm ? nil : .timingCurve(0.2, 0.8, 0.3, 1, duration: 0.22 * SettingsPlace.pace)) { isOpen.toggle() }
    }
}

/// A command as it is typed, with the icon that copies beside it. Alone it lies in a recess. Below another one it has none,
/// and what that one says already is paler, so that the rest stands out.
private struct CommandWords: View {
    var example: InTerminal.Example, base: String?
    init(_ example: InTerminal.Example, after base: String? = nil) { (self.example, self.base) = (example, base) }
    var body: some View {
        HStack(spacing: base == nil ? 4 : 6) {
            let words = Text(inked).font(.system(size: 11, design: .monospaced)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            if base == nil { words.padding(.horizontal, 8).frame(height: 24).recessed(6) } else { words }
            CopyIcon(text: example.typed, name: "the command: \(example.title)")
        }
    }
    private var inked: AttributedString {
        let words = example.command.split(separator: " "), known = zip(words, (base ?? "").split(separator: " ")).prefix { $0 == $1 }.count
        return InTerminal.inked(words.prefix(known).map { $0 + " " }.joined(), isPale: true) + InTerminal.inked(words.dropFirst(known).joined(separator: " "))
    }
}
extension InTerminal {
    /// The examples in a command, what stands in [ ], in color.
    static func inked(_ command: some StringProtocol, isPale: Bool = false) -> AttributedString {
        var all = AttributedString()
        for (i, part) in command.split(separator: "[", omittingEmptySubsequences: false).enumerated() {
            let halves = part.split(separator: "]", maxSplits: 1, omittingEmptySubsequences: false)
            for (j, half) in (i == 0 ? [part] : halves).enumerated() {
                var piece = AttributedString(half)
                let ink = i > 0 && j == 0 ? Color(nsColor: Ink.limeWords) : .primary
                piece.foregroundColor = isPale ? ink.opacity(0.5) : ink
                all += piece
            }
        }
        return all
    }
}

/// Copies, and shows a tick for as long as a notification of success stays.
struct CopyIcon: View {
    var text: String, name: String
    @State private var times = 0
    @State private var isTaken = false
    @State private var isOver = false
    var body: some View {
        Button { Clipboard.copy(text); times += 1 } label: {
            ListIcon(isTaken ? .done : .copy).foregroundStyle(isTaken ? Color(nsColor: Ink.green) : isOver ? Color.primary : Ink.detail).frame(width: 24, height: 24)
        }
        .buttonStyle(ToolStyle()).onHover { isOver = $0 }.hoverFade(isOver).hint("Copy", isSpoken: false).accessibilityLabel(isTaken ? "Copied" : "Copy \(name)")
        .task(id: times) {
            guard times > 0 else { return }
            isTaken = true
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { isTaken = false }
        }
    }
}

extension View { func recessed(_ corner: CGFloat) -> some View { modifier(Recess(corner: corner)) } }
/// The colours of the preview's.
private struct Recess: ViewModifier {
    var corner: CGFloat
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    func body(content: Content) -> some View {
        let isDark = scheme == .dark, more = contrast == .increased ? 3.0 : 1, well = RoundedRectangle(cornerRadius: corner, style: .continuous)
        content.background(well.fill(.black.opacity(isDark ? 0.22 : 0.06).shadow(.inner(color: .black.opacity(0.18), radius: 1.5, y: 1))))
            .overlay(well.strokeBorder(isDark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), lineWidth: 0.5).allowsHitTesting(false))
    }
}
