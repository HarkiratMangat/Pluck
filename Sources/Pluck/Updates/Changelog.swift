import SwiftUI

/// One line of the changelog, such as "Fixed: Button hints no longer cover open menus."
struct Change: Equatable {
    /// In the order they stand in. Each has an icon and an ink of its own: see Kinds of change in docs/design.md.
    enum Kind: String, CaseIterable {
        case new = "New", improved = "Improved", optimized = "Optimized", security = "Security", fixed = "Fixed", housekeeping = "Housekeeping"
        var icon: Icon { switch self { case .new: .fresh; case .improved: .better; case .optimized: .faster; case .fixed: .fixed; case .security: .safe; case .housekeeping: .upkeep } }
        var ink: NSColor { switch self { case .new: Ink.cyan; case .improved: Ink.orange; case .optimized: Ink.yellow; case .fixed: Ink.green; case .security: Ink.violet; case .housekeeping: Ink.grey } }
    }
    /// Older notes on GitHub don't say.
    var kind: Kind?
    var text: String

    init(_ line: String) {
        // "Security fix:" is a security line that also says a hole was closed: see `Updater.closesHole`.
        let parts = line.split(separator: ":", maxSplits: 1), name = parts.first.map(String.init) ?? ""
        kind = parts.count == 2 ? Kind(rawValue: name == "Security fix" ? "Security" : name) : nil
        text = kind == nil ? line : parts[1].trimmingCharacters(in: .whitespaces)
    }

    /// Kind by kind, and otherwise as they were written. Those without a kind come last.
    static func sorted(_ changes: [Change]) -> [Change] { (Kind.allCases + [nil]).flatMap { kind in changes.filter { $0.kind == kind } } }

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
    /// In place of changes, or about all of them.
    var remark = ""
    var id: String { version }

    /// The changelog that Pluck carries, so that it can show it without going online.
    static let own: [Edition] = {
        guard let url = Bundle.main.url(forResource: "CHANGELOG", withExtension: "md"), let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return read(text)
    }()

    static func read(_ text: String) -> [Edition] {
        var all: [Edition] = []
        for line in text.split(whereSeparator: \.isNewline).map(String.init) {
            if line.hasPrefix("## ") { all.append(Edition(version: String(line.dropFirst(3)))) }
            else if all.isEmpty { continue }
            else if line.hasPrefix("- ") { all[all.count - 1].changes.append(Change(String(line.dropFirst(2)))) }
            else { all[all.count - 1].remark = line }
        }
        #if !DEBUG
        // "Next" is what isn't out yet. Only the test build has it.
        all.removeAll { $0.version.first?.isNumber != true }
        #endif
        for i in all.indices { all[i].changes = Change.sorted(all[i].changes) }
        return all
    }
}
