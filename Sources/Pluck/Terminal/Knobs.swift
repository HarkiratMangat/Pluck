import AppKit
import Carbon.HIToolbox
import PluckCore

/// Every setting of the app by a name that can be typed.
@MainActor
struct Knob {
    var group: String, name: String, says: String
    /// Empty when anything can be typed.
    var choices: [String]
    /// How it is in a new Pluck.
    var standard: String
    var value: @MainActor () -> String
    /// Gives back what is still left to do, if anything.
    var set: @MainActor (String) throws -> String?
}

@MainActor
enum Knobs {
    private static var p: Preferences { .shared }
    private static func onOff(_ on: Bool) -> String { on ? "on" : "off" }
    private static func flip(_ group: String, _ name: String, _ says: String, _ standard: Bool, _ path: ReferenceWritableKeyPath<Preferences, Bool>, then: @escaping (Bool) -> String? = { _ in nil }) -> Knob {
        Knob(group: group, name: name, says: says, choices: ["on", "off"], standard: onOff(standard), value: { onOff(p[keyPath: path]) }, set: { p[keyPath: path] = $0 == "on"; return then($0 == "on") })
    }
    /// One of several, by the name it has here and the value it stands for.
    private static func choice<T: Equatable>(_ group: String, _ name: String, _ says: String, _ standard: String, _ all: [(String, T)], _ path: ReferenceWritableKeyPath<Preferences, T>, then: @escaping () -> Void = {}) -> Knob {
        Knob(group: group, name: name, says: says, choices: all.map(\.0), standard: standard, value: { all.first { $0.1 == p[keyPath: path] }?.0 ?? "" }, set: { typed in p[keyPath: path] = all.first { $0.0 == typed }!.1; then(); return nil })
    }
    private static func dashed(_ title: String) -> String { title.lowercased().replacingOccurrences(of: " ", with: "-") }

    static var language: String { p.tongue ?? (p.language == .automatic ? "automatic" : p.language.title) }

    static let all: [Knob] = {
        var k: [Knob] = [
            Knob(group: "General", name: "start-at-login", says: "Start at login", choices: ["on", "off"], standard: "off", value: { onOff(LoginItem.isOn) }, set: {
                do { try LoginItem.set($0 == "on") } catch { throw Complaint("macOS didn’t allow it. Set it in System Settings, General, Login Items") }
                return LoginItem.needsApproval ? "Allow Pluck in System Settings, General, Login Items." : nil
            }),
            flip("General", "menu-icon", "Show menu bar icon", true, \.showsMenuIcon),
            flip("General", "click-to-capture", "Click the icon to capture text", false, \.clicksToCapture),
            choice("General", "background", "Window background", "wallpaper", Backdrop.allCases.map { (dashed($0.title), $0) }, \.backdrop),
            flip("General", "freeze-screen", "Freeze the screen while selecting", false, \.freezesScreen),
            flip("General", "notification", "Show a notification", true, \.showsResult),
            choice("General", "notification-stays", "How long it stays", "normal", Stay.allCases.map { ($0.rawValue, $0) }, \.stay),
            choice("General", "sound", "Sound", "pluck", Sound.allCases.map { (dashed($0.title), $0) }, \.sound),

            flip("Text", "keep-line-breaks", "Keep line breaks", true, \.keepLineBreaks),
            flip("Text", "keep-indentation", "Keep indentation in code", true, \.keepIndentation),
            choice("Text", "tables", "Copy tables as", "text", TableStyle.allCases.map { ($0.rawValue, $0) }, \.tables),
            choice("Text", "when-adding", "When adding to the clipboard, start with", "new-line", [("new-line", .newLine), ("blank-line", .blankLine), ("space", .space)], \.joiner),
            Knob(group: "Text", name: "language", says: "Language", choices: [], standard: "automatic", value: { language }, set: { typed in
                if typed.lowercased() == "automatic" { p.language = .automatic; p.tongue = nil; return nil }
                let t = try ReadJob.tongue(typed)
                if t.needsAccurate, p.model == .fast { throw Complaint("\(t.name) needs accurate reading: pluck settings accuracy accurate") }
                p.language = t.language
                p.tongue = t.name
                return nil
            }),
            Knob(group: "Text", name: "accuracy", says: "Text recognition", choices: ["accurate", "fast"], standard: "accurate", value: { p.model == .balanced ? "accurate" : "fast" }, set: {
                if $0 == "fast", let t = Tongue.all.first(where: { $0.name == p.tongue }), t.needsAccurate { throw Complaint("\(t.name) can only be read with accurate") }
                p.model = $0 == "fast" ? .fast : .balanced
                return nil
            }),
            flip("Text", "handwriting", "Better handwriting", true, \.usesExtraReader) { $0 && !Parcel.handwriting.isHere ? "It counts once its model is here: pluck models get handwriting" : nil },
            flip("Text", "qr-codes", "Read QR codes", true, \.readsCodes),
            flip("Text", "exact-text", "Use exact text from apps", true, \.usesExactText) { $0 && !SharedWords.isAllowed ? "It needs Accessibility, in System Settings, Privacy & Security." : nil },
        ]
        let names = ["leave-out-emoji", "leave-out-symbols", "leave-out-bullets", "leave-out-blank-lines", "plain-punctuation", "sentence-capitals", "calm-capitals", "leave-out-line-numbers", "leave-out-prompts", "leave-out-link-tracking", "leave-out-footnotes"]
        k += zip(names, Polish.switches).map { name, x in
            Knob(group: "Clean Up", name: name, says: x.name, choices: ["on", "off"], standard: "off", value: { onOff(p.polish[keyPath: x.path]) }, set: { p.polish[keyPath: x.path] = $0 == "on"; return nil })
        }
        k += [
            choice("History", "keep", "How many captures to keep", "50", [("nothing", 0), ("10", 10), ("50", 50), ("200", 200)], \.historyLimit) { History.shared.trim() },
            choice("History", "delete-after", "Delete captures after days", "never", [("never", 0), ("1", 1), ("7", 7), ("30", 30)], \.historyDays) { History.shared.trim() },
            flip("History", "skip-passwords", "Skip passwords and keys", true, \.skipsSecrets),
            flip("History", "skip-card-numbers", "Skip card and bank account numbers", true, \.skipsCards),
            flip("History", "skip-one-time-codes", "Skip one-time codes", true, \.skipsCodes),
            flip("History", "hide-unsaved", "Hide unsaved captures from clipboard managers", true, \.hidesUnsaved),
            Knob(group: "History", name: "apps", says: "Save captures from every app except skip-apps, or only from only-apps", choices: ["except", "only"], standard: "except", value: { Exclusions.shared.appRule.rawValue }, set: { Exclusions.shared.appRule = .init(rawValue: $0)!; return nil }),
            Knob(group: "History", name: "phrases", says: "Save text except with skip-phrases, or only with only-phrases", choices: ["except", "only"], standard: "except", value: { Exclusions.shared.phraseRule.rawValue }, set: { Exclusions.shared.phraseRule = .init(rawValue: $0)!; return nil }),
            flip("Updates", "check-weekly", "Check for updates once a week", false, \.checksWeekly),
            flip("Updates", "off-the-grid", "Off the Grid: nothing goes online", false, \.blocksInternet),
        ]
        return k
    }()

    // MARK: Lists

    /// What a list holds, and how it is changed. Phrases are as private as History.
    private struct Roll { var name: String, says: String, isPrivate = false, items: @MainActor () -> [String], add: @MainActor ([String]) throws -> Void, remove: @MainActor (String) -> Bool }
    private static let rolls: [Roll] = {
        @MainActor func apps(_ rule: Exclusions.Rule, _ name: String, _ says: String) -> Roll {
            let e = Exclusions.shared
            return Roll(name: name, says: says, items: { (e.apps[rule] ?? []).map { id in title(ofApp: id).map { "\($0)  \(id)" } ?? id } }, add: { new in
                let ids = try new.map(app)
                e.apps[rule] = (e.apps[rule] ?? []) + ids.filter { !(e.apps[rule] ?? []).contains($0) }
            }, remove: { old in
                let before = e.apps[rule] ?? [], after = before.filter { $0.lowercased() != old.lowercased() && title(ofApp: $0)?.lowercased() != old.lowercased() }
                e.apps[rule] = after
                return after.count < before.count
            })
        }
        @MainActor func phrases(_ rule: Exclusions.Rule, _ name: String, _ says: String) -> Roll {
            let e = Exclusions.shared
            return Roll(name: name, says: says, isPrivate: true, items: { e.phrases[rule] ?? [] }, add: { new in
                guard e.canEditPhrases else { throw Complaint("the list is locked, like History") }
                e.setPhrases((e.phrases[rule] ?? []) + new, for: rule)
            }, remove: { old in
                let before = e.phrases[rule] ?? [], after = before.filter { $0.lowercased() != old.lowercased() }
                if after.count < before.count { e.setPhrases(after, for: rule) }
                return after.count < before.count
            })
        }
        return [
            Roll(name: "replacements", says: "Find and replace, from top to bottom", items: { p.replacements.map { "\(ReplacementList.shown($0.find))  →  \($0.with.isEmpty ? "(nothing)" : ReplacementList.shown($0.with))" } }, add: { new in
                guard (1...2).contains(new.count), let pair = Polish.Replacement.list([[new[0], new.count == 2 ? new[1] : ""]]).first else { throw Complaint(typed: "it is pluck settings replacements add \"what to find\" \"what to put there\"") }
                guard p.replacements.count < Polish.Replacement.most || p.replacements.contains(where: { $0.find == pair.find }) else { throw Complaint("there are \(Polish.Replacement.most) already, which is the most") }
                if let i = p.replacements.firstIndex(where: { $0.find == pair.find }) { p.replacements[i] = pair } else { p.replacements.append(pair) }
            }, remove: { old in let n = p.replacements.count; p.replacements.removeAll { $0.find == old }; return p.replacements.count < n }),
            apps(.except, "skip-apps", "Captures from these are never saved"), apps(.only, "only-apps", "Only captures from these are saved, while apps is only"),
            phrases(.except, "skip-phrases", "Text with one of these is never saved"), phrases(.only, "only-phrases", "Only text with one of these is saved, while phrases is only"),
        ]
    }()

    private static func title(ofApp id: String) -> String? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.deletingPathExtension().lastPathComponent }
    private static func app(_ typed: String) throws -> String {
        if NSWorkspace.shared.urlForApplication(withBundleIdentifier: typed) != nil { return typed }
        if let id = NSWorkspace.shared.runningApplications.first(where: { $0.localizedName?.lowercased() == typed.lowercased() })?.bundleIdentifier { return id }
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities", "/Applications/Utilities", "/System/Cryptexes/App/System/Applications", NSHomeDirectory() + "/Applications"]
        for f in folders {
            let found = (try? FileManager.default.contentsOfDirectory(atPath: f))?.first { $0.lowercased() == typed.lowercased() + ".app" }
            if let found, let id = Bundle(path: f + "/" + found)?.bundleIdentifier { return id }
        }
        throw Complaint("there is no app called \(typed) on this Mac. An identifier such as com.apple.Safari works too")
    }

    // MARK: Shortcuts

    private static let actions: [(name: String, action: Action)] = [
        ("capture", .capture), ("capture-and-paste", .capturePasting), ("capture-joined", .captureJoined), ("capture-and-add", .captureAdding),
        ("capture-last", .captureAgain), ("capture-unsaved", .captureUnsaved), ("capture-formula", .captureFormula), ("history", .history),
    ]
    private static func shown(_ a: Action) -> String { p.shortcuts[a]?.symbols.joined() ?? "none" }

    /// "cmd+shift+2", "⇧⌘2", "ctrl+f5"
    static func shortcut(_ typed: String) -> Shortcut? {
        var keys: NSEvent.ModifierFlags = [], left = typed.lowercased()
        for (sign, key) in [("⌘", NSEvent.ModifierFlags.command), ("⇧", .shift), ("⌥", .option), ("⌃", .control)] where left.contains(sign) { keys.insert(key); left = left.replacingOccurrences(of: sign, with: "") }
        var parts = left.split(separator: "+", omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: .whitespaces) }
        if left.hasSuffix("++") || left == "+" { parts.append("+") }
        let words: [String: NSEvent.ModifierFlags] = ["cmd": .command, "command": .command, "shift": .shift, "opt": .option, "option": .option, "alt": .option, "ctrl": .control, "control": .control]
        for part in parts.dropLast() { guard let key = words[part] else { return nil }; keys.insert(key) }
        guard let last = parts.last else { return nil }
        let named = ["space": kVK_Space, "return": kVK_Return, "enter": kVK_Return, "tab": kVK_Tab, "delete": kVK_Delete, "escape": kVK_Escape, "esc": kVK_Escape, "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow, "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown]
        if let n = named[last] { return Shortcut(key: UInt32(n), modifiers: keys) }
        // Keys by what they write on this keyboard. Those beside the letters come before the number pad.
        return (0..<127 as Range<UInt32>).lazy.map { Shortcut(key: $0, modifiers: keys) }.first { s in s.isFunctionKey || last.count == 1 ? s.keyName.lowercased() == last : false }
    }

    private static func shortcuts(_ rest: [String], _ c: Caller) throws -> Int32 {
        guard let name = rest.first else {
            for a in actions { c.say("\(a.name.padding(toLength: 20, withPad: " ", startingAt: 0))\(shown(a.action).padding(toLength: 8, withPad: " ", startingAt: 0))\(a.action.title)") }
            return 0
        }
        let action = try self.action(name)
        guard rest.count > 1 else { c.say("\(action.title): \(shown(action))"); return 0 }
        let typed = rest[1...].joined(separator: "+"), before = p.shortcuts[action]
        if typed.lowercased() == "none" { p.shortcuts[action] = nil; c.note("\(action.title): no shortcut"); return 0 }
        let new = try usable(typed)
        if let other = Action.allCases.first(where: { $0 != action && p.shortcuts[$0] == new }) { throw Complaint("\(new.symbols.joined()) is for \(other.title) already") }
        if new.isTakenBySystem { throw Complaint("macOS uses \(new.symbols.joined()) itself") }
        p.shortcuts[action] = new
        if HotKeys.shared.failed.contains(action) { p.shortcuts[action] = before; throw Complaint("\(new.symbols.joined()) is taken by another app") }
        c.note("\(action.title): \(new.symbols.joined())")
        return 0
    }

    private static func named(_ word: String) throws -> Knob {
        if let knob = all.first(where: { $0.name == word }) { return knob }
        let near = (all.map(\.name) + rolls.map(\.name) + ["shortcut"]).filter { $0.contains(word) || word.contains($0) || Self.isSlip(word, $0) }
            throw Complaint(typed: "there is no setting called \(word). " + (near.isEmpty ? "pluck settings shows them all" : "Do you mean \(near.joined(separator: " or "))?"))
    }
    private static func wanted(_ more: [String], of knob: Knob) throws -> String {
        let typed = more.joined(separator: knob.choices.isEmpty ? " " : "-").lowercased(), alike = ["yes": "on", "true": "on", "no": "off", "false": "off"], wanted = knob.choices == ["on", "off"] ? alike[typed] ?? typed : typed
        guard knob.choices.isEmpty || knob.choices.contains(wanted) else { throw Complaint(typed: "\(knob.name) can be \(knob.choices.joined(separator: ", "))") }
        return wanted
    }
    private static func action(_ name: String) throws -> Action {
        guard let action = actions.first(where: { $0.name == name.lowercased() })?.action else { throw Complaint(typed: "the shortcuts are \(actions.map(\.name).joined(separator: ", "))") }
        return action
    }
    private static func usable(_ typed: String) throws -> Shortcut {
        guard let new = shortcut(typed) else { throw Complaint(typed: "a shortcut looks like cmd+shift+2, and not like \(typed)") }
        guard new.isUsable else { throw Complaint("a shortcut needs cmd, opt or ctrl, or it would get in the way of typing") }
        return new
    }

    /// What the guide needs: the names there are, and what `answer` would say to words it doesn't understand.
    static var shortcutNames: [(name: String, title: String)] { actions.map { ($0.name, $0.action.title) } }
    static func keys(_ typed: String) -> [String] { shortcut(typed)?.symbols ?? ["–"] }
    static func symbols(_ typed: String) -> String { shortcut(typed)?.symbols.joined() ?? typed }
    static func title(ofShortcut name: String) -> String { (try? action(name))?.title ?? name }
    static func check(_ words: [String]) throws {
        guard let word = words.first?.lowercased() else { return }
        let more = Array(words.dropFirst())
        switch word {
        case "shortcut", "shortcuts": if let name = more.first { _ = try action(name); let keys = more.dropFirst().joined(separator: "+"); if !keys.isEmpty, keys.lowercased() != "none" { _ = try usable(keys) } }
        case "export": if more.count > 1 { throw Complaint(typed: "it is pluck settings export, and then a file") }
        case "import": if more.count != 1 { throw Complaint(typed: "it is pluck settings import, and then a file") }
        case "reset":
            guard let name = more.first?.lowercased() else { throw Complaint(typed: "which one? Such as pluck settings reset tables, or reset all") }
            guard name == "all" || all.contains(where: { $0.name == name }) else { throw Complaint(typed: "there is no setting called \(name). pluck settings shows them all") }
        default:
            if rolls.contains(where: { $0.name == word }) { if let first = more.first, !["add", "remove"].contains(first.lowercased()) { throw Complaint(typed: "it is pluck settings \(word), and then add or remove") }; return }
            let knob = try named(word)
            if !more.isEmpty { _ = try wanted(more, of: knob); if knob.name == "language", more[0].lowercased() != "automatic" { _ = try ReadJob.tongue(more.joined(separator: " ")) } }
        }
    }

    // MARK: Answering

    static func answer(_ rest: [String], _ c: Caller) async throws -> Int32 {
        guard let word = rest.first?.lowercased() else { list(c); return 0 }
        let more = Array(rest.dropFirst())
        switch word {
        case "shortcut", "shortcuts": return try shortcuts(more, c)
        case "export": return try await export(c)
        case "import": return try await importing(more, c)
        case "reset": return try await reset(more, c)
        default: break
        }
        if let roll = rolls.first(where: { $0.name == word }) { return try await change(roll, more, c) }
        let knob = try named(word)
        guard !more.isEmpty else {
            c.say("\(knob.name)  \(knob.value())")
            c.say(knob.says + (knob.choices.isEmpty ? "" : ". Can be: \(knob.choices.joined(separator: ", "))"))
            return 0
        }
        let wanted = try wanted(more, of: knob)
        let before = knob.value(), left = try knob.set(wanted), after = knob.value()
        c.note(before == after ? "\(knob.name) is \(after) already" : "\(knob.name): \(before) → \(after)")
        if let left { c.note(left) }
        return 0
    }

    /// One or two letters wrong, missing, too many or the wrong way round.
    private static func isSlip(_ typed: String, _ name: String) -> Bool {
        let a = Array(typed), b = Array(name)
        guard abs(a.count - b.count) <= 2, min(a.count, b.count) > 3 else { return false }
        var row = Array(0...b.count)
        for i in 1...a.count {
            var next = [i]
            for j in 1...b.count { next.append(min(row[j] + 1, next[j - 1] + 1, row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1))) }
            row = next
        }
        return row[b.count] <= 2
    }

    private static func list(_ c: Caller) {
        let wide = (all.map(\.name.count) + actions.map { $0.name.count + 9 }).max()! + 2
        func row(_ name: String, _ value: String, _ says: String) { c.say("  " + name.padding(toLength: wide, withPad: " ", startingAt: 0) + value.padding(toLength: max(14, value.count + 2), withPad: " ", startingAt: 0) + says) }
        func count(_ r: Roll) -> String { r.isPrivate ? "" : r.items().isEmpty ? "none" : String(r.items().count) }
        for group in ["General", "Text", "Clean Up", "History", "Updates"] {
            c.say((group == "General" ? "" : "\n") + group)
            for k in all where k.group == group { row(k.name, k.value(), k.says) }
            for r in rolls where (r.name == "replacements" ? "Clean Up" : "History") == group { row(r.name, count(r), r.says) }
        }
        c.say("\nShortcuts")
        for a in actions { row("shortcut \(a.name)", shown(a.action), a.action.title) }
    }

    private static func change(_ roll: Roll, _ rest: [String], _ c: Caller) async throws -> Int32 {
        if roll.isPrivate { try await approve(c, "show and change your list of phrases") }
        switch rest.first?.lowercased() {
        case nil:
            let all = roll.items()
            if all.isEmpty { c.note("\(roll.name) is empty. Add to it: pluck settings \(roll.name) add …") } else { all.forEach(c.say) }
        case "add":
            guard rest.count > 1 else { throw Complaint(typed: "what should be added? Such as pluck settings \(roll.name) add …") }
            try roll.add(Array(rest.dropFirst()))
            c.note("\(roll.name): \(counted(roll.items().count, "entry", "entries"))")
        case "remove":
            guard rest.count > 1 else { throw Complaint(typed: "what should be removed? pluck settings \(roll.name) shows what is there") }
            for old in rest.dropFirst() where !roll.remove(old) { throw Complaint("\(roll.name) has no \(old)") }
            c.note("\(roll.name): \(counted(roll.items().count, "entry", "entries"))")
        default: throw Complaint(typed: "it is pluck settings \(roll.name), and then add or remove")
        }
        return 0
    }

    private static func reset(_ rest: [String], _ c: Caller) async throws -> Int32 {
        let typed = try Typed(rest, switches: ["yes"])
        guard let word = typed.names.first?.lowercased() else { throw Complaint(typed: "which one? Such as pluck settings reset tables, or reset all") }
        let chosen = word == "all" ? all.filter { $0.value() != $0.standard } : all.filter { $0.name == word }
        guard word == "all" || !chosen.isEmpty else { throw Complaint(typed: "there is no setting called \(word). pluck settings shows them all") }
        if word == "all" {
            guard !chosen.isEmpty else { c.note("All settings are as in a new Pluck."); return 0 }
            for k in chosen { c.say("\(k.name): \(k.value()) → \(k.standard)") }
            guard try await c.confirm("Reset \(counted(chosen.count, "setting"))? Lists and shortcuts stay.", typed) else { return 1 }
        }
        // Accuracy before language, which can depend on it.
        for k in chosen.sorted(by: { $0.name < $1.name }) { _ = try k.set(k.standard) }
        c.note(word == "all" ? "Done." : "\(word): \(chosen[0].value())")
        return 0
    }

    private static func export(_ c: Caller) async throws -> Int32 {
        if Exclusions.Rule.allCases.contains(where: { !(Exclusions.shared.phrases[$0] ?? []).isEmpty }) { try await approve(c, "save your list of phrases with the settings") }
        c.say(String(decoding: try SettingsFile.make(), as: UTF8.self))
        return 0
    }

    private static func importing(_ rest: [String], _ c: Caller) async throws -> Int32 {
        let typed = try Typed(rest, switches: ["yes", "add", "replace"])
        guard let data = c.file else { throw Complaint(typed: "it is pluck settings import, and then a file") }
        let contents: SettingsFile.Contents
        do { contents = try SettingsFile.read(data) } catch { throw Complaint("the file can’t be imported. \(error.localizedDescription)") }
        if contents.hasPhrases { try await approve(c, "change your list of phrases") }
        let lines = (contents.changes + contents.lists).map(\.line)
        guard !lines.isEmpty else { c.note("This Mac has the same settings already."); return 0 }
        lines.forEach(c.say)
        if !contents.rules.isEmpty { c.say("Find and replace in everything you copy:"); contents.rules.forEach { c.say("  \($0)") } }
        guard try await c.confirm("Change \(counted(lines.count, "setting"))?", typed) else { return 1 }
        var adds = !typed.has("replace")
        if !contents.lists.isEmpty, SettingsFile.hasLists, !typed.has("add"), !typed.has("replace"), !typed.has("yes") { adds = !["r", "replace"].contains(try await c.ask("Add to the lists you have, or replace them? [add/replace]")) }
        for left in SettingsFile.apply(contents, addingToLists: adds) { c.note(left) }
        c.note("Settings imported.")
        return 0
    }

    #if DEBUG
    /// The settings whose start value here isn't the one a new Pluck has.
    static var wrongStandards: [String] { all.filter { $0.value() != $0.standard }.map { "\($0.name) \($0.value())" } }
    #endif
}
