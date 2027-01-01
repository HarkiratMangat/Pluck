import AppKit
import PluckCore

/// Why a command can't go on. What it says is for the person who typed it.
struct Complaint: Error {
    var text: String, code: Int32 = 1
    init(_ text: String) { self.text = text }
    /// Something was typed that Pluck doesn't know.
    init(typed text: String) { self.text = text; code = 64 }
}

/// The options of each command, for the command itself and for the guide that writes it.
struct Known {
    /// `values` are followed by something. `either` can be turned round.
    var values: Set<String> = [], switches: Set<String> = [], either: Set<String> = []
    static let read = Known(values: ["pages", "language", "tables", "output", "as"], switches: ["save", "subfolders", "formula", "codes", "accurate", "fast", "copy", "add", "replace", "quiet"],
                            either: Set(ReadJob.either.map(\.name) + ["read-codes", "handwriting"]))
    static let capture = Known(switches: ["formula", "add"], either: ["line-breaks", "save"])
    static let history = Known(values: ["as"], switches: ["yes", "pinned-too"])
    static let update = Known(switches: ["check", "back", "skip", "yes"]), models = Known(switches: ["yes"]), settings = Known(switches: ["yes", "add", "replace"])
    /// What `-o` brings along where the app answers.
    var intoFile: Known { Known(values: values.union(["output"]), switches: switches.union(["add", "replace", "quiet"]), either: either) }
}

/// What was typed, taken apart: names, and the options among them in any order.
struct Typed {
    private(set) var names: [String] = []
    private(set) var given: [String: String] = [:]
    private static let short = ["-o": "--output", "-h": "--help", "-q": "--quiet"]

    init(_ arguments: [String], _ known: Known) throws { try self.init(arguments, values: known.values, switches: known.switches, either: known.either) }
    /// `values` are followed by something, as in `--pages 3` or `--pages=3`. `either` can be turned round, as in `--no-emoji`.
    init(_ arguments: [String], values: Set<String> = [], switches: Set<String> = [], either: Set<String> = []) throws {
        var rest = arguments[...], isOver = false
        while let word = rest.popFirst() {
            if isOver || word == "-" || !word.hasPrefix("-") { names.append(word); continue }
            if word == "--" { isOver = true; continue }
            let parts = word.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init), option = Self.short[parts[0]] ?? parts[0]
            let name = String(option.drop { $0 == "-" }), positive = name.hasPrefix("no-") ? String(name.dropFirst(3)) : name
            if values.contains(name), option.hasPrefix("--") {
                guard let value = parts.count == 2 ? parts[1] : rest.popFirst(), !value.isEmpty else { throw Complaint(typed: "\(parts[0]) needs something after it. Try pluck help") }
                given[name] = value
            } else if option.hasPrefix("--"), parts.count == 1, switches.contains(name) { given[name] = "on" }
            else if option.hasPrefix("--"), parts.count == 1, either.contains(positive) { given[positive] = name == positive ? "on" : "off" }
            else { throw Complaint(typed: "there is no \(parts[0]) here. Try pluck help") }
        }
    }
    func has(_ name: String) -> Bool { given[name] == "on" }
    func isOn(_ name: String) -> Bool? { given[name].map { $0 == "on" } }
    subscript(_ name: String) -> String? { given[name] }
}

/// `pluck` in Terminal. The command is `Resources/pluck`, which starts Pluck with `--read`.
enum Command {
    static func run(_ arguments: [String]) async -> Int32 {
        do { return try await answer(arguments) }
        catch let c as Complaint { complain(c.text); return c.code }
        catch { complain(error.localizedDescription); return 1 }
    }

    /// The words that do something of their own. A file with such a name is read as `./history`.
    private static func answer(_ arguments: [String]) async throws -> Int32 {
        let rest = Array(arguments.dropFirst())
        switch arguments.first {
        case "--version": say(await MainActor.run { Updater.version }); return 0
        case "help": return try Help.show(rest.first)
        case "languages": languages(); return 0
        case "changelog": return try changelog(rest)
        case "clipboard": return try await read(rest, .clipboard)
        case "watch": return try await read(rest, .watch)
        case "capture" where rest.contains("--last"): return try await read(rest.filter { $0 != "--last" }, .lastArea)
        case "capture", "history", "update", "models", "open":
            if rest.contains("--help") || rest.contains("-h") { return try Help.show(arguments[0]) }
            let (words, output) = try Errand.split(rest)
            return try Errand.run([arguments[0]] + (arguments[0] == "history" ? kind(words, output) : words), output: output)
        case "settings": return try settings(rest)
        case "status":
            guard Line.reach() != nil else { say("Pluck \(Updater.number), not open. Open it: pluck open"); return 0 }
            return try Errand.run(["status"])
        case "quit":
            guard Line.reach() != nil else { note("Pluck isn’t open."); return 0 }
            _ = try Errand.run(["quit"])
            for _ in 0..<100 where Line.reach() != nil { usleep(50_000) }
            guard Line.reach() == nil else { throw Complaint("Pluck didn’t close") }
            note("Pluck is closed.")
            return 0
        default:
            if arguments.contains(where: { ["--help", "-h"].contains($0) }) || arguments.isEmpty && isatty(STDIN_FILENO) == 1 { return try Help.show(nil) }
            return try await read(arguments, .files)
        }
    }

    private static func read(_ arguments: [String], _ origin: ReadJob.Origin) async throws -> Int32 {
        if arguments.contains("--help") { return try Help.show("read") }
        var job = try await ReadJob(arguments, from: origin)
        return try await job.run()
    }

    /// A file says by its name what kind of text it wants.
    private static func kind(_ words: [String], _ output: Typed?) -> [String] {
        guard let path = output?["output"], !words.contains(where: { $0.hasPrefix("--as") }) else { return words }
        return words + ["--as", ["md": "markdown", "markdown": "markdown", "json": "json"][URL(fileURLWithPath: path).pathExtension.lowercased()] ?? "text"]
    }

    private static func settings(_ rest: [String]) throws -> Int32 {
        if rest.contains("--help") || rest.contains("-h") { return try Help.show("settings") }
        let typed = try? Typed(rest, switches: ["yes", "add", "replace"])
        switch rest.first {
        case "export":
            guard let typed, typed.names.count <= 2 else { throw Complaint(typed: "it is pluck settings export, and then a file") }
            let file = typed.names.dropFirst().first, output = try file.map { try Typed(["--output", $0] + (typed.has("replace") ? ["--replace"] : []), values: ["output"], switches: ["replace"]) }
            if let file { try Keep.check(file, adds: false, replaces: typed.has("replace")) }
            return try Errand.run(["settings", "export"], output: output)
        case "import":
            guard let typed, typed.names.count == 2 else { throw Complaint(typed: "it is pluck settings import, and then a file") }
            guard let data = try? Data(contentsOf: URL(fileURLWithPath: typed.names[1])) else { throw Complaint("\(typed.names[1]) can’t be opened") }
            guard data.count < 2_000_000 else { throw Complaint("\(typed.names[1]) isn’t a settings file") }
            return try Errand.run(["settings", "import"] + ["yes", "add", "replace"].filter(typed.has).map { "--\($0)" }, file: data)
        default: return try Errand.run(["settings"] + rest)
        }
    }

    // MARK: Words that only tell something

    private static func languages() {
        let widest = Tongue.all.map(\.name.count).max() ?? 0
        for t in Tongue.all { say(t.name.padding(toLength: widest + 2, withPad: " ", startingAt: 0) + t.own + (t.needsAccurate ? "  (only with --accurate)" : "")) }
    }

    private static func changelog(_ rest: [String]) throws -> Int32 {
        let all = Edition.own
        var shown = Array(all.prefix(1))
        if let word = rest.first {
            shown = word == "all" ? all : all.filter { $0.version == word }
            guard !shown.isEmpty else { throw Complaint("there was no version \(word). pluck changelog all shows every one") }
        }
        for (i, e) in shown.enumerated() {
            say((i > 0 ? "\n" : "") + "Pluck \(e.version)" + (e.date.map { ", \($0)" } ?? ""))
            for c in e.changes { say("  " + (c.kind.map { "\($0.rawValue): " } ?? "") + c.text) }
        }
        return 0
    }

    // MARK: Speaking

    /// A code, a file name or a picture can hold characters that Terminal would obey instead of showing them.
    static func harmless(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.properties.generalCategory != .control || $0 == "\n" || $0 == "\t" }))
    }
    static func say(_ text: String) { put(Data((harmless(text) + "\n").utf8)) }
    /// As it is. Only for what goes into a file or another command.
    static func put(_ data: Data) { try? FileHandle.standardOutput.write(contentsOf: data) }
    static func complain(_ text: String) { note("pluck: \(text)") }
    /// What was done goes where messages go, so that it never ends up in the text.
    static func note(_ text: String) { progress(nil); try? FileHandle.standardError.write(contentsOf: Data((harmless(text) + "\n").utf8)) }

    private static let isWatched = isatty(STDERR_FILENO) == 1
    private nonisolated(unsafe) static var isShowing = false
    /// How far it is, on a line that is written over and gone at the end. Nobody sees it unless this is a Terminal window.
    static func progress(_ text: String?) {
        guard isWatched, text != nil || isShowing else { return }
        isShowing = text != nil
        try? FileHandle.standardError.write(contentsOf: Data(("\r\u{1B}[K" + harmless(text ?? "")).utf8))
    }

    /// Asked unseen, on the window itself: what comes in may be a picture, and what goes out a file.
    static func password(_ prompt: String) -> String? {
        var room = [CChar](repeating: 0, count: 1024)
        defer { for i in room.indices { room[i] = 0 } }
        guard readUnseen(harmless(prompt), &room, room.count, 0x02) != nil else { return nil }  // RPP_REQUIRE_TTY
        return String(cString: room)
    }
}

@_silgen_name("readpassphrase")
private func readUnseen(_ prompt: UnsafePointer<CChar>, _ room: UnsafeMutablePointer<CChar>, _ size: Int, _ flags: Int32) -> UnsafeMutablePointer<CChar>?

/// "1 page", "12 pages"
func counted(_ n: Int, _ one: String, _ many: String? = nil) -> String { "\(n) \(n == 1 ? one : many ?? one + "s")" }
