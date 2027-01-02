import AppKit

/// What only the open app can do, asked for from Terminal. Pluck is opened for it when it isn't, without a window.
enum Errand {
    /// `output` is where the answer goes instead of the window.
    static func run(_ words: [String], file: Data? = nil, save: [String: Any]? = nil, output: Typed? = nil) throws -> Int32 {
        guard let line = Line.reach() ?? start() else { throw Complaint("Pluck doesn’t answer. Quit it, open it again, and try once more") }
        var size = winsize()
        _ = ioctl(STDOUT_FILENO, TIOCGWINSZ, &size)
        var first: [String: Any] = ["words": words, "version": Updater.number, "asks": isatty(STDIN_FILENO) == 1 && isatty(STDERR_FILENO) == 1, "width": isatty(STDOUT_FILENO) == 1 ? Int(size.ws_col) : 0]
        first["file"] = file?.base64EncodedString()
        first["save"] = save
        line.send(first)

        var text = Data(), leavingFor: String?
        while let m = line.next() {
            if let out = m["out"] as? String { if output != nil { text += Data((out + "\n").utf8) } else { Command.progress(nil); Command.say(out) } }
            if let note = m["note"] as? String { Command.note(note) }
            if let far = m["progress"] as? String { Command.progress(far.isEmpty ? nil : far) }
            if let question = m["ask"] as? String {
                Command.progress(nil)
                try? FileHandle.standardError.write(contentsOf: Data((Command.harmless(question) + " ").utf8))
                line.send(["answer": readLine() ?? ""])
            }
            leavingFor = m["leaving"] as? String ?? leavingFor
            if let end = m["end"] as? Int {
                Command.progress(nil)
                if end == 0, let output, let path = output["output"] { try Keep.store(text, path, adds: output.has("add"), replaces: output.has("replace")); if !output.has("quiet") { Command.note("Saved in \(path).") } }
                return Int32(end)
            }
        }
        Command.progress(nil)
        // It went to make room for its newer self, which lies where it lay.
        if let leavingFor {
            for _ in 0..<100 { if installed() == leavingFor { Command.note("Pluck \(leavingFor) is installed."); return 0 }; usleep(100_000) }
        }
        throw Complaint("Pluck closed before it was done")
    }

    private static func installed() -> String? { NSDictionary(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String }

    private static func start() -> Line? {
        // By way of macOS, so that Pluck is an app of its own and not a part of Terminal.
        var words = ["-g", "-a", Bundle.main.bundlePath, "--args", "--for-command"]
        #if DEBUG
        // A test has its own Pluck, beside whichever is open.
        let here = ProcessInfo.processInfo.environment
        if Place.isDriven { words = ["-g", "-n"] + ["PLUCK_QUIET", "PLUCK_PLACE", "PLUCK_APPROVAL"].flatMap { k in here[k].map { ["--env", "\(k)=\($0)"] } ?? [] } + ["--env", "PLUCK_REHEARSAL=wait \(here["PLUCK_SERVES"] ?? "20000"); quit"] + words.dropFirst() }
        #endif
        let end = Date(timeIntervalSinceNow: 12)
        while end.timeIntervalSinceNow > 0 {
            let open = Process()
            open.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            (open.arguments, open.standardOutput, open.standardError) = (words, FileHandle.nullDevice, FileHandle.nullDevice)
            guard (try? open.run()) != nil else { return nil }
            open.waitUntilExit()
            // For a moment after Pluck has closed, macOS won't open it again. It says so, or only seems to do it.
            guard open.terminationStatus == 0 else { usleep(200_000); continue }
            for i in 0..<80 {
                if let line = Line.reach() { return line }
                if i > 15, i % 5 == 0, !isComing { break }
                usleep(30_000)
            }
        }
        return nil
    }

    /// It was opened, and is on its way or there.
    private static var isComing: Bool {
        NSRunningApplication.runningApplications(withBundleIdentifier: Bundle.main.bundleIdentifier ?? "").contains { !$0.isTerminated && $0.processIdentifier != getpid() && $0.bundleURL?.standardizedFileURL == Bundle.main.bundleURL.standardizedFileURL }
    }

    /// What `-o` and its friends mean for a text that comes from the app.
    static func split(_ words: [String]) throws -> (words: [String], output: Typed?) {
        var rest: [String] = [], mine: [String] = [], i = 0
        while i < words.count {
            let w = words[i]
            if w == "-o" || w == "--output" { guard i + 1 < words.count else { throw Complaint(typed: "\(w) needs a file after it") }; mine += ["--output", words[i + 1]]; i += 2; continue }
            if w.hasPrefix("--output=") { mine.append(w) } else if ["--replace", "--quiet", "-q"].contains(w) { mine.append(w) } else { rest.append(w) }
            i += 1
        }
        guard mine.contains(where: { $0.hasPrefix("--output") }) else {
            if let odd = mine.first { throw Complaint(typed: "\(odd) needs -o and a file") }
            return (rest, nil)
        }
        // Without a file, adding means the clipboard. With one, the file.
        if let i = rest.firstIndex(of: "--add") { rest.remove(at: i); mine.append("--add") }
        let output = try Typed(mine, values: ["output"], switches: ["add", "replace", "quiet"])
        try Keep.check(output["output"]!, adds: output.has("add"), replaces: output.has("replace"))
        return (rest, output)
    }
}
