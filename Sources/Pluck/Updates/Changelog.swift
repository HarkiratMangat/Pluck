import SwiftUI

/// One line of the changelog, such as "Fixed: Button hints no longer cover open menus."
struct Change: Equatable {
    /// In the order they stand in. Each has an icon and an ink of its own: see Kinds of change in docs/design.md.
    enum Kind: String, CaseIterable {
        case new = "New", improved = "Improved", optimized = "Optimized", security = "Security", fixed = "Fixed", upkeep = "Upkeep"
        var icon: Icon { switch self { case .new: .fresh; case .improved: .better; case .optimized: .faster; case .fixed: .fixed; case .security: .safe; case .upkeep: .upkeep } }
        var ink: NSColor { switch self { case .new: Ink.cyan; case .improved: Ink.orange; case .optimized: Ink.yellow; case .fixed: Ink.green; case .security: Ink.violet; case .upkeep: Ink.grey } }
    }
    /// Older notes on GitHub don't say.
    var kind: Kind?
    var text: String

    init(_ line: String) {
        // "Security fix:" is a security line that also says a hole was closed: see `Updater.closesHole`.
        let parts = line.split(separator: ":", maxSplits: 1), name = parts.first.map(String.init) ?? ""
        // Upkeep was called housekeeping until 1.6.0.
        kind = parts.count == 2 ? Kind(rawValue: ["Security fix": "Security", "Housekeeping": "Upkeep"][name] ?? name) : nil
        text = kind == nil ? line : parts[1].trimmingCharacters(in: .whitespaces)
    }

    /// Kind by kind, and otherwise as they were written. Those without a kind come last.
    static func sorted(_ changes: [Change]) -> [Change] { (Kind.allCases + [nil]).flatMap { kind in changes.filter { $0.kind == kind } } }

    /// The same, with every kind said once.
    static func grouped(_ changes: [Change]) -> [(kind: Kind?, changes: [Change])] {
        (Kind.allCases + [nil]).map { kind in (kind, changes.filter { $0.kind == kind }) }.filter { !$0.1.isEmpty }
    }

    /// Bold and code as they are written on GitHub. A link in it would lead who knows where, so it is only words.
    var styled: AttributedString {
        var s = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        s.link = nil
        return s
    }
}

/// What a version changed.
struct Edition: Equatable, Identifiable {
    var version: String, changes: [Change] = []
    /// When it came out, in UTC: "2026-12-30".
    var day = ""
    /// Some were finished and only came out as part of the next one. There is no going back to those.
    var isReleased = true
    var id: String { version }

    /// The changelog that Pluck carries, so that it can show it without going online.
    static let own: [Edition] = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return read(text)
    }()

    /// "Dec 30, 2026"
    var date: String? { (try? Date(day, strategy: Self.written)).map { $0.formatted(Self.shown) } }
    private static let written = Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day()
    private static let shown = Date.VerbatimFormatStyle(format: "\(month: .abbreviated) \(day: .defaultDigits), \(year: .defaultDigits)", locale: Locale(identifier: "en_US"), timeZone: .gmt, calendar: Calendar(identifier: .gregorian))

    /// A version begins with a line like "## 1.6.0 (2026-12-30)" or "## 1.4.2 (2026-12-30, not released)".
    static func read(_ text: String) -> [Edition] {
        var all: [Edition] = []
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("## ") {
                let parts = line.dropFirst(3).split(separator: " ", maxSplits: 1).map(String.init), about = parts.count == 2 ? parts[1] : ""
                all.append(Edition(version: parts.first ?? "", day: String(about.dropFirst().prefix(10)), isReleased: !about.contains("not released")))
            }
            else if all.isEmpty { continue }
            else if line.hasPrefix("- ") { all[all.count - 1].changes.append(Change(String(line.dropFirst(2)))) }
        }
        #if !DEBUG
        // "Next" is what isn't out yet. Only the test build has it.
        all.removeAll { $0.version.first?.isNumber != true }
        #endif
        for i in all.indices { all[i].changes = Change.sorted(all[i].changes) }
        return all
    }
}
