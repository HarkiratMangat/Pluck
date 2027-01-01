import SwiftUI

/// The guide to the command: whoever reads it says what they want, and the command writes itself. It can be typed in as well, and then the
/// choices follow. What Terminal answers here is what the command really answers, with files of these names. docs/design.md, "The guide".
enum Guide {
    /// Something in a command that is the person's own: a file, some pages. As typed, and as Terminal takes it.
    struct Value: Equatable { var raw: String, word: String }
    /// One thing to choose, and what it types. What stands in [ ] is an example, until somebody types their own.
    struct Way: Identifiable {
        var id: String, typed: String, says: String
        /// Why it can't be chosen with the rest, when it can't.
        var missing: (Picks) -> String? = { _ in nil }
        /// When there is only one thing it can be for, choosing it chooses that too.
        var brings: (says: String, change: (inout Picks) -> Void)?
        /// What there is to choose from, if that is known. A list in a list when there are two things to choose.
        var menu: (@MainActor () -> [MenuGroup])?
        init(_ id: String, _ typed: String, _ says: String, menu: (@MainActor () -> [MenuGroup])? = nil, brings: (String, (inout Picks) -> Void)? = nil, missing: @escaping (Picks) -> String? = { _ in nil }) {
            (self.id, self.typed, self.says, self.menu, self.brings, self.missing) = (id, typed, says, menu, brings, missing)
        }
        var examples: [String] { typed.split(separator: "[", omittingEmptySubsequences: false).dropFirst().map { String($0.prefix { $0 != "]" }) } }

        /// What it types, with what is somebody's own in it. Of a list of files the last place takes all.
        func parts(_ p: Picks) -> [(text: String, isValue: Bool)] {
            if id == "web", let source = p.source { return [(source + " |", false)] }
            let given = (p.values[id] ?? []).map(\.raw), places = examples
            var n = 0, out: [(String, Bool)] = []
            for (i, part) in typed.split(separator: "[", omittingEmptySubsequences: false).enumerated() {
                let halves = part.split(separator: "]", maxSplits: 1, omittingEmptySubsequences: false)
                if i == 0 { out.append((String(part), false)); continue }
                out.append((n >= given.count ? String(halves[0]) : n == places.count - 1 ? given[n...].joined(separator: " ") : given[n], true))
                n += 1
                // The / after a folder is a part of its name as soon as somebody types one.
                if halves.count > 1, !(id == "dir" && !given.isEmpty) { out.append((String(halves[1]), false)) }
            }
            return out.filter { !$0.0.isEmpty }
        }
        @MainActor func inked(_ p: Picks) -> AttributedString {
            parts(p).reduce(into: AttributedString()) { all, part in var piece = AttributedString(part.text); piece.foregroundColor = part.isValue ? Color(nsColor: Ink.limeWords) : .primary; all += piece }
        }
    }
    struct MenuGroup { var title: String, rows: [(title: String, values: [String])] }

    struct Picks: Equatable {
        /// Empty for a command that is all right, and that no row stands for.
        var what: String
        var to = "", more: Set<String> = [], values: [String: [Value]] = [:]
        /// Options without a row, what gives Pluck a picture in place of `curl`, and what comes after Pluck.
        var others: [String] = [], source: String?, tail = ""
        func has(_ id: String) -> Bool { more.contains(id) }
        var isFile: Bool { ["txt", "md", "csv", "pdf", "json"].contains(to) }
        func word(_ id: String, _ n: Int = 0) -> String? { values[id].flatMap { $0.count > n ? $0[n].word : nil } }
    }
    struct Topic: Identifiable {
        var title: String, icon: Icon, ink: NSColor, lead: String
        /// What the first list is about. Of it, and of where the text goes, there is always one chosen.
        var asks: String, what: [Way]
        var to: [Way] = [], had: [Way] = [], more: [Way] = []
        var begins: String
        /// What goes in and what comes out, with the names they have in the command.
        var art: (Picks) -> [(GuideArt, String)]
        var answer: @MainActor (Picks) -> String
        var id: String { title }
        var ways: [Way] { what + to + had + more }
        var first: Picks { Picks(what: what[0].id, to: to.first?.id ?? "") }

        func command(_ p: Picks) -> String {
            func said(_ way: Way) -> String { way.parts(p).map(\.text).joined() }
            let way = said(what.first { $0.id == p.what } ?? what[0])
            // What gives Pluck a picture stands before it.
            let start = way.hasSuffix("|") ? "\(way) \(begins)" : "\(begins) \(way)"
            return ([start, to.first { $0.id == p.to }.map(said) ?? ""] + (had + more).filter { p.has($0.id) }.map(said) + p.others + [p.tail]).filter { !$0.isEmpty }.joined(separator: " ")
                .replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespaces)
        }
        /// What doesn't go with the rest any more goes, and what the rest can't do without comes.
        func tidied(_ p: Picks) -> Picks {
            var p = p
            if let way = to.first(where: { $0.id == p.to }), way.missing(p) != nil { p.to = "dir" }
            for way in had + more where p.has(way.id) && way.missing(p) != nil { p.more.remove(way.id) }
            if p.what == "watch", ["txt", "md", "csv"].contains(p.to) { p.more.insert("add") }
            return p
        }
        /// Chosen with a click: the one in place of the other, or one more, and whatever it brings along.
        func picking(_ id: String, _ p: Picks) -> Picks {
            var p = p
            if what.contains(where: { $0.id == id }) { p.what = id } else if to.contains(where: { $0.id == id }) {
                // The same name with another ending.
                if let old = p.values[p.to]?.first, p.isFile, old.raw == old.word, case let stem = (old.word as NSString).deletingPathExtension, !stem.isEmpty, ["txt", "md", "csv", "pdf", "json"].contains(id) { p.values[id] = [Value(raw: "\(stem).\(id)", word: "\(stem).\(id)")] }
                p.to = id
            } else if p.more.remove(id) == nil {
                for r in Guide.rivals where r.contains(id) { p.more.subtract(r) }
                let way = (had + more).first { $0.id == id }
                if way?.missing(p) != nil { way?.brings?.change(&p) }
                p.more.insert(id)
            }
            return tidied(p)
        }
        /// What there is to try: each pair of the first two lists, alone, with every option that goes with it, and with all of them at once.
        var all: [Picks] {
            what.flatMap { w in
                (to.isEmpty ? [""] : to.map(\.id)).flatMap { t -> [Picks] in
                    let p = tidied(Picks(what: w.id, to: t))
                    if p.to != t { return [] }
                    let fit = (had + more).filter { $0.missing(p) == nil }.map(\.id), every = fit.filter { !["replace", "codes"].contains($0) }
                    func with(_ m: Set<String>) -> Picks { var q = p; for r in Guide.rivals where !r.isDisjoint(with: m) { q.more.subtract(r) }; q.more.formUnion(m); return tidied(q) }
                    return [p] + fit.map { with([$0]) }.filter { $0 != p && !($0.has("add") && $0.has("replace")) } + (every.count > 1 ? [with(Set(every))] : [])
                }
            }
        }
    }

    /// As many lines and letters as there is room for below the command.
    static let lines = 4, letters = 64
    /// One of them at most.
    static let rivals: [Set<String>] = [["add", "replace"], ["formula", "codes"]]

    private static let note = "Milk, eggs, bread\nCall Anna at 5", sign = "No swimming\nafter sunset", boat = "The boat left before sunrise."
    private static let plain = "Not for a spreadsheet or a searchable PDF.", selected = "Only for an area you select.", watched = "Not while a folder is watched: new text goes on at the end."
    private static func asking(_ why: String, _ when: String...) -> Way { Way("yes", "--yes", "Don’t ask first") { when.contains($0.what) ? nil : why } }
    private static func version(_ by: Int) -> String {
        let n = Updater.number.split(separator: ".").compactMap { Int($0) }
        return n.count < 2 ? Updater.number : "\(n[0]).\(max(0, n[1] + by)).0"
    }
    private static func file(_ p: Picks, _ id: String, _ example: String) -> String { p.word(id).map { ($0 as NSString).lastPathComponent } ?? example }
    /// A PDF as long as it has to be for the pages somebody types, and at least twelve.
    private static func pages(_ p: Picks) -> [Int] {
        let typed = p.has("pages") ? p.word("pages") ?? "2-5,9" : "1-12", most = typed.split { !$0.isNumber }.compactMap { Int($0) }.max() ?? 0
        return (try? Pages(typed).among(max(12, min(most, 99_999)))) ?? []
    }
    @MainActor private static func groups(_ rows: (Knob) -> [(String, [String])]) -> [MenuGroup] {
        ["General", "Text", "Clean Up", "History", "Updates"].map { g in MenuGroup(title: g, rows: Knobs.all.filter { $0.group == g }.flatMap(rows)) }.filter { !$0.rows.isEmpty }
    }
    @MainActor private static func knob(_ p: Picks) -> Knob { Knobs.all.first { $0.name == (p.word(p.what) ?? "tables").lowercased() } ?? Knobs.all.first { $0.name == "tables" }! }

    @MainActor static let topics: [Topic] = [
        Topic(title: "Read files", icon: .text, ink: Ink.yellow, lead: "Get the text out of pictures and PDFs.", asks: "What to read",
              what: [Way("pic", "[picture.png]", "A picture"), Way("doc", "[document.pdf]", "A PDF"), Way("folder", "[folder]", "Everything in a folder"),
                     Way("clip", "clipboard", "The picture you copied"), Way("web", "curl -s [address] |", "A picture from the web"), Way("watch", "watch [folder]", "New pictures, as they arrive")],
              to: [Way("here", "", "Stays in Terminal"), Way("copy", "--copy", "The clipboard"), Way("save", "--save", "History"), Way("txt", "-o [text.txt]", "A text file"), Way("md", "-o [text.md]", "Markdown"),
                   Way("csv", "-o [table.csv]", "A spreadsheet, for tables"), Way("pdf", "-o [searchable.pdf]", "A PDF you can search") { $0.what == "watch" ? watched : nil },
                   Way("json", "-o [text.json]", "Data for programs") { $0.what == "watch" ? watched : nil }, Way("dir", "-o [texts]/", "A file for each, in a folder")],
              had: [Way("add", "--add", "Add to it", brings: ("Chooses a text file too.", { $0.to = "txt" })) { ["copy", "txt", "md", "csv"].contains($0.to) ? nil : "Only for the clipboard, or a file of text or tables." },
                    Way("replace", "--replace", "Replace it", brings: ("Chooses a text file too.", { if $0.what == "watch" { $0.what = "folder" }; if !$0.isFile { $0.to = "txt" } })) { $0.what == "watch" ? watched : $0.isFile ? nil : "Only for a file." }],
              more: [Way("pages", "--pages [2-5,9]", "Only some pages", brings: ("Chooses a PDF too.", { $0.what = "doc" })) { $0.what == "doc" ? nil : "Only for a PDF." },
                     Way("deep", "--subfolders", "Folders inside it too", brings: ("Chooses a folder too.", { $0.what = "folder" })) { ["folder", "watch"].contains($0.what) ? nil : "Only for a folder." },
                     Way("language", "--language [english]", "In one language", menu: { [MenuGroup(title: "", rows: Tongue.all.map { ($0.name, [typed($0.name.contains(",") ? $0.code : $0.name.lowercased())]) })] }),
                     Way("fast", "--fast", "Faster, a little less careful"), Way("join", "--no-line-breaks", "Without line breaks"),
                     Way("formula", "--formula", "A formula, as LaTeX") { ["csv", "pdf"].contains($0.to) ? plain : nil },
                     Way("codes", "--codes", "Only the QR code") { ["csv", "pdf"].contains($0.to) ? plain : nil }],
              begins: "pluck", art: { p in
                  let named = p.what == "web" ? "the web" : p.what == "clip" ? "Clipboard" : (p.values[p.what]?.count ?? 0) > 1 ? "\(p.values[p.what]!.count) files" : file(p, p.what, ["doc": "document.pdf", "folder": "folder", "watch": "folder"][p.what] ?? "picture.png")
                  let from: GuideArt = p.has("codes") ? .code : p.has("formula") ? .formula : ["doc": .pages(Set(pages(p))), "folder": .folder, "clip": .clipboard(false), "web": .web, "watch": .watch][p.what] ?? .note
                  let end: GuideArt = switch p.to { case "copy": .clipboard(p.has("add")); case "save": .history; case "dir": .files; case "json": .json; case "here": p.has("formula") ? .latex : .text; default: p.has("add") ? .added : .file(p.to) }
                  let place = ["copy": "Clipboard", "save": "History", "here": "Terminal"][p.to] ?? file(p, p.to, ["txt": "text.txt", "md": "text.md", "csv": "table.csv", "pdf": "searchable.pdf", "json": "text.json", "dir": "texts"][p.to] ?? "")
                  return [(from, named), (end, place)]
              }, answer: { p in
                  if p.what == "watch" { return "Watching \(p.word("watch") ?? "folder"). Press ⌃C to stop." }
                  let count = pages(p).count, files = p.values[p.what]?.count ?? 1
                  var text = ["doc": "Chapter \(pages(p).first ?? 1)\n\(boat)" + (count > 1 ? "\n…" : ""), "folder": sign + "\n…"][p.what] ?? note
                  let isOne = ["formula", "codes", "join"].contains(where: p.has)
                  if p.has("join") { text = text.replacingOccurrences(of: "\n", with: " ") }
                  if p.has("formula") { text = "E = mc^{2}" }
                  if p.has("codes") { text = "https://example.com/ticket/4821" }
                  let much = isOne ? 1 : ["doc": 2 * count, "folder": 5][p.what] ?? 2 * files
                  let said = p.what == "doc" ? counted(count, "page") : p.what == "folder" ? "2 pictures" : files > 1 ? "\(files) pictures" : counted(much, "line")
                  let name = p.to == "dir" ? (p.word("dir") ?? "texts/") : file(p, p.to, ["txt": "text.txt", "md": "text.md", "csv": "table.csv", "pdf": "searchable.pdf", "json": "text.json"][p.to] ?? "")
                  switch p.to {
                  case "here": return text
                  case "copy": return "Copied \(counted(much, "line"))."
                  case "save": return text + "\nSaved in History."
                  case "dir": return (p.what == "folder" ? "2 files" : counted(files, "file")) + " → \(name)"
                  case "csv": return p.has("add") ? "1 table, 4 rows added to \(name)" : "1 table, 4 rows → \(name)"
                  default: return p.has("add") ? "\(said) added to \(name)" : "\(said) → \(name)"
                  }
              }),
        Topic(title: "Capture", icon: .capture, ink: Ink.cyan, lead: "Select an area of the screen. Its text comes back, and is copied too.", asks: "What to capture",
              what: [Way("new", "", "An area you select"), Way("last", "--last", "The same area as last time")],
              more: [Way("join", "--no-line-breaks", "Without line breaks"), Way("formula", "--formula", "A formula, as LaTeX"), Way("add", "--add", "Add to what you copied last") { $0.what == "new" ? $0.has("file") ? "With a file, --add goes on at its end. Type it if you want that." : nil : selected },
                     Way("unsaved", "--no-save", "Leave it out of History") { $0.what == "new" ? nil : selected }, Way("file", "-o [notes.txt]", "Into a file too")],
              begins: "pluck capture", art: { p in
                  [(p.has("formula") ? .formula : p.what == "last" ? .again : .screen, "the screen"), p.has("file") ? (.file("txt"), file(p, "file", "notes.txt")) : (p.has("formula") ? .latex : p.what == "last" ? .text : .clipboard(p.has("add")), p.what == "last" ? "Terminal" : "Clipboard")]
              }, answer: { $0.has("file") ? $0.what == "last" ? "1 line → \(file($0, "file", "notes.txt"))" : "Saved in \($0.word("file") ?? "notes.txt")." : $0.has("formula") ? "E = mc^{2}" : "Meeting moved to 3 PM" }),
        Topic(title: "History", icon: .history, ink: Ink.violet, lead: "What you captured. Touch ID or your password opens it.", asks: "What to do",
              what: [Way("all", "", "See the newest first"), Way("find", "[milk]", "Find one by a word"), Way("show", "show [2]", "See all of one"), Way("copy", "copy [2]", "Copy one"), Way("pin", "pin [2]", "Pin one, so it stays"),
                     Way("unpin", "unpin [2]", "Unpin it"), Way("delete", "delete [2]", "Delete one"), Way("clear", "clear", "Delete all that isn’t pinned")],
              more: [Way("file", "-o [captures.md]", "Into a file") { ["all", "find", "show"].contains($0.what) ? nil : "Only for what you see." }, Way("pinned", "--pinned-too", "The pinned ones too") { $0.what == "clear" ? nil : "Only for deleting all." }, asking("Only for deleting.", "delete", "clear")],
              begins: "pluck history", art: { p in
                  if p.has("file") { return [(.history, "History"), (.file("md"), file(p, "file", "captures.md"))] }
                  return ["find": [(.found, "History")], "show": [(.history, "History"), (.text, "Terminal")], "copy": [(.history, "History"), (.clipboard(false), "Clipboard")], "pin": [(.pin, "")], "unpin": [(.pin, "")], "delete": [(.bin, "")], "clear": [(.history, "History"), (.bin, "")]][p.what] ?? [(.history, "History")]
              }, answer: { p in
                  if p.has("file") { return "Saved in \(p.word("file") ?? "captures.md")." }
                  let count = p.has("pinned") ? "3 captures" : "2 captures", many = max(1, (try? Pages(p.word(p.what) ?? "2").among(99_999))?.count ?? 1)
                  switch p.what {
                  case "find": return p.values["find"].map { "3  11:21 AM  The capture with “\($0.map(\.word).joined(separator: " "))” in it" } ?? "3  11:21 AM  Milk, eggs, bread Call Anna at 5"
                  case "show": return sign
                  case "copy": return "Copied \(counted(many, "capture"))."
                  case "pin", "unpin": return "\(counted(many, "capture")) \(p.what)ned."
                  case "delete": return p.has("yes") ? "\(counted(many, "capture")) deleted." : many > 1 ? "Delete \(many) captures? [y/N]" : "Delete “No swimming after sunset”? [y/N]"
                  case "clear": return p.has("yes") ? "\(count) deleted." : "Delete \(count)?\(p.has("pinned") ? "" : " 1 pinned one stays.") [y/N]"
                  default: return "1  4:12 PM   Coffee 4.50 Bagel 3.20 Total 7.70\n2  3:58 PM   No swimming after sunset\n3  11:21 AM  Milk, eggs, bread Call Anna at 5"
                  }
              }),
        Topic(title: "Settings", icon: .gear, ink: Ink.magenta, lead: "Everything the Settings window has. The open app changes at once.", asks: "What to do",
              what: [Way("all", "", "See all of them"), Way("one", "[tables]", "Look at one", menu: { groups { [($0.says, [$0.name])] } }),
                     Way("change", "[tables] [markdown]", "Change one", menu: { Knobs.all.filter { !$0.choices.isEmpty }.map { k in MenuGroup(title: k.says, rows: k.choices.map { ($0, [k.name, $0]) }) } }),
                     Way("shortcut", "shortcut [capture] [ctrl+1]", "Set a shortcut", menu: { [MenuGroup(title: "", rows: Knobs.shortcutNames.map { ($0.title, [$0.name]) })] }), Way("app", "skip-apps add [Safari]", "Leave an app out"),
                     Way("export", "export [mac.plucksettings]", "Save them in a file"), Way("import", "import [mac.plucksettings]", "Bring them in"), Way("reset", "reset [tables]", "Put one back", menu: { groups { [($0.says, [$0.name])] } }), Way("everything", "reset all", "Put all of them back")],
              more: [asking("Only for bringing in, or putting all back.", "import", "everything")],
              begins: "pluck settings", art: { p in ["one": [(.slider, "")], "change": [(.slider, "")], "shortcut": [(.keys(Knobs.keys(p.values["shortcut"]?.dropFirst().map(\.word).joined(separator: "+") ?? "ctrl+1")), "")], "app": [(.app, "")], "export": [(.sliders, "Settings"), (.mac, file(p, "export", "mac.plucksettings"))], "import": [(.mac, file(p, "import", "mac.plucksettings")), (.sliders, "Settings")], "reset": [(.back, "")], "everything": [(.back, "")]][p.what] ?? [(.sliders, "Settings")] }, answer: { p in
                  let k = knob(p)
                  switch p.what {
                  case "one": return "\(k.name)  \(k.standard)\n\(k.says)" + (k.choices.isEmpty ? "" : ". Can be: \(k.choices.joined(separator: ", "))")
                  case "change":
                      let new = p.values["change"].map { $0.dropFirst().map(\.word).joined(separator: k.choices.isEmpty ? " " : "-").lowercased() } ?? "markdown"
                      return new == k.standard ? "\(k.name) is \(new) already" : "\(k.name): \(k.standard) → \(new)"
                  case "shortcut": return "\(Knobs.title(ofShortcut: p.word("shortcut") ?? "capture")): \(Knobs.symbols(p.values["shortcut"]?.dropFirst().map(\.word).joined(separator: "+") ?? "ctrl+1"))"
                  case "app": return "skip-apps: \(counted(p.values["app"]?.count ?? 1, "entry", "entries"))"
                  case "export": return "Saved in \(p.word("export") ?? "mac.plucksettings")."
                  case "import": return "Copy tables as: Markdown\n" + (p.has("yes") ? "Settings imported." : "Change 1 setting? [y/N]")
                  case "reset": return "\(k.name): \(k.standard)"
                  case "everything": return "tables: markdown → text\n" + (p.has("yes") ? "Done." : "Reset 1 setting? Lists and shortcuts stay. [y/N]")
                  default: return "General\n  start-at-login   off         Start at login\n  menu-icon        on          Show menu bar icon\n  …"
                  }
              }),
        Topic(title: "Updates", icon: .update, ink: Ink.teal, lead: "Goes online only when you ask.", asks: "What to do",
              what: [Way("look", "update --check", "Look for a new version"), Way("get", "update", "Get it"), Way("back", "update --back", "Go back one version"), Way("skip", "update --skip", "Leave the newest one out"), Way("news", "changelog", "See what changed")],
              more: [asking("Only for going back.", "back")],
              begins: "pluck", art: { ["look": [(.web, "GitHub"), (.news, "")], "get": [(.web, "GitHub"), (.mac, "this Mac")], "back": [(.back, "")]][$0.what] ?? [(.news, "")] }, answer: { p in
                  switch p.what {
                  case "get": return "Pluck \(version(1)) is out. You have \(Updater.number).\n  …\nPluck \(version(1)) is installed."
                  case "back": return p.has("yes") ? "Pluck \(version(-1)) is installed." : "Go back to Pluck \(version(-1))? [y/N]"
                  case "skip": return "Pluck \(version(1)) is skipped. The next one won’t be."
                  case "news": return "Pluck \(Updater.number)\n  New: …\n  Improved: …"
                  default: return "Pluck \(Updater.number) is the newest version."
                  }
              }),
        Topic(title: "Extra readers", icon: .cleanUp, ink: Ink.green, lead: "Two downloads for what is hard to read. Pluck works without them.", asks: "What to do",
              what: [Way("all", "", "See which are here"), Way("get", "get [handwriting]", "Get one", menu: { readers }), Way("remove", "remove [handwriting]", "Remove one", menu: { readers })],
              more: [asking("Only for getting and removing.", "get", "remove")],
              begins: "pluck models", art: { ["get": [(.web, "online"), (.reader, $0.word("get") ?? "handwriting")], "remove": [(.reader, $0.word("remove") ?? "handwriting"), (.bin, "")]][$0.what] ?? [(.reader, "")] }, answer: { p in
                  let isFormulas = p.word(p.what)?.lowercased() == "formulas", name = isFormulas ? "Formulas" : "Handwriting", size = isFormulas ? "59 MB" : "1.8 GB"
                  switch p.what {
                  case "get": return p.has("yes") ? "\(name) is ready." : "\(size) from \(isFormulas ? "GitHub" : "Hugging Face"). Download? [y/N]"
                  case "remove": return p.has("yes") ? "\(name) is removed." : "Remove \(name.lowercased())? It frees \(size). [y/N]"
                  default: return "handwriting  not here  1.8 GB  reads messy writing and Persian\nformulas     not here  59 MB   reads equations as LaTeX"
                  }
              }),
        Topic(title: "Pluck", icon: .info, ink: Ink.grey, lead: "The app itself, and where to find more.", asks: "What to do",
              what: [Way("status", "status", "Check that everything works"), Way("languages", "languages", "See the languages it reads"), Way("open", "open [settings]", "Open a window", menu: { [MenuGroup(title: "", rows: ["Settings", "History", "Guide"].map { ($0, [$0.lowercased()]) })] }),
                     Way("quit", "quit", "Quit the app"), Way("help", "help", "Help in Terminal"), Way("about", "help [capture]", "Help about one command", menu: { [MenuGroup(title: "", rows: Help.order.map { ($0, [$0]) })] }), Way("everything", "help all", "Every command and option")],
              begins: "pluck", art: { ["status": [(.ticks, "")], "languages": [(.languages, "")], "quit": [(.quit, "")], "help": [(.terminal, "Terminal")], "about": [(.terminal, "Terminal")], "everything": [(.terminal, "Terminal"), (.news, "")]][$0.what] ?? [(.window, "")] }, answer: { p in
                  switch p.what {
                  case "status": return "Pluck             \(Updater.number), open\nScreen recording  allowed\nAccessibility     allowed\n…"
                  case "languages": return "Afrikaans             Afrikaans\nAlbanian              Shqip\nArabic                العربية\n…"
                  case "quit": return "Pluck is closed."
                  case "about": return "Everything about pluck \(p.word("about") ?? "capture"), and its options."
                  case "help", "everything": return "Read\n  pluck picture.png              one picture, or a PDF\n  pluck *.png                    several\n  …"
                  default: return "The window opens. Terminal says nothing."
                  }
              }),
    ]
    private static let readers = [MenuGroup(title: "", rows: [("Messy handwriting, 1.8 GB", ["handwriting"]), ("Formulas, 59 MB", ["formulas"])])]
}
