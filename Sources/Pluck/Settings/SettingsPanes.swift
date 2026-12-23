import PluckCore
import SwiftUI
import UniformTypeIdentifiers

private let paneWidth: CGFloat = 520

private struct Pane<Content: View>: View {
    @ViewBuilder var content: Content
    /// What a window can be on this screen, less its title bar and tabs.
    private var tallest: CGFloat { max(420, (NSScreen.main?.visibleFrame.height ?? 800) - 110) }
    private var form: some View { Form { content }.formStyle(.grouped) }

    var body: some View {
        // As tall as it needs to be. Long lists of apps or phrases scroll instead of running off the screen.
        ViewThatFits(in: .vertical) {
            form.scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
            form
        }
        .frame(width: paneWidth)
        .frame(maxHeight: tallest)
    }
}

private struct Labelled: View {
    var title: String, detail: String
    init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }
    var body: some View {
        Text(title)
        Text(detail)
    }
}

/// A few moments to choose from. Each one is shown as it is chosen.
private struct StaySlider: View {
    @Binding var stay: Stay
    private let width: CGFloat = 236
    private var place: Binding<Double> {
        Binding(get: { Double(Stay.allCases.firstIndex(of: stay)!) }, set: { choose(Stay.allCases[Int($0.rounded())]) })
    }

    var body: some View {
        VStack(spacing: 2) {
            // The first and last stop sit under the middle of their words.
            Slider(value: place, in: 0...Double(Stay.allCases.count - 1), step: 1) { Text("Stays on screen") }
                .labelsHidden().padding(.leading, width / 8 - 1).padding(.trailing, width / 8 - 1)
                .accessibilityValue(stay.title)
            HStack(spacing: 0) {
                ForEach(Stay.allCases) { s in
                    Text(s.title).font(.system(size: 11)).foregroundStyle(s == stay ? .primary : .secondary)
                        .frame(maxWidth: .infinity).contentShape(Rectangle()).onTapGesture { choose(s) }
                }
            }
            .accessibilityHidden(true)
        }
        .frame(width: width)
        .padding(.trailing, -16)  // The last word ends where the switches do.
    }

    private func choose(_ new: Stay) {
        guard new != stay else { return }
        stay = new
        ResultCard.shared.show(.note("Stays about this long", "Longer for links and problems", symbol: "clock", Ink.cyan), near: nil)
    }
}

// MARK: General

struct GeneralPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @StateObject private var permission = Permission()
    @State private var startsAtLogin = LoginItem.isOn
    @State private var loginProblem: String?

    var body: some View {
        Pane {
            if !permission.isGranted {
                Section {
                    LabeledContent {
                        if permission.needsRestart { Button("Restart Pluck") { Permission.restart() } } else { Button("Allow…") { Permission.ask() } }
                    } label: {
                        Labelled(permission.needsRestart ? "Screen recording is allowed" : "Screen recording is off", permission.needsRestart ? "Pluck has to restart to use it." : "Pluck can’t read text from the screen without it.")
                    }
                }
            }
            Section {
                Toggle(isOn: $startsAtLogin) {
                    Text("Start at login")
                    if let loginProblem { Text(loginProblem) }
                }
                .onChange(of: startsAtLogin) { _, on in changeLogin(on) }
                Toggle(isOn: $preferences.showsMenuIcon) {
                    Labelled("Show in menu bar", "Shows a tick when text is copied. If hidden, open Pluck again to get here.")
                }
            }
            Section("Capturing") {
                Toggle(isOn: $preferences.freezesScreen) {
                    Labelled("Freeze the screen while selecting", "For video, and for menus that would close. Selecting starts a moment later.")
                }
            }
            Section("After copying") {
                Toggle(isOn: $preferences.showsResult) {
                    Labelled("Show a pop-up notification", "What was copied, briefly, at the top of the screen. Problems always show.")
                }
                LabeledContent("Stays on screen") { StaySlider(stay: $preferences.stay) }.disabled(!preferences.showsResult)
                // Heard as it is chosen.
                Picker(selection: Binding(get: { preferences.sound }, set: { preferences.sound = $0; Chime.play($0) })) {
                    Text(Sound.none.title).tag(Sound.none)
                    Divider()
                    ForEach(Sound.own) { Text($0.title).tag($0) }
                    Divider()
                    ForEach(Sound.fromMacOS) { Text($0.title).tag($0) }
                } label: { Text("Sound") }
            }
            Section {
                LabeledContent {
                    Button("Import…") { SettingsFile.importFile() }
                    Button("Export…") { SettingsFile.export() }
                } label: {
                    Labelled("Settings on another Mac", "Shortcuts and lists included. Captures stay here.")
                }
            }
        }
        .onAppear { permission.watch(); startsAtLogin = LoginItem.isOn }
        .onDisappear { permission.stop() }
    }

    private func changeLogin(_ on: Bool) {
        guard on != LoginItem.isOn else { return }
        do {
            try LoginItem.set(on)
            loginProblem = LoginItem.needsApproval ? "Approve Pluck in System Settings, under Login Items." : nil
        } catch {
            loginProblem = "macOS refused: \(error.localizedDescription)"
            startsAtLogin = LoginItem.isOn
        }
    }
}

// MARK: Clean up

struct CleanUpPane: View {
    @ObservedObject private var preferences = Preferences.shared
    private static let example = "HARBOUR NEWS FOR TODAY 🎉\nthe ferry is back. it leaves at nine.\n\n• Bring a “warm” coat ★\n• Tickets — €12"

    var body: some View {
        Pane {
            Section {
                toggle(\.removesEmoji, "Emoji", nil)
                toggle(\.removesSymbols, "Symbols", "Arrows, stars, keys and shapes. Currency and maths stay.")
                toggle(\.removesBullets, "Bullets and list numbers", nil)
                toggle(\.removesBlankLines, "Blank lines", nil)
            } header: { Text("Leave out") }
            Section {
                toggle(\.capitalisesSentences, "Start sentences with a capital letter", "Names like iPhone, links and commands stay as they are.")
                toggle(\.calmsCapitals, "Turn ALL CAPS into normal sentences", "Common initials such as PDF and USA stay. Names may lose their capital.")
                toggle(\.plainPunctuation, "Use plain quotes and dashes", "Straight quotes, short dashes and three dots, for code and forms.")
            } header: { Text("Fix") }
            Section {
                HStack(alignment: .top, spacing: 12) {
                    sheet("On screen", Self.example)
                    sheet("Copied", preferences.tidying.apply(to: Self.example))
                }
            } footer: {
                Text("Code keeps its capitals and list marks. History saves the text as it was copied.")
                    .font(.callout).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10)
            }
            Section { ReplacementList() } header: { Labelled("Find and replace", "Exact matches, capitals included, from top to bottom. In code too.") }
        }
    }

    private func toggle(_ path: WritableKeyPath<Polish, Bool>, _ title: String, _ detail: String?) -> some View {
        Toggle(isOn: Binding(get: { preferences.polish[keyPath: path] }, set: { preferences.polish[keyPath: path] = $0 })) {
            Text(title)
            if let detail { Text(detail) }
        }
    }

    private func sheet(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            // Room for the untouched text, so that nothing moves as switches change.
            Text(Self.example).font(.callout).hidden().overlay(alignment: .topLeading) { Text(text).font(.callout) }
                .frame(maxWidth: .infinity, alignment: .topLeading).padding(10)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.5), in: RoundedRectangle(cornerRadius: 6))
        }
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
            Button("Add", action: add).disabled(!canAdd)
        }
        ForEach(preferences.replacements, id: \.find) { rule in
            LabeledContent {
                Button("Remove", systemImage: "minus.circle") { preferences.replacements.removeAll { $0.find == rule.find } }.labelStyle(.iconOnly).buttonStyle(.borderless)
            } label: {
                HStack(spacing: 8) {
                    Text(Self.shown(rule.find)).lineLimit(1)
                    Image(systemName: "arrow.right").font(.caption).foregroundStyle(.secondary).accessibilityLabel("becomes")
                    if rule.with.isEmpty { Text("nothing").foregroundStyle(.secondary) } else { Text(Self.shown(rule.with)).lineLimit(1) }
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
    @State private var isClearing = false
    @State private var isStartingOver = false
    private var kept: String { history.storage == .paused ? "not saved yet" : "saved" }

    var body: some View {
        Pane {
            if history.storage == .paused {
                Section {
                    LabeledContent {
                        Button("Start Over…") { isStartingOver = true }
                    } label: {
                        Labelled("Saving is paused", "The keychain won’t open the key to your history. Capturing works as usual, and Pluck keeps trying.")
                    }
                }
            }
            Section {
                Picker("Keep in history", selection: $preferences.historyLimit) {
                    Text("Nothing").tag(0)
                    Text("Last 10 captures").tag(10)
                    Text("Last 50 captures").tag(50)
                    Text("Last 200 captures").tag(200)
                }
                .onChange(of: preferences.historyLimit) { _, _ in history.trim() }
                Picker("Delete captures after", selection: $preferences.historyDays) {
                    Text("Never").tag(0)
                    Text("1 day").tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }
                .onChange(of: preferences.historyDays) { _, _ in history.trim() }
                .disabled(preferences.historyLimit == 0)
                LabeledContent {
                    Button("Clear…") { isClearing = true }.disabled(history.entries.isEmpty)
                } label: {
                    Labelled(history.entries.isEmpty ? "No captures saved" : history.entries.count == 1 ? "1 capture \(kept)" : "\(history.entries.count) captures \(kept)", history.storage == .paused ? "Gone when Pluck quits, unless the key opens first." : "Encrypted, and only on this Mac.")
                }
            }
            Section {
                Toggle("Skip passwords and keys", isOn: $preferences.skipsSecrets)
                Toggle("Skip card numbers", isOn: $preferences.skipsCards)
                Toggle("Skip one-time codes", isOn: $preferences.skipsCodes)
                Toggle(isOn: $preferences.hidesUnsaved) {
                    Labelled("Hide skipped captures from clipboard managers", "Most of them respect this. You can still paste.")
                }
            } header: {
                Labelled("Never save", "Skipped captures are still copied. They just don’t go into history.")
            }
            Section {
                Picker("Save captures from", selection: $exclusions.appRule) {
                    Text("Every app except these").tag(Exclusions.Rule.except)
                    Text("Only these apps").tag(Exclusions.Rule.only)
                }
                AppList(apps: Binding(get: { exclusions.apps[exclusions.appRule] ?? [] }, set: { exclusions.apps[exclusions.appRule] = $0 }), isOnly: exclusions.appRule == .only)
                Picker("Save text", selection: $exclusions.phraseRule) {
                    Text("Unless it contains").tag(Exclusions.Rule.except)
                    Text("Only if it contains").tag(Exclusions.Rule.only)
                }
                if exclusions.lostPhrases {
                    LabeledContent {
                        Button("Go On Without Them") { exclusions.setPhrases([], for: exclusions.phraseRule) }
                    } label: {
                        Labelled("Your phrases can’t be opened", "Nothing is saved until you add them again or go on without them.")
                    }
                }
                PhraseList(rule: exclusions.phraseRule).id(exclusions.phraseRule).disabled(!exclusions.canEditPhrases)
            }
            .disabled(preferences.historyLimit == 0)
        }
        .confirmationDialog("Clear all saved captures?", isPresented: $isClearing) {
            Button("Clear History", role: .destructive) { history.clear() }
        } message: { Text("This can’t be undone.") }
        .confirmationDialog("Start a new history?", isPresented: $isStartingOver) {
            Button("Start Over", role: .destructive) { history.startOver() }
        } message: { Text("Captures saved before can’t be opened again.") }
    }
}

/// Apps by icon and name, added from the Applications folder.
private struct AppList: View {
    @Binding var apps: [String]
    var isOnly: Bool

    var body: some View {
        LabeledContent {
            Button("Add App…", action: choose)
        } label: {
            Text(!apps.isEmpty ? (apps.count == 1 ? "1 app" : "\(apps.count) apps") : isOnly ? "No apps yet, so nothing is saved" : "No apps").foregroundStyle(.secondary)
        }
        ForEach(apps, id: \.self) { id in
            let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)
            LabeledContent {
                Button("Remove", systemImage: "minus.circle") { apps.removeAll { $0 == id } }.labelStyle(.iconOnly).buttonStyle(.borderless)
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
            Button("Add", action: add).disabled(new.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        ForEach(phrases, id: \.self) { phrase in
            LabeledContent {
                Button("Remove", systemImage: "minus.circle") { exclusions.setPhrases(phrases.filter { $0 != phrase }, for: rule) }.labelStyle(.iconOnly).buttonStyle(.borderless)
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

    var body: some View {
        Pane {
            Section {
                ForEach(Action.allCases) { action in
                    LabeledContent {
                        ShortcutField(action: action)
                    } label: {
                        Text(action.title)
                        if let warning = warning(for: action) { Text(warning).foregroundStyle(.red) }
                    }
                }
            } footer: {
                HStack {
                    Spacer()
                    Button("Restore Default") { preferences.shortcuts = [.capture: .standard] }
                        .disabled(preferences.shortcuts == [.capture: .standard])
                }
            }
            Section("While selecting") {
                key("Hold ⇧", "Add to what is already on the clipboard")
                key("Hold ⌥", preferences.keepLineBreaks ? "Join the lines into one paragraph" : "Keep the line breaks")
                key("Hold Space", "Move the selection")
                key("Esc", "Cancel")
            }
        }
    }

    private func key(_ name: String, _ does: String) -> some View {
        LabeledContent(does) { Text(name) }
    }

    private func warning(for action: Action) -> String? {
        guard let mine = preferences.shortcuts[action] else { return nil }
        if let other = Action.allCases.first(where: { $0 != action && preferences.shortcuts[$0] == mine }) { return "Also set for “\(other.title)”." }
        if mine.isTakenBySystem { return "macOS uses this one. Change it in System Settings, or pick another." }
        if HotKeys.shared.failed.contains(action) { return "Another app has claimed this one." }
        return nil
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
                    .foregroundStyle(isRecording || shortcut == nil ? .secondary : .primary)
                    .frame(minWidth: 118)
            }
            .help(isRecording ? "Esc to keep the old one, Delete to remove it" : "Click, then press the keys you want")
            .accessibilityLabel("\(action.title) shortcut")
            .accessibilityValue(shortcut?.symbols.joined() ?? "None")
            Button { preferences.shortcuts[action] = nil; stop() } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .foregroundStyle(.tertiary)
                .opacity(shortcut == nil ? 0 : 1)
                .disabled(shortcut == nil)
                .accessibilityLabel("Remove shortcut")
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
            Section {
                Toggle(isOn: $preferences.keepLineBreaks.animating(to: .paragraph, $sample)) {
                    Labelled("Keep line breaks", "Turn off to join wrapped lines into paragraphs. Code always keeps its lines.")
                }
                Toggle(isOn: $preferences.keepIndentation.animating(to: .code, $sample)) { Text("Keep indentation in code") }
                Picker(selection: Binding(get: { preferences.tables }, set: { preferences.tables = $0; sample = .table })) {
                    ForEach(TableStyle.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Labelled("Copy tables as", "Text that lines up in columns. Everything else stays plain.")
                }
                SamplePreview(sample: $sample, options: preferences.textOptions)
            }
            Section {
                Picker("When adding to the clipboard, start with", selection: $preferences.joiner) {
                    Text("A new line").tag(Joiner.newLine)
                    Text("A blank line").tag(Joiner.blankLine)
                    Text("A space").tag(Joiner.space)
                }
                Toggle("Read QR codes", isOn: $preferences.readsCodes)
            }
            Section {
                Picker(selection: $preferences.language) {
                    Text("Automatic").tag(Language.automatic)
                    Divider()
                    Text(Language.standardTitle).tag(Language.standard)
                    ForEach(Script.allCases, id: \.self) { Text($0.title).tag(Language.script($0)) }
                } label: {
                    Labelled("Language", "Automatic reads them all, accents included. Choose one if it guesses wrong.")
                }
                LabeledContent {
                    Picker("Text recognition", selection: $preferences.model) {
                        Text("Accurate").tag(Model.balanced)
                        Text("Fastest").tag(Model.fast)
                    }
                    .pickerStyle(.segmented).labelsHidden().fixedSize()
                } label: {
                    Labelled("Text recognition", preferences.model == .balanced
                        ? "Best with small text, code and symbols."
                        : "Quicker on long passages, with more slips. Not for Japanese.")
                }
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

    private var font: Font { sample.isCode ? .system(size: 11.5, design: .monospaced) : .system(size: 12) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Example", selection: $sample) { ForEach(Sample.allCases) { Text($0.rawValue).tag($0) } }
                .pickerStyle(.segmented).labelsHidden().fixedSize()
            HStack(alignment: .top, spacing: 12) {
                side("On screen") {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(sample.placed.enumerated()), id: \.offset) { _, p in
                            Text(p.text).font(font).fixedSize().offset(x: p.x * 7, y: p.line * 17)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
                }
                side("Copied") {
                    Text(Page(sample.lines).text(options).replacingOccurrences(of: "\t", with: "  ⇥  "))
                        .font(font)
                        .lineSpacing(2)
                        .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func side(_ title: String, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            content()
                .padding(10)
                .background(.background, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(.separator, lineWidth: 0.5))
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: About

struct AboutPane: View {
    private let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
            Text("Pluck").font(.system(size: 22, weight: .semibold)).padding(.top, 10)
            Text("Version \(version)").foregroundStyle(.secondary).padding(.top, 2)
            UpdateRow().padding(.top, 14)
            Text("Everything is read on this Mac and stays here.\nPluck goes online only when you check for updates.")
                .multilineTextAlignment(.center).padding(.top, 4)
            HStack(spacing: 12) {
                Button("Show Welcome") { Windows.shared.showWelcome() }
                Button("Licenses") {
                    if let url = Bundle.main.url(forResource: "Licenses", withExtension: "txt") { NSWorkspace.shared.open(url) }
                }
                Button("Source Code") { NSWorkspace.shared.open(Updater.home) }
            }
            .padding(.top, 18)
            Text("Reads with PP-OCRv6 by PaddlePaddle, running on ONNX Runtime.")
                .font(.caption).foregroundStyle(.secondary).padding(.top, 18)
        }
        .padding(.vertical, 28)
        .padding(.horizontal, 60)
        .frame(width: paneWidth)
    }
}
