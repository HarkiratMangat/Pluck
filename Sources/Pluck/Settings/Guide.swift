import SwiftUI

/// The guide to the command: whoever reads it says what they want, and the command writes itself. What Terminal answers here is what the
/// command really answers, with files of these names. docs/design.md, "The guide".
enum Guide {
    /// One thing to choose, and what it types. What stands in [ ] is an example.
    struct Way: Identifiable {
        var id: String, typed: String, says: String
        /// Why it can't be chosen with the rest, when it can't.
        var missing: (Picks) -> String? = { _ in nil }
        init(_ id: String, _ typed: String, _ says: String, missing: @escaping (Picks) -> String? = { _ in nil }) { (self.id, self.typed, self.says, self.missing) = (id, typed, says, missing) }
    }
    struct Picks: Equatable {
        var what: String, to = "", more: Set<String> = []
        func has(_ id: String) -> Bool { more.contains(id) }
        var isFile: Bool { ["txt", "md", "csv", "pdf", "json"].contains(to) }
    }
    struct Topic: Identifiable {
        var title: String, icon: Icon, ink: NSColor, lead: String
        /// What the first list is about. Of it, and of where the text goes, there is always one chosen.
        var asks: String, what: [Way]
        var to: [Way] = [], had: [Way] = [], more: [Way] = []
        /// What stands before and after the first choice.
        var begins: String
        var art: (Picks) -> [GuideArt]
        var answer: (Picks) -> String
        var id: String { title }
        var first: Picks { Picks(what: what[0].id, to: to.first?.id ?? "") }

        func command(_ p: Picks) -> String {
            let way = what.first { $0.id == p.what }!.typed
            // What gives Pluck a picture stands before it.
            let start = way.hasSuffix("|") ? "\(way) \(begins)" : "\(begins) \(way)"
            return ([start, to.first { $0.id == p.to }?.typed ?? ""] + (had + more).filter { p.has($0.id) }.map(\.typed)).filter { !$0.isEmpty }.joined(separator: " ").trimmingCharacters(in: .whitespaces)
        }
        /// Without what doesn't go with the rest any more.
        func tidied(_ p: Picks) -> Picks {
            var p = p
            for way in had + more where p.has(way.id) && way.missing(p) != nil { p.more.remove(way.id) }
            return p
        }
        /// What there is to try: each pair of the first two lists, alone, with every option that goes with it, and with all of them at once.
        var all: [Picks] {
            what.flatMap { w in
                (to.isEmpty ? [""] : to.map(\.id)).flatMap { t -> [Picks] in
                    let p = Picks(what: w.id, to: t)
                    let fit = (had + more).filter { $0.missing(p) == nil }.map(\.id), every = fit.filter { !["replace", "codes"].contains($0) }
                    return [p] + fit.map { Picks(what: w.id, to: t, more: [$0]) } + (every.count > 1 ? [Picks(what: w.id, to: t, more: Set(every))] : [])
                }
            }
        }
    }

    /// As many lines and letters as there is room for below the command.
    static let lines = 4, letters = 64

    private static let note = "Milk, eggs, bread\nCall Anna at 5", sign = "No swimming\nafter sunset", boat = "The boat left before sunrise."
    private static let asks = Way("yes", "--yes", "Don’t ask first")
    private static func asking(_ said: String, _ when: String...) -> Way { Way(asks.id, asks.typed, asks.says) { when.contains($0.what) ? nil : said } }
    private static let plain = "Not for a spreadsheet or a searchable PDF.", selected = "Only for an area you select."
    /// One of them at most.
    static let rivals: [Set<String>] = [["add", "replace"], ["formula", "codes"]]
    private static func version(_ by: Int) -> String {
        let n = Updater.number.split(separator: ".").compactMap { Int($0) }
        return n.count < 2 ? Updater.number : "\(n[0]).\(max(0, n[1] + by)).0"
    }

    @MainActor static let topics: [Topic] = [
        Topic(title: "Read files", icon: .text, ink: Ink.yellow, lead: "Get the text out of pictures and PDFs.", asks: "What to read",
              what: [Way("pic", "[picture.png]", "A picture"), Way("pdf", "[document.pdf]", "A PDF"), Way("folder", "[folder]", "Everything in a folder"),
                     Way("clip", "clipboard", "The picture you copied"), Way("web", "curl -s [address] |", "A picture from the web"), Way("watch", "watch [folder]", "New pictures, as they arrive")],
              to: [Way("here", "", "Stays in Terminal"), Way("copy", "--copy", "The clipboard"), Way("save", "--save", "History"), Way("txt", "-o [text.txt]", "A text file"), Way("md", "-o [text.md]", "Markdown"),
                   Way("csv", "-o [table.csv]", "A spreadsheet, for tables"), Way("pdf", "-o [searchable.pdf]", "A PDF you can search"), Way("json", "-o [text.json]", "Data for programs"), Way("dir", "-o [texts]/", "A file for each, in a folder")],
              had: [Way("add", "--add", "Add to it") { ["copy", "txt", "md", "csv"].contains($0.to) ? nil : "Only for the clipboard, or a file of text or tables." },
                    Way("replace", "--replace", "Replace it") { $0.isFile ? nil : "Only for a file." }],
              more: [Way("pages", "--pages [2-5,9]", "Only some pages") { $0.what == "pdf" ? nil : "Only for a PDF." }, Way("deep", "--subfolders", "Folders inside it too") { ["folder", "watch"].contains($0.what) ? nil : "Only for a folder." },
                     Way("language", "--language [english]", "In one language"), Way("fast", "--fast", "Faster, a little less careful"), Way("join", "--no-line-breaks", "Without line breaks"),
                     Way("formula", "--formula", "A formula, as LaTeX") { ["csv", "pdf"].contains($0.to) ? plain : nil },
                     Way("codes", "--codes", "Only the QR code") { ["csv", "pdf"].contains($0.to) ? plain : nil }],
              begins: "pluck", art: { p in
                  let from: GuideArt = p.has("codes") ? .code : p.has("formula") ? .formula : ["pdf": .pages(p.has("pages") ? [2, 3, 4, 5] : [1, 2, 3, 4, 5, 6]), "folder": .folder, "clip": .clipboard(false), "web": .web, "watch": .watch][p.what] ?? .note
                  let end: GuideArt = switch p.to { case "copy": .clipboard(p.has("add")); case "save": .history; case "dir": .files; case "json": .json; case "here": p.has("formula") ? .latex : .text; default: p.has("add") ? .added : .file(p.to) }
                  return [from, end]
              }, answer: { p in
                  if p.what == "watch" { return "Watching folder. Press ⌃C to stop." }
                  var text = ["pdf": p.has("pages") ? "Chapter 2\n\(boat)\n…" : "Chapter 1\n\(boat)\n…", "folder": sign + "\n…"][p.what] ?? note
                  let isOne = ["formula", "codes", "join"].contains(where: p.has)
                  if p.has("join") { text = text.replacingOccurrences(of: "\n", with: " ") }
                  if p.has("formula") { text = "E = mc^{2}" }
                  if p.has("codes") { text = "https://example.com/ticket/4821" }
                  let count = isOne ? 1 : ["pdf": p.has("pages") ? 10 : 24, "folder": 5][p.what] ?? 2, pages = p.has("pages") ? 5 : 12
                  let much = p.what == "pdf" ? "\(pages) pages" : p.what == "folder" ? "2 pictures" : counted(count, "line"), file = ["txt": "text.txt", "md": "text.md", "pdf": "searchable.pdf", "json": "text.json"][p.to] ?? ""
                  switch p.to {
                  case "here": return text
                  case "copy": return "Copied \(counted(count, "line"))."
                  case "save": return text + "\nSaved in History."
                  case "dir": return (p.what == "folder" ? "2 files" : "1 file") + " → texts/"
                  case "csv": return p.has("add") ? "1 table, 4 rows added to table.csv" : "1 table, 4 rows → table.csv"
                  default: return p.has("add") ? "\(much) added to \(file)" : "\(much) → \(file)"
                  }
              }),
        Topic(title: "Capture", icon: .capture, ink: Ink.cyan, lead: "Select an area of the screen, and its text comes back. It is copied too.", asks: "What to capture",
              what: [Way("new", "", "An area you select"), Way("last", "--last", "The same area as last time")],
              more: [Way("join", "--no-line-breaks", "Without line breaks"), Way("formula", "--formula", "A formula, as LaTeX"), Way("add", "--add", "Add to what you copied last") { $0.what == "new" ? nil : selected },
                     Way("unsaved", "--no-save", "Leave it out of History") { $0.what == "new" ? nil : selected }, Way("file", "-o [notes.txt]", "Into a file too")],
              begins: "pluck capture", art: { p in
                  [p.has("formula") ? .formula : p.what == "last" ? .again : .screen, p.has("file") ? .file("txt") : p.has("formula") ? .latex : p.what == "last" ? .text : .clipboard(p.has("add"))]
              }, answer: { $0.has("file") ? $0.what == "last" ? "1 line → notes.txt" : "Saved in notes.txt." : $0.has("formula") ? "E = mc^{2}" : "Meeting moved to 3 PM" }),
        Topic(title: "History", icon: .history, ink: Ink.violet, lead: "What you captured. Touch ID or your password opens it, for ten minutes in this window.", asks: "What to do",
              what: [Way("all", "", "See the newest first"), Way("find", "[milk]", "Find one by a word"), Way("show", "show [2]", "See all of one"), Way("copy", "copy [2]", "Copy one"), Way("pin", "pin [2]", "Pin one, so it stays"),
                     Way("unpin", "unpin [2]", "Unpin it"), Way("delete", "delete [2]", "Delete one"), Way("clear", "clear", "Delete all that isn’t pinned")],
              more: [Way("file", "-o [captures.md]", "Into a file") { ["all", "find", "show"].contains($0.what) ? nil : "Only for what you see." }, Way("pinned", "--pinned-too", "The pinned ones too") { $0.what == "clear" ? nil : "Only for deleting all." }, asking("Only for deleting.", "delete", "clear")],
              begins: "pluck history", art: { p in
                  if p.has("file") { return [.history, .file("md")] }
                  return ["find": [.found], "show": [.history, .text], "copy": [.history, .clipboard(false)], "pin": [.pin], "unpin": [.pin], "delete": [.bin], "clear": [.history, .bin]][p.what] ?? [.history]
              }, answer: { p in
                  if p.has("file") { return "Saved in captures.md." }
                  let count = p.has("pinned") ? "3 captures" : "2 captures"
                  switch p.what {
                  case "find": return "3  11:21 AM  Milk, eggs, bread Call Anna at 5"
                  case "show": return sign
                  case "copy": return "Copied 1 capture."
                  case "pin", "unpin": return "1 capture \(p.what)ned."
                  case "delete": return p.has("yes") ? "1 capture deleted." : "Delete “No swimming after sunset”? [y/N]"
                  case "clear": return p.has("yes") ? "\(count) deleted." : "Delete \(count)?\(p.has("pinned") ? "" : " 1 pinned one stays.") [y/N]"
                  default: return "1  4:12 PM   Coffee 4.50 Bagel 3.20 Total 7.70\n2  3:58 PM   No swimming after sunset\n3  11:21 AM  Milk, eggs, bread Call Anna at 5"
                  }
              }),
        Topic(title: "Settings", icon: .gear, ink: Ink.magenta, lead: "Everything the Settings window has. The open app changes at once.", asks: "What to do",
              what: [Way("all", "", "See all of them"), Way("one", "tables", "Look at one"), Way("change", "tables [markdown]", "Change one"), Way("shortcut", "shortcut capture [cmd+shift+1]", "Set a shortcut"), Way("app", "skip-apps add [Safari]", "Leave an app out"),
                     Way("export", "export [mac.plucksettings]", "Save them in a file"), Way("import", "import [mac.plucksettings]", "Bring them in"), Way("reset", "reset tables", "Put one back"), Way("everything", "reset all", "Put all of them back")],
              more: [asking("Only for bringing in, or putting all back.", "import", "everything")],
              begins: "pluck settings", art: { ["one": [.slider], "change": [.slider, .table], "shortcut": [.keys], "app": [.app], "export": [.sliders, .mac], "import": [.mac, .sliders], "reset": [.back], "everything": [.back]][$0.what] ?? [.sliders] }, answer: { p in
                  switch p.what {
                  case "one": return "tables  text\nCopy tables as. Can be: text, tabs, csv, markdown"
                  case "change": return "tables: text → markdown"
                  case "shortcut": return "Capture Text: ⇧⌘1"
                  case "app": return "skip-apps: 1 entry"
                  case "export": return "Saved in mac.plucksettings."
                  case "import": return "Copy tables as: Markdown\n" + (p.has("yes") ? "Settings imported." : "Change 1 setting? [y/N]")
                  case "reset": return "tables: text"
                  case "everything": return "tables: markdown → text\n" + (p.has("yes") ? "Done." : "Reset 1 setting? Lists and shortcuts stay. [y/N]")
                  default: return "General\n  start-at-login   off         Start at login\n  menu-icon        on          Show menu bar icon\n  …"
                  }
              }),
        Topic(title: "Updates", icon: .update, ink: Ink.teal, lead: "Goes online only when you ask.", asks: "What to do",
              what: [Way("look", "update --check", "Look for a new version"), Way("get", "update", "Get it"), Way("back", "update --back", "Go back one version"), Way("skip", "update --skip", "Leave the newest one out"), Way("news", "changelog", "See what changed")],
              more: [asking("Only for going back.", "back")],
              begins: "pluck", art: { ["look": [.web, .news], "get": [.web, .mac], "back": [.back]][$0.what] ?? [.news] }, answer: { p in
                  switch p.what {
                  case "get": return "Pluck \(version(1)) is out. You have \(Updater.number).\n  …\nPluck \(version(1)) is installed."
                  case "back": return p.has("yes") ? "Pluck \(version(-1)) is installed." : "Go back to Pluck \(version(-1))? [y/N]"
                  case "skip": return "Pluck \(version(1)) is skipped. The next one won’t be."
                  case "news": return "Pluck \(Updater.number)\n  New: …\n  Improved: …"
                  default: return "Pluck \(Updater.number) is the newest version."
                  }
              }),
        Topic(title: "Extra readers", icon: .cleanUp, ink: Ink.green, lead: "Two downloads for what is hard to read. Pluck works without them.", asks: "What to do",
              what: [Way("all", "", "See which are here"), Way("handwriting", "get [handwriting]", "Get one for messy writing"), Way("formulas", "get [formulas]", "Get one for formulas"), Way("remove", "remove [formulas]", "Remove one")],
              more: [asking("Only for getting and removing.", "handwriting", "formulas", "remove")],
              begins: "pluck models", art: { ["handwriting": [.web, .reader], "formulas": [.web, .reader], "remove": [.reader, .bin]][$0.what] ?? [.reader] }, answer: { p in
                  switch p.what {
                  case "handwriting": return p.has("yes") ? "Handwriting is ready." : "1.8 GB from Hugging Face. Download? [y/N]"
                  case "formulas": return p.has("yes") ? "Formulas is ready." : "59 MB from GitHub. Download? [y/N]"
                  case "remove": return p.has("yes") ? "Formulas is removed." : "Remove formulas? It frees 59 MB. [y/N]"
                  default: return "handwriting  not here  1.8 GB  reads messy writing and Persian\nformulas     not here  59 MB   reads equations as LaTeX"
                  }
              }),
        Topic(title: "Pluck", icon: .info, ink: Ink.grey, lead: "The app itself, and where to find more.", asks: "What to do",
              what: [Way("status", "status", "Check that everything works"), Way("languages", "languages", "See the languages it reads"), Way("settings", "open settings", "Open Settings"), Way("history", "open history", "Open History"), Way("guide", "open guide", "Open this guide"),
                     Way("quit", "quit", "Quit the app"), Way("help", "help", "Help in Terminal"), Way("everything", "help all", "Every command and option")],
              begins: "pluck", art: { ["status": [.ticks], "languages": [.languages], "quit": [.quit], "help": [.terminal], "everything": [.terminal, .news]][$0.what] ?? [.window] }, answer: { p in
                  switch p.what {
                  case "status": return "Pluck             \(Updater.number), open\nScreen recording  allowed\nAccessibility     allowed\n…"
                  case "languages": return "Afrikaans             Afrikaans\nAlbanian              Shqip\nArabic                العربية\n…"
                  case "quit": return "Pluck is closed."
                  case "help", "everything": return "Read\n  pluck picture.png              one picture, or a PDF\n  pluck *.png                    several\n  …"
                  default: return "The window opens. Terminal says nothing."
                  }
              }),
    ]
}
