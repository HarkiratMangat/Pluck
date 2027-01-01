import AppKit
import Combine
import LocalAuthentication
import PluckCore
import ScreenCaptureKit

/// Someone in Terminal, as the open app sees them.
final class Caller: @unchecked Sendable {  // `waiting` and `isGone` are touched only under `lock`.
    let words: [String], file: Data?, save: [String: Any]?, width: Int
    /// The Terminal window and the app it was typed in, looked up as it came in. Nil if that can't be told for sure.
    let window: String?, app: String?
    private let line: Line, canAsk: Bool, lock = NSLock()
    private var waiting: CheckedContinuation<String?, Never>?, isGone = false

    fileprivate init?(_ line: Line) {
        guard let first = line.next(), let words = first["words"] as? [String] else { return nil }
        guard first["version"] as? String == Updater.number else {
            line.send(["note": "pluck: the Pluck that is open is another version. Quit it and try again", "end": 1])
            line.hangUp()
            return nil
        }
        (self.line, self.words) = (line, words)
        let program = line.program, window = program.flatMap { Kin.window(of: $0.pid) }, app = program.flatMap { Kin.app(of: $0.pid) }
        // Looked up by its number, which could belong to somebody else by now.
        let isSure = program?.isStillThere == true
        (self.window, self.app) = (isSure ? window : nil, isSure ? app : nil)
        file = (first["file"] as? String).flatMap { Data(base64Encoded: $0) }
        save = first["save"] as? [String: Any]
        (canAsk, width) = (first["asks"] as? Bool ?? false, first["width"] as? Int ?? 0)
    }

    /// The text that was asked for.
    func say(_ text: String) { line.send(["out": text]) }
    /// What happened.
    func note(_ text: String) { line.send(["note": text]) }
    func progress(_ text: String) { line.send(["progress": text]) }
    /// Pluck is about to be replaced by this version, and the command waits for that.
    func leave(for version: String) { line.send(["leaving": version]) }
    fileprivate func end(_ code: Int32) { line.send(["end": Int(code)]); line.hangUp() }

    func ask(_ question: String) async throws -> String {
        guard canAsk else { throw Complaint("\(question.prefix { $0 != "[" })There is nobody to ask here, so add --yes") }
        let answer = await withCheckedContinuation { done in
            if lock.withLock({ if isGone { return true }; waiting = done; return false }) { done.resume(returning: nil) } else { line.send(["ask": question]) }
        }
        guard let answer else { throw CancellationError() }
        return answer.trimmingCharacters(in: .whitespaces).lowercased()
    }
    func confirm(_ question: String, _ typed: Typed) async throws -> Bool {
        if typed.has("yes") { return true }
        return ["y", "yes"].contains(try await ask(question + " [y/N]"))
    }

    /// Runs until the other side is gone.
    fileprivate func listen() {
        while let m = line.next() {
            let done = lock.withLock { () -> CheckedContinuation<String?, Never>? in defer { waiting = nil }; return waiting }
            done?.resume(returning: m["answer"] as? String)
        }
        let done = lock.withLock { () -> CheckedContinuation<String?, Never>? in isGone = true; defer { waiting = nil }; return waiting }
        done?.resume(returning: nil)
    }
}

/// Answers the command for Terminal while Pluck is open.
@MainActor
final class Desk {
    static let shared = Desk()
    private var door: DispatchSourceRead?
    private var guests = 0, leaving: DispatchWorkItem?
    /// Opened only to answer a command, Pluck goes again by itself, unless someone has used it meanwhile.
    private var isOnlyForCommand = CommandLine.arguments.contains("--for-command")
    static var opensQuietly: Bool { shared.isOnlyForCommand }
    func wasUsed() { isOnlyForCommand = false; leaving?.cancel() }
    /// The command may ask macOS twice to open Pluck. The second time isn't someone who looks for it.
    private let began = Date()
    var isOpening: Bool { isOnlyForCommand && began.timeIntervalSinceNow > -15 }

    func open() {
        // Away from the start, which waits for nothing.
        DispatchQueue.global(qos: .utility).async {
            guard let socket = Line.wait() else { return }
            let door = DispatchSource.makeReadSource(fileDescriptor: socket, queue: .global(qos: .userInitiated))
            door.setEventHandler {
                let s = accept(socket, nil, nil)
                guard s >= 0 else { return }
                _ = fcntl(s, F_SETFD, FD_CLOEXEC)
                let line = Line(s)
                guard line.isOwn else { return }
                Thread.detachNewThread { Self.receive(line) }
            }
            door.setCancelHandler { Darwin.close(socket) }
            door.resume()
            DispatchQueue.main.async { MainActor.assumeIsolated { self.door = door; self.goSoon() } }
        }
    }
    func close() { if door != nil { unlink(Line.place) } }

    nonisolated private static func receive(_ line: Line) {
        guard let caller = Caller(line) else { return }
        let work = Task { @MainActor in
            shared.guests += 1
            shared.leaving?.cancel()
            defer { shared.guests -= 1; shared.goSoon() }
            do { caller.end(try await shared.answer(caller)) }
            catch let c as Complaint { caller.note("pluck: \(c.text)"); caller.end(c.code) }
            catch is CancellationError { caller.end(130) }
            catch { caller.note("pluck: \(error.localizedDescription)"); caller.end(1) }
        }
        caller.listen()
        work.cancel()
    }

    private func goSoon() {
        leaving?.cancel()
        guard isOnlyForCommand, guests == 0 else { return }
        let go = DispatchWorkItem { MainActor.assumeIsolated { if self.isOnlyForCommand, self.guests == 0 { NSApp.terminate(nil) } } }
        leaving = go
        DispatchQueue.main.asyncAfter(deadline: .now() + 600, execute: go)
    }

    private func answer(_ c: Caller) async throws -> Int32 {
        let rest = Array(c.words.dropFirst())
        switch c.words.first {
        case "capture": return try await capture(rest, c)
        case "save": return save(c)
        case "history": return try await history(rest, c)
        case "settings": return try await Knobs.answer(rest, c)
        case "update": return try await update(rest, c)
        case "models": return try await models(rest, c)
        case "status": status(c); return 0
        case "open": return try open(rest)
        case "quit": DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { NSApp.terminate(nil) }; return 0
        default: throw Complaint(typed: "there is no such command. Try pluck help")
        }
    }

    // MARK: Capturing

    private func capture(_ rest: [String], _ c: Caller) async throws -> Int32 {
        let typed = try Typed(rest, switches: ["formula", "add"], either: ["line-breaks", "save"]), p = Preferences.shared, controller = CaptureController.shared
        if let odd = typed.names.first { throw Complaint(typed: "pluck capture takes no \(odd). Try pluck help capture") }
        if controller.isSelecting { throw Complaint("an area is being selected already") }
        let notAllowed = Complaint("Pluck may not record the screen yet. Its window shows how to allow it")
        if typed.has("formula"), !FormulaReader.isHere { throw Complaint("formulas need a model that isn’t here yet. Get it: pluck models get formulas") }
        let intent = Intent(joinsLines: typed.isOn("line-breaks").map { $0 != p.keepLineBreaks } ?? false, addsToClipboard: typed.has("add"), isUnsaved: typed.isOn("save") == false, isFormula: typed.has("formula"))
        #if DEBUG
        let isPretended = ProcessInfo.processInfo.environment["PLUCK_SCREEN"] != nil
        #else
        let isPretended = false
        #endif
        if !isPretended, !ScreenGrabber.isAllowed { controller.needsPermission(); throw notAllowed }
        let text: String?
        do {
            text = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { done in controller.begin(intent) { done.resume(with: $0) } }
            } onCancel: { Task { @MainActor in if controller.isSelecting { controller.cancel() } } }
        } catch let error as SCStreamError where error.code == .userDeclined { throw notAllowed }
        guard let text else { return 130 }
        guard !text.isEmpty else { c.note("No text found."); return 1 }
        c.say(text)
        return 0
    }

    private func save(_ c: Caller) -> Int32 {
        guard let text = c.save?["text"] as? String, !text.isEmpty else { return 1 }
        guard Preferences.shared.historyLimit > 0 else { c.note("Not saved in History, which is off."); return 1 }
        let all = [text] + (c.save?["judged"] as? [String] ?? []), rules = Exclusions.shared
        let isLeftOut = all.contains { rules.reason(for: $0, owners: nil) != nil }, isQuiet = c.save?["quiet"] as? Bool == true
        if !isLeftOut { History.shared.add(text) }
        // With a list of phrases the answer is the same either way, or any program could find out what is on it, one guess after another.
        // A window that may see History is told.
        if rules.phraseRule == .only || !(rules.phrases[rules.phraseRule] ?? []).isEmpty || !rules.canEditPhrases, !Approval.isGiven(c) {
            if !isQuiet { c.note("Sent to History. Your phrases there decide whether it stays.") }
            return 0
        }
        if isLeftOut { c.note("Not saved in History. Your rules there leave it out."); return 1 }
        if !isQuiet { c.note("Saved in History.") }
        return 0
    }

    // MARK: History

    private func history(_ rest: [String], _ c: Caller) async throws -> Int32 {
        let typed = try Typed(rest, values: ["as"], switches: ["yes", "pinned-too"]), h = History.shared, word = typed.names.first ?? ""
        let kind = typed["as"] ?? "text"
        guard ["text", "markdown", "json"].contains(kind) else { throw Complaint(typed: "--as can be text, markdown or json here") }
        try await Approval.ask(c, "show your history")
        for _ in 0..<50 where h.storage == .opening { try await Task.sleep(for: .milliseconds(100)) }
        guard h.storage == .ready else { throw Complaint("History is locked. Open it in Pluck to see why") }
        func chosen() throws -> [Entry] {
            guard typed.names.count > 1 else { throw Complaint(typed: "which one? Such as pluck history \(word) 1. pluck history shows their numbers") }
            guard !h.entries.isEmpty else { throw Complaint("there is nothing in History") }
            return try typed.names.dropFirst().flatMap { name in
                do { return try Pages(name).among(h.entries.count) } catch let problem as Complaint {
                    throw problem.code == 64 ? Complaint(typed: "\(name) isn’t a number. Try pluck history") : Complaint("there \(h.entries.count == 1 ? "is" : "are") only \(counted(h.entries.count, "capture"))")
                }
            }.map { h.entries[$0 - 1] }
        }
        func said(_ n: Int) -> String { counted(n, "capture") }
        switch word {
        case "show": c.say(Self.written(try chosen(), kind))
        case "copy": let all = try chosen(); Clipboard.copy(all); c.note("Copied \(said(all.count)).")
        case "pin", "unpin": let all = try chosen(); h.pin(Set(all.map(\.id)), word == "pin"); c.note("\(said(all.count)) \(word)ned.")
        case "delete":
            let all = try chosen()
            guard try await c.confirm(all.count == 1 ? "Delete “\(Self.short(all[0].preview, 40))”?" : "Delete \(said(all.count))?", typed) else { return 1 }
            c.note("\(said(h.remove(Set(all.map(\.id))).count)) deleted.")
        case "clear":
            let all = typed.has("pinned-too"), pins = h.entries.filter(\.isPinned).count, count = h.entries.count - (all ? 0 : pins)
            guard count > 0 else { c.note(pins > 0 ? "Only pinned captures are left. --pinned-too deletes them as well." : "There is nothing in History."); return 0 }
            guard try await c.confirm("Delete \(said(count))?" + (pins > 0 && !all ? " \(pins) pinned \(pins == 1 ? "one stays" : "ones stay")." : ""), typed) else { return 1 }
            h.clear(pinnedToo: all)
            c.note("\(said(count)) deleted.")
        default:
            let sought = typed.names.joined(separator: " "), found = h.entries.enumerated().filter { sought.isEmpty || $0.element.text.range(of: sought, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            guard !found.isEmpty else { c.note(sought.isEmpty ? "There is nothing in History." : "Nothing in History has “\(sought)”."); return sought.isEmpty ? 0 : 1 }
            // Into a file or another command, it is the whole text and not a list to look at.
            guard c.width > 0 || typed["as"] == nil else { c.say(Self.written(found.map(\.element), kind)); return 0 }
            let wide = String(h.entries.count).count, left = max(20, (c.width > 0 ? c.width : 100) - wide - 20)
            for (i, e) in found {
                let when = e.date.formatted(Calendar.current.isDateInToday(e.date) ? .dateTime.hour().minute() : .dateTime.month(.abbreviated).day())
                c.say("\(String(i + 1).leftPadded(wide))  \(when.padding(toLength: 8, withPad: " ", startingAt: 0))  \(e.isPinned ? "pinned  " : "")\(Self.short(e.preview, left - (e.isPinned ? 8 : 0)))")
            }
        }
        return 0
    }

    private static func short(_ s: String, _ n: Int) -> String { s.count > n ? s.prefix(n - 1).trimmingCharacters(in: .whitespaces) + "…" : s }
    private static func written(_ all: [Entry], _ kind: String) -> String {
        switch kind {
        case "json":
            let list = all.map { ["text": $0.text, "date": $0.date.formatted(.iso8601), "pinned": $0.isPinned] as [String: Any] }
            return (try? JSONSerialization.data(withJSONObject: list, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? ""
        case "markdown": return all.map { "## \($0.date.formatted(date: .abbreviated, time: .shortened))\n\n\($0.text)" }.joined(separator: "\n\n")
        default: return all.map(\.text).joined(separator: "\n\n")
        }
    }

    // MARK: Going online, only because someone asked for it

    private static func online() throws {
        if Preferences.shared.blocksInternet { throw Complaint("Off the Grid is on, so nothing goes online. Turn it off: pluck settings off-the-grid off") }
    }

    private func update(_ rest: [String], _ c: Caller) async throws -> Int32 {
        let typed = try Typed(rest, switches: ["check", "back", "skip", "yes"]), u = Updater.shared
        try Self.online()
        if u.isBusy { throw Complaint("an update is running already") }
        c.progress("Asking GitHub")
        await u.lookUp()
        try Task.checkCancellation()
        if case .failed(let why) = u.state { throw Complaint(why) }
        if typed.has("back") {
            guard let old = u.previous else { throw Complaint(Updater.wentBackFrom == nil ? "there is no version to go back to" : "you went back once already. The only way is forward") }
            guard try await c.confirm((u.isRiskyToGoBack ? "This version closed a security hole, and going back opens it again. " : "") + "Go back to Pluck \(old.version)?", typed) else { return 1 }
            return try await install(old, c)
        }
        guard case .available(let new) = u.state else { c.note("Pluck \(Updater.version) is the newest version."); return 0 }
        if typed.has("skip") { u.skip(); c.note("Pluck \(new.version) is skipped. The next one won’t be."); return 0 }
        c.say("Pluck \(new.version) is out. You have \(Updater.version).")
        for r in u.news { for line in r.notes { c.say("  \(line)") } }
        if typed.has("check") { c.note("Get it: pluck update"); return 0 }
        return try await install(new, c)
    }

    private func install(_ release: Updater.Release, _ c: Caller) async throws -> Int32 {
        let u = Updater.shared
        var hasBegun = false
        return try await withTaskCancellationHandler {
            Task { u.install(release) }
            for await state in u.$state.values {
                switch state {
                case .downloading(let r, let far): hasBegun = true; c.progress("Downloading Pluck \(r.version), \(Int(far * 100)) % of \(Parcel.said(r.size))")
                case .installing(let r): hasBegun = true; c.progress("Installing Pluck \(r.version)"); c.leave(for: r.version)
                case .failed(let why): throw Complaint(why)
                default: if hasBegun { throw CancellationError() }
                }
            }
            return 1
        } onCancel: { Task { @MainActor in if case .downloading = u.state { u.cancel() } } }
    }

    private func models(_ rest: [String], _ c: Caller) async throws -> Int32 {
        let all: [(name: String, says: String, from: String, download: ReaderDownload)] = [
            ("handwriting", "reads messy writing and Persian better", "Hugging Face", .shared), ("formulas", "reads equations as LaTeX", "GitHub", .formulas),
        ]
        let typed = try Typed(rest, switches: ["yes"])
        guard let word = typed.names.first else {
            for m in all { c.say("\(m.name.padding(toLength: 13, withPad: " ", startingAt: 0))\((m.download.state == .ready ? "here" : "not here").padding(toLength: 10, withPad: " ", startingAt: 0))\(Parcel.said(m.download.parcel.size).padding(toLength: 8, withPad: " ", startingAt: 0))\(m.says)") }
            return 0
        }
        guard ["get", "remove"].contains(word), typed.names.count == 2, let m = all.first(where: { $0.name == typed.names[1].lowercased() }) else { throw Complaint(typed: "it is pluck models get or remove, and then handwriting or formulas") }
        let d = m.download
        if word == "remove" {
            guard d.state != .absent else { c.note("\(m.name.capitalized) isn’t here."); return 0 }
            guard try await c.confirm("Remove \(m.name)? It frees \(Parcel.said(d.parcel.size)).", typed) else { return 1 }
            d.remove()
            c.note("\(m.name.capitalized) is removed.")
            return 0
        }
        if d.state == .ready { c.note("\(m.name.capitalized) is here already."); return 0 }
        try Self.online()
        guard try await c.confirm("\(Parcel.said(d.parcel.size)) from \(m.from). Download?", typed) else { return 1 }
        return try await withTaskCancellationHandler {
            d.start()
            for await state in d.$state.values {
                switch state {
                case .loading(let n): c.progress("\(Parcel.said(n)) of \(Parcel.said(d.parcel.size))")
                case .checking: c.progress("Checking")
                case .ready: c.note("\(m.name.capitalized) is ready."); return 0
                case .stopped(_, let why): throw Complaint("the download stopped. \(why)")
                case .absent: throw Complaint("the download was taken away")
                }
            }
            return 1
        } onCancel: { Task { @MainActor in d.pause() } }
    }

    // MARK: The app itself

    private func status(_ c: Caller) {
        let p = Preferences.shared, h = History.shared
        func row(_ name: String, _ what: String) { c.say(name.padding(toLength: 18, withPad: " ", startingAt: 0) + what) }
        row("Pluck", "\(Updater.version), open")
        row("Screen recording", ScreenGrabber.isAllowed ? "allowed" : "not allowed. Allow it: pluck open welcome")
        row("Accessibility", SharedWords.isAllowed ? "allowed" : "not allowed. Exact text and pasting need it")
        row("Reading", "\(p.model == .balanced ? "accurate" : "fast"), language \(Knobs.language)")
        row("Handwriting", ReaderDownload.shared.state != .ready ? "not here" : p.usesExtraReader ? "on" : "off")
        row("Formulas", FormulaReader.isHere ? "here" : "not here")
        row("History", p.historyLimit == 0 ? "off" : h.storage == .paused ? "locked" : "keeps \(p.historyLimit)")
        row("Internet", p.blocksInternet ? "off the grid" : "only when you ask" + (p.checksWeekly ? ", and for updates once a week" : ""))
        row("Updates", Updater.shared.waiting.map { "Pluck \($0) is out. Get it: pluck update" } ?? Updater.lastCheck())
        for a in HotKeys.shared.failed { row("Shortcut", "\(p.shortcuts[a]?.symbols.joined() ?? "") for \(a.title) is taken by another app") }
    }

    private func open(_ rest: [String]) throws -> Int32 {
        wasUsed()
        switch rest.first?.lowercased() {
        case "history": Windows.shared.showHistory()
        case "welcome": Windows.shared.showWelcome()
        case "guide": Windows.shared.showGuide()
        case nil, "settings":
            let word = rest.dropFirst().joined(separator: " ").lowercased().replacingOccurrences(of: "-", with: " ")
            guard let pane = word.isEmpty ? SettingsPane.general : SettingsPane.allCases.first(where: { $0.title.lowercased() == word }) else { throw Complaint(typed: "the tabs are \(SettingsPane.allCases.map { $0.title.lowercased() }.joined(separator: ", "))") }
            Windows.shared.showSettings(pane)
        default: throw Complaint(typed: "it is pluck open settings, history, guide or welcome")
        }
        return 0
    }
}

extension String {
    fileprivate func leftPadded(_ n: Int) -> String { String(repeating: " ", count: max(0, n - count)) + self }
}

/// What is private is shown in Terminal only after Touch ID or the password, or any program could read it. Then that one window is
/// trusted for ten minutes, the way sudo does it: macOS says which window asks, so no other program can pass for it.
@MainActor
private enum Approval {
    private static var until: [String: Date] = [:]
    #if DEBUG
    private static var hasAsked = false
    #endif

    /// This window was let in during the last ten minutes.
    static func isGiven(_ c: Caller) -> Bool {
        until = until.filter { $0.value > .now }
        return c.window.map { until[$0] != nil } ?? false
    }

    static func ask(_ c: Caller, _ what: String) async throws {
        let window = c.window
        if isGiven(c) { return }
        #if DEBUG
        // `once`: someone says yes the first time, and no to whoever asks after that.
        if let answer = ProcessInfo.processInfo.environment["PLUCK_APPROVAL"] {
            defer { hasAsked = true }
            guard answer == "yes" || answer == "once" && !hasAsked else { throw Complaint("it wasn’t allowed") }
            if let window { until[window] = .now + 600 }
            return
        }
        #endif
        let context = LAContext()
        context.localizedCancelTitle = "Don’t Allow"
        let reason = "\(what) in \(c.app ?? "another program")"
        do {
            try await withTaskCancellationHandler { _ = try await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) } onCancel: { context.invalidate() }
        } catch {
            try Task.checkCancellation()
            throw Complaint((error as? LAError)?.code == .passcodeNotSet ? "this Mac has no password, so Pluck can’t ask whether it is you" : "it wasn’t allowed")
        }
        if let window { until[window] = .now + 600 }
    }
}

/// What macOS knows of a program.
enum Kin {
    /// The Terminal window it runs in, as macOS knows it: the device, who began there, and when. Nil without one.
    static func window(of pid: pid_t) -> String? {
        let first = getsid(pid)
        guard let me = facts(pid), me.kp_eproc.e_tdev != -1, first > 0, let leader = facts(first) else { return nil }
        let start = leader.kp_proc.p_un.__p_starttime
        return "\(me.kp_eproc.e_tdev) \(first) \(start.tv_sec).\(start.tv_usec)"
    }
    /// The app it was started in, such as Terminal.
    static func app(of pid: pid_t) -> String? {
        var pid = pid
        for _ in 0..<30 {
            if let app = NSRunningApplication(processIdentifier: pid), app.activationPolicy == .regular, let name = app.localizedName { return name }
            guard let parent = facts(pid)?.kp_eproc.e_ppid, parent > 1 else { return nil }
            pid = parent
        }
        return nil
    }
    /// Whether macOS holds some other program answerable for what this one does, such as the Terminal it is typed in. If that can't be told, no.
    static var answersToAnother: Bool {
        typealias Ask = @convention(c) (pid_t) -> pid_t
        guard let ask = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "responsibility_get_pid_responsible_for_pid") else { return false }
        let other = unsafeBitCast(ask, to: Ask.self)(getpid())
        guard other > 0, other != getpid(), let its = path(of: other), let mine = path(of: getpid()) else { return false }
        return its != mine
    }
    private static func path(of pid: pid_t) -> String? {
        var room = [CChar](repeating: 0, count: 4 * Int(MAXPATHLEN))
        return proc_pidpath(pid, &room, UInt32(room.count)) > 0 ? String(cString: room) : nil
    }
    private static func facts(_ pid: pid_t) -> kinfo_proc? {
        var info = kinfo_proc(), size = MemoryLayout<kinfo_proc>.stride, name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        return sysctl(&name, 4, &info, &size, nil, 0) == 0 && size > 0 ? info : nil
    }
}

extension Knobs { static func approve(_ c: Caller, _ what: String) async throws { try await Approval.ask(c, what) } }
