import Foundation
import PluckCore
import UniformTypeIdentifiers

/// From what is chosen to a command, and from a command somebody typed back to what is chosen. A command that Pluck would refuse is
/// refused here with the same words, by the same checks.
extension Guide {
    /// A word of a command: where it stands, as it was typed, and what Terminal makes of it.
    struct Token: Equatable { var range: NSRange, raw: String, word: String }
    struct Reading { var topic: Int, picks: Picks, values: [(way: String, range: NSRange)] }

    /// Nothing in it that a shell would take for anything but a letter. Each sign is looked at: a pattern with $ lets a new line at the end through.
    static func isPlain(_ s: String) -> Bool { !s.isEmpty && s.unicodeScalars.allSatisfy { $0.properties.isAlphabetic || $0.properties.numericType != nil || "/._+,@%:=-".unicodeScalars.contains($0) } }
    /// A file may have signs in its name that steer Terminal. Copied and pasted, they would do so even between quotation marks.
    static func isHarmless(_ s: String) -> Bool { !s.unicodeScalars.contains { [.control, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) } }
    /// A path as it has to be typed, short where it is in the home folder.
    static func typed(_ path: String) -> String {
        let home = NSHomeDirectory() + "/", isMine = path.hasPrefix(home), rest = isMine ? String(path.dropFirst(home.count)) : path
        let isPlain = isPlain(rest) && !(rest.hasPrefix("-") && !isMine)
        return (isMine ? "~/" : "") + (isPlain ? rest : "'" + rest.replacingOccurrences(of: "'", with: "'\\''") + "'")
    }

    /// The words of a command, and from where on it is no longer Pluck's: a file to write to, or the next command.
    static func tokens(_ text: String) throws -> (words: [Token], tail: String) {
        var all: [Token] = [], word = "", start: String.Index?, quote: Character?, i = text.startIndex
        func close(_ end: String.Index) { if let s = start { all.append(Token(range: NSRange(s..<end, in: text), raw: String(text[s..<end]), word: word)) }; word = ""; start = nil }
        while i < text.endIndex {
            let c = text[i], next = text.index(after: i)
            if let q = quote { if c == q { quote = nil } else if c == "\\", q == "\"", next < text.endIndex { word.append(text[next]); i = text.index(after: next); continue } else { word.append(c) } } else if c == "'" || c == "\"" {
                quote = c; start = start ?? i
            } else if c == "\\", next < text.endIndex { start = start ?? i; word.append(text[next]); i = text.index(after: next); continue } else if c.isWhitespace { close(i) } else if "><;&".contains(c) {
                close(i)
                return (all, String(text[i...]).trimmingCharacters(in: .whitespacesAndNewlines))
            } else if c == "|" {
                close(i)
                // What gives Pluck a picture stands before it. Whatever comes after is somebody else's.
                if all.contains(where: { $0.word == "pluck" }) { return (all, String(text[i...]).trimmingCharacters(in: .whitespacesAndNewlines)) }
                all.append(Token(range: NSRange(i..<next, in: text), raw: "|", word: "|"))
            } else { start = start ?? i; word.append(c) }
            i = next
        }
        guard quote == nil else { throw Complaint(typed: "a quotation mark is still open") }
        close(text.endIndex)
        return (all, "")
    }

    @MainActor static func read(_ text: String, now: (topic: Int, picks: Picks)) throws -> Reading {
        var (words, tail) = try tokens(text)
        // Copied together with the sign of the shell.
        if let first = words.first, ["%", "$"].contains(first.word) { words.removeFirst() }
        var out = Reading(topic: 0, picks: Picks(what: ""), values: [])
        out.picks.tail = tail
        func keep(_ id: String, _ values: [Token]) {
            guard !values.isEmpty else { return }
            out.picks.values[id] = values.map { .init(raw: $0.raw, word: $0.word) }
            out.values += values.map { (id, $0.range) }
        }
        var isPiped = false
        if let bar = words.firstIndex(where: { $0.word == "|" }) {
            let before = Array(words[..<bar])
            guard !before.isEmpty else { throw Complaint(typed: "something has to stand before the |, such as curl -s and an address") }
            if before.count == 3, before[0].word == "curl", before[1].word == "-s" { keep("web", [before[2]]) } else { out.picks.source = (text as NSString).substring(with: NSUnionRange(before.first!.range, before.last!.range)) }
            words.removeFirst(bar + 1)
            isPiped = true
        }
        guard words.first?.word == "pluck" else { throw Complaint(typed: "every command begins with pluck") }
        words.removeFirst()

        let first = words.first?.word ?? ""
        out.topic = ["capture": 1, "history": 2, "settings": 3, "update": 4, "changelog": 4, "models": 5, "status": 6, "languages": 6, "open": 6, "quit": 6, "help": 6, "--version": 6, "--help": 6, "-h": 6][isPiped ? "" : first] ?? 0
        let isLast = out.topic == 1 && words.contains { $0.word == "--last" }
        let known: Known = switch out.topic { case 0: .read; case 1: isLast ? .read : Known.capture.intoFile; case 2: Known.history.intoFile; case 3: .settings; case 4: .update; case 5: .models; default: Known() }

        // The options, as Typed takes them apart, but each with its place.
        var names: [Token] = [], given: [String: Token?] = [:], isOver = false, rest = words[...]
        if out.topic != 0 { rest = rest.dropFirst() }
        func other(_ tokens: Token...) { out.picks.others.append(tokens.map(\.raw).joined(separator: " ")) }
        while let t = rest.popFirst() {
            if isOver || t.word == "-" || !t.word.hasPrefix("-") { names.append(t); continue }
            if t.word == "--" { isOver = true; continue }
            if out.topic == 6 || isLast && t.word == "--last" { names.append(t); continue }
            let parts = t.word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init), long = ["-o": "--output", "-q": "--quiet"][parts[0]] ?? parts[0]
            let name = String(long.drop { $0 == "-" }), positive = name.hasPrefix("no-") ? String(name.dropFirst(3)) : name
            if known.values.contains(name), long.hasPrefix("--") {
                var value: Token?
                if parts.count == 2, let sign = t.raw.firstIndex(of: "=") {
                    let n = t.raw.utf16.distance(from: t.raw.startIndex, to: t.raw.index(after: sign))
                    value = Token(range: NSRange(location: t.range.location + n, length: t.range.length - n), raw: String(t.raw[t.raw.index(after: sign)...]), word: parts[1])
                } else { value = rest.popFirst() }
                guard let value, !value.word.isEmpty else { throw Complaint(typed: "\(parts[0]) needs something after it") }
                if ["tables", "as"].contains(name) || name == "output" && value.word == "-" { other(Token(range: t.range, raw: "--\(name)", word: ""), value); given["other " + name] = value } else { given[name] = value }
            } else if long.hasPrefix("--"), parts.count == 1, known.switches.contains(name) || known.either.contains(positive) { given[name] = .some(nil) } else { throw Complaint(typed: "there is no \(parts[0]) here. Try pluck help") }
        }
        func has(_ name: String) -> Bool { given[name] != nil }
        /// Into what is chosen where there is a row for it, and else among the others.
        func take(_ rows: [String: String]) {
            for (name, value) in given.sorted(by: { $0.key < $1.key }) where !name.hasPrefix("other ") {
                if let id = rows[name] { out.picks.more.insert(id); if let value { keep(id, [value]) } } else if let value { other(Token(range: value.range, raw: "--\(name)", word: ""), value) } else { out.picks.others.append("--\(name)") }
            }
        }
        if has("add"), has("replace") { throw Complaint(typed: "--add and --replace don’t go together") }

        switch out.topic {
        case 0, 1:
            if out.topic == 1 {
                if let odd = names.first(where: { $0.word != "--last" }) { throw Complaint(typed: "pluck capture takes no \(odd.word). Try pluck help capture") }
                out.picks.what = isLast ? "last" : "new"
            } else if names.first?.word == "clipboard" {
                if names.count > 1 { throw Complaint(typed: "pluck clipboard reads what you copied, so \(names[1].word) is one too many") }
                out.picks.what = "clip"
            } else if names.first?.word == "watch" {
                guard names.count == 2 else { throw Complaint(typed: "pluck watch needs one folder, such as pluck watch ~/Desktop") }
                out.picks.what = "watch"
                keep("watch", [names[1]])
            } else if isPiped {
                if let odd = names.first { throw Complaint(typed: "the picture comes from before the |, so \(odd.word) is one too many") }
                out.picks.what = "web"
            } else {
                guard let name = names.first else { throw Complaint(typed: "what should it read? Type a picture, a PDF or a folder, or drop one here") }
                out.picks.what = kind(of: name, among: names, now: has("subfolders") ? "folder" : has("pages") ? "doc" : now.topic == 0 ? now.picks.what : "pic")
                keep(out.picks.what, names)
            }
            if let p = given["pages"], let p { _ = try Pages(p.word).among(99_999) }
            if let l = given["language"], let l, l.word.lowercased() != "automatic" { let t = try ReadJob.tongue(l.word); if t.needsAccurate, has("fast") { throw Complaint("\(t.name) can only be read with --accurate") } }
            if let t = given["other tables"], let t, TableStyle(rawValue: t.word.lowercased()) == nil { throw Complaint(typed: "--tables can be text, tabs, csv, markdown, bullets or json") }
            if has("formula"), has("codes") { throw Complaint(typed: "--formula and --codes don’t go together") }
            if has("accurate"), has("fast") { throw Complaint(typed: "--accurate and --fast don’t go together") }
            if has("replace"), !has("output") { throw Complaint(typed: "--replace needs -o and a file") }
            if out.topic == 1 { take(["no-line-breaks": "join", "formula": "formula", "add": "add", "no-save": "unsaved", "output": "file"]); break }
            if has("add"), !has("output"), !has("copy") { throw Complaint(typed: "--add needs -o and a file, or --copy") }
            if let o = given["output"], let o {
                out.picks.to = place(of: o.word)
                keep(out.picks.to, [o])
                if out.picks.to == "pdf", has("copy") { throw Complaint(typed: "--copy copies text, and not a PDF") }
                if has("add"), ["pdf", "json"].contains(out.picks.to) { throw Complaint("nothing can be added to a \(out.picks.to.uppercased()) file. --replace writes a new one") }
                if out.picks.what == "watch", out.picks.to != "dir", !has("add") { throw Complaint(typed: "add --add, so that each new text goes on at the end of \(o.word)") }
                given["output"] = nil
            } else if has("copy") { out.picks.to = "copy"; given["copy"] = nil } else if has("save") { out.picks.to = "save"; given["save"] = nil } else { out.picks.to = "here" }
            take(["pages": "pages", "language": "language", "add": "add", "replace": "replace", "subfolders": "deep", "fast": "fast", "no-line-breaks": "join", "formula": "formula", "codes": "codes"])
        case 2:
            let word = names.first?.word ?? "", more = Array(names.dropFirst())
            if ["show", "copy", "pin", "unpin", "delete"].contains(word) {
                guard !more.isEmpty else { throw Complaint(typed: "which one? Such as pluck history \(word) 1. pluck history shows their numbers") }
                for n in more { do { _ = try Pages(n.word) } catch { throw Complaint(typed: "\(n.word) isn’t a number. Try pluck history") } }
                out.picks.what = word
                keep(word, more)
            } else if word == "clear" { out.picks.what = "clear" } else if names.isEmpty { out.picks.what = "all" } else { out.picks.what = "find"; keep("find", names) }
            if !has("output"), has("add") || has("replace") || has("quiet") { throw Complaint(typed: "\(has("add") ? "--add" : has("replace") ? "--replace" : "--quiet") needs -o and a file") }
            take(["output": "file", "pinned-too": "pinned", "yes": "yes"])
        case 3:
            try Knobs.check(names.map(\.word))
            let word = names.first?.word.lowercased() ?? "", more = Array(names.dropFirst())
            switch word {
            case "": out.picks.what = "all"
            case "shortcut", "shortcuts": if more.count >= 2 { out.picks.what = "shortcut"; keep("shortcut", more) }
            case "export": if more.count == 1 { out.picks.what = "export"; keep("export", more) }
            case "import": out.picks.what = "import"; keep("import", more)
            case "reset": out.picks.what = more[0].word.lowercased() == "all" ? "everything" : "reset"; if out.picks.what == "reset" { keep("reset", more) }
            case "skip-apps" where more.count >= 2 && more[0].word == "add": out.picks.what = "app"; keep("app", Array(more.dropFirst()))
            default: if Knobs.all.contains(where: { $0.name == word }) { out.picks.what = more.isEmpty ? "one" : "change"; keep(out.picks.what, names) }
            }
            take(["yes": "yes"])
        case 4:
            if first == "changelog" { out.picks.what = names.isEmpty ? "news" : "" } else {
                if let odd = names.first { throw Complaint(typed: "pluck update takes no \(odd.word). Try pluck help update") }
                out.picks.what = has("back") ? "back" : has("skip") ? "skip" : has("check") ? "look" : "get"
                for n in ["back", "skip", "check"] { given[n] = nil }
            }
            take(["yes": "yes"])
        case 5:
            let word = names.first?.word ?? "", model = names.dropFirst().first?.word.lowercased() ?? ""
            guard names.isEmpty || names.count == 2 && ["get", "remove"].contains(word) && ["handwriting", "formulas"].contains(model) else { throw Complaint(typed: "it is pluck models get or remove, and then handwriting or formulas") }
            out.picks.what = names.isEmpty ? "all" : word
            if names.count == 2 { keep(word, [names[1]]) }
            take(["yes": "yes"])
        default:
            let more = names.first?.word.lowercased()
            switch first {
            case "open":
                guard let more = more ?? Optional("settings"), ["settings", "history", "guide", "welcome"].contains(more) else { throw Complaint(typed: "it is pluck open settings, history, guide or welcome") }
                if names.count == 1 { out.picks.what = "open"; keep("open", [names[0]]) }
            case "help":
                if let more, more != "all", !Help.order.contains(more) { throw Complaint(typed: "there is no help for \(more). Try pluck help") }
                out.picks.what = more == nil ? "help" : more == "all" ? "everything" : "about"
                if more != nil, more != "all" { keep("about", [names[0]]) }
            default: if names.isEmpty, topics[6].what.contains(where: { $0.id == first }) { out.picks.what = first }
            }
        }
        return out
    }

    /// By its name alone: looking on the disk while somebody types could make macOS ask for a permission. Until the name says more, it stays what it was.
    private static func kind(of name: Token, among all: [Token], now: String) -> String {
        let ending = (name.word as NSString).pathExtension.lowercased()
        if name.word.hasSuffix("/") || name.word == "folder" { return "folder" }
        if ending == "pdf", all.allSatisfy({ $0.word.lowercased().hasSuffix(".pdf") }) { return "doc" }
        if UTType(filenameExtension: ending)?.conforms(to: .image) == true { return "pic" }
        return ["pic", "doc", "folder"].contains(now) ? now : "pic"
    }
    private static func place(of name: String) -> String {
        if name.hasSuffix("/") { return "dir" }
        return ["md": "md", "markdown": "md", "csv": "csv", "tsv": "csv", "pdf": "pdf", "json": "json"][(name as NSString).pathExtension.lowercased()] ?? "txt"
    }
}
