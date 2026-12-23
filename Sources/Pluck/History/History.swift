import AppKit
import CryptoKit
import SwiftUI

struct Entry: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var text: String
    var date = Date()

    /// One tidy run of text for menus and cards.
    var preview: String {
        String(text.prefix(400)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// Set when the capture is a single web or email address and nothing else.
    var link: URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count < 2000, !t.contains(where: \.isWhitespace),
              let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue),
              let match = detector.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), match.range.length == (t as NSString).length,
              let url = match.url, ["http", "https", "mailto"].contains(url.scheme) else { return nil }
        return url
    }
}

@MainActor
final class History: ObservableObject {
    static let shared = History()
    enum Storage { case opening, ready, paused }

    @Published private(set) var entries: [Entry] = []
    /// Capturing works in every state. Only saving waits for the key.
    @Published private(set) var storage = Storage.opening
    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Place.folder, isDirectory: true)
    private let folder = History.folder
    private let queue = DispatchQueue(label: "pluck.history", qos: .utility)
    private var key: SymmetricKey?
    private var lastTry = Date.distantPast
    private var clock: Timer?

    private init() {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        open()
        clock = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { History.shared.trim() } }
        clock?.tolerance = 600
    }

    // MARK: Opening

    private func open() {
        lastTry = .now
        let folder = folder
        queue.async {
            let key = Vault.key(), (found, lost) = key.map { Self.read(folder, $0) } ?? ([], false)
            DispatchQueue.main.async { MainActor.assumeIsolated { self.opened(key, found, lost) } }
        }
    }

    private func opened(_ key: SymmetricKey?, _ found: [Entry], _ lost: Bool) {
        guard let key else { storage = .paused; return }
        self.key = key
        Exclusions.shared.unlock(key)
        // Captures made while it was opening come first.
        let known = Set(entries.map(\.id)), isNew = !entries.isEmpty
        entries += found.filter { !known.contains($0.id) }
        storage = .ready
        trim()
        if isNew { save() }
        if lost { ResultCard.shared.show(.note("Old history can’t be opened", "This Mac no longer has its key. New captures are saved.", symbol: "exclamationmark", Ink.red), near: nil) }
    }

    nonisolated private static func read(_ folder: URL, _ key: SymmetricKey) -> (entries: [Entry], lost: Bool) {
        let locked = folder.appendingPathComponent("history.pluck"), plain = folder.appendingPathComponent("history.json"), files = FileManager.default
        func setAside(_ file: URL) {
            try? files.moveItem(at: file, to: folder.appendingPathComponent("history-unreadable-\(Int(Date().timeIntervalSince1970)).\(file.pathExtension)"))
        }
        var entries: [Entry] = [], lost = false
        if let data = try? Data(contentsOf: locked) {
            if let opened = try? Vault.open(data, key), let saved = try? JSONDecoder().decode([Entry].self, from: opened) { entries = saved }
            else { setAside(locked); lost = true }
        }
        // Before history was locked it was a plain file. That goes only once the locked copy has been read back.
        if let data = try? Data(contentsOf: plain) {
            guard let old = try? JSONDecoder().decode([Entry].self, from: data) else { setAside(plain); return (entries, lost) }
            let known = Set(entries.map(\.id)), all = entries + old.filter { !known.contains($0.id) }
            if write(all, to: locked, key), let back = try? Vault.open(Data(contentsOf: locked), key), (try? JSONDecoder().decode([Entry].self, from: back)) == all { try? files.removeItem(at: plain) }
            entries = all
        }
        return (entries, lost)
    }

    @discardableResult
    nonisolated private static func write(_ entries: [Entry], to file: URL, _ key: SymmetricKey) -> Bool {
        guard let data = try? JSONEncoder().encode(entries), let locked = try? Vault.seal(data, key), (try? locked.write(to: file, options: .atomic)) != nil else { return false }
        try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        return true
    }

    /// Gives up on a key the keychain won't hand over, and on what it locked.
    func startOver() {
        let folder = folder
        queue.async {
            Vault.forget()
            try? FileManager.default.moveItem(at: folder.appendingPathComponent("history.pluck"), to: folder.appendingPathComponent("history-unreadable-\(Int(Date().timeIntervalSince1970)).pluck"))
            DispatchQueue.main.async { MainActor.assumeIsolated { self.storage = .opening; self.open() } }
        }
    }

    // MARK: Entries

    @discardableResult
    func add(_ text: String) -> Entry {
        let entry = Entry(text: text)
        guard Preferences.shared.historyLimit > 0 else { return entry }
        if storage == .paused, lastTry.timeIntervalSinceNow < -60 { open() }
        // The same capture twice in a row is one entry with a newer time.
        if entries.first?.text == text { entries.removeFirst() }
        entries.insert(entry, at: 0)
        trim()
        save()
        return entry
    }

    func update(_ id: UUID, text: String) {
        guard let i = entries.firstIndex(where: { $0.id == id }), entries[i].text != text else { return }
        entries[i].text = text
        save()
    }

    func remove(_ ids: Set<UUID>) { entries.removeAll { ids.contains($0.id) }; save() }
    func clear() { entries = []; save() }

    func trim() {
        let limit = Preferences.shared.historyLimit, days = Preferences.shared.historyDays, before = entries.count
        if days > 0 { let oldest = Date(timeIntervalSinceNow: -Double(days) * 86_400); entries.removeAll { $0.date < oldest } }
        if entries.count > limit { entries = Array(entries.prefix(limit)) }
        if entries.count != before { save() }
    }

    private func save() {
        // Without the key, what is on disk stays as it is.
        guard let key else { return }
        let snapshot = entries, file = folder.appendingPathComponent("history.pluck")
        queue.async { if snapshot.isEmpty { try? FileManager.default.removeItem(at: file) } else { Self.write(snapshot, to: file, key) } }
    }

    /// Lets the last write land before the app quits.
    func flush() { queue.sync {} }
}

struct HistoryView: View {
    @ObservedObject private var history = History.shared
    @ObservedObject private var preferences = Preferences.shared
    @ObservedObject var selection: HistorySelection
    @State private var search = ""
    @State private var justCopied = false

    private var found: [Entry] {
        search.isEmpty ? history.entries : history.entries.filter { $0.text.localizedCaseInsensitiveContains(search) }
    }
    private var current: Entry? { selection.ids.count == 1 ? history.entries.first { selection.ids.contains($0.id) } : nil }

    var body: some View {
        NavigationSplitView {
            List(selection: $selection.ids) {
                ForEach(found) { entry in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.preview.isEmpty ? "Empty" : entry.preview).lineLimit(2).foregroundStyle(entry.preview.isEmpty ? .secondary : .primary)
                        TimelineView(.periodic(from: entry.date, by: 60)) { now in
                            // Counted in minutes, so it is never out of date.
                            Group { if now.date.timeIntervalSince(entry.date) < 60 { Text("Just now") } else { Text(entry.date, format: .relative(presentation: .named)) } }
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 3)
                    .tag(entry.id)
                }
            }
            .contextMenu(forSelectionType: UUID.self) { ids in
                Button("Copy") { copy(ids) }
                Button("Delete", role: .destructive) { delete(ids) }
            } primaryAction: { copy($0) }
            .onDeleteCommand { delete(selection.ids) }
            .onCopyCommand { [NSItemProvider(object: text(of: selection.ids) as NSString)] }
            .searchable(text: $search, placement: .sidebar, prompt: "Search")
            .navigationSplitViewColumnWidth(min: 220, ideal: 260, max: 360)
            .overlay { empty }
        } detail: {
            if let current {
                EntryEditor(entry: current).id(current.id)
            } else {
                Text(selection.ids.count > 1 ? "\(selection.ids.count) captures selected" : "Select a capture to read or correct it.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // Always there, or the window would change shape whenever nothing is selected.
        .toolbar {
            ToolbarItem {
                Button("Delete", systemImage: "trash") { delete(selection.ids) }.help("Delete").disabled(selection.ids.isEmpty)
            }
            if let link = current?.link {
                ToolbarItem { Button("Open Link", systemImage: "safari") { NSWorkspace.shared.open(link) }.help("Open this link") }
            }
            ToolbarItem {
                Button(justCopied ? "Copied" : "Copy", systemImage: justCopied ? "checkmark" : "doc.on.doc") {
                    copy(selection.ids)
                    justCopied = true
                }
                .help("Copy all of the text").keyboardShortcut("c", modifiers: [.command, .shift]).disabled(selection.ids.isEmpty)
            }
        }
        .onChange(of: selection.ids) { justCopied = false }
        .onChange(of: current?.text) { justCopied = false }
        .task(id: justCopied) {
            guard justCopied else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { justCopied = false }
        }
        .frame(minWidth: 620, minHeight: 360)
        .onChange(of: found.map(\.id)) { _, ids in
            if !selection.ids.isEmpty, selection.ids.isDisjoint(with: ids) { selection.ids = [] }
        }
    }

    @ViewBuilder private var empty: some View {
        if history.entries.isEmpty {
            VStack(spacing: 6) {
                Text(preferences.historyLimit == 0 ? "History is off" : "Nothing captured yet").fontWeight(.medium)
                Text(preferences.historyLimit == 0 ? "Turn it on in Settings to keep your captures." : preferences.shortcuts[.capture].map { "Press \($0.symbols.joined()) and drag across some text." } ?? "Choose Capture Text from the menu bar.")
                    .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(24)
        } else if found.isEmpty {
            Text("No captures contain “\(search)”").foregroundStyle(.secondary).multilineTextAlignment(.center).padding(24)
        }
    }

    private func text(of ids: Set<UUID>) -> String { history.entries.filter { ids.contains($0.id) }.map(\.text).joined(separator: "\n") }
    private func copy(_ ids: Set<UUID>) { Clipboard.copy(text(of: ids)) }
    private func delete(_ ids: Set<UUID>) {
        let order = found.map(\.id), last = order.lastIndex { ids.contains($0) }
        history.remove(ids)
        // Select the neighbour, so several can be deleted in a row.
        let next = last.flatMap { i in order[(i + 1)...].first { !ids.contains($0) } ?? order[..<i].last { !ids.contains($0) } }
        selection.ids = next.map { [$0] } ?? []
    }
}

final class HistorySelection: ObservableObject { @Published var ids: Set<UUID> = [] }

enum Clipboard {
    static func copy(_ text: String) {
        guard !text.isEmpty else { return }
        Place.clipboard.clearContents()
        Place.clipboard.setString(text, forType: .string)
    }
}

private struct EntryEditor: View {
    let entry: Entry
    @State private var text: String

    /// Indented lines only line up in a fixed-width font.
    private var isCode: Bool { entry.text.contains("\n  ") }

    init(entry: Entry) { self.entry = entry; _text = State(initialValue: entry.text) }

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: isCode ? 13 : 14, design: isCode ? .monospaced : .default))
            .lineSpacing(3)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 8)  // In line with the title.
            .padding(.top, 8)
            .onChange(of: text) { _, new in
                History.shared.update(entry.id, text: new)
            }
    }
}
