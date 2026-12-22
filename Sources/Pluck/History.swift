import AppKit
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
    @Published private(set) var entries: [Entry] = []
    private let file: URL
    private let queue = DispatchQueue(label: "pluck.history", qos: .utility)

    private init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Place.folder, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        file = folder.appendingPathComponent("history.json")
        if let data = try? Data(contentsOf: file) {
            if let saved = try? JSONDecoder().decode([Entry].self, from: data) { entries = saved }
            else { try? FileManager.default.moveItem(at: file, to: folder.appendingPathComponent("history-unreadable-\(Int(Date().timeIntervalSince1970)).json")) }
        }
        trim()
    }

    @discardableResult
    func add(_ text: String) -> Entry {
        let entry = Entry(text: text)
        guard Preferences.shared.historyLimit > 0 else { return entry }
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
        let limit = Preferences.shared.historyLimit
        if entries.count > limit { entries = Array(entries.prefix(limit)); save() }
    }

    private func save() {
        let snapshot = entries, file = file
        queue.async {
            if snapshot.isEmpty { try? FileManager.default.removeItem(at: file); return }
            guard let data = try? JSONEncoder().encode(snapshot) else { return }
            try? data.write(to: file, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        }
    }

    /// Lets the last write land before the app quits.
    func flush() { queue.sync {} }
}

struct HistoryView: View {
    @ObservedObject private var history = History.shared
    @ObservedObject private var preferences = Preferences.shared
    @ObservedObject var selection: HistorySelection
    @State private var search = ""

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
                        TimelineView(.everyMinute) { _ in Text(entry.date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary) }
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
    @State private var justCopied = false

    /// Indented lines only line up in a fixed-width font.
    private var isCode: Bool { entry.text.contains("\n  ") }

    init(entry: Entry) { self.entry = entry; _text = State(initialValue: entry.text) }

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: isCode ? 13 : 14, design: isCode ? .monospaced : .default))
            .lineSpacing(3)
            .scrollContentBackground(.hidden)
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .onChange(of: text) { _, new in
                justCopied = false
                History.shared.update(entry.id, text: new)
            }
            .toolbar {
                ToolbarItemGroup {
                    if let link = Entry(text: text).link { Button("Open Link", systemImage: "safari") { NSWorkspace.shared.open(link) } }
                    Button(justCopied ? "Copied" : "Copy", systemImage: justCopied ? "checkmark" : "doc.on.doc") {
                        Clipboard.copy(text)
                        justCopied = true
                    }
                    .help("Copy all of this text")
                    .keyboardShortcut("c", modifiers: [.command, .shift])
                }
            }
            .task(id: justCopied) {
                guard justCopied else { return }
                try? await Task.sleep(for: .seconds(1.6))
                if !Task.isCancelled { justCopied = false }
            }
    }
}
