import AppKit
import CryptoKit
import PluckCore
import SwiftUI

struct Entry: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var text: String
    var date = Date()
    /// Both are missing in what older versions saved.
    var pinned: Bool?, looks: [Look]?
    var isPinned: Bool { pinned == true }
    /// What it was made of, when that was more than words. Gone once the text is changed, which it no longer fits.
    var parts: [Part]?
    /// It has to stay out of clipboard managers, in whatever form it is copied. Never set on what History keeps, and known even when history is off.
    var isSecret: Bool?
    /// From what it can be copied in another form. Older captures had no parts, but tabs still tell a table.
    @MainActor var made: [Part] {
        if let parts { return parts }
        let rows = Tidy.isTable(text) ? text.split(separator: "\n").map { $0.components(separatedBy: "\t") } : []
        return !rows.isEmpty && Set(rows.map(\.count)).count == 1 ? [.table(rows)] : Setting.isCode(text) ? [.code(text, language: CodeLanguage.guess(text))] : [.text(text)]
    }

    /// main.rs, setup.py and ASP.NET are addresses too, as far as macOS is concerned. Nobody who captured one wants to go there. Endings that many
    /// sites use, such as .ai and .so, stay links.
    static func isFileName(_ s: String) -> Bool {
        let parts = s.lowercased().split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 2, !parts[0].isEmpty, !parts[0].contains("/") else { return false }
        if parts[1] == "net" { return ["asp", "vb", "ado", "ml"].contains(parts[0]) }
        return ["py", "md", "ts", "cs", "cc", "mm", "pm", "rs", "sh", "mk"].contains(parts[1]) && !["docs.rs", "crates.rs", "bun.sh", "esm.sh", "astral.sh", "charm.sh"].contains(s.lowercased())
    }

    /// The links and addresses in it, each once, for whoever wants to open one.
    var links: [URL] {
        guard text.contains(where: { $0 == "." }), let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return [] }
        var seen = Set<URL>()
        return detector.matches(in: text, range: NSRange(text.startIndex..., in: text)).filter { m in Range(m.range, in: text).map { !Self.isFileName(String(text[$0])) } ?? true }.compactMap(\.url).filter { ["http", "https", "mailto"].contains($0.scheme) && seen.insert($0).inserted }
    }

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
              let url = match.url, ["http", "https", "mailto"].contains(url.scheme), !Self.isFileName(t) else { return nil }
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
        if lost { ResultCard.shared.show(.note("Old history can’t be opened", "This Mac no longer has its key. New captures are saved.", .failure, Ink.red), near: nil) }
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
    func add(_ text: String, parts: [Part]? = nil) -> Entry {
        let entry = Entry(text: text, parts: parts)
        guard Preferences.shared.historyLimit > 0 else { return entry }
        if storage == .paused, lastTry.timeIntervalSinceNow < -60 { open() }
        // The same capture twice in a row is one entry with a newer time.
        if var same = entries.first, same.text == text {
            (same.date, same.parts) = (entry.date, parts)
            entries[0] = same
            save()
            return same
        }
        entries.insert(entry, at: 0)
        trim()
        save()
        return entry
    }

    func update(_ id: UUID, text: String, looks: [Look]? = nil) {
        guard let i = entries.firstIndex(where: { $0.id == id }), entries[i].text != text || entries[i].looks != looks else { return }
        if entries[i].text != text { entries[i].parts = nil }
        entries[i].text = text
        entries[i].looks = looks
        saveSoon()
    }

    /// Another language for its code.
    func correct(_ id: UUID, _ parts: [Part]) {
        guard let i = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[i].parts = parts
        save()
    }

    func pin(_ ids: Set<UUID>, _ on: Bool) {
        for i in entries.indices where ids.contains(entries[i].id) { entries[i].pinned = on ? true : nil }
        save()
        if !on { trim() }
    }

    /// Gives back what it took and from where, for whoever wants to undo it.
    @discardableResult
    func remove(_ ids: Set<UUID>) -> [(place: Int, entry: Entry)] {
        let gone = entries.enumerated().filter { ids.contains($0.element.id) }.map { (place: $0.offset, entry: $0.element) }
        entries.removeAll { ids.contains($0.id) }
        save()
        return gone
    }
    func restore(_ gone: [(place: Int, entry: Entry)]) {
        for (place, entry) in gone where !entries.contains(where: { $0.id == entry.id }) { entries.insert(entry, at: min(place, entries.count)) }
        save()
    }

    func clear(pinnedToo: Bool = false) { entries = pinnedToo ? [] : entries.filter(\.isPinned); save() }

    /// Pinned captures are never removed by a limit, and don't count for it.
    func trim() {
        let limit = Preferences.shared.historyLimit, days = Preferences.shared.historyDays, before = entries.count
        if days > 0 { let oldest = Date(timeIntervalSinceNow: -Double(days) * 86_400); entries.removeAll { !$0.isPinned && $0.date < oldest } }
        var left = limit
        if entries.count > limit { entries.removeAll { e in if e.isPinned { return false }; left -= 1; return left < 0 } }
        if entries.count != before { save() }
    }

    /// Asks first. The same question in History and in Settings.
    func askToClear(in window: NSWindow?, then done: @escaping () -> Void = {}) {
        let pins = entries.filter(\.isPinned).count, hasBoth = pins > 0 && pins < entries.count, alert = NSAlert(), box = NSButton(checkboxWithTitle: "Clear pinned captures too", target: nil, action: nil)
        alert.messageText = "Clear all saved captures?"
        alert.informativeText = "This can’t be undone." + (hasBoth ? " Pinned captures stay." : "")
        if hasBoth { box.sizeToFit(); alert.accessoryView = box }
        alert.addRemoval("Clear History")
        alert.addButton(withTitle: "Cancel")
        let answer: (NSApplication.ModalResponse) -> Void = { [self] in
            guard $0 == .alertFirstButtonReturn else { return }
            clear(pinnedToo: !hasBoth || box.state == .on)
            done()
        }
        if let window { alert.beginSheetModal(for: window, completionHandler: answer) } else { answer(alert.runModal()) }
    }

    /// While someone types, one write after a short rest is enough.
    private var waiting: DispatchWorkItem?
    private func saveSoon() {
        waiting?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { self.save() } }
        waiting = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    private func save() {
        waiting?.cancel()
        waiting = nil
        // Without the key, what is on disk stays as it is.
        guard let key else { return }
        let snapshot = entries, file = folder.appendingPathComponent("history.pluck")
        queue.async { if snapshot.isEmpty { try? FileManager.default.removeItem(at: file) } else { Self.write(snapshot, to: file, key) } }
    }

    /// Lets the last write land before the app quits.
    func flush() { if waiting != nil { save() }; queue.sync {} }
}

enum Clipboard {
    static func copy(_ text: String) {
        guard !text.isEmpty else { return }
        Place.clipboard.clearContents()
        Place.clipboard.setString(text, forType: .string)
    }

    /// Several are joined with a new line. A formatted version goes along only when there is formatting.
    @MainActor static func copy(_ entries: [Entry]) {
        let text = entries.map(\.text).joined(separator: "\n")
        guard !text.isEmpty else { return }
        var looks: [Look] = [], at = 0
        for e in entries {
            looks += (e.looks ?? []).map { Look(kind: $0.kind, at: $0.at + at, count: $0.count, to: $0.to) }
            at += (e.text as NSString).length + 1
        }
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        if !looks.isEmpty {
            let rich = Setting.formatted(text, looks)
            if let rtf = rich.rtf { item.setData(rtf, forType: .rtf) }
            item.setString(rich.html, forType: .html)
        }
        Place.clipboard.clearContents()
        Place.clipboard.writeObjects([item])
    }
}
