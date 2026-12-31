import Combine
import PluckCore
import SwiftUI
import UniformTypeIdentifiers

/// A few moments between two ends. Each one is shown as it is chosen.
private struct StaySlider: View {
    @Binding var stay: Stay
    private var place: Binding<Double> {
        Binding(get: { Double(Stay.allCases.firstIndex(of: stay)!) }, set: { choose(Stay.allCases[Int($0.rounded())]) })
    }

    var body: some View {
        VStack(spacing: 2) {
            Slider(value: place, in: 0...Double(Stay.allCases.count - 1), step: 1) { Text("Stays on screen") }
                .labelsHidden().accessibilityValue(stay.title)
            HStack { Text("Shorter"); Spacer(); Text("Longer") }.font(.system(size: 11)).foregroundStyle(Ink.detail).accessibilityHidden(true)
        }
        .frame(width: 180)
    }

    private func choose(_ new: Stay) {
        guard new != stay else { return }
        stay = new
        ResultCard.shared.show(.note("Stays about this long", "Longer for links and problems", .stay, Ink.cyan), near: nil, isExample: true)
    }
}

// MARK: General

struct GeneralPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @StateObject private var permission = Permission()
    @State private var startsAtLogin = LoginItem.wasOn
    @State private var loginProblem: String?

    var body: some View {
        Pane {
            if !permission.isGranted {
                Card {
                    LabeledContent {
                        if permission.needsRestart { Button("Restart Pluck") { Permission.restart() }.hint("Close Pluck and open it again.") } else { Button("Open System Settings") { Permission.ask() }.hint("Open Privacy & Security, where you allow screen recording.") }
                    } label: {
                        Labelled("Screen recording", permission.needsRestart ? "Allowed. Restart Pluck to finish." : "Pluck can’t read the screen without it.")
                    }
                }
            }
            Card {
                Toggle(isOn: $startsAtLogin) {
                    Text("Start at login")
                    if let loginProblem { Text(loginProblem).font(.system(size: 11)).foregroundStyle(Ink.detail) }
                }
                .onChange(of: startsAtLogin) { _, on in changeLogin(on) }
                Toggle(isOn: $preferences.showsMenuIcon) {
                    Labelled("Show menu bar icon", "If off, open Pluck again to get back to Settings.")
                }
                Toggle(isOn: $preferences.clicksToCapture) {
                    Labelled("Click the icon to capture text", preferences.clicksToCapture ? "Right-click it for the menu." : "A click opens the menu.")
                }
                .disabled(!preferences.showsMenuIcon)
            }
            Card("Appearance") { BackdropPicker(backdrop: $preferences.backdrop) }
            Card("Capturing") {
                Toggle("Freeze the screen while selecting", isOn: $preferences.freezesScreen)
            }
            Card("After copying") {
                Toggle(isOn: $preferences.showsResult) {
                    Labelled("Show a pop-up notification", preferences.showsResult ? "Appears at the top of the screen." : "Appears only when something goes wrong.")
                }
                LabeledContent("Stays on screen") { StaySlider(stay: $preferences.stay) }.disabled(!preferences.showsResult)
                // Heard as it is chosen.
                Choice(selection: Binding(get: { preferences.sound }, set: { preferences.sound = $0; Chime.play($0) }), now: preferences.sound.title) {
                    Text(Sound.none.title).tag(Sound.none)
                    Divider()
                    ForEach(Sound.own) { Text($0.title).tag($0) }
                    Divider()
                    ForEach(Sound.fromMacOS) { Text($0.title).tag($0) }
                } label: { Text("Sound") }
            }
            Card {
                LabeledContent {
                    Button("Import…") { SettingsFile.importFile() }.hint("Choose a file from another Mac. You see every change before it’s made.")
                    Button("Export…") { SettingsFile.export() }.hint("Save your settings, shortcuts and lists as a file.")
                } label: {
                    Labelled("Settings on another Mac", "Shortcuts and lists included. Captures stay here.")
                }
            }
        }
        .onAppear { permission.watch() }
        .task { startsAtLogin = await LoginItem.look() }
        .onDisappear { permission.stop() }
    }

    private func changeLogin(_ on: Bool) {
        guard on != LoginItem.wasOn else { return }
        do {
            try LoginItem.set(on)
            loginProblem = LoginItem.needsApproval ? "Approve Pluck in System Settings, under Login Items." : nil
        } catch {
            loginProblem = "macOS refused: \(error.localizedDescription)"
        }
        Task { startsAtLogin = await LoginItem.look() }
    }
}

// MARK: Clean up

struct CleanUpPane: View {
    @ObservedObject private var preferences = Preferences.shared
    private static let example = "HARBOR NEWS TODAY 🎉\nthe ferry is back. come at nine.\n\n• Bring a “warm” coat ★\n• Tickets — €12"

    var body: some View {
        Pane {
            Card("Leave out") {
                toggle(\.removesEmoji, "Emoji", nil)
                toggle(\.removesSymbols, "Symbols", "Arrows, stars, keys and shapes. Currency and math stay.")
                toggle(\.removesBullets, "Bullets and list numbers", nil)
                toggle(\.removesBlankLines, "Blank lines", nil)
            }
            Card("Fix") {
                toggle(\.capitalisesSentences, "Start sentences with a capital letter", "Names like iPhone, links and commands stay as they are.")
                toggle(\.calmsCapitals, "Turn ALL CAPS into normal sentences", "PDF, USA and the like stay. Names may lose their capital.")
                toggle(\.plainPunctuation, "Use plain quotes and dashes", "Straight quotes, short dashes and three dots, for code and forms.")
            }
            VStack(alignment: .leading, spacing: 7) {
                let result = preferences.tidying.apply(to: Self.example)
                Preview(result: result) { sheet(Self.example) } after: { sheet(result) } side: { EmptyView() }
                Text("Code keeps its capitals and list marks. History saves the text as it was copied.")
                    .font(.system(size: 11)).foregroundStyle(Ink.detail).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12)
            }
            Card("Find and replace", "Exact matches, capitals included, from top to bottom. In code too.") { ReplacementList() }
        }
    }

    private func toggle(_ path: WritableKeyPath<Polish, Bool>, _ title: String, _ detail: String?) -> some View {
        Toggle(isOn: Binding(get: { preferences.polish[keyPath: path] }, set: { preferences.polish[keyPath: path] = $0 })) {
            if let detail { Labelled(title, detail) } else { Text(title) }
        }
    }

    /// Room for the longer of the two, so that both stay level and nothing is cut off.
    private func sheet(_ text: String) -> some View {
        ZStack(alignment: .topLeading) {
            Text(Self.example).hidden()
            Text(preferences.tidying.apply(to: Self.example)).hidden()
            Text(text)
        }
        .font(.system(size: 12)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).padding(10).frame(maxWidth: .infinity, minHeight: 106, alignment: .topLeading)
    }
}

struct ReplacementList: View {
    @ObservedObject private var preferences = Preferences.shared
    @State private var find = ""
    @State private var with = ""
    private var canAdd: Bool { !find.isEmpty && [find, with].allSatisfy(Polish.Replacement.isPlain) && preferences.replacements.count < Polish.Replacement.most }

    var body: some View {
        // First, so that a long list never pushes it out of sight.
        HStack {
            TextField("Find", text: $find, prompt: Text("Find")).labelsHidden().onSubmit(add)
            TextField("Replace with", text: $with, prompt: Text("Replace with")).labelsHidden().onSubmit(add)
            Button("Add", action: add).disabled(!canAdd).hint("Add this rule.")
        }
        ForEach(preferences.replacements, id: \.find) { rule in
            LabeledContent {
                RemoveButton { preferences.replacements.removeAll { $0.find == rule.find } }
            } label: {
                HStack(spacing: 8) {
                    Text(Self.shown(rule.find)).lineLimit(1)
                    ControlIcon(.becomes).foregroundStyle(Ink.detail)
                    if rule.with.isEmpty { Text("nothing").foregroundStyle(Ink.detail) } else { Text(Self.shown(rule.with)).lineLimit(1) }
                }
            }
        }
    }

    /// Spaces at the ends count, so they can be seen.
    static func shown(_ s: String) -> String {
        let inner = s.trimmingCharacters(in: .whitespaces)
        guard inner.count < s.count else { return s }
        return s.prefix { $0.isWhitespace }.map { _ in "␣" }.joined() + inner + (inner.isEmpty ? "" : s.reversed().prefix { $0.isWhitespace }.map { _ in "␣" }.joined())
    }

    /// Finding the same thing again changes the rule that was there.
    private func add() {
        guard canAdd else { return }
        let new = Polish.Replacement(find: find, with: with)
        if let i = preferences.replacements.firstIndex(where: { $0.find == new.find }) { preferences.replacements[i] = new } else { preferences.replacements.append(new) }
        (find, with) = ("", "")
    }
}

// MARK: History

struct HistoryPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @ObservedObject private var history = History.shared
    @ObservedObject private var exclusions = Exclusions.shared
    private var kept: String { history.storage == .paused ? "not saved yet" : "saved" }

    var body: some View {
        Pane {
            if history.storage == .paused {
                Card {
                    LabeledContent {
                        Button("Start Over…") { NSAlert.ask("Start a new history?", "Captures saved before can’t be opened again.", "Start Over") { history.startOver() } }.hint("Give up the history that can’t be opened and begin a new one. You’re asked first.")
                    } label: {
                        Labelled("Saving is paused", "The keychain won’t open the key to your history. Capturing works as usual, and Pluck keeps trying.")
                    }
                }
            }
            Card {
                Choice("Keep in history", preferences.historyLimit == 0 ? "Nothing" : "Last \(preferences.historyLimit) captures", selection: $preferences.historyLimit) {
                    Text("Nothing").tag(0)
                    Text("Last 10 captures").tag(10)
                    Text("Last 50 captures").tag(50)
                    Text("Last 200 captures").tag(200)
                }
                .onChange(of: preferences.historyLimit) { _, _ in history.trim() }
                Choice("Delete captures after", [0: "Never", 1: "1 day"][preferences.historyDays] ?? "\(preferences.historyDays) days", selection: $preferences.historyDays) {
                    Text("Never").tag(0)
                    Text("1 day").tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .onChange(of: preferences.historyDays) { _, _ in history.trim() }
                .disabled(preferences.historyLimit == 0)
                LabeledContent {
                    Button("Clear…") { history.askToClear(in: NSApp.keyWindow) }.disabled(history.entries.isEmpty).hint("Delete saved captures. You’re asked first.")
                } label: {
                    Labelled(history.entries.isEmpty ? "No captures saved" : history.entries.count == 1 ? "1 capture \(kept)" : "\(history.entries.count) captures \(kept)", history.storage == .paused ? "Gone when Pluck quits, unless the key opens first." : "Encrypted, and only on this Mac.")
                }
            }
            Card("Never save", "Skipped captures are still copied. They just don’t go into history.") {
                Toggle("Skip passwords and keys", isOn: $preferences.skipsSecrets)
                Toggle("Skip card numbers", isOn: $preferences.skipsCards)
                Toggle("Skip one-time codes", isOn: $preferences.skipsCodes)
                Toggle(isOn: $preferences.hidesUnsaved) {
                    Labelled("Hide skipped captures from clipboard managers", "Most of them respect this. You can still paste.")
                }
            }
            Card {
                Choice("Save captures from", exclusions.appRule == .except ? "Every app except these" : "Only these apps", selection: $exclusions.appRule) {
                    Text("Every app except these").tag(Exclusions.Rule.except)
                    Text("Only these apps").tag(Exclusions.Rule.only)
                }
                AppList(apps: Binding(get: { exclusions.apps[exclusions.appRule] ?? [] }, set: { exclusions.apps[exclusions.appRule] = $0 }), isOnly: exclusions.appRule == .only)
                Choice("Save text", exclusions.phraseRule == .except ? "Unless it contains" : "Only if it contains", selection: $exclusions.phraseRule) {
                    Text("Unless it contains").tag(Exclusions.Rule.except)
                    Text("Only if it contains").tag(Exclusions.Rule.only)
                }
                if exclusions.lostPhrases {
                    LabeledContent {
                        Button("Go On Without Them") { exclusions.setPhrases([], for: exclusions.phraseRule) }.hint("Start again with an empty list.")
                    } label: {
                        Labelled("Your phrases can’t be opened", "Nothing is saved until you add them again or go on without them.")
                    }
                }
                PhraseList(rule: exclusions.phraseRule).id(exclusions.phraseRule).disabled(!exclusions.canEditPhrases)
            }
            .disabled(preferences.historyLimit == 0)
        }
    }
}

/// Apps by icon and name, added from the Applications folder.
private struct AppList: View {
    @Binding var apps: [String]
    var isOnly: Bool

    var body: some View {
        LabeledContent {
            Button("Add App…", action: choose).hint("Choose an app for this list.")
        } label: {
            Text(!apps.isEmpty ? (apps.count == 1 ? "1 app" : "\(apps.count) apps") : isOnly ? "No apps yet, so nothing is saved" : "No apps").foregroundStyle(Ink.detail)
        }
        ForEach(apps, id: \.self) { id in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            LabeledContent {
                RemoveButton { apps.removeAll { $0 == id } }
            } label: {
                HStack(spacing: 8) {
                    if let url { Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20).accessibilityHidden(true) }
                    Text(url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? id)
                }
            }
        }
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Add"
        panel.begin { answer in
            guard answer == .OK else { return }
            for id in panel.urls.compactMap({ Bundle(url: $0)?.bundleIdentifier }) where !apps.contains(id) { apps.append(id) }
        }
    }
}

private struct PhraseList: View {
    var rule: Exclusions.Rule
    @ObservedObject private var exclusions = Exclusions.shared
    @State private var new = ""

    private var phrases: [String] { exclusions.phrases[rule] ?? [] }

    var body: some View {
        HStack {
            TextField("Add a phrase", text: $new, prompt: Text(rule == .only && phrases.isEmpty ? "Add a phrase, or nothing is saved" : "Add a phrase")).labelsHidden().onSubmit(add)
            Button("Add", action: add).disabled(new.trimmingCharacters(in: .whitespaces).isEmpty).hint("Add this to the list.")
        }
        ForEach(phrases, id: \.self) { phrase in
            LabeledContent {
                RemoveButton { exclusions.setPhrases(phrases.filter { $0 != phrase }, for: rule) }
            } label: { Text(phrase).lineLimit(1) }
        }
    }

    private func add() {
        guard !new.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        exclusions.setPhrases(phrases + [new], for: rule)
        new = ""
    }
}

// MARK: Shortcuts

struct ShortcutsPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @ObservedObject private var formulas = ReaderDownload.formulas
    @State private var canPaste = Paster.isAllowed
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Pane {
            Card {
                // The one for formulas is set where they are downloaded, and shown here once they are.
                ForEach(Action.allCases.filter { $0 != .captureFormula || formulas.state == .ready }) { action in
                    LabeledContent {
                        ShortcutField(action: action)
                    } label: {
                        Text(action.title)
                        if let warning = warning(for: action) { Text(warning).font(.system(size: 11)).foregroundStyle(Color(nsColor: Ink.redWords)) }
                        else if action == .capturePasting {
                            let waits = preferences.shortcuts[action] != nil && !canPaste
                            HStack(spacing: 4) {
                                Text(waits ? "Needs Accessibility to paste." : "Types the text where your cursor is.").foregroundStyle(Ink.detail)
                                if waits { LinkButton("Allow…") { SharedWords.request() }.hint("macOS lets Pluck press ⌘V for you only with this permission.") }
                            }
                            .lineLimit(1)
                            .font(.system(size: 11))
                        }
                    }
                }
            } footer: {
                HStack {
                    Spacer()
                    Button("Restore Default") { preferences.shortcuts = [.capture: .standard] }.hint("Back to \(Shortcut.standard.symbols.joined()) for Capture Text, and none for the others.")
                        .disabled(preferences.shortcuts == [.capture: .standard])
                }
            }
            Card("While selecting") {
                key("Hold ⇧", HeldKeys.shift)
                key("Hold ⌥", HeldKeys.option(joins: preferences.keepLineBreaks))
                key("Hold Space", "Move the selection")
                key("Esc", "Cancel")
            }
            Card("Terminal") {
                LabeledContent { CopyButton(title: "Copy Setup", text: InTerminal.setup).hint("Copies one line for Terminal.") } label: {
                    Labelled("Use Pluck in Terminal", "Paste the setup there once. It asks for your password.")
                }
                LabeledContent { CommandSlip(command: InTerminal.example) } label: {
                    Labelled("Then try it", "Reads every PNG picture on your desktop.")
                }
            }
        }
        .onReceive(tick) { _ in if preferences.shortcuts[.capturePasting] != nil { canPaste = Paster.isAllowed } }
    }

    private func key(_ name: String, _ does: String) -> some View {
        LabeledContent(does) {
            HStack(spacing: 6) { ForEach(name.split(separator: " ").map(String.init), id: \.self) { if $0 == "Hold" { Text($0) } else { KeyCap($0) } } }.accessibilityElement(children: .combine)
        }
    }

    private func warning(for action: Action) -> String? {
        guard let mine = preferences.shortcuts[action] else { return nil }
        if let other = Action.allCases.first(where: { $0 != action && preferences.shortcuts[$0] == mine }) { return "Also set for “\(other.title)”." }
        if mine.isTakenBySystem { return "macOS uses this one. Change it in System Settings, or pick another." }
        if HotKeys.shared.failed.contains(action) { return "Another app has claimed this one." }
        return nil
    }
}

/// What to type in Terminal. The command itself is Resources/pluck.
enum InTerminal {
    /// Runs as it is on any Mac, since that is where screenshots land.
    static let example = "pluck ~/Desktop/*.png"
    /// Links to this very app, wherever it is.
    static var setup: String { setup(for: Bundle.main.bundlePath) }
    static func setup(for app: String) -> String {
        let file = app + "/Contents/Resources/pluck", isPlain = file.range(of: "^[A-Za-z0-9/._-]+$", options: .regularExpression) != nil
        return "sudo mkdir -p /usr/local/bin && sudo ln -sf \(isPlain ? file : "'" + file.replacingOccurrences(of: "'", with: "'\\''") + "'") /usr/local/bin/pluck"
    }
}

/// Copies, and says so for as long as a notification of success stays.
private struct Copies: ViewModifier {
    var times: Int
    @Binding var isTaken: Bool
    func body(content: Content) -> some View {
        content.task(id: times) {
            guard times > 0 else { return }
            isTaken = true
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { isTaken = false }
        }
    }
}

/// As wide as its longer word, so that nothing moves when it says that it has copied.
private struct CopyButton: View {
    var title: String, text: String
    @State private var times = 0
    @State private var isTaken = false
    var body: some View {
        Button { Clipboard.copy(text); times += 1 } label: { ZStack { Text(title).hidden(); Text("Copied").hidden(); Text(isTaken ? "Copied" : title) } }
            .accessibilityLabel(isTaken ? "Copied" : title).modifier(Copies(times: times, isTaken: $isTaken))
    }
}

/// A command as it is typed, in a recess like the preview's, with the icon that copies beside it.
private struct CommandSlip: View {
    var command: String
    @State private var times = 0
    @State private var isTaken = false
    @State private var isOver = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    var body: some View {
        let isDark = scheme == .dark, more = contrast == .increased ? 3.0 : 1, well = RoundedRectangle(cornerRadius: 6, style: .continuous)
        HStack(spacing: 6) {
            Text(command).font(.system(size: 11, design: .monospaced)).lineLimit(1).fixedSize().textSelection(.enabled)
                .padding(.horizontal, 8).frame(height: 24)
                .background(well.fill(.black.opacity(isDark ? 0.22 : 0.06).shadow(.inner(color: .black.opacity(0.18), radius: 1.5, y: 1))))
                .overlay(well.strokeBorder(isDark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), lineWidth: 0.5).allowsHitTesting(false))
            Button { Clipboard.copy(command); times += 1 } label: {
                ListIcon(isTaken ? .done : .copy).foregroundStyle(isTaken ? Color(nsColor: Ink.green) : isOver ? Color.primary : Ink.detail).frame(width: 24, height: 24)
            }
            .buttonStyle(ToolStyle()).onHover { isOver = $0 }.hoverFade(isOver).hint("Copy", isSpoken: false).accessibilityLabel(isTaken ? "Copied" : "Copy the command")
        }
        .modifier(Copies(times: times, isTaken: $isTaken))
    }
}

private extension Notification.Name { static let shortcutFieldStarted = Notification.Name("PluckShortcutFieldStarted") }

struct ShortcutField: View {
    let action: Action
    @ObservedObject private var preferences = Preferences.shared
    @State private var isRecording = false
    @State private var held: NSEvent.ModifierFlags = []
    @State private var refused = false
    @State private var monitor: Any?

    private var shortcut: Shortcut? { preferences.shortcuts[action] }

    var body: some View {
        HStack(spacing: 6) {
            Button { isRecording ? stop() : start() } label: {
                Text(label)
                    // Quieter than a shortcut that is set, but never as faint as a button that can't be used.
                    .foregroundStyle(isRecording || shortcut == nil ? Ink.detail : .primary)
                    // Without a shortcut there is nothing to remove, and the field takes that room too.
                    .frame(minWidth: shortcut == nil ? 148 : 118)
            }
            .hint(isRecording ? "Esc to keep the old one, Delete to remove it" : "Click, then press the keys you want")
            .accessibilityLabel("\(action.title) shortcut")
            .accessibilityValue(shortcut?.symbols.joined() ?? "None")
            if shortcut != nil { RemoveButton(name: "Remove shortcut", hint: "Remove this shortcut", isTwin: true) { preferences.shortcuts[action] = nil; stop() } }
        }
        .onDisappear { stop() }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didResignKeyNotification)) { _ in stop() }
        // Its own call may arrive only after it has begun to listen.
        .onReceive(NotificationCenter.default.publisher(for: .shortcutFieldStarted)) { if $0.object as? String != action.rawValue { stop() } }
    }

    private var label: String {
        guard isRecording else { return shortcut?.symbols.joined(separator: " ") ?? "Add Shortcut" }
        if refused { return "Include ⌘, ⌥ or ⌃" }
        let symbols = Shortcut(key: 0, modifiers: held).symbols.dropLast()
        return symbols.isEmpty ? "Press keys" : symbols.joined(separator: " ")
    }

    private func start() {
        // Only one field listens at a time; the others hear this and stop.
        NotificationCenter.default.post(name: .shortcutFieldStarted, object: action.rawValue)
        HotKeys.shared.suspend()
        isRecording = true
        refused = false
        held = []
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .flagsChanged]) { event in
            if event.type == .flagsChanged {
                held = event.modifierFlags.intersection(Shortcut.allowed)
                if !held.isEmpty { refused = false }
                return nil
            }
            let pressed = Shortcut(key: UInt32(event.keyCode), modifiers: event.modifierFlags)
            if pressed.modifiers.isEmpty, event.keyCode == 53 { stop(); return nil }
            if pressed.modifiers.isEmpty, event.keyCode == 51 || event.keyCode == 117 { preferences.shortcuts[action] = nil; stop(); return nil }
            guard pressed.isUsable else { refused = true; return nil }
            preferences.shortcuts[action] = pressed
            stop()
            if action == .capturePasting, !Paster.isAllowed { SharedWords.request() }
            return nil
        }
    }

    private func stop() {
        guard isRecording else { return }
        isRecording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        HotKeys.shared.register(preferences.shortcuts)
        preferences.objectWillChange.send()
    }
}

// MARK: Text

struct TextPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @State private var sample = Sample.paragraph

    var body: some View {
        Pane {
            Card {
                Toggle(isOn: $preferences.keepLineBreaks.animating(to: .paragraph, $sample)) {
                    Labelled("Keep line breaks", "Turn off to join wrapped lines into paragraphs. Code keeps its lines.")
                }
                Toggle(isOn: $preferences.keepIndentation.animating(to: .code, $sample)) { Text("Keep indentation in code") }
                Choice(selection: Binding(get: { preferences.tables }, set: { preferences.tables = $0; sample = .table }), now: preferences.tables.title) {
                    ForEach(TableStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Labelled("Copy tables as", "Text that lines up in columns. Everything else stays plain.")
                }
            }
            SamplePreview(sample: $sample, options: preferences.textOptions)
            Card("Adding to the clipboard", "Hold ⇧ while selecting, and the new text is added to what you copied before.") {
                LabeledContent("Put between them") {
                    Picker("Put between them", selection: $preferences.joiner) {
                        Text("New line").tag(Joiner.newLine)
                        Text("Blank line").tag(Joiner.blankLine)
                        Text("Space").tag(Joiner.space)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                }
            }
            Card("Reading") {
                LanguageRow()
                LabeledContent {
                    Picker("Text recognition", selection: $preferences.model) {
                        Text("Accurate").tag(Model.balanced)
                        Text("Fastest").tag(Model.fast)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                } label: {
                    Labelled("Text recognition", preferences.model == .balanced
                        ? "About 0.1 seconds. Best in every language."
                        : "About 0.05 seconds.\nNearly as accurate in English, less so in others.\nCan’t read Japanese or Vietnamese.")
                }
                HandwritingRow()
                FormulaRow()
                Toggle("Read QR codes", isOn: $preferences.readsCodes)
                ExactTextRow()
            }
        }
    }
}

/// Something to download: to be had, on its way, or here.
private struct ParcelRow<Ready: View>: View {
    var name: String, offer: String, from: String, what: String
    @ObservedObject var download: ReaderDownload
    /// What there is to set once it is here.
    @ViewBuilder var ready: Ready
    @ObservedObject private var preferences = Preferences.shared
    private var size: Int { download.parcel.size }

    var body: some View {
        switch download.state {
        case .absent:
            LabeledContent { Button("Download \(Parcel.said(size))") { download.start() }.disabled(preferences.blocksInternet).hint(preferences.blocksInternet ? ReaderDownload.whyNot : "Get \(what) from \(from). Nothing about you is sent.") } label: { Labelled(name, offer) }
        case .loading(let n):
            LabeledContent {
                Text(Parcel.said(n)).monospacedDigit().font(.system(size: 11))
                bar(Double(n) / Double(size))
                Button("Stop") { download.remove() }.hint("Stop, and delete what has come so far.")
            } label: { Labelled(name, "Downloading. You can close this window.") }
        case .checking:
            LabeledContent { bar(1) } label: { Labelled(name, "Checking what was downloaded.") }
        case .stopped(let n, let why):
            LabeledContent {
                if n > 0 { Button("Remove") { download.remove() }.hint("Delete what has come so far.") }
                Button(n > 0 ? "Continue" : "Try Again") { download.start() }.disabled(preferences.blocksInternet).hint(preferences.blocksInternet ? ReaderDownload.whyNot : n > 0 ? "Go on where it stopped." : "Start the download again.")
            } label: { Labelled(name, n > 0 ? "Stopped at \(Parcel.said(n)). \(why)" : "The download didn’t start. \(why)") }
        case .ready:
            ready
            LabeledContent { Button("Remove…") { NSAlert.ask("Remove \(what)?", "You can download it again at any time.", "Remove") { download.remove() } }.hint("Delete \(what). You’re asked first.") } label: { Labelled(what.prefix(1) == "t" ? what.dropFirst(4).prefix(1).uppercased() + what.dropFirst(5) : what, "\(Parcel.said(size)) on this Mac.") }
        }
    }

    private func bar(_ part: Double) -> some View {
        Capsule().fill(.primary.opacity(0.12)).frame(width: 120, height: 5)
            .overlay(alignment: .leading) { Capsule().fill(Color(nsColor: Ink.cyan)).frame(width: max(5, 120 * min(1, part))) }
            .accessibilityElement().accessibilityLabel("Downloading \(what)").accessibilityValue("\(Int(part * 100)) percent")
    }
}

private struct HandwritingRow: View {
    @ObservedObject private var preferences = Preferences.shared
    var body: some View {
        ParcelRow(name: "Better handwriting", offer: "Reads messy writing better. Adds Hebrew.", from: "Hugging Face", what: "the extra reader", download: .shared) {
            Toggle(isOn: $preferences.usesExtraReader) { Labelled("Better handwriting", "Steps in when writing is hard to read. Takes a few seconds.") }
        }
    }
}

/// Its own shortcut, since nobody wants LaTeX by surprise.
private struct FormulaRow: View {
    var body: some View {
        ParcelRow(name: "Formulas", offer: "Copies an equation as LaTeX, for papers and notes.", from: "GitHub", what: "the formula reader", download: .formulas) {
            LabeledContent { ShortcutField(action: .captureFormula) } label: { Labelled("Capture Formula", "Select one equation, and its LaTeX is copied.") }
        }
    }
}

/// On, but not allowed yet, it says what is missing and leads there.
private struct ExactTextRow: View {
    @ObservedObject private var preferences = Preferences.shared
    @State private var isAllowed = SharedWords.isAllowed
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        let waits = preferences.usesExactText && !isAllowed
        Toggle(isOn: Binding(get: { preferences.usesExactText }, set: { preferences.usesExactText = $0; if $0, !isAllowed { SharedWords.request() } })) {
            Labelled("Use exact text from apps", "Fixes reading mistakes with the app’s own text, in apps that share it.")
        }
        .onReceive(tick) { _ in if preferences.usesExactText { isAllowed = SharedWords.isAllowed } }
        if waits {
            LabeledContent {
                Button("Open System Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!) }.hint("Open Privacy & Security, where you allow Accessibility.")
            } label: {
                Labelled("Accessibility isn’t allowed yet", "Until then Pluck only reads the picture.")
            }
        }
    }
}

private extension Binding where Value == Bool {
    /// Changing an option also turns the preview to a sample that shows what it does.
    func animating(to kind: Sample, _ sample: Binding<Sample>) -> Binding<Bool> {
        Binding(get: { wrappedValue }, set: { wrappedValue = $0; sample.wrappedValue = kind })
    }
}

enum Sample: String, CaseIterable, Identifiable {
    case paragraph = "Paragraph", code = "Code", table = "Table"
    var id: String { rawValue }

    /// (text, x, line), laid out the way the reader would report them.
    private var pieces: [(String, CGFloat, CGFloat)] {
        switch self {
        case .paragraph: [("The ferry leaves at nine,", 0, 0), ("so be at the pier by half", 0, 1), ("past eight.", 0, 2), ("Bring a coat.", 0, 4)]
        case .code: [("if tide.isHigh {", 0, 0), ("ferry.depart()", 4, 1), ("} else {", 0, 2), ("ferry.wait(20)", 4, 3)]
        case .table: [("Ferry", 0, 0), ("Leaves", 13, 0), ("Skerry", 0, 1), ("09:00", 13, 1), ("Hallan", 0, 2), ("11:40", 13, 2)]
        }
    }

    var isCode: Bool { self == .code }

    var lines: [TextLine] {
        pieces.map { text, x, line in
            TextLine(text: text, confidence: 1, bounds: CGRect(x: x * 10, y: line * 22, width: CGFloat(text.count) * 10, height: 18), pitch: isCode ? 10 : nil)
        }
    }
    var placed: [(text: String, x: CGFloat, line: CGFloat)] { pieces.map { ($0.0, $0.1, $0.2) } }
}

private struct SamplePreview: View {
    @Binding var sample: Sample
    var options: TextOptions

    private var font: Font { sample.isCode ? .system(size: 11, design: .monospaced) : .system(size: 12) }

    var body: some View {
        let copied = Page(sample.lines).text(options).replacingOccurrences(of: "\t", with: "  ⇥  ")
        Preview(result: copied) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(sample.placed.enumerated()), id: \.offset) { _, p in
                    Text(p.text).font(font).fixedSize().offset(x: p.x * (sample.isCode ? 6.8 : 7), y: p.line * 17)
                }
            }
            .padding(10).frame(maxWidth: .infinity, minHeight: 106, maxHeight: .infinity, alignment: .topLeading)
        } after: {
            Text(copied).font(font).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                .padding(10).frame(maxWidth: .infinity, minHeight: 106, maxHeight: .infinity, alignment: .topLeading)
        } side: {
            Picker("Example", selection: $sample) { ForEach(Sample.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
        }
    }
}

// MARK: About

struct AboutPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @StateObject private var permission = Permission()
    @State private var sharesText = AboutPane.canShare
    private static var canShare: Bool {
        #if DEBUG
        if let p = PermissionPills.pretend { return p }
        #endif
        return SharedWords.isAllowed
    }
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        // In the middle of the pane, and scrolled only when a small window has no room for it.
        GeometryReader { g in ScrollView {
            VStack(spacing: 0) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 88, height: 88)
                Text("Pluck").font(.system(size: 27, weight: .bold, design: .serif)).padding(.top, 6)
                Text("Version \(Updater.version)").foregroundStyle(Ink.detail).padding(.top, 2)
                PermissionPills(permissions: permissions).padding(.top, 16).zIndex(1)
                ConnectionPill().padding(.top, 10)
                Text("Nothing you copy is ever sent anywhere.").padding(.top, 20)
                HStack(spacing: 12) {
                    Button("Show Welcome") { Windows.shared.showWelcome() }.hint("Go through the five steps again.")
                    Button("Licenses") {
                        if let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt") { NSWorkspace.shared.open(url) }
                    }
                    .hint("The open source parts in Pluck and their licenses.")
                    Button("GitHub") { NSWorkspace.shared.open(Updater.home) }.hint("Open Pluck’s page and its source code in your browser.")
                }
                .glassButtons().padding(.top, 16)
                Text("Reads with PP-OCRv6 by PaddlePaddle, running on ONNX Runtime.")
                    .font(.system(size: 11)).foregroundStyle(Ink.detail).padding(.top, 16)
            }
            .padding(.top, 16).padding(.bottom, 80).padding(.horizontal, 24)
            .frame(maxWidth: .infinity, minHeight: g.size.height)
            // At the very foot, however tall the window is. Its clouds need the room.
            .overlay(alignment: .bottom) { MakerLine().padding(.bottom, 26) }
        } }
        .scrollBounceBehavior(.basedOnSize)
        .onAppear { permission.watch() }
        .onDisappear { permission.stop() }
        .onReceive(tick) { _ in if preferences.usesExactText || preferences.shortcuts[.capturePasting] != nil { sharesText = Self.canShare } }
    }

    private var permissions: [PermissionPills.One] {
        let recording = "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture", access = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        var all: [PermissionPills.One] = []
        if permission.isGranted { all.append(.init(name: "Screen recording", state: "Allowed", says: "Lets Pluck read the text in the area you select. It looks only when you capture." + (preferences.usesExactText || preferences.shortcuts[.capturePasting] != nil ? "" : " It’s the only permission Pluck needs."), ink: Ink.green) { open(recording) }) }
        else if permission.needsRestart { all.append(.init(name: "Screen recording", state: "Allowed after a restart", says: "macOS lets Pluck see the screen once it has started again.", ink: Ink.yellow, isAllowed: false, end: "Restart Pluck") { Permission.restart() }) }
        else { all.append(.init(name: "Screen recording", state: "Not allowed yet", says: "Pluck can’t read the screen without it.", ink: Ink.red, isAllowed: false, end: "Open System Settings") { Permission.ask() }) }
        // Only for those who turned on something that needs it.
        let pastes = preferences.shortcuts[.capturePasting] != nil, asks = preferences.usesExactText
        if asks || pastes {
            all.append(sharesText ? .init(name: "Accessibility", state: "Allowed", says: [asks ? "Lets Pluck ask apps for their exact text, which corrects reading mistakes. Password fields are skipped." : nil, pastes ? "Lets Capture and Paste type the text for you." : nil].compactMap { $0 }.joined(separator: " "), ink: Ink.green) { open(access) }
                : .init(name: "Accessibility", state: "Not allowed yet", says: !asks ? "Without it, Capture and Paste only copies." : "Without it, Pluck can’t ask apps for their exact text, so that stays off." + (pastes ? " Capture and Paste only copies." : ""), ink: Ink.yellow, isAllowed: false, end: "Open System Settings") { open(access) })
        }
        return all
    }

    private func open(_ place: String) { if let url = URL(string: place) { NSWorkspace.shared.open(url) } }
}

/// Whether Pluck may go online at all, as a pill like those of the permissions. A second line says what it means, and a click turns it round.
private struct ConnectionPill: View {
    @ObservedObject private var preferences = Preferences.shared
    @State private var isOver = false

    var body: some View {
        let isOff = preferences.blocksInternet, ink = Color(nsColor: isOff ? Ink.grey : Ink.cyan)
        Button { preferences.blocksInternet.toggle() } label: {
            HStack(spacing: 7) {
                IconView(isOff ? .offline : .online).foregroundStyle(ink).frame(width: 18)
                VStack(alignment: .leading, spacing: 0) {
                    Text(isOff ? "Off the grid" : "Connections allowed").font(.system(size: 12, weight: .medium))
                    Text(isOff ? "Pluck can’t go online, whatever you press." : "For updates and downloads you choose.").font(.system(size: 10)).foregroundStyle(Ink.detail)
                }
                .lineLimit(1)
            }
        }
        .buttonStyle(Look(ink: ink, isOver: isOver)).onHover { isOver = $0 }
        .hoverFade(isOver)
        .hint(isOff ? Hint(name: "Connections", state: "Off", ink: Ink.grey, text: "Pluck makes no connections at all. Links still open in your browser.", click: "Click to allow connections again.")
            : Hint(name: "Connections", state: "Allowed", ink: Ink.link, text: "Pluck only goes online when you choose to update or download extra models.", click: "Click to go off the grid."))
        .accessibilityLabel(isOff ? "Off the grid" : "Connections allowed").accessibilityAddTraits(.isToggle)
    }

    private struct Look: ButtonStyle {
        var ink: Color, isOver: Bool
        func makeBody(configuration: Configuration) -> some View {
            // As wide as the two pills above, with either words, so that nothing moves with a click.
            configuration.label.padding(.leading, 13).frame(width: 260, height: 36, alignment: .leading)
                .background(Capsule().fill(ink.opacity(configuration.isPressed ? 0.30 : isOver ? 0.22 : 0.12))).contentShape(Capsule())
        }
    }
}

/// One pill for each permission: green, or red or yellow with a cross while it is missing. When the pointer rests on it, a note says more.
@MainActor struct PermissionPills: View {
    struct One: Identifiable {
        var name: String, state: String, says: String, ink: NSColor, isAllowed = true
        /// What is left to do, which a click does.
        var end: String?
        var act: () -> Void
        var id: String { name }
        var click: String { end == "Restart Pluck" ? "Click to restart Pluck." : "Click to open System Settings." }
    }
    var permissions: [One]
    @State private var over: String?
    #if DEBUG
    static var pretend: Bool?
    #endif

    var body: some View {
        HStack(spacing: 10) {
            ForEach(permissions) { p in
                Button(action: p.act) {
                    HStack(spacing: 5) {
                        Image(systemName: p.isAllowed ? "checkmark.shield" : "xmark.shield").font(.system(size: 12, weight: .medium)).symbolRenderingMode(.hierarchical).foregroundStyle(Color(nsColor: p.ink))
                        Text(p.name).font(.system(size: 12, weight: .medium))
                    }
                }
                .buttonStyle(Look(ink: Color(nsColor: p.ink), isOver: over == p.id))
                .onHover { inside in if inside { over = p.id } else if over == p.id { over = nil } }
                .hoverFade(over == p.id)
                .accessibilityLabel("\(p.name). \(p.state).").hint(Hint(name: p.name, state: p.state, ink: p.ink, text: p.says, click: p.click))
            }
        }
    }
    private struct Look: ButtonStyle {
        var ink: Color, isOver: Bool
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.padding(.leading, 9).padding(.trailing, 12).frame(height: 26)
                .background(Capsule().fill(ink.opacity(configuration.isPressed ? 0.30 : isOver ? 0.22 : 0.12))).contentShape(Capsule())
        }
    }
}
