import PluckCore
import SwiftUI

private let paneWidth: CGFloat = 520

private struct Pane<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollDisabled(true)
            .frame(width: paneWidth)
            .fixedSize(horizontal: false, vertical: true)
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

// MARK: General

struct GeneralPane: View {
    @ObservedObject private var preferences = Preferences.shared
    @ObservedObject private var history = History.shared
    @StateObject private var permission = Permission()
    @State private var startsAtLogin = LoginItem.isOn
    @State private var loginProblem: String?
    @State private var isClearing = false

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
                    Labelled("Show in menu bar", "When hidden, open Pluck again from Applications to get back here.")
                }
            }
            Section("Capturing") {
                Toggle(isOn: $preferences.freezesScreen) {
                    Labelled("Freeze the screen while selecting", "For video, and for menus that would close. Selecting starts a moment later.")
                }
                Toggle(isOn: $preferences.showsResult) {
                    Labelled("Show a notification", "The copied text, briefly, at the top of the screen. Problems always show.")
                }
                Toggle("Play a sound", isOn: $preferences.playsSound)
            }
            Section {
                Picker("Keep in history", selection: $preferences.historyLimit) {
                    Text("Nothing").tag(0)
                    Text("Last 10 captures").tag(10)
                    Text("Last 50 captures").tag(50)
                    Text("Last 200 captures").tag(200)
                }
                .onChange(of: preferences.historyLimit) { _, _ in history.trim() }
                LabeledContent {
                    Button("Clear…") { isClearing = true }.disabled(history.entries.isEmpty)
                } label: {
                    Labelled(history.entries.isEmpty ? "No captures saved" : history.entries.count == 1 ? "1 capture saved" : "\(history.entries.count) captures saved", "Stored only on this Mac.")
                }
            }
        }
        .onAppear { permission.watch(); startsAtLogin = LoginItem.isOn }
        .onDisappear { permission.stop() }
        .confirmationDialog("Clear all saved captures?", isPresented: $isClearing) {
            Button("Clear History", role: .destructive) { history.clear() }
        } message: { Text("This can’t be undone.") }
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
        .onReceive(NotificationCenter.default.publisher(for: .shortcutFieldStarted)) { _ in stop() }
    }

    private var label: String {
        guard isRecording else { return shortcut?.symbols.joined(separator: " ") ?? "Add shortcut" }
        if refused { return "Include ⌘, ⌥ or ⌃" }
        let symbols = Shortcut(key: 0, modifiers: held).symbols.dropLast()
        return symbols.isEmpty ? "Press keys" : symbols.joined(separator: " ")
    }

    private func start() {
        // Only one field listens at a time; the others hear this and stop.
        NotificationCenter.default.post(name: .shortcutFieldStarted, object: nil)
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
                Toggle(isOn: $preferences.tabsBetweenColumns.animating(to: .table, $sample)) {
                    Labelled("Separate table columns with tabs", "So a table pastes into spreadsheet cells.")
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
                    Text("Latin, Chinese and Japanese").tag(Language.standard)
                    ForEach(Script.allCases, id: \.self) { Text($0.title).tag(Language.script($0)) }
                } label: {
                    Labelled("Language", "Automatic works it out line by line. Choose one if it guesses wrong.")
                }
                Picker(selection: $preferences.model) {
                    Text("Accurate").tag(Model.balanced)
                    Text("Fastest").tag(Model.fast)
                } label: {
                    Labelled("Text recognition", preferences.model == .balanced
                        ? "Best with small text, code and symbols."
                        : "About three times quicker on long passages, with more slips. Not for Japanese.")
                }
                .pickerStyle(.segmented)
                .fixedSize(horizontal: false, vertical: true)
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
