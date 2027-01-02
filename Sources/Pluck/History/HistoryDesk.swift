import AppKit
import Carbon.HIToolbox
import PluckCore
import SwiftUI

/// What is selected in History and what is being done with it. The window comes and goes, this stays.
@MainActor
final class HistoryDesk: ObservableObject {
    @Published var ids: Set<UUID> = [] { didSet { if ids != oldValue { hasCopied = false; stage?.showText() } } }
    @Published var search = "" { didSet { if search != oldValue { refresh() } } }
    /// Several are being picked, each with a round box.
    @Published var isPicking = false
    /// The one that is swiped aside, and how far.
    @Published var aside: UUID?
    @Published var pull: CGFloat = 0
    /// Shows a tick where something was just copied.
    @Published var taken: UUID?
    @Published var hasCopied = false
    @Published var note: Note?
    /// What is on where the cursor is.
    @Published var on: Set<Look.Kind> = []
    /// The list has the keyboard.
    @Published var wantsKeys = 0
    @Published var wantsSearch = 0
    @Published private(set) var groups: [Group] = []
    /// In the capture that is shown.
    @Published var links: [URL] = []

    struct Group: Identifiable, Equatable { var title: String, entries: [Entry]; var id: String { title } }
    struct Note: Equatable { var says: String, canUndo: Bool, id = UUID() }

    weak var stage: HistoryStage?
    private let history = History.shared
    private var lastPicked: UUID?
    private var gone: (entries: [(place: Int, entry: Entry)], ids: Set<UUID>)?
    private var watching: Any?

    init() { watching = history.$entries.sink { [weak self] new in MainActor.assumeIsolated { self?.refresh(new) } } }

    // MARK: The list

    private func refresh(_ all: [Entry]? = nil) {
        let all = all ?? history.entries, found = search.isEmpty ? all : all.filter { Self.place(of: search, in: $0.text) != nil }
        let new = Self.grouped(found, now: Date()), wasEmpty = groups.isEmpty
        if new != groups { groups = new }
        let known = Set(found.map(\.id)), left = ids.intersection(known)
        if left != ids { ids = left }
        if all.isEmpty { isPicking = false }
        // Opened before the history was: the newest is chosen once it is there.
        if wasEmpty, search.isEmpty, ids.isEmpty, let first = new.first?.entries.first { DispatchQueue.main.async { if self.ids.isEmpty, !self.isPicking { self.only(first.id) } } }
    }

    /// Where the words are, whatever stands between them: a space or the end of a line. Capitals and accents make no difference.
    static func place(of search: String, in text: String) -> NSRange? {
        let words = search.split(whereSeparator: \.isWhitespace).map(String.init), loose: NSString.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], all = text as NSString
        guard let first = words.first else { return nil }
        var from = 0
        while from < all.length {
            let start = all.range(of: first, options: loose, range: NSRange(location: from, length: all.length - from))
            guard start.location != NSNotFound else { return nil }
            var end = NSMaxRange(start), isHere = true
            for word in words.dropFirst() {
                let gap = end
                while end < all.length, let u = UnicodeScalar(all.character(at: end)), CharacterSet.whitespacesAndNewlines.contains(u) { end += 1 }
                let next = all.range(of: word, options: [loose, .anchored], range: NSRange(location: end, length: all.length - end))
                guard end > gap, next.location != NSNotFound else { isHere = false; break }
                end = NSMaxRange(next)
            }
            if isHere { return NSRange(location: start.location, length: end - start.location) }
            from = start.location + max(1, start.length)
        }
        return nil
    }

    static func grouped(_ all: [Entry], now: Date) -> [Group] {
        let days = Calendar.current, today = days.startOfDay(for: now)
        var out: [Group] = []
        for e in all.filter(\.isPinned) + all.filter({ !$0.isPinned }) {
            let age = days.dateComponents([.day], from: days.startOfDay(for: e.date), to: today).day ?? 0
            let title = e.isPinned ? "Pinned" : age <= 0 ? "Today" : age == 1 ? "Yesterday" : age < 8 ? "Last 7 days" : age < 31 ? "Last 30 days" : e.date.formatted(.dateTime.month(.wide).year())
            if let i = out.lastIndex(where: { $0.title == title }) { out[i].entries.append(e) } else { out.append(Group(title: title, entries: [e])) }
        }
        return out
    }

    var order: [UUID] { groups.flatMap { $0.entries.map(\.id) } }
    var chosen: [Entry] { groups.flatMap(\.entries).filter { ids.contains($0.id) } }
    var current: Entry? { ids.count == 1 ? history.entries.first { ids.contains($0.id) } : nil }
    var allPinned: Bool { !ids.isEmpty && chosen.allSatisfy(\.isPinned) }
    var isMany: Bool { isPicking || ids.count > 1 }

    func only(_ id: UUID?) { ids = id.map { [$0] } ?? []; if let id { lastPicked = id } }

    func click(_ id: UUID, _ keys: NSEvent.ModifierFlags) {
        if aside != nil { return settle(nil) }
        wantsKeys += 1
        let all = order
        if keys.contains(.shift), let from = lastPicked.flatMap(all.firstIndex), let to = all.firstIndex(of: id) { ids = Set(all[min(from, to)...max(from, to)]) }
        else if keys.contains(.command) || isPicking { if ids.contains(id) { ids.remove(id) } else { ids.insert(id) }; lastPicked = id }
        else { only(id) }
    }
    /// The arrow keys. With Shift the selection grows.
    func step(_ by: Int, grows: Bool) {
        let all = order
        guard !all.isEmpty else { return }
        let at = lastPicked.flatMap(all.firstIndex) ?? (by > 0 ? -1 : all.count), next = all[min(max(0, at + by), all.count - 1)]
        if grows { ids.insert(next); lastPicked = next } else { only(next) }
    }
    var cursor: UUID? { lastPicked }
    func pickAll() { let all = Set(order); ids = ids == all ? [] : all; if ids.isEmpty { isPicking = true } }
    func togglePicking() { isPicking.toggle(); settle(nil); if !isPicking, ids.count != 1 { only(order.first) } }

    // MARK: Swiping

    static let wide: CGFloat = 126
    func settle(_ id: UUID?) {
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : .timingCurve(0.23, 1, 0.32, 1, duration: 0.2)) { pull = id == nil ? 0 : Self.wide; if id != nil { aside = id } }
        if id == nil { aside = nil }
    }
    func drag(_ id: UUID, to x: CGFloat) { if aside != id { aside = id }; pull = min(Self.wide + 14, max(0, x)) }
    func let_go(_ id: UUID) { settle(pull > Self.wide * 0.45 ? id : nil) }

    // MARK: Doing things

    func copy(_ which: Set<UUID>, saysSo: Bool = false) {
        let entries = groups.flatMap(\.entries).filter { which.contains($0.id) }
        guard !entries.isEmpty else { return }
        Clipboard.copy(entries)
        if which == ids { tick() }
        if saysSo { say(entries.count == 1 ? "Copied" : "\(entries.count) captures copied") }
    }
    /// From the icon of a capture, which doesn't select it.
    func take(_ id: UUID) {
        copy([id])
        taken = id
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if self.taken == id { self.taken = nil } }
    }
    private var ticks = 0
    private func tick() {
        hasCopied = true
        ticks += 1
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [ticks] in if ticks == self.ticks { self.hasCopied = false } }
    }
    /// What is selected, in every form that fits. Several captures are one after the other.
    var forms: CopyAs {
        let all = chosen, one = all.count == 1 ? all[0] : nil
        // Words that someone has formatted are more than their parts tell.
        return CopyAs(parts: all.flatMap(\.made), text: all.map(\.text).joined(separator: "\n"), markdown: all.contains { $0.looks != nil } ? all.map { Setting.markdown($0.text, $0.looks ?? []) }.joined(separator: "\n") : nil, name: one?.link == nil ? nil : "Link", corrected: one.map { e in { [weak self] new in History.shared.correct(e.id, new); self?.say("\(new.language ?? "Code") from now on") } }) { [weak self] said, _ in self?.tick(); self?.say(said) }
    }
    func linkMenu(_ links: [URL]) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        for l in links.prefix(20) {
            let words = l.absoluteString.replacingOccurrences(of: #"^(https?://(www\.)?|mailto:)"#, with: "", options: .regularExpression)
            m.addItem(row(words.count > 48 ? words.prefix(47) + "…" : words, l.scheme == "mailto" ? .email : .link) { NSWorkspace.shared.open(l) })
        }
        return m
    }
    func copyAs(_ make: (Entry) -> String, _ said: String) {
        guard !chosen.isEmpty else { return }
        Clipboard.copy(chosen.map(make).joined(separator: "\n"))
        tick()
        say(said)
    }

    func pin(_ which: Set<UUID>) {
        let entries = history.entries.filter { which.contains($0.id) }
        guard !entries.isEmpty else { return }
        settle(nil)
        history.pin(which, !entries.allSatisfy(\.isPinned))
    }

    func delete(_ which: Set<UUID>) {
        guard !which.isEmpty else { return }
        let all = order, last = all.lastIndex { which.contains($0) }, was = ids
        settle(nil)
        // Select the neighbour, so several can be deleted in a row.
        let next = last.flatMap { i in all[(i + 1)...].first { !which.contains($0) } ?? all[..<i].last { !which.contains($0) } }
        let took = history.remove(which)
        if !was.isDisjoint(with: which) { only(isPicking ? nil : next) }
        gone = (took, was)
        say(took.count == 1 ? "Deleted" : "\(took.count) captures deleted", canUndo: true)
    }
    func undoDelete() {
        guard let gone else { return }
        history.restore(gone.entries)
        ids = gone.ids
        self.gone = nil
        note = nil
    }
    var canUndoDelete: Bool { gone != nil && note?.canUndo == true }

    func say(_ words: String, canUndo: Bool = false) {
        let new = Note(says: words, canUndo: canUndo)
        note = new
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: words, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        DispatchQueue.main.asyncAfter(deadline: .now() + (canUndo ? 6 : 2.4)) { if self.note == new { self.note = nil; if canUndo { self.gone = nil } } }
    }

    func clear() { history.askToClear(in: stage?.window) { self.isPicking = false; self.only(self.order.first) } }

    // MARK: Tools

    enum Tool { case look(Look.Kind), link, plain, sentence, title, upper, lower, bullets, numbers, indent, outdent, join, blank, spaces, quotes, cleanUp, writingTools }
    func use(_ tool: Tool) {
        guard let text = stage?.text, current != nil else { return }
        switch tool {
        case .look(let kind): text.toggle(kind)
        case .link: stage?.askForLink()
        case .plain: text.clearFormatting()
        case .sentence: text.change("Sentence Case", Tidy.sentences)
        case .title: text.change("Title Case", Tidy.titles)
        case .upper: text.change("Upper Case") { $0.uppercased() }
        case .lower: text.change("Lower Case") { $0.lowercased() }
        case .bullets: text.change("Bulleted List", wholeLines: true) { Tidy.listed($0, numbers: false) }
        case .numbers: text.change("Numbered List", wholeLines: true) { Tidy.listed($0, numbers: true) }
        case .indent: text.change("Indent", wholeLines: true) { Tidy.indented($0, out: false) }
        case .outdent: text.change("Outdent", wholeLines: true) { Tidy.indented($0, out: true) }
        case .join: if !Setting.isCode(text.string) { text.change("Join Lines", Tidy.joined) }
        case .blank: text.change("Remove Blank Lines", Tidy.withoutBlankLines)
        case .spaces: text.change("Remove Extra Spaces", Tidy.withoutExtraSpaces)
        case .quotes: text.change("Plain Quotes and Dashes", Tidy.plainQuotes)
        case .cleanUp: let isCode = Setting.isCode(text.string); text.change("Clean Up") { Preferences.shared.tidying.apply(to: $0, isCode: isCode) }
        case .writingTools: text.openWritingTools()
        }
    }

    // MARK: Menus

    enum Menu { case more, lists, tidy, copy }
    private func row(_ title: String, _ icon: Icon, _ key: String = "", _ keys: NSEvent.ModifierFlags = .command, isOn: Bool = true, _ act: @escaping () -> Void) -> NSMenuItem {
        let item = Row(title: title, action: #selector(Row.go), keyEquivalent: key)
        (item.act, item.target, item.keyEquivalentModifierMask, item.isEnabled) = (act, item, keys, isOn)
        let image = icon.image(.regular, NSColor.black.withAlphaComponent(0.85), canvas: NSSize(width: 26, height: 18))
        image.isTemplate = true
        item.image = image
        return item
    }
    private final class Row: NSMenuItem { var act: () -> Void = {}; @objc func go() { act() } }

    func menu(_ which: Menu) -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        func add(_ title: String, _ icon: Icon, _ tool: Tool, _ key: String = "", _ keys: NSEvent.ModifierFlags = .command) { m.addItem(row(title, icon, key, keys) { [weak self] in self?.use(tool) }) }
        switch which {
        case .more:
            add("Strikethrough", .strikethrough, .look(.strike), "x", [.command, .shift])
            add("Highlight", .highlight, .look(.highlight), "h", [.command, .shift])
            add("Link…", .link, .link, "k")
            m.addItem(.separator())
            add("Sentence case", .sentenceCase, .sentence)
            add("Title Case", .titleCase, .title)
            add("UPPER CASE", .upperCase, .upper)
            add("lower case", .lowerCase, .lower)
            m.addItem(.separator())
            add("Clear Formatting", .clearFormat, .plain)
        case .lists:
            add("Bulleted List", .bullets, .bullets, "7", [.command, .shift])
            add("Numbered List", .numbers, .numbers, "9", [.command, .shift])
            m.addItem(.separator())
            add("Indent", .indent, .indent, "]")
            add("Outdent", .outdent, .outdent, "[")
        case .tidy:
            add("Join Lines", .joinLines, .join)
            add("Remove Blank Lines", .blankLines, .blank)
            add("Remove Extra Spaces", .extraSpaces, .spaces)
            add("Use Plain Quotes and Dashes", .quotes, .quotes)
            m.addItem(.separator())
            add("Apply My Clean Up Settings", .cleanUp, .cleanUp)
        case .copy:
            forms.add(to: m)
            // The first is the text as it is, which has a shortcut here.
            if let first = m.items.first(where: { $0.title == "Plain Text" || $0.title == "Code" }), forms.parts.kind != .formula { (first.keyEquivalent, first.keyEquivalentModifierMask) = ("c", [.command, .shift, .option]) }
            m.addItem(.separator())
            m.addItem(row("Share…", .share) { [weak self] in self?.stage?.share() })
        }
        return m
    }
    func copyPlain() { copyAs(\.text, "Copied without formatting") }

    /// The same for one capture as for all that are selected.
    func rowMenu(_ id: UUID) -> NSMenu {
        settle(nil)
        if !ids.contains(id) { if isPicking { ids.insert(id) } else { only(id) } }
        let m = NSMenu(), n = ids.count, of = n > 1 ? " \(n) Captures" : ""
        m.autoenablesItems = false
        if !isPicking { m.addItem(row("Select", .select) { [weak self] in self?.isPicking = true }); m.addItem(.separator()) }
        m.addItem(row("Copy" + of, .copy, "c", [.command, .shift]) { [weak self] in guard let self else { return }; copy(ids, saysSo: true) })
        m.addItem(row((allPinned ? "Unpin" : "Pin") + of, allPinned ? .pinned : .pin) { [weak self] in guard let self else { return }; pin(ids) })
        m.addItem(.separator())
        m.addItem(row("Delete" + of, .delete, "\u{8}", []) { [weak self] in guard let self else { return }; delete(ids) })
        return m
    }

    /// The keys of everything above, wherever the cursor is.
    func answers(_ e: NSEvent) -> Bool {
        let keys = e.modifierFlags.intersection([.command, .shift, .option, .control]), key = e.charactersIgnoringModifiers?.lowercased() ?? ""
        let hasText = current != nil && !(stage?.isAsking ?? false)
        switch (keys, key, Int(e.keyCode)) {
        case ([.command, .control], "s", _): stage?.toggleSidebar()
        case (.command, "f", _): stage?.find()
        case ([.command, .shift], "c", _): copy(ids)
        case ([.command, .shift, .option], _, kVK_ANSI_C): copyPlain()
        case (.command, "z", _) where canUndoDelete && !(stage?.canUndoText ?? false): undoDelete()
        case (.command, "b", _) where hasText: use(.look(.bold))
        case (.command, "i", _) where hasText: use(.look(.italic))
        case (.command, "u", _) where hasText: use(.look(.underline))
        case ([.command, .shift], "x", _) where hasText: use(.look(.strike))
        case ([.command, .shift], "h", _) where hasText: use(.look(.highlight))
        case (.command, "k", _) where hasText: use(.link)
        case ([.command, .shift], _, kVK_ANSI_7) where hasText: use(.bullets)
        case ([.command, .shift], _, kVK_ANSI_9) where hasText: use(.numbers)
        case (.command, "]", _) where hasText: use(.indent)
        case (.command, "[", _) where hasText: use(.outdent)
        default: return false
        }
        return true
    }
}
