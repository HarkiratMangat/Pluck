import AppKit
import PluckCore
import UniformTypeIdentifiers

/// Everything in Settings as one readable file, for setting up another Mac. Captures and keys are never in it.
@MainActor
enum SettingsFile {
    static let kind = UTType(exportedAs: "app.pluck.settings", conformingTo: .json)
    private static let format = 1

    /// One difference between the file and this Mac, said in words, and how to make it.
    struct Change { var line: String, apply: () -> Void }
    struct Contents {
        /// It would show or change what is on the list of phrases.
        var hasPhrases = false
        var changes: [Change] = [], lists: [Change] = [], added: [Change] = [], startsAtLogin: Bool?, area: CGRect?
        /// Every find and replace rule in the file, to be read before saying yes.
        var rules: [String] = []
    }
    enum Problem: LocalizedError {
        case unreadable, newer
        var errorDescription: String? { self == .newer ? "It was made by a newer version of Pluck. Update Pluck on this Mac first." : "It is damaged, or not a Pluck settings file. Nothing was changed." }
    }

    private static let switches: [(key: String, name: String, path: ReferenceWritableKeyPath<Preferences, Bool>)] = [
        ("keepLineBreaks", "Keep line breaks", \.keepLineBreaks), ("keepIndentation", "Keep indentation in code", \.keepIndentation),
        ("readsCodes", "Read QR codes", \.readsCodes), ("usesExtraReader", "Better handwriting", \.usesExtraReader), ("usesExactText", "Use exact text from apps", \.usesExactText),
        ("showsResult", "Show a notification", \.showsResult), ("blocksInternet", "Off the grid", \.blocksInternet), ("checksWeekly", "Check for updates once a week", \.checksWeekly),
        ("freezesScreen", "Freeze the screen while selecting", \.freezesScreen), ("showsMenuIcon", "Show menu bar icon", \.showsMenuIcon), ("clicksToCapture", "Click the icon to capture text", \.clicksToCapture),
        ("skipsSecrets", "Skip passwords and keys", \.skipsSecrets), ("skipsCards", "Skip card numbers", \.skipsCards),
        ("skipsCodes", "Skip one-time codes", \.skipsCodes), ("hidesUnsaved", "Hide unsaved captures from clipboard managers", \.hidesUnsaved),
    ]
    private static let numbers: [(key: String, name: String, allowed: [Int], path: ReferenceWritableKeyPath<Preferences, Int>)] = [
        ("historyLimit", "Keep in history", [0, 10, 50, 200], \.historyLimit), ("historyDays", "Delete captures after days", [0, 1, 7, 30], \.historyDays),
    ]

    // MARK: Writing

    static func make() throws -> Data {
        let p = Preferences.shared, e = Exclusions.shared
        var s: [String: Any] = ["joiner": p.joiner.rawValue, "model": p.model.rawValue, "language": p.language.stored, "languageName": p.tongue ?? "", "tables": p.tables.rawValue, "sound": p.sound.rawValue, "stay": p.stay.rawValue, "backdrop": p.backdrop.rawValue, "playsSound": p.sound != .none, "tabsBetweenColumns": p.tables == .tabs,
                                "replacements": p.replacements.map { [$0.find, $0.with] }, "startsAtLogin": LoginItem.isOn,
                                "shortcuts": Dictionary(uniqueKeysWithValues: Action.allCases.map { ($0.rawValue, p.shortcuts[$0]?.stored ?? "") }),
                                "appRule": e.appRule.rawValue, "phraseRule": e.phraseRule.rawValue]
        for x in switches { s[x.key] = p[keyPath: x.path] }
        for x in numbers { s[x.key] = p[keyPath: x.path] }
        for x in Polish.switches { s[x.key] = p.polish[keyPath: x.path] }
        for r in Exclusions.Rule.allCases { s["apps.\(r.rawValue)"] = e.apps[r] ?? []; s["phrases.\(r.rawValue)"] = e.phrases[r] ?? [] }
        if let last = p.lastArea { s["lastArea"] = [last.rect.minX, last.rect.minY, last.rect.width, last.rect.height].map(Double.init) }
        return try JSONSerialization.data(withJSONObject: ["pluckSettings": format, "version": Updater.version, "settings": s], options: [.prettyPrinted, .sortedKeys])
    }

    // MARK: Reading

    /// Checks everything before anything is changed. Settings this version does not know are left out.
    static func read(_ data: Data) throws -> Contents {
        guard data.count < 2_000_000, let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any], let number = top["pluckSettings"] as? Int, let s = top["settings"] as? [String: Any] else { throw Problem.unreadable }
        guard number <= format else { throw Problem.newer }
        let p = Preferences.shared, e = Exclusions.shared
        var c = Contents()
        func onOff(_ b: Bool) -> String { b ? "on" : "off" }

        for x in switches { if let v = s[x.key] as? Bool, v != p[keyPath: x.path] { c.changes.append(Change(line: "\(x.name): \(onOff(v))") { p[keyPath: x.path] = v }) } }
        for x in numbers { if let v = s[x.key] as? Int, x.allowed.contains(v), v != p[keyPath: x.path] {
            c.changes.append(Change(line: "\(x.name): \(v == 0 ? (x.key == "historyLimit" ? "nothing" : "never") : String(v))") { p[keyPath: x.path] = v; History.shared.trim() })
        } }
        for x in Polish.switches { if let v = s[x.key] as? Bool, v != p.polish[keyPath: x.path] { c.changes.append(Change(line: "\(x.name): \(onOff(v))") { p.polish[keyPath: x.path] = v }) } }
        if let v = (s["joiner"] as? String).flatMap(Joiner.init), v != p.joiner { c.changes.append(Change(line: "When adding to the clipboard, start with: \(["newLine": "a new line", "blankLine": "a blank line", "space": "a space"][v.rawValue]!)") { p.joiner = v }) }
        if let v = (s["tables"] as? String).flatMap(TableStyle.init) ?? (s["tables"] == nil ? (s["tabsBetweenColumns"] as? Bool).map { $0 ? .tabs : .text } : nil), v != p.tables { c.changes.append(Change(line: "Copy tables as: \(v.title)") { p.tables = v }) }
        if let v = (s["sound"] as? String).flatMap(Sound.init) ?? (s["sound"] == nil ? (s["playsSound"] as? Bool).flatMap { $0 == (p.sound != .none) ? nil : $0 ? .standard : Sound.none } : nil), v != p.sound { c.changes.append(Change(line: "Sound: \(v.title)") { p.sound = v }) }
        if let v = (s["stay"] as? String).flatMap(Stay.init), v != p.stay { c.changes.append(Change(line: "Notification stays: \(v.title)") { p.stay = v }) }
        if let v = (s["backdrop"] as? String).flatMap(Backdrop.init), v != p.backdrop { c.changes.append(Change(line: "Window background: \(v.title)") { p.backdrop = v }) }
        if let v = (s["model"] as? String).flatMap(Model.init), v != p.model { c.changes.append(Change(line: "Text recognition: \(v == .balanced ? "Accurate" : "Fastest")") { p.model = v }) }
        if let raw = s["language"] as? String, Language(stored: raw).stored == raw, Language(stored: raw) != p.language {
            let v = Language(stored: raw)
            let tongue = (s["languageName"] as? String).flatMap { name in Tongue.all.first { $0.name == name && $0.language == v } }?.name
            c.changes.append(Change(line: "Language: \(tongue ?? v.title)") { p.language = v; p.tongue = tongue })
        }
        if let raw = s["shortcuts"] as? [String: String] {
            for action in Action.allCases {
                guard let stored = raw[action.rawValue] else { continue }
                let new = Shortcut(stored: stored)
                guard new != p.shortcuts[action], new?.isUsable ?? stored.isEmpty else { continue }
                c.changes.append(Change(line: "\(action.title): \(new?.symbols.joined() ?? "no shortcut")") { p.shortcuts[action] = new })
            }
        }
        if let v = s["startsAtLogin"] as? Bool, v != LoginItem.isOn { c.startsAtLogin = v; c.changes.append(Change(line: "Start at login: \(onOff(v))") {}) }
        // Another Mac has other screens. It is used only where it fits, and nobody needs to hear about it.
        if let a = s["lastArea"] as? [Double], a.count == 4, a.allSatisfy(\.isFinite), p.lastArea == nil {
            let r = CGRect(x: a[0], y: a[1], width: a[2], height: a[3])
            if r.width > 2, r.height > 2, let screen = NSScreen.screens.first, CGRect(origin: .zero, size: screen.frame.size).contains(r) { c.area = r }
        }

        func list(_ key: String) -> [String]? {
            var seen = Set<String>()
            return (s[key] as? [String])?.filter { !$0.isEmpty && $0.count < 500 && seen.insert($0).inserted }.prefix(1000).map { $0 }
        }
        if let v = (s["appRule"] as? String).flatMap(Exclusions.Rule.init), v != e.appRule { c.changes.append(Change(line: "Save captures from: \(v == .except ? "every app except the listed ones" : "only the listed apps")") { e.appRule = v }) }
        if let v = (s["phraseRule"] as? String).flatMap(Exclusions.Rule.init), v != e.phraseRule { c.changes.append(Change(line: "Save text: \(v == .except ? "unless it contains a listed phrase" : "only if it contains a listed phrase")") { e.phraseRule = v }) }
        if let raw = s["replacements"] as? [Any], case let v = Polish.Replacement.list(raw), v != p.replacements {
            let old = p.replacements
            c.rules = v.map { "\(ReplacementList.shown($0.find))  →  \($0.with.isEmpty ? "(nothing)" : ReplacementList.shown($0.with))" }
            c.lists.append(Change(line: v.isEmpty ? "No find and replace rules" : "\(count(v.count, "find and replace rule"))") { p.replacements = v })
            c.added.append(Change(line: "") { p.replacements = Polish.Replacement.list((old + v).map { [$0.find, $0.with] }) })
        }
        for r in Exclusions.Rule.allCases {
            let which = r == .except ? "never saved" : "the only ones saved"
            if let v = list("apps.\(r.rawValue)"), Set(v) != Set(e.apps[r] ?? []), !v.isEmpty || !(e.apps[r] ?? []).isEmpty {
                let old = e.apps[r] ?? []
                c.lists.append(Change(line: "\(count(v.count, "app")) \(which)") { e.apps[r] = v })
                c.added.append(Change(line: "") { e.apps[r] = old + v.filter { !old.contains($0) } })
            }
            if let v = list("phrases.\(r.rawValue)"), !v.isEmpty || !(e.phrases[r] ?? []).isEmpty { c.hasPhrases = true }
            if e.canEditPhrases, let v = list("phrases.\(r.rawValue)"), Set(v) != Set(e.phrases[r] ?? []), !v.isEmpty || !(e.phrases[r] ?? []).isEmpty {
                let old = e.phrases[r] ?? []
                c.lists.append(Change(line: "\(count(v.count, "phrase")) \(which)") { e.setPhrases(v, for: r) })
                c.added.append(Change(line: "") { e.setPhrases(old + v, for: r) })
            }
        }
        return c
    }

    private static func count(_ n: Int, _ noun: String) -> String { n == 1 ? "1 \(noun)" : "\(n) \(noun)s" }

    /// Makes the changes, and returns what could not be done or is left for the person to do.
    static func apply(_ c: Contents, addingToLists: Bool) -> [String] {
        let before = Preferences.shared.shortcuts, working = Set(before.keys).subtracting(HotKeys.shared.failed)
        for change in c.changes + (addingToLists ? c.added : c.lists) { change.apply() }
        if let area = c.area { Preferences.shared.lastArea = (CGMainDisplayID(), area) }
        var left: [String] = []
        for action in HotKeys.shared.failed where before[action] != Preferences.shared.shortcuts[action] {
            left.append("\(action.title): \(Preferences.shared.shortcuts[action]?.symbols.joined() ?? "") is taken by another app, so the shortcut you had stays.")
            Preferences.shared.shortcuts[action] = working.contains(action) ? before[action] : nil
        }
        if let on = c.startsAtLogin {
            do { try LoginItem.set(on) } catch { left.append("Start at login could not be changed. Set it in System Settings, General, Login Items.") }
            if LoginItem.needsApproval { left.append("macOS wants you to allow Pluck in System Settings, General, Login Items.") }
        }
        if !ScreenGrabber.isAllowed { left.append("Allow screen recording. macOS asks for it on every Mac.") }
        return left
    }

    // MARK: Asking

    static func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [kind]
        panel.nameFieldStringValue = "Pluck Settings"
        panel.message = "The file has your settings, shortcuts and lists, blocked phrases included. It is not encrypted. Captures are not in it."
        panel.begin { answer in
            guard answer == .OK, let url = panel.url else { return }
            do { try make().write(to: url, options: .atomic) } catch { tell("The settings could not be saved", error.localizedDescription) }
        }
    }

    /// Whether this Mac has lists of its own, which a file could add to or replace.
    static var hasLists: Bool {
        let e = Exclusions.shared
        return !Preferences.shared.replacements.isEmpty || Exclusions.Rule.allCases.contains { !(e.apps[$0] ?? []).isEmpty || !(e.phrases[$0] ?? []).isEmpty }
    }

    static func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [kind, .json]
        panel.message = "Choose a settings file made by Pluck. You’ll see what changes before anything does."
        panel.begin { answer in if answer == .OK, let url = panel.url { importFile(url) } }
    }

    static func importFile(_ url: URL) {
        let contents: Contents
        do { contents = try read(Data(contentsOf: url)) } catch { return tell("“\(url.lastPathComponent)” can’t be imported", error.localizedDescription) }
        let lines = (contents.changes + contents.lists).map(\.line)
        guard !lines.isEmpty else { return tell("Nothing to change", "This Mac already has the same settings.") }
        let alert = NSAlert(), shown = 14
        alert.messageText = lines.count == 1 ? "Change 1 setting?" : "Change \(lines.count) settings?"
        alert.informativeText = lines.prefix(shown).joined(separator: "\n") + (lines.count > shown ? "\nand \(lines.count - shown) more" : "")
        let hasLists = !contents.lists.isEmpty && hasLists
        if !contents.rules.isEmpty { alert.accessoryView = ruleList(contents.rules) }
        if hasLists { alert.addButton(withTitle: "Change and Add to Lists"); alert.addButton(withTitle: "Change and Replace Lists") } else { alert.addButton(withTitle: "Change") }
        alert.addButton(withTitle: "Cancel")
        NSApp.activate()
        let answer = alert.runModal()
        guard answer == .alertFirstButtonReturn || hasLists && answer == .alertSecondButtonReturn else { return }
        let left = apply(contents, addingToLists: hasLists && answer == .alertFirstButtonReturn)
        tell("Settings imported", left.isEmpty ? "Everything is in place." : left.joined(separator: "\n\n"))
    }

    /// These rewrite whatever is copied from then on, so all of them are shown.
    private static func ruleList(_ rules: [String]) -> NSView {
        let scroll = NSTextView.scrollableTextView(), text = scroll.documentView as! NSTextView
        scroll.frame = NSRect(x: 0, y: 0, width: 300, height: min(160, 24 + rules.count * 17))
        scroll.borderType = .bezelBorder
        text.string = "Find and replace in everything you copy:\n" + rules.joined(separator: "\n")
        text.isEditable = false
        text.font = .systemFont(ofSize: 11)
        text.textContainerInset = NSSize(width: 4, height: 4)
        return scroll
    }

    private static func tell(_ title: String, _ detail: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = detail
        NSApp.activate()
        alert.runModal()
    }
}
