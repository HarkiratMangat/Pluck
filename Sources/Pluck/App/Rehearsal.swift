import AppKit
import PluckCore
import Carbon.HIToolbox
import SwiftUI

#if DEBUG
private extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { r in self.draw(in: r); color.set(); r.fill(using: .sourceAtop); return true }
    }
}

/// Drives the real overlay with made-up mouse and key events and prints what happened.
@MainActor
enum Rehearsal {
    static func runIfAsked() {
        guard let script = ProcessInfo.processInfo.environment["PLUCK_REHEARSAL"] else { return }
        setbuf(stdout, nil)
        Task {
            for step in script.split(separator: ";").map({ $0.trimmingCharacters(in: .whitespaces) }) where !step.isEmpty { await perform(step) }
        }
    }

    private static var held: NSEvent.ModifierFlags = []
    private static var backdrop: NSWindow?
    /// The notifications since the last picture was handed over.
    static var cards: [String] = []
    /// Waits for a result instead of a fixed time.
    private static func wait(_ seconds: Double, until isDone: () -> Bool) async {
        let end = Date().addingTimeInterval(seconds)
        while !isDone(), Date() < end { try? await Task.sleep(for: .milliseconds(10)) }
    }
    private static var memoryAtFirst: UInt64?
    private static var footprint: UInt64 {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return info.phys_footprint / 1_048_576
    }
    private static var overlays: [OverlayPanel] { NSApp.windows.compactMap { $0 as? OverlayPanel }.filter(\.isVisible) }

    private static func perform(_ step: String) async {
        let words = step.split(separator: " ").map(String.init)
        let started = CFAbsoluteTimeGetCurrent()
        switch words[0] {
        case "wait": try? await Task.sleep(for: .milliseconds(Int(words[1])!))
        case "say": print("## \(step.dropFirst(4))")  // Several things tried in one start of the app: what follows belongs to this one.
        case "shown": // shown copied|nothing|failure: until such a notification has come
            await wait(10) { cards.contains { $0.hasPrefix(words[1]) } }
        case "begin": CaptureController.shared.begin()
        case "begin-append": CaptureController.shared.begin(Intent(addsToClipboard: true))
        case "begin-paste": CaptureController.shared.begin(Intent(pastesInto: NSWorkspace.shared.frontmostApplication?.processIdentifier))
        case "pasting": // pasting yes|no|elsewhere|off: files are pasted from now on, with or without the permission, or after a change of app
            Paster.pretend = words[1] == "off" ? nil : words[1] != "no"
            Paster.pretendFront = words[1] == "off" ? nil : NSWorkspace.shared.frontmostApplication?.processIdentifier ?? 2
            CaptureController.pastesFiles = words[1] == "elsewhere" ? 1 : Paster.pretendFront
        case "pressed": // which keys would have been pressed since the last time, as another app would see them
            try? await Task.sleep(for: .milliseconds(120))
            await wait(3) { !Paster.isAboutToPress }
            print("pressed", Paster.pressed.compactMap { e in NSEvent(cgEvent: e).map { ($0.type == .keyDown ? "down " : "up ") + ($0.modifierFlags.contains(.command) ? "⌘" : "") + ($0.charactersIgnoringModifiers ?? "") } })
            Paster.pressed = []
        case "begin-formula": CaptureController.shared.beginFormula()
        case "begin-join": CaptureController.shared.begin(Intent(joinsLines: true))
        case "again": CaptureController.shared.again()
        case "set":
            let p = Preferences.shared, on = words[2] == "true"
            switch words[1] {
            case "freezesScreen": p.freezesScreen = on
            case "showsResult": p.showsResult = on
            case "usesExactText": p.usesExactText = on
            case "usesExtraReader": p.usesExtraReader = on
            case "blocksInternet": p.blocksInternet = on
            case "keepLineBreaks": p.keepLineBreaks = on
            case "clicksToCapture": p.clicksToCapture = on
            case "historyLimit": p.historyLimit = Int(words[2])!; History.shared.trim()
            case "model": p.model = Model(rawValue: words[2])!
            default: Place.defaults.set(on, forKey: words[1])
            }
        case "icon":
            let image = NSImage(size: NSSize(width: 36, height: 22), flipped: false) { r in
                NSColor(white: 0.1, alpha: 1).setFill(); r.fill()
                Ink.menuIcon.tinted(.white).draw(at: NSPoint(x: 7, y: 0), from: .zero, operation: .sourceOver, fraction: 1)
                return true
            }
            if let data = image.tiffRepresentation { try? data.write(to: URL(fileURLWithPath: words[1])) }
        case "clickis": print("click: \((NSApp.delegate as? AppDelegate)?.clickOpensMenu == true ? "menu" : "capture")")
        case "cardform": // cardform csv: as if chosen from the arrow of the notification
            if case .copied(let e, _, _, let isPrivate)? = ResultCard.shared.last { CopyAs(parts: e.made, text: e.text, isPrivate: isPrivate || e.isSecret == true).copy(PluckCore.Form(rawValue: words[1])!) } else { print("no card") }
        case "tile": // tile [name]: what the notification offers when it is unfolded, or that one thing chosen
            guard let forms = ResultCard.shared.forms() else { print("no tile"); break }
            if words.count > 1 {
                let name = words[1...].joined(separator: " "), all = forms.shelves.flatMap(\.choices)
                if let c = all.last(where: { $0.title == name }) { c.act() } else { print("nothing called \(name)") }
            } else { print("tile", forms.shelves.map { "\($0.title) \($0.choices.map(\.title).joined(separator: ","))" }.joined(separator: " | "), forms.languages == nil ? "" : "| Language") }
        case "sent": // what lies in the folder for other apps, and who may read it
            for f in (FileManager.default.enumerator(at: SendTo.folder, includingPropertiesForKeys: [])?.allObjects as? [URL] ?? []) where !f.hasDirectoryPath { print("there is \(f.lastPathComponent) \(String((((try? FileManager.default.attributesOfItem(atPath: f.path))?[.posixPermissions] as? Int) ?? 0), radix: 8)) [\(((try? String(contentsOf: f, encoding: .utf8)) ?? "").prefix(300).replacingOccurrences(of: "\n", with: "¶"))]") }
        case "tidysent": SendTo.tidy(olderThan: Double(words[1])!); print("left \((try? FileManager.default.contentsOfDirectory(atPath: SendTo.folder.path))?.count ?? 0)")
        case "html": print("html:", Place.clipboard.string(forType: .html) ?? "none")
        case "polishes": Preferences.shared.polish = Polish()
        case "formula-kept": History.shared.add(String(step.dropFirst(13)), parts: [.formula(String(step.dropFirst(13)))]); History.shared.flush()
        case "types": print("clipboard types:", Place.clipboard.types?.map(\.rawValue) ?? [])
        case "polish": for x in Polish.switches where words.contains(x.key) { Preferences.shared.polish[keyPath: x.path] = true }
        case "tables": Preferences.shared.tables = TableStyle(rawValue: words[1])!
        case "replace": // replace one=>two,three=>four
            Preferences.shared.replacements = step.dropFirst(8).components(separatedBy: ",").filter { !$0.isEmpty }.map { let p = $0.components(separatedBy: "=>"), w = p[1].components(separatedBy: ":"); return .init(find: p[0], with: w[0], wholeWords: w.count > 1 && w[1].contains("words"), anyCapitals: w.count > 1 && w[1].contains("capitals")) }
        case "rules": print("rules", Preferences.shared.replacements.map { "\($0.find)=>\($0.with)" }, Preferences.shared.tables.rawValue)
        case "ready": // as soon as the app has started and its history is there, or can't be
            let end = Date().addingTimeInterval(1.3)
            while "\(History.shared.storage)" != "ready", Date() < end { try? await Task.sleep(for: .milliseconds(5)) }
            try? await Task.sleep(for: .milliseconds(50))
        case "storage": print("history \(History.shared.storage) \(History.shared.entries.count) entries")
        case "add": print("kept:", Exclusions.shared.reason(for: step.dropFirst(4).description, owners: nil).map { "no, \($0)" } ?? "yes"); History.shared.add(step.dropFirst(4).replacingOccurrences(of: "\\n", with: "\n")); History.shared.flush()
        case "check": // check owner,owner|text
            let parts = step.dropFirst(6).split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
            print(parts[1].prefix(46), "->", Exclusions.shared.reason(for: parts[1], owners: Set(parts[0].split(separator: ",").map(String.init))).map { "\($0)" } ?? "saved")
        case "rule": Exclusions.shared.appRule = .init(rawValue: words[1])!; Exclusions.shared.phraseRule = .init(rawValue: words[2])!
        case "apps": Exclusions.shared.apps[.init(rawValue: words[1])!] = Array(words.dropFirst(2))
        case "phrases": Exclusions.shared.setPhrases(words.dropFirst(2).joined(separator: " ").components(separatedBy: ","), for: .init(rawValue: words[1])!)
        case "veils": // which of these windows show at a place: the Dock's clear one over the whole screen, one like it of another app, a panel, an ordinary one, and one behind it
            let dock = Int(NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier ?? 0)
            let all = CGDisplayBounds(CGMainDisplayID()), place = CGRect(x: 100, y: 100, width: 200, height: 100)
            let list: [[CFString: Any]] = [(dock, 20, all), (11, 25, all), (12, 3, place), (13, 0, place.insetBy(dx: -50, dy: -50)), (14, 0, all)].map { pid, layer, frame in
                [kCGWindowOwnerPID: pid_t(pid), kCGWindowLayer: layer, kCGWindowAlpha: 1.0, kCGWindowBounds: frame.dictionaryRepresentation]
            }
            print("seen", Exclusions.windows(under: place, on: CGMainDisplayID(), in: list).keys.sorted())
        case "owners": print("owners", Exclusions.owners(of: CGRect(x: Double(words[1])!, y: Double(words[2])!, width: Double(words[3])!, height: Double(words[4])!), on: CGMainDisplayID()).count)
            print("owners by name", Exclusions.owners(of: CGRect(x: Double(words[1])!, y: Double(words[2])!, width: Double(words[3])!, height: Double(words[4])!), on: CGMainDisplayID()).sorted())
        case "export": try? SettingsFile.make().write(to: URL(fileURLWithPath: words[1]))
        case "import":
            do {
                let c = try SettingsFile.read(Data(contentsOf: URL(fileURLWithPath: words[1])))
                print("import:", (c.changes + c.lists).map(\.line), c.rules)
                if words.count > 2 { print("left:", SettingsFile.apply(c, addingToLists: words[2] == "add")) }
            } catch { print("import refused:", error.localizedDescription) }
        case "update":
            Updater.shared.check()
            for _ in 0..<100 { if case .checking = Updater.shared.state { try? await Task.sleep(for: .milliseconds(50)) } else { break } }
            print("update: \(Updater.shared.state)".prefix(170))
            if case .available(let r) = Updater.shared.state { print("size: \(r.size)") }
        case "weekly": // weekly on|off|due|ago N: the check that nobody presses. `due` is what the clock does every hour
            switch words[1] {
            case "on": Preferences.shared.checksWeekly = true
            case "off": Preferences.shared.checksWeekly = false
            case "ago": Place.defaults.set(Date().addingTimeInterval(-86400 * Double(words[2])!), forKey: "lastUpdateCheck")
            case "skip": Updater.shared.skip()
            case "blocked", "overtaken":
                Updater.isSlow = true
                Updater.shared.checkIfDue()
                try? await Task.sleep(for: .milliseconds(100))
                if words[1] == "blocked" { Preferences.shared.blocksInternet = true } else { Updater.shared.check(); Updater.shared.cancel() }
            default: Updater.shared.checkIfDue()
            }
            try? await Task.sleep(for: .milliseconds(500))
            print("weekly \(Preferences.shared.checksWeekly): \(Updater.shared.state)".prefix(90), "news", Updater.shared.news.map(\.version), "says", Preferences.shared.checksWeekly ? Updater.nextCheck() : Updater.lastCheck(), "waiting", Updater.shared.waiting ?? "none", "told", cards.filter { $0.hasPrefix("update") }.count)
        case "pretend": Updater.shared.pretend(words[1]) // idle|checking|current|new|told|loading|installing|failed: the Updates tab as it would be then
        case "retry": Updater.shared.retry(); await Updater.shared.settle(); print("retried: \(Updater.shared.state)".prefix(120))
        case "news": print("news", Change.sorted(Updater.shared.news.first?.notes.map(Change.init) ?? []).map { $0.kind?.rawValue ?? "none" }, "risky", Updater.shared.isRiskyToGoBack, "day", Updater.shared.news.first?.day ?? "")
        case "editions": print("editions", Edition.own.map { "\($0.version) \($0.changes.count)" }, "without a kind", Edition.own.flatMap(\.changes).filter { $0.kind == nil }.map(\.text), "days", Edition.own.map { $0.date ?? "none" }, "never out", Edition.own.filter { !$0.isReleased }.map(\.version))
        case "notes": print("notes", Updater.shared.news.map { "\($0.version): " + $0.notes.joined(separator: " | ") }.joined(separator: " || "))
        case "install", "goback":
            let chosen: Updater.Release? = if words[0] == "goback" { Updater.shared.previous } else if case .available(let r) = Updater.shared.state { r } else { nil }
            guard let release = chosen else { return print("nothing to install") }
            Updater.shared.install(release)
            for _ in 0..<200 {
                try? await Task.sleep(for: .milliseconds(50))
                if case .failed(let why) = Updater.shared.state { return print("refused: \(why)") }
            }
        case "language": Preferences.shared.language = Language(stored: words[1]); Preferences.shared.tongue = nil
        case "tongues": // tongues file [dark] [typed]: the list of languages as a picture
            let view = NSHostingView(rootView: LanguageList(isOpen: .constant(true)).background(Color(nsColor: .windowBackgroundColor)))
            view.appearance = NSAppearance(named: words.contains("dark") ? .darkAqua : .aqua)
            view.frame = NSRect(x: 0, y: 0, width: 290, height: 372)
            let window = NSWindow(contentRect: view.frame, styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.contentView = view
            try? await Task.sleep(for: .milliseconds(300))
            if let map = view.bitmapImageRepForCachingDisplay(in: view.bounds) { view.cacheDisplay(in: view.bounds, to: map); try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1])) }
            print("languages \(Tongue.all.count), on this Mac \(Tongue.onThisMac.map(\.name))")
        case "phone": // phone file: what happens when a phone sends this picture or scan
            cards = []
            let board = NSPasteboard.withUniqueName(), url = URL(fileURLWithPath: words[1])
            board.declareTypes([url.pathExtension == "pdf" ? .pdf : .init("public.\(url.pathExtension)")], owner: nil)
            if let data = try? Data(contentsOf: url) { board.setData(data, forType: board.types![0]) }
            print("phone taken \((NSApp.delegate as? AppDelegate)?.readSelection(from: board) ?? false)")
            // As Return would, in the window that opened.
            Windows.shared.fileDesk?.copy { _ in }
            board.releaseGlobally()
        case "phonemenu": // what Capture from File offers when it opens, how long that takes, and what it leaves in memory
            guard let menu = (NSApp.delegate as? AppDelegate)?.statusMenu else { return print("no menu") }
            func size() -> Int { var i = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4); _ = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }; return Int(i.phys_footprint / 1_048_576) }
            for turn in 1...3 {
                var t = CFAbsoluteTimeGetCurrent(); let before = size()
                menu.delegate?.menuNeedsUpdate?(menu)
                let first = (CFAbsoluteTimeGetCurrent() - t) * 1000
                guard let read = menu.items.first(where: { $0.title == "Capture from File" })?.submenu else { return print("no submenu") }
                t = CFAbsoluteTimeGetCurrent()
                read.delegate?.menuNeedsUpdate?(read); read.delegate?.menuNeedsUpdate?(read)
                print("phonemenu \(turn): menu \(String(format: "%.1f", first)) ms, phones \(String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - t) * 1000)) ms, \(before) to \(size()) MB, \(read.items.map(\.title)), devices \(read.items.last?.submenu?.items.filter { $0.action != nil && !$0.isEnabled }.count ?? 0), actions \(Set(read.items.last?.submenu?.items.filter(\.isEnabled).map(\.title) ?? []).sorted()), main menu \(NSApp.mainMenu?.items.count ?? 0), inside \(read.items.last?.submenu?.items.map(\.title) ?? [])")
                // Phones are looked for in the background.
                await wait(1) { read.delegate?.menuNeedsUpdate?(read); return read.items.last?.submenu?.items.contains { ["Take Photo", "No iPhone or iPad found"].contains($0.title) } == true }
            }
        case "openfiles": cards = []; (NSApp.delegate as? AppDelegate)?.application(NSApp, open: words.dropFirst().map { URL(fileURLWithPath: $0) })
        case "empty": if let first = History.shared.entries.first { History.shared.update(first.id, text: "") }
        case "menukey": print("menu key", Shortcut(key: UInt32(words[1])!, modifiers: .command).menuKey.unicodeScalars.map { String($0.value, radix: 16) }.joined())
        case "addlink": // a link added to what is on the clipboard
            let link = URL(string: "https://www.example.com/help")!, entry = Entry(text: link.absoluteString)
            print("added link says", Copied.added.title, Copied.added.detail(entry.text))
        case "pill": // when the Quit pill takes the keys
            guard let app = NSApp.delegate as? AppDelegate, case let menu = app.statusMenu else { return print("no menu") }
            app.menuNeedsUpdate(menu)
            guard let last = menu.items.last, let pill = last.view as? MenuFooter else { return print("no pill") }
            var said = ["opened \(pill.acceptsFirstResponder)"]
            for (name, item) in [("chosen", last), ("left", menu.items.first), ("chosen again", last), ("closed", nil)] { app.menu(menu, willHighlight: item); said.append("\(name) \(pill.acceptsFirstResponder)") }
            print("pill takes keys:", said.joined(separator: ", "))
        case "requestor":
            print("requestor for tiff \(NSApp.validRequestor(forSendType: nil, returnType: .tiff).map { "\(type(of: $0))" } ?? "none"), pdf \(NSApp.validRequestor(forSendType: nil, returnType: .pdf).map { "\(type(of: $0))" } ?? "none")")
        case "menuitems":
            guard let menu = (NSApp.delegate as? AppDelegate)?.statusMenu else { return print("no menu") }
            menu.delegate?.menuNeedsUpdate?(menu)
            for item in menu.items { print("  \(item.isSeparatorItem ? "---" : item.title)\(item.submenu.map { " > " + $0.items.map { $0.isSeparatorItem ? "---" : $0.title }.joined(separator: " | ") } ?? "")") }
        case "menupicture": // menupicture file [dark]: the rows of the menu as a picture, laid out by hand, without opening it
            guard let menu = (NSApp.delegate as? AppDelegate)?.statusMenu else { return print("no menu") }
            menu.delegate?.menuNeedsUpdate?(menu)
            let rows = menu.items.filter { !$0.isHidden && !$0.isAlternate }, width: CGFloat = 256
            func height(_ i: NSMenuItem) -> CGFloat { i.isSeparatorItem ? 11 : i.view?.frame.height ?? max(24, (i.image?.size.height ?? 0) + 6, (i.attributedTitle?.size().height ?? 0) + 6) }
            let total = rows.map(height).reduce(12, +), sheet = NSView(frame: NSRect(x: 0, y: 0, width: width, height: total))
            let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width * 2), pixelsHigh: Int(total * 2), bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
            map.size = sheet.frame.size
            NSAppearance(named: words.count > 2 ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: map)
                NSColor.windowBackgroundColor.setFill(); sheet.bounds.fill()
                var y = total - 6
                for i in rows {
                    let h = height(i); y -= h
                    if i.isSeparatorItem { NSColor.separatorColor.setFill(); NSRect(x: 15, y: y + 5, width: width - 30, height: 1).fill(); continue }
                    if let v = i.view {
                        v.frame.size.width = width
                        let shift = NSAffineTransform(); shift.translateX(by: 0, yBy: y); shift.concat()
                        v.draw(v.bounds)
                        shift.invert(); shift.concat(); continue
                    }
                    if let image = i.image { (image.isTemplate ? image.tinted(.secondaryLabelColor) : image).draw(in: NSRect(x: 15, y: y + (h - image.size.height) / 2, width: image.size.width, height: image.size.height)) }
                    let title = NSMutableAttributedString(attributedString: i.attributedTitle ?? NSAttributedString(string: i.title, attributes: [.font: NSFont.menuFont(ofSize: 13)]))
                    title.addAttribute(.foregroundColor, value: NSColor.labelColor, range: NSRange(location: 0, length: title.length))
                    title.draw(at: NSPoint(x: 47, y: y + (h - title.size().height) / 2))
                }
                NSGraphicsContext.restoreGraphicsState()
            }
            try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1]))
        case "menuprobe": // menuprobe seconds [up|down|right|return ...]: opens the menu in sight, presses the keys after a second, inside this app only, and says what is chosen
            guard let app = NSApp.delegate as? AppDelegate, case let menu = app.statusMenu else { return print("no menu") }
            var keys = Array(words.dropFirst(2)), ticks = 0
            let end = Int(Double(words[1])! / 0.08)
            func later(_ seconds: Double, repeats: Bool, _ work: @escaping @MainActor () -> Void) -> Timer {
                let t = Timer(timeInterval: seconds, repeats: repeats) { _ in MainActor.assumeIsolated(work) }
                RunLoop.main.add(t, forMode: .common)
                return t
            }
            _ = later(0.01, repeats: false) { app.openMenu() }
            let watch = later(0.08, repeats: true) {
                ticks += 1
                let footer = menu.items.last?.view as? MenuFooter, window = footer?.window
                if ticks <= end { print("menu \(ticks): window \(window?.windowNumber ?? 0), chosen \(menu.highlightedItem?.title ?? "nothing"), pill lit \(footer?.isLit ?? false), listening \(window?.firstResponder === footer)"); fflush(stdout) }
                if ticks == 22 {
                    let mine = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []).filter { $0[kCGWindowOwnerPID as String] as? Int32 == getpid() && ($0[kCGWindowLayer as String] as? Int ?? 0) > 100 }
                    print("menus \(mine.compactMap { ($0[kCGWindowNumber as String] as? Int).map(String.init) }.joined(separator: ","))"); fflush(stdout)
                }
                if ticks == end, let read = menu.items.first(where: { $0.title == "Capture from File" })?.submenu {
                    func tree(_ m: NSMenu, _ depth: Int) { for i in m.items { print("tree \(String(repeating: "  ", count: depth))\(i.isSeparatorItem ? "---" : i.title)\(i.isEnabled ? "" : " (off)")\(i.image == nil ? "" : " (icon)")"); i.submenu.map { tree($0, depth + 1) } } }
                    tree(read, 0); print("tree window \(NSApp.windows.filter { $0.isVisible }.map(\.windowNumber))"); fflush(stdout)
                }
                if ticks >= end { return app.closeMenu() }
                if ticks > 12, !keys.isEmpty {
                    let key = keys.removeFirst(), (code, text): (UInt16, String) = ["up": (126, "\u{F700}"), "down": (125, "\u{F701}"), "right": (124, "\u{F703}"), "return": (36, "\r")][key]!
                    print("press \(key)"); fflush(stdout)
                    for type in [NSEvent.EventType.keyDown, .keyUp] {
                        if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window?.windowNumber ?? 0, context: nil, characters: text, charactersIgnoringModifiers: text, isARepeat: false, keyCode: code) { NSApp.postEvent(e, atStart: false) }
                    }
                }
            }
            try? await Task.sleep(for: .seconds(Double(words[1])! + 0.6))
            watch.invalidate()
            print("probe over")
        case "menu": Timer.scheduledTimer(withTimeInterval: 0.01, repeats: false) { _ in MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.openMenu() } }  // Not on the main queue, which a menu would hold up.
        case "submenu": Timer.scheduledTimer(withTimeInterval: 0.01, repeats: false) { _ in MainActor.assumeIsolated { (NSApp.delegate as? AppDelegate)?.openSubmenu(words[1...].joined(separator: " ")) } }
        case "endmenu": (NSApp.delegate as? AppDelegate)?.closeMenu()
        case "settings": Windows.shared.showSettings(SettingsPane(rawValue: Int(words[1])!))
        case "close": NSApp.windows.filter { $0.isVisible && $0.styleMask.contains(.titled) }.forEach { $0.close() }
        case "overlaytest": // the selection surface, never shown: do held keys count without having been let go first?
            final class Listener: OverlayDelegate {
                func overlay(_ v: OverlayView, didSelect r: CGRect, modifiers m: NSEvent.ModifierFlags) { print("selected \(r) shift \(m.contains(.shift)) option \(m.contains(.option))") }
                func overlay(_ v: OverlayView, isResting r: CGRect) {}
                func overlayDidCancel() { print("cancelled") }
                func overlayHint(for m: NSEvent.ModifierFlags) -> String? { print("hint asked, shift \(m.contains(.shift))"); return nil }
            }
            let listener = Listener()
            for flags in [NSEvent.ModifierFlags.shift, .option, []] {
                let panel = OverlayPanel(screen: NSScreen.screens[0], frozen: nil)
                panel.surface.delegate = listener
// A key that somebody really holds down meanwhile would count as one from before.
                panel.surface.flagsChanged(with: NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 56)!)
                panel.surface.flagsChanged(with: NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 56)!)
                func mouse(_ t: NSEvent.EventType, _ x: Double, _ y: Double) -> NSEvent { NSEvent.mouseEvent(with: t, location: NSPoint(x: x, y: panel.frame.height - y), modifierFlags: flags, timestamp: 0, windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)! }
                panel.surface.mouseDown(with: mouse(.leftMouseDown, 100, 100))
                panel.surface.mouseDragged(with: mouse(.leftMouseDragged, 300, 160))
                panel.surface.mouseUp(with: mouse(.leftMouseUp, 300, 160))
            }
        case "queue": // queue file: how long the last of five readings waits when the four before it are given up
            guard let image = ImageFile.load(URL(fileURLWithPath: words[1])) else { return print("no image") }
            let model = Preferences.shared.model
            _ = try? await Reader.shared.read(image, model: model, language: .automatic, codes: false)
            func time(_ body: () async -> Void) async -> Int { let t = CFAbsoluteTimeGetCurrent(); await body(); return Int((CFAbsoluteTimeGetCurrent() - t) * 1000) }
            let alone = await time { _ = try? await Reader.shared.read(image, model: model, language: .automatic, codes: false) }
            for givesUp in [false, true] {
                let four = (0..<4).map { _ in Task { try await Reader.shared.read(image, model: model, language: .automatic, codes: false) } }
                try? await Task.sleep(for: .milliseconds(5))
                if givesUp { four.forEach { $0.cancel() } }
                let last = await time { _ = try? await Reader.shared.read(image, model: model, language: .automatic, codes: false) }
                print("alone \(alone) ms, behind four \(givesUp ? "given up" : "still wanted") \(last) ms")
            }
        case "lookat": // lookat file: what Pluck reads alone, who answered for macOS, how long that took, and what comes out
            guard let image = ImageFile.load(URL(fileURLWithPath: words[1...].joined(separator: " "))), var result = try? await Reader.shared.read(image, model: Preferences.shared.model, language: .automatic, codes: true) else { return print("not read") }
            print("alone: \(result.text(TextOptions()).replacingOccurrences(of: "\n", with: " / "))  doubtful \(result.page.isDoubtful)")
            var seen: [Sighting] = []
            let start = CFAbsoluteTimeGetCurrent()
            seen = await MacReader.shared.look(at: image)
            let took = CFAbsoluteTimeGetCurrent() - start
            result.join(seen)
            print("macOS: \(MacReader.shared.last?.rawValue ?? "none") \(seen.count) lines \(String(format: "%.2f", took)) s")
            print("together: \(result.text(TextOptions()).replacingOccurrences(of: "\n", with: " / "))")
        case "speed": // speed file: milliseconds to read it, by Pluck's model alone, as a capture, and as Capture from File. The middle one of fifteen
            guard let image = ImageFile.load(URL(fileURLWithPath: words[1...].joined(separator: " "))) else { return print("not read") }
            let model = Preferences.shared.model, whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            for _ in 0..<2 { _ = await MacReader.shared.look(at: image) }
            // In turns, so that whatever else the Mac does falls on all three alike.
            var times: [[Double]] = [[], [], []]
            for turn in 0..<45 {
                let t = CFAbsoluteTimeGetCurrent()
                switch turn % 3 {
                case 0: _ = try? await Reader.shared.read(image, model: model, language: .automatic, codes: true)
                case 1: _ = await CaptureController.shared.rehearse(image, whole, scale: 1)
                default:
                    async let seen = MacReader.shared.look(at: image)
                    var result = try? await Reader.shared.read(image, model: model, language: .automatic, codes: true)
                    result?.join(await seen)
                }
                times[turn % 3].append(CFAbsoluteTimeGetCurrent() - t)
            }
            let middle = times.map { Int($0.sorted()[$0.count / 2] * 1000) }, least = times.map { Int($0.min()! * 1000) }
            print("speed: alone \(middle[0]), capture \(middle[1]), picture \(middle[2]) ms; at best \(least[0]), \(least[1]), \(least[2])")
        case "alone": // alone file.pdf: what Pluck's own model reads on each page, without macOS
            for sheet in SheetDesk([URL(fileURLWithPath: words[1...].joined(separator: " "))]).sheets { if let image = sheet.draw() { print("alone:", (try? await Reader.shared.read(image, model: Preferences.shared.model, language: .automatic, codes: false))?.text(TextOptions()).replacingOccurrences(of: "\n", with: " ") ?? "failed") } }
        case "looks": // looks file: the picture as a screen, read by drawing an area. Who was asked, and how long it took
            guard let image = ImageFile.load(URL(fileURLWithPath: words[1...].joined(separator: " "))) else { return print("not read") }
            (MacReader.shared.last, ExtraReader.last) = (nil, nil)
            let start = CFAbsoluteTimeGetCurrent(), text = await CaptureController.shared.rehearse(image, CGRect(x: 0, y: 0, width: image.width, height: image.height), scale: 1)?.text(TextOptions()) ?? "failed"
            print("capture: \(text.replacingOccurrences(of: "\n", with: " / "))  macOS \(MacReader.shared.last?.rawValue ?? "not asked"), \(ExtraReader.last == nil ? "extra not asked" : "extra asked"), \(String(format: "%.2f", CFAbsoluteTimeGetCurrent() - start)) s")
        case "all": // all folder out.json [captures]: reads folder/set/* the way Capture from File or a capture does, for scoring
            let folder = URL(fileURLWithPath: words[1]), files = ((try? JSONSerialization.jsonObject(with: Data(contentsOf: folder.appendingPathComponent("files.json")))) as? [[String: Any]] ?? []).compactMap { $0["file"] as? String }
            var results: [[String: Any]] = []
            for name in files {
                guard let image = ImageFile.load(folder.appendingPathComponent("set/" + name)) else { continue }
                ExtraReader.last = nil
                let start = CFAbsoluteTimeGetCurrent()
                var result: Result?
                if words.count > 3 {
                    // With more of the same ground around it, as on a screen. Letters that the edge of a selection cuts are left out on purpose.
                    let w = image.width + 200, h = image.height + 200
                    guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue),
                          let corner = image.cropping(to: CGRect(x: 0, y: 0, width: 1, height: 1)) else { continue }
                    c.interpolationQuality = .none
                    c.draw(corner, in: CGRect(x: 0, y: 0, width: w, height: h))
                    c.draw(image, in: CGRect(x: 100, y: 100, width: image.width, height: image.height))
                    // Small enough in points to lie on this Mac's screen, or the rest of it would be cut off.
                    let screen = CGDisplayBounds(CGMainDisplayID()).size, scale = max(2, CGFloat(w) / screen.width, CGFloat(h) / screen.height)
                    result = await CaptureController.shared.rehearse(c.makeImage()!, CGRect(x: 76 / scale, y: 76 / scale, width: CGFloat(image.width + 48) / scale, height: CGFloat(image.height + 48) / scale), scale: scale)
                } else {
                    async let seen = MacReader.shared.look(at: image)
                    result = try? await Reader.shared.read(image, model: Preferences.shared.model, language: .automatic, codes: true)
                    let found = await seen
                    await result?.improve(with: image, seen: found)
                }
                results.append(["file": name, "text": result?.text(TextOptions()) ?? "", "ms": (CFAbsoluteTimeGetCurrent() - start) * 1000, "extra": ExtraReader.last ?? 0])
            }
            try? JSONSerialization.data(withJSONObject: ["results": results]).write(to: URL(fileURLWithPath: words[2]))
            print("read \(results.count)")
        case "formula": // formula file: read as LaTeX, by the same way as a selection
            guard let image = ImageFile.load(URL(fileURLWithPath: words[1])) else { return print("no file") }
            let start = CFAbsoluteTimeGetCurrent()
            do {
                let result = try await FormulaReader.result(image, model: Preferences.shared.model, language: Preferences.shared.language)
                print("formula in \(Int((CFAbsoluteTimeGetCurrent() - start) * 1000)) ms: \(result.formula!)")
                _ = Delivery.deliver(result, intent: Intent(isFormula: true), near: nil, owners: nil)
            } catch { print("no formula: \(error.localizedDescription)") }
        case "reader": // reader start|stop|state|wait|cut: the download of the extra reader. `cut` waits until some of it is here
            let d = ReaderDownload.shared
            switch words[1] {
            case "start": d.start()
            case "stop": d.remove()
            case "wait": for _ in 0..<3000 { switch d.state { case .loading, .checking: try? await Task.sleep(for: .milliseconds(20)); default: break } }
            case "cut": for _ in 0..<200 { if case .loading(let n) = d.state, n > 0 { break }; try? await Task.sleep(for: .milliseconds(20)) }
            default: break
            }
            print("reader \(d.state), here \(Parcel.handwriting.isHere), on \(ExtraReader.isOn), intact \(words[1] == "state" && Parcel.handwriting.isHere && Parcel.handwriting.areIntact())")
        case "picture": // picture history|cleanup|kept|welcome|card|link|unsaved|nothing|failure file [dark]: other windows as pictures, without showing them
            let view: NSView, size: NSSize
            switch words[1] {
            case "history":
                let desk = HistoryDesk()
                desk.only(desk.order.first)
                (view, size) = (HistoryStage(desk: desk), HistoryStage.usual)
            case "cleanup": view = NSHostingView(rootView: CleanUpPane().environment(\.controlActiveState, .key)); size = view.fittingSize
            case "text": view = NSHostingView(rootView: TextPane().frame(width: 560, height: 800).environment(\.controlActiveState, .key)); size = NSSize(width: 560, height: 800)
            case "kept": view = NSHostingView(rootView: HistoryPane().environment(\.controlActiveState, .key)); size = view.fittingSize
            case _ where words[1].hasPrefix("welcome"): view = NSHostingView(rootView: WelcomeView(from: Int(words[1].dropFirst(7)).flatMap(WelcomeView.Step.init), close: {})); size = view.fittingSize
            case "tip": view = NSHostingView(rootView: KeysTipView(joins: true).padding(CardView.margin)); size = view.fittingSize
            default:
                let state = ResultCard.State()
                state.isShown = true
                state.message = words[1] == "failure" ? .failure("No image on the clipboard", "Copy a picture first")
                    : words[1] == "nothing" ? .nothing : words[1] == "link" ? .copied(Entry(text: "https://example.com/help"), .link(URL(string: "https://example.com/help")!), isKept: true)
                    : .copied(Entry(text: "The ferry leaves at nine, so be at the pier by half past eight.\nBring a coat."), .text, isKept: words[1] != "unsaved", isPrivate: words[1] == "unsaved")
                view = NSHostingView(rootView: CardView(state: state, isSolid: true, hover: { _ in }, open: { _ in }, follow: { _ in })); size = view.fittingSize
            }
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: words.count > 3 ? .darkAqua : .aqua)
            if !["card", "link", "unsaved", "nothing", "failure"].contains(words[1]) {
                view.wantsLayer = true
                window.effectiveAppearance.performAsCurrentDrawingAppearance { view.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor }
            }
            window.contentView = view
            window.setContentSize(size)
            try? await Task.sleep(for: .milliseconds(400))
            view.layoutSubtreeIfNeeded()
            if let map = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                view.cacheDisplay(in: view.bounds, to: map)
                try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[2]))
            }
        case "poster": // the picture in the README, in sight for three seconds: selecting, then the notification
            let corner = NSScreen.main!.frame.origin, stage = NSRect(x: corner.x + 40, y: corner.y + 120, width: 500, height: 248)
            let state = ResultCard.State(); state.isShown = true
            state.message = .copied(Entry(text: "Harbor Market\nEvery Saturday, 9 to 4\nPier 7, rain or shine"), .text, isKept: true)
            let ink = InkView(frame: NSRect(origin: .zero, size: stage.size), scale: 2, frozen: nil)
            let room = CardView.room, place = NSRect(x: stage.midX - room.width / 2, y: stage.maxY - 12 + CardView.margin - room.height, width: room.width, height: room.height)
            let sheets: [(NSRect, NSView)] = [(stage, NSHostingView(rootView: Poster())), (stage, ink), (place, NSHostingView(rootView: CardView(state: state, hover: { _ in }, open: { _ in }, follow: { _ in })))]
            let windows = sheets.map { frame, view in
                let w = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                (w.contentView, w.isOpaque, w.backgroundColor, w.hasShadow, w.level, w.ignoresMouseEvents, w.isReleasedWhenClosed) = (view, false, .clear, false, .floating, true, false)
                w.appearance = NSAppearance(named: .aqua)
                return w
            }
            windows[0].orderFrontRegardless(); windows[1].orderFrontRegardless()
            ink.dim(); ink.show(CGRect(x: 66, y: 74, width: 368, height: 132))
            print("poster", windows.map { String($0.windowNumber) }.joined(separator: ",")); fflush(stdout)
            try? await Task.sleep(for: .seconds(1.6))
            windows[1].orderOut(nil); windows[2].orderFrontRegardless()
            try? await Task.sleep(for: .seconds(1.6))
            windows.forEach { $0.orderOut(nil) }
        case "film": // film [dark]: the moving picture in the README, each of its frames held until /tmp/frame names a later one, and numbered below
            let isDark = words.contains("dark"), look = NSAppearance(named: isDark ? .darkAqua : .aqua), corner = NSScreen.main!.frame.origin
            let stage = NSRect(x: corner.x + 40, y: corner.y + 240, width: 860, height: 400), poster = NSRect(x: stage.minX + 24, y: stage.minY + 76, width: 500, height: 248)
            let text = "Harbor Market\nEvery Saturday, 9 to 4\nPier 7, rain or shine", state = ResultCard.State()
            (state.isShown, state.message) = (true, .copied(Entry(text: text), .text, isKept: true))
            let ink = InkView(frame: NSRect(origin: .zero, size: stage.size), scale: 2, frozen: nil), scene = FilmScene.Now(), room = CardView.room
            func sheet(_ frame: NSRect, _ view: NSView) -> NSPanel {
                let w = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                (w.contentView, w.isOpaque, w.backgroundColor, w.hasShadow, w.level, w.ignoresMouseEvents, w.isReleasedWhenClosed) = (view, false, .clear, false, .floating, true, false)
                w.appearance = look
                return w
            }
            let place = NSRect(x: stage.midX - room.width / 2, y: stage.maxY - 14 + CardView.margin - room.height, width: room.width, height: room.height)
            let back = sheet(NSRect(x: stage.minX, y: stage.minY - 60, width: 860, height: 460), NSHostingView(rootView: FilmScene(now: scene))), picture = sheet(poster, NSHostingView(rootView: Poster().clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous)))), front = sheet(stage, ink)  // The whole screen goes dim, as it really does.
            let keys = sheet(NSRect(x: stage.minX, y: stage.minY, width: 860, height: 70), NSHostingView(rootView: FilmKeys(now: scene)))  // Over it: they are a caption, and not on the screen.
            let card = sheet(place, NSHostingView(rootView: CardView(state: state, hover: { _ in }, open: { _ in }, follow: { _ in })))
            picture.appearance = NSAppearance(named: .aqua)
            [back, picture, front, keys].forEach { $0.orderFrontRegardless() }
            ink.clear()
            func ease(_ t: Double) -> Double { let t = min(1, max(0, t)); return t * t * (3 - 2 * t) }
            let whole = CGRect(x: poster.minX - stage.minX + 66, y: stage.maxY - poster.maxY + 74, width: 368, height: 132)
            for frame in 0..<200 {
                let t = Double(frame) / 30
                scene.keys = t > 0.5 && t < 1.25 ? ["⇧", "⌘", "2"] : t > 3.9 && t < 4.65 ? ["⌘", "V"] : []
                scene.words = t > 4.35 ? text : ""
                scene.frame = frame
                if t > 0.95, t < 2.35 {
                    if t < 1.0 { ink.dim() }
                    front.alphaValue = ease((t - 0.93) / 0.24)
                    let e = ease((t - 1.2) / 0.95)
                    scene.pointer = CGPoint(x: whole.minX + whole.width * e, y: whole.minY + whole.height * e)
                    ink.show(CGRect(x: whole.minX, y: whole.minY, width: max(1, whole.width * e), height: max(1, whole.height * e)))
                } else if front.isVisible, t >= 2.35 { front.orderOut(nil) }
                let up = ease((t - 2.45) / 0.2) * (1 - ease((t - 5.4) / 0.25))
                card.alphaValue = up
                card.setFrameOrigin(NSPoint(x: place.minX, y: place.minY + 8 * (1 - up)))
                if up > 0, !card.isVisible { card.orderFrontRegardless() }
                while (Int((try? String(contentsOfFile: "/tmp/frame", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") ?? 0) <= frame { try? await Task.sleep(for: .milliseconds(8)) }
            }
            print("filmed")
            [back, picture, front, keys, card].forEach { $0.orderOut(nil) }
        case "underneath": // underneath light|dark [over] [against]: every notification over a made-up desktop, below the wallpaper where only a window capture sees it. macOS draws the blur only with `over`, in sight. `against` puts dark cards on a light desk and light ones on a dark desk.
            let isDark = words[1] == "dark", look = NSAppearance(named: isDark ? .darkAqua : .aqua), low = words.contains("over") ? NSWindow.Level.floating : NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopWindow)) - 20)
            let origin = NSScreen.main!.frame.origin, stage = NSRect(x: origin.x, y: origin.y, width: 1200, height: 560)
            let desk = NSWindow(contentRect: stage, styleMask: .borderless, backing: .buffered, defer: false)
            desk.contentView = NSHostingView(rootView: MadeUpDesk(isOpposite: words.contains("against")))
            var windows = [desk], x: CGFloat = 0, y = stage.maxY - 150
            let link = URL(string: "https://www.example.com/help?id=42")!, mail = URL(string: "mailto:ferry@example.com")!, prosaic = Entry(text: "One line\nand another\nand a third")
            let messages: [ResultCard.Message] = [.copied(prosaic, .text, isKept: true), .copied(Entry(text: link.absoluteString), .link(link), isKept: true), .copied(Entry(text: "ferry@example.com"), .email(mail), isKept: true),
                .copied(prosaic, .lastArea, isKept: true), .copied(prosaic, .table(.csv), isKept: true), .copied(Entry(text: "WIFI:harbor"), .code, isKept: true), .copied(prosaic, .added, isKept: true), .copied(prosaic, .image, isKept: true),
                .copied(prosaic, .text, isKept: false, isPrivate: true), .working, .nothing, .failure("No image on the clipboard", "Copy a picture first"), .failure("Image can’t be opened", "Choose a PNG, JPEG, HEIC or other image"),
                .note("Pluck 1.1.0 installed", "Settings and history kept", .done, Ink.green), .note("Old history can’t be opened", "This Mac no longer has its key. New captures are saved.", .failure, Ink.red)]
            for message in messages {
                let state = ResultCard.State(); state.isShown = true; state.message = message
                let panel = NSPanel(contentRect: NSRect(x: stage.minX + x, y: y, width: CardView.room.width, height: CardView.room.height), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
                panel.contentView = NSHostingView(rootView: CardView(state: state, hover: { _ in }, open: { _ in }, follow: { _ in }))
                (panel.isOpaque, panel.backgroundColor, panel.hasShadow) = (false, .clear, false)
                windows.append(panel)
                x += 285; if x > 900 { x = 0; y -= 120 }
            }
            for (i, w) in windows.enumerated() {
                w.isReleasedWhenClosed = false; w.appearance = look; w.ignoresMouseEvents = true; w.collectionBehavior = [.stationary, .ignoresCycle]
                w.level = NSWindow.Level(rawValue: low.rawValue + (i == 0 ? 0 : 1)); w.orderFrontRegardless()
            }
            print("underneath", windows.map { String($0.windowNumber) }.joined(separator: ",")); fflush(stdout)
            try? await Task.sleep(for: .seconds(words.contains("over") ? 1.7 : 9))
            if words.contains("over") {  // The other appearance, without showing it all twice.
                windows.forEach { $0.appearance = NSAppearance(named: isDark ? .aqua : .darkAqua) }
                try? await Task.sleep(for: .seconds(1.7))
            }
            windows.forEach { $0.orderOut(nil) }
        case "sounds": // sounds folder: Pluck's own sounds as files
            print("every sound is in the menu \(Set(Sound.own + Sound.fromMacOS + [.none]) == Set(Sound.allCases))")
            for sound in Sound.own {
                let t = CFAbsoluteTimeGetCurrent()
                guard let data = sound.wave else { print("sound \(sound.title) missing"); continue }
                print("sound \(sound.title) \(data.count) bytes in \(String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - t) * 1000)) ms, plays \(NSSound(data: data) != nil)")
                try? data.write(to: URL(fileURLWithPath: words[1] + "/\(sound.title).wav"))
            }
        case "copied": NotificationCenter.default.post(name: .textDelivered, object: nil)
        case "sound": Preferences.shared.sound = Sound(rawValue: words[1])!
        case "stay": Preferences.shared.stay = Stay(rawValue: words[1])!
        case "hist": // hist what …: History without its window in sight: state, pick 0,2, select from length, use tool, link address, pin, delete, undo, copy, as md|plain|para, motion, hits
            Windows.shared.showHistory()
            let desk = Windows.shared.desk, stage = desk.stage!, rest = words.dropFirst(2).joined(separator: " ")
            stage.layoutSubtreeIfNeeded()
            switch words[1] {
            case "state":
                print("groups", desk.groups.map { "\($0.title) \($0.entries.count)" }, "chosen \(desk.ids.count)", "said \(desk.note?.says ?? "nothing")")
                print("text [\(stage.text.string.replacingOccurrences(of: "\n", with: "⏎").replacingOccurrences(of: "\t", with: "⇥"))] looks \((stage.text.looks ?? []).map { "\($0.kind.rawValue)\($0.at)+\($0.count)\($0.to.map { " " + $0 } ?? "")" }) \(stage.text.measure)")
            case "pick": desk.ids = Set(rest.split(separator: ",").compactMap { Int($0) }.map { desk.order[$0] })
            case "select": stage.text.setSelectedRange(NSRange(location: Int(words[2])!, length: Int(words[3])!))
            case "use":
                let tools: [String: HistoryDesk.Tool] = ["bold": .look(.bold), "italic": .look(.italic), "underline": .look(.underline), "strike": .look(.strike), "highlight": .look(.highlight), "plain": .plain, "sentence": .sentence, "title": .title, "upper": .upper, "lower": .lower,
                                                         "bullets": .bullets, "numbers": .numbers, "indent": .indent, "outdent": .outdent, "join": .join, "blank": .blank, "spaces": .spaces, "quotes": .quotes, "clean": .cleanUp]
                if let t = tools[words[2]] { desk.use(t) } else { print("no tool \(words[2])") }
            case "link": let to = stage.text.place; stage.text.link(to.range, to: Tidy.address(rest), typed: rest)
            case "type": stage.text.insertText(rest == "⏎" ? "\n" : rest, replacementRange: stage.text.selectedRange())
            case "return": stage.text.insertNewline(nil)
            case "pin": desk.pin(desk.ids)
            case "delete": desk.delete(desk.ids)
            case "undo": desk.undoDelete()
            case "undotext": stage.text.undoManager?.undo()
            case "copy": desk.copy(desk.ids)
            case "as": desk.copyAs({ rest == "md" ? Setting.markdown($0.text, $0.looks ?? []) : rest == "para" ? Tidy.oneParagraph($0.text) : $0.text }, "Copied")
            case "search": desk.search = rest
            case "form": if let f = PluckCore.Form(rawValue: words[2]) { desk.forms.copy(f) } else { print("no form \(words[2])") }
            case "language": let f = desk.forms; f.corrected?(f.parts.speaking(rest))
            case "forms": let f = desk.forms; print("forms", f.parts.kind.rawValue, f.parts.language ?? "-", PluckCore.Form.fitting(f.parts).map(\.rawValue).joined(separator: ","), "files", f.files.map { "\($0.title).\($0.ending)" }.joined(separator: ","))
            case "file": // hist file ending path: saves the form with that ending
                if let f = desk.forms.files.first(where: { $0.ending == words[2] }), let d = f.data() { try? d.write(to: URL(fileURLWithPath: words[3...].joined(separator: " "))) } else { print("no file \(words[2])") }
            case "links": print("links", desk.links.map(\.absoluteString))
            case "menus": for m in [HistoryDesk.Menu.more, .lists, .tidy, .copy] { print("menu", desk.menu(m).items.map { $0.isSeparatorItem ? "---" : $0.title + ($0.image == nil && !$0.isSectionHeader ? " (no icon)" : "") }.joined(separator: " | ")) }; if let id = desk.order.first { print("menu", desk.rowMenu(id).items.map { $0.isSeparatorItem ? "---" : $0.title }.joined(separator: " | ")) }
            case "motion": // hidden, looked at, out, back, and in its place again
                print(stage.rehearse(0)); stage.toggleSidebar(); print("half way", stage.rehearse(0.1)); print("hidden", stage.rehearse(3))
                stage.pointer(at: NSPoint(x: 30, y: 200)); print("near", stage.rehearse(1)); stage.pointer(at: NSPoint(x: 44, y: 200)); print("at the text", stage.rehearse(1))
                stage.pointer(at: NSPoint(x: 8, y: 200)); try? await Task.sleep(for: .milliseconds(200)); print("out", stage.rehearse(2))
                stage.pointer(at: NSPoint(x: 500, y: 200)); try? await Task.sleep(for: .milliseconds(300)); print("back", stage.rehearse(2)); stage.toggleSidebar(); print("shown", stage.rehearse(2))
            default: print("no such thing")
            }
        case "over": // over x y: what lies there in the window of the files, from the top down
            guard let w = NSApp.windows.first(where: { $0.title == "Choose What to Read" }), let frame = w.contentView?.superview else { return print("no window") }
            w.contentView?.layoutSubtreeIfNeeded()
            var hit = frame.hitTest(frame.convert(NSPoint(x: Double(words[1])!, y: w.frame.height - Double(words[2])!), from: nil)), chain: [String] = []
            print("moves the window:", hit?.mouseDownCanMoveWindow ?? false)
            while let h = hit { chain.append("\(type(of: h))".prefix(48).description); hit = h.superview }
            print("there:", chain.joined(separator: " < "))
        case "hits": // hits settings|history: which view would get a click at the places of the buttons at the top
            words[1] == "history" ? Windows.shared.showHistory() : words[1] == "guide" ? Windows.shared.showGuide() : Windows.shared.showSettings(.general)
            guard let w = words[1] == "history" ? Windows.shared.desk.stage?.window : NSApp.windows.first(where: { $0.title == "Settings" }), let frame = w.contentView?.superview else { return print("no window") }
            w.contentView?.layoutSubtreeIfNeeded()
            print("buttons", [NSWindow.ButtonType.closeButton, .zoomButton].map { w.standardWindowButton($0).map { b in let r = b.convert(b.bounds, to: nil); return "\(Int(r.minX)),\(Int(w.frame.height - r.maxY)) \(Int(r.width))" } ?? "none" })
            for x in words[1] == "history" ? [218.0, 270, 420, 700, 800, 560] : [142, 300, 600] {
                let hit = frame.hitTest(frame.convert(NSPoint(x: x, y: w.frame.height - 26), from: nil))
                print("at \(Int(x)),26:", hit.map { "\(type(of: $0))" } ?? "nothing", hit?.isDescendant(of: w.contentView!) == true ? "ours" : "macOS's")
            }
        case "daylight": // daylight file: which picture of a dynamic wallpaper is shown when, at four hours of a December day in Toronto, light and dark
            guard let file = CGImageSourceCreateWithURL(URL(fileURLWithPath: words[1]) as CFURL, nil) else { return print("no file") }
            let zone = TimeZone(identifier: "America/Toronto")!
            print("daylight", [3, 8, 12, 17, 22].map { h in
                let now = Date(timeIntervalSince1970: 1_798_347_600 + h * 3600), sun = Daylight.sun(at: now, in: zone)
                return "\(Int(h)): \(Daylight.picture(of: file, isDark: false, at: now, in: zone))/\(Daylight.picture(of: file, isDark: true, at: now, in: zone)) sun \(Int((sun.height * 180 / .pi).rounded()))° \(Int((sun.compass * 180 / .pi + 360).truncatingRemainder(dividingBy: 360).rounded()))°"
            }.joined(separator: ", "))
        case "wallpaper": // where the ground of the windows comes from, and how long that takes, first and again
            for _ in 0..<2 {
                let t = CFAbsoluteTimeGetCurrent()
                let image = await withCheckedContinuation { done in Wallpaper.find(for: NSScreen.main!) { done.resume(returning: $0) } }
                if let i = image, words.count > 1 { try? NSBitmapImageRep(cgImage: i).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1])) }
                print("wallpaper \(image.map { "\($0.width)x\($0.height)" } ?? "none") in \(String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - t) * 1000)) ms")
            }
        case "tip": // tip: four captures in a row, each waiting long enough for the tip, and one that is quicker
            for wait in [0, 60, 60, 60, 60] {
                KeysTip.shared.offer(on: NSScreen.main!, after: 0.03)
                try? await Task.sleep(for: .milliseconds(wait))
                KeysTip.shared.hide()
            }
            print("tips done")
        case "held": // what the label by the pointer says with each key, and with both
            for flags in [NSEvent.ModifierFlags.shift, .option, [.shift, .option]] { print("held:", CaptureController.shared.overlayHint(for: flags) ?? "nothing") }
        case "ground": // ground: how the ground moved in the last drag
            let t = WallpaperGround.Pane.trace, steps = zip(t, t.dropFirst()).map { abs($1.lies - $0.lies) }, far = t.map { abs($0.lies - $0.goal) }
            print("ground \(t.count) pictures, \(WallpaperGround.Pane.told) times told, largest step \(Int(steps.max() ?? 0)), furthest behind \(Int(far.max() ?? 0)), window \(Int(zip(t, t.dropFirst()).map { abs($1.goal - $0.goal) }.max() ?? 0)) a step, \(Int((t.last?.time ?? 0) - (t.first?.time ?? 0))) s")
            for x in t.dropFirst(max(0, t.count / 2 - 12)).prefix(24) { print("  \(String(format: "%.3f", x.time - t[0].time)) window \(Int(-x.goal)) ground \(String(format: "%.1f", x.lies))") }
            WallpaperGround.Pane.trace = []; WallpaperGround.Pane.told = 0
        case "ground?": print("backdrop", Preferences.shared.backdrop, "exact", Preferences.shared.usesExactText)
        case "windows": Preferences.shared.backdrop = Backdrop(rawValue: words[1])!
        case "pace": SettingsPlace.pace = Double(words[1])!
        case "access": PermissionPills.pretend = words[1] == "true"
        case "paper": if let i = NSImage(contentsOfFile: words[1]) { NSApp.applicationIconImage = i }  // the icon of the real Pluck, for pictures
        case "where": // where Settings: its place on the screen in pixels, from the top left
            if let w = NSApp.windows.first(where: { $0.isVisible && $0.title == words[1] }), let s = w.screen { print("where \(Int(w.frame.width * 2))x\(Int(w.frame.height * 2))+\(Int(w.frame.minX * 2))+\(Int((s.frame.maxY - w.frame.maxY) * 2))") }
        case "stayis":
            let p = Preferences.shared.stay, link = Entry(text: "https://example.com"), short = Entry(text: "Hello there")
            print("stay is \(p.rawValue):", [.copied(short, .text, isKept: true), .copied(link, .link(link.link!), isKept: true), .nothing, .failure("", "")].map { String(format: "%.1f", ResultCard.seconds(for: $0, p)) }.joined(separator: " "))
        case "soundis": print("sound is \(Preferences.shared.sound.rawValue)")
        case "marks": // marks file [dark] [icon]: the menu bar icon's answer, frame by frame, enlarged
            let n = 26, side: CGFloat = 88, isDark = words.contains("dark"), icon = Icon(rawValue: words.last!) ?? .text
            NSAppearance(named: isDark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                let map = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side) * n / 2 * 2, pixelsHigh: Int(side) * 4, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
                map.size = NSSize(width: side * CGFloat(n / 2), height: side * 2)
                NSGraphicsContext.saveGraphicsState(); NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: map)
                (isDark ? NSColor(white: 0.12, alpha: 1) : .white).setFill(); NSRect(origin: .zero, size: map.size).fill()
                for i in 0..<n {
                    // The way there above, the way back below.
                    let t = i < n / 2 ? Double(i) * MenuMark.there / Double(n / 2 - 1) : 1.6 + Double(i - n / 2) * MenuMark.back / Double(n / 2 - 1)
                    let p = MenuMark.pose(at: t) ?? .init(), image = Ink.menuIcon(p, icon, Ink.cyan)
                    (image.isTemplate && isDark ? image.tinted(.white) : image).draw(in: NSRect(x: side * CGFloat(i % (n / 2)) + 11, y: i < n / 2 ? side + 11 : 11, width: 66, height: 66))
                }
                NSGraphicsContext.restoreGraphicsState()
                try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1]))
            }
        case "fades": // the shade's way in and out, measured far outside the screen
            let ink = InkPanel(screen: NSScreen.screens[0], frozen: nil)
            ink.setFrameOrigin(NSPoint(x: -30_000, y: -30_000))
            ink.orderFrontRegardless()
            func watch(_ name: String, _ ms: Int, _ value: () -> Float) async {
                var seen: [String] = []
                for _ in 0..<(ms / 20) { try? await Task.sleep(for: .milliseconds(20)); seen.append(String(format: "%.2f", value())) }
                print(name, seen.joined(separator: " "))
            }
            try? await Task.sleep(for: .milliseconds(100))
            ink.ink.dim()
            await watch("in", 260) { ink.ink.fades.shade }
            ink.ink.show(CGRect(x: 100, y: 100, width: 300, height: 80))
            await watch("drawing", 100) { ink.ink.fades.shade }
            var isDone = false
            ink.ink.lift { isDone = true }
            await watch("out", 240) { ink.ink.fades.stage }
            print("lifted \(isDone)")
            ink.orderOut(nil)
        case "drawing": // drawing [file]: how long one step of a drag takes to draw, small and large. With a file, areas of several sizes on white
            if words.count > 1, let c = CGContext(data: nil, width: 1000, height: 360, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
                for (i, area) in [CGSize(width: 6, height: 4), CGSize(width: 40, height: 18), CGSize(width: 64, height: 40), CGSize(width: 66, height: 90), CGSize(width: 90, height: 20)].enumerated() {
                    let ink = InkView(frame: CGRect(x: 0, y: 0, width: 100, height: 180), scale: 2, frozen: nil), cell = CGRect(x: i * 200, y: 0, width: 200, height: 360)
                    ink.dim()
                    ink.layer!.sublayers!.forEach { $0.sublayers?.forEach { $0.removeAllAnimations() } }
                    ink.show(CGRect(x: 5, y: 40, width: area.width, height: area.height))
                    c.setFillColor(.white); c.fill(cell)
                    c.saveGState(); c.clip(to: cell); c.translateBy(x: cell.minX, y: 360); c.scaleBy(x: 2, y: -2); ink.layer!.render(in: c); c.restoreGState()
                }
                try? NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1]))
            }
            let size = CGSize(width: 1728, height: 1117), view = InkView(frame: CGRect(origin: .zero, size: size), scale: 2, frozen: nil)
            for (name, from, to) in [("small", 4.0, 60.0), ("large", 300.0, 1500.0)] {
                let t = CFAbsoluteTimeGetCurrent()
                for i in 0..<200 { let w = from + (to - from) * Double(i) / 200; view.show(CGRect(x: 100, y: 100, width: w, height: w * 0.6)); CATransaction.flush() }
                print("drawing \(name): \(String(format: "%.3f", (CFAbsoluteTimeGetCurrent() - t) * 5)) ms a step")
            }
        case "crosshair": // crosshair file: the pointer over white and over black, as large as on a Retina display
            let image = Ink.crosshair.image, w = Int(image.size.width), h = Int(image.size.height)
            guard let c = CGContext(data: nil, width: 4 * w, height: 2 * h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return }
            c.scaleBy(x: 2, y: 2)
            NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
            for (i, ground) in [NSColor.white, .black].enumerated() {
                let r = NSRect(x: i * w, y: 0, width: w, height: h)
                ground.setFill(); r.fill(); image.draw(in: r)
            }
            NSGraphicsContext.current = nil
            try? NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1]))
        case "switching": // switching: how long each tab of Settings takes to be there, the first time and again, without a window on screen
            let place = SettingsPlace(), host = NSHostingView(rootView: SettingsView(place: place)), window = NSWindow(contentRect: NSRect(origin: .zero, size: SettingsView.usual), styleMask: [.titled, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            host.layoutSubtreeIfNeeded()
            if words.count > 1 {  // switching general: only that one and About in turn, for ten seconds, to be looked into with `sample`
                let end = Date().addingTimeInterval(10)
                while Date() < end { for pane in [SettingsPane.general, .about] { place.pane = pane; host.layoutSubtreeIfNeeded(); CATransaction.flush(); try? await Task.sleep(for: .milliseconds(20)) } }
                return
            }
            for round in ["first", "again"] {
                var times: [String] = []
                for pane in [SettingsPane.text, .cleanUp, .history, .shortcuts, .terminal, .updates, .about, .general] {
                    try? await Task.sleep(for: .milliseconds(250))
                    let t = CFAbsoluteTimeGetCurrent()
                    place.pane = pane
                    host.layoutSubtreeIfNeeded()
                    CATransaction.flush()
                    times.append("\(pane) \(Int((CFAbsoluteTimeGetCurrent() - t) * 1000))")
                }
                print("switching, \(round), ms:", times.joined(separator: ", "))
            }
        case "render": // render pane|all file|folder [dark|light] [width height]: Settings as a picture, without a window on screen
            let size = words.count > 5 ? NSSize(width: Double(words[4])!, height: Double(words[5])!) : SettingsView.usual
            let chosen = words[1] == "all" ? SettingsPane.allCases : [SettingsPane(rawValue: Int(words[1])!)!]
            let views = chosen.map { pane in
                let place = SettingsPlace()
                place.pane = pane
                if words.contains("collapsed") != place.isCollapsed { place.isCollapsed.toggle() }
                let host = NSHostingController(rootView: SettingsView(place: place))
                host.sizingOptions = []
                let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
                window.isReleasedWhenClosed = false
                window.appearance = NSAppearance(named: words.count > 3 && words[3] == "dark" ? .darkAqua : .aqua)
                window.contentViewController = host
                window.setContentSize(size)
                return (pane, place, host, window)
            }
            defer { views.forEach { $0.1.isCollapsed = false } }
            try? await Task.sleep(for: .milliseconds(300))
            for (pane, _, host, _) in views {
                host.view.layoutSubtreeIfNeeded()
                if let map = host.view.bitmapImageRepForCachingDisplay(in: host.view.bounds) {
                    host.view.cacheDisplay(in: host.view.bounds, to: map)
                    try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1] == "all" ? "\(words[2])/p\(pane.rawValue).png" : words[2]))
                }
                print("pane \(pane.rawValue) \(Int(host.view.bounds.width)) x \(Int(host.view.bounds.height)), needs \(Int(host.view.fittingSize.width)) x \(Int(host.view.fittingSize.height))")
            }
        case "showguide": Windows.shared.showGuide()
        case "guide": // guide file dark|light topic [what [to [more,more]]] [width height]: the guide as a picture, without a window on screen
            let place = GuidePlace(), t = Int(words[3])!
            place.choose(t)
            if words.count > 4 { place.pick(words[4]) }
            if words.count > 5, words[5] != "-" { place.pick(words[5]) }
            if words.count > 6, words[6] != "-" { words[6].split(separator: ",").forEach { place.pick(String($0)) } }
            if let typed = ProcessInfo.processInfo.environment["PLUCK_TYPED"] { place.type(typed) }
            let size = words.count > 8 ? NSSize(width: Double(words[7])!, height: Double(words[8])!) : GuideView.usual, host = NSHostingController(rootView: GuideView(place: place))
            host.sizingOptions = []
            let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: words[2] == "dark" ? .darkAqua : .aqua); window.contentViewController = host; window.setContentSize(size)
            try? await Task.sleep(for: .milliseconds(250))
            host.view.layoutSubtreeIfNeeded()
            if let map = host.view.bitmapImageRepForCachingDisplay(in: host.view.bounds) { host.view.cacheDisplay(in: host.view.bounds, to: map); try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: words[1])) }
        case "names": // names folder: drops each file there on the guide whose name has a control character, and says whether one got in
            let odd = (try? FileManager.default.contentsOfDirectory(atPath: words[1]))?.filter { !Guide.isHarmless($0) } ?? []
            var refused = 0, inside = 0
            for name in odd { let place = GuidePlace(); _ = place.take([URL(fileURLWithPath: words[1] + "/" + name)]); if place.text[0].contains("rm x") || !Guide.isHarmless(place.text[0]) { inside += 1 } else { refused += 1 } }
            print("\(refused) refused, \(inside) in a command")
        case "shut": NSApp.windows.filter { $0.title == words[1...].joined(separator: " ") }.forEach { $0.close() }
        case "clip": Place.clipboard.clearContents(); Place.clipboard.setData(try? Data(contentsOf: URL(fileURLWithPath: words[1])), forType: .png)
        case "desk": print("window: \(Windows.shared.fileDesk.map { $0.summary.title } ?? "none")")
        case "sheets": // sheets file,file|clipboard op op …: opens the window to choose what to read, and does in it what somebody would
            guard let desk = words[1] == "clipboard" ? CaptureController.clipboardDesk() : SheetDesk(words[1].split(separator: ",").map { URL(fileURLWithPath: String($0)) }), Windows.shared.showFiles(desk) else { return print("sheets: nothing to read") }
            func settle() async { await wait(30) { !desk.isReading } }
            for op in words.dropFirst(2) {
                let two = op.split(separator: "=", maxSplits: 1).map(String.init), v = two.count > 1 ? two[1] : ""
                switch two[0] {
                case "tick": desk.tick(Int(v)! - 1)
                case "now": desk.show(Int(v)! - 1)
                case "pages": print("pages \(v): \(desk.choose(v))")
                case "box": let n = v.split(separator: ",").map { Double($0)! }; desk.add(CGRect(x: n[1], y: n[2], width: n[3], height: n[4]), on: Int(n[0]) - 1)
                case "unbox": let n = v.split(separator: ",").map { Int($0)! }; desk.remove(n[1] - 1, on: n[0] - 1)
                case "all": desk.chooseAll()
                case "none": desk.chooseNone()
                case "join": desk.joinsLines.toggle()
                case "unlock": print("unlocked \(desk.unlock(v))")
                case "say": print("summary: \(desk.summary.title) | \(desk.summary.detail) | pages \(desk.pages) | now \(desk.now + 1) of \(desk.sheets.count) | \(desk.problem ?? desk.gap ?? "no problem")")
                case "text": await settle(); print("text: [\(desk.text.replacingOccurrences(of: "\n", with: "¶"))] later \(desk.later)")
                case "forms": print("forms", desk.forms.kind.rawValue)
                case "as": var end: Bool?; desk.copy(as: PluckCore.Form(rawValue: v)!) { end = $0 }; await wait(60) { end != nil }; print("as [\((Place.clipboard.string(forType: .string) ?? "").replacingOccurrences(of: "\n", with: "¶"))]")
                case "copy": var end: Bool?; desk.copy { end = $0 }; await wait(desk.chosen.isEmpty ? 0.3 : 60) { end != nil }; print("copied \(end.map(String.init) ?? "never"): [\((Place.clipboard.string(forType: .string) ?? "").replacingOccurrences(of: "\n", with: "¶"))]")
                case "save": let n = v.split(separator: ":", maxSplits: 1).map(String.init); var end: Bool?; desk.save(Keep.Kind(rawValue: n[0])!, to: URL(fileURLWithPath: n[1])) { end = $0 }; await wait(60) { end != nil }; print("saved \(end.map(String.init) ?? "never")")
                case "ahead": await settle(); print("read \(desk.read.count)")
                case "break": desk.broken = Int(v)! - 1
                case "reads": print("read \(desk.reads) times")
                case "shot": // shot=file:dark[:w:h]
                    await settle()
                    let n = v.split(separator: ":").map(String.init), size = n.count > 3 ? NSSize(width: Double(n[2])!, height: Double(n[3])!) : SheetsView.usual, host = NSHostingController(rootView: SheetsView(desk: desk) {})
                    host.sizingOptions = []
                    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false; window.appearance = NSAppearance(named: n[1] == "dark" ? .darkAqua : .aqua); window.contentViewController = host; window.setContentSize(size)
                    try? await Task.sleep(for: .milliseconds(900))
                    if let map = host.view.bitmapImageRepForCachingDisplay(in: host.view.bounds) { host.view.cacheDisplay(in: host.view.bounds, to: map); try? map.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: n[0])) }
                default: print("unknown \(op)")
                }
            }
        case "typed": // typed file: each line as if typed in the guide, and what is chosen then. One that begins with + is a click, and one with < is a file dropped there
            let place = GuidePlace()
            for line in (try? String(contentsOfFile: words[1], encoding: .utf8))?.split(separator: "\n").map(String.init) ?? [] {
                if line.hasPrefix("+") { let w = line.dropFirst().split(separator: " ").map(String.init); if let n = Int(w[0]) { place.choose(n) } else { place.pick(w[0], w.count > 1 ? Array(w.dropFirst()) : nil) } } else if line.hasPrefix("<") { print("taken \(place.take(line.dropFirst().split(separator: " ").map { URL(fileURLWithPath: String($0)) }))") } else { place.type(line) }
                let p = place.picks[place.topic], text = place.text[place.topic] as NSString
                print("\(line) => \(text) | \(place.topic) \(p.what) \(p.to) \(p.more.sorted().joined(separator: ",")) | \(p.others.joined(separator: " ")) | \(place.values.map { text.substring(with: $0) }.joined(separator: " ~ ")) | \(place.problem[place.topic] ?? "ok")\(place.wish.map { " | selects " + text.substring(with: NSIntersectionRange($0.range, NSRange(location: 0, length: text.length))) } ?? "")")
            }
        case "guides": // everything the guide can write, with its answer on one line, and how much of the room below the command the longest answer takes
            var longest = (0, 0)
            for topic in Guide.topics { for p in topic.all {
                let lines = topic.answer(p).components(separatedBy: "\n")
                longest = (max(longest.0, lines.count), max(longest.1, lines.map(\.count).max()!))
                let command = topic.command(p)
                print("command: \(command)\t\(lines.joined(separator: "¶"))")
                // And back again: what was written is understood as what was chosen.
                let n = Guide.topics.firstIndex { $0.id == topic.id }!
                do { let r = try Guide.read(command, now: (n, p)); if (r.topic, r.picks.what, r.picks.to, r.picks.more) != (n, p.what, topic.to.isEmpty ? "" : p.to, p.more) { print("misread: \(command) as \(r.picks.what) \(r.picks.to) \(r.picks.more)") } } catch { print("refused: \(command): \((error as? Complaint)?.text ?? "")") }
            } }
            var widest: (CGFloat, String) = (0, "")
            func wide(_ s: String, _ font: NSFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }
            for topic in Guide.topics { for way in topic.what + topic.to + topic.had + topic.more {
                let w = wide(way.says, .systemFont(ofSize: 12)) + wide(way.typed.filter { $0 != "[" && $0 != "]" }, .monospacedSystemFont(ofSize: 11, weight: .regular)) + (way.menu == nil ? 0 : WayRow.chevron)
                if w > widest.0 { widest = (w, way.says) }
            } }
            print("widest: \(widest.0 <= GuideView.room ? "fits" : "too wide"), \(Int(widest.0)) of \(Int(GuideView.room)), \(widest.1)")
            print("longest: \(longest.0) of \(Guide.lines) lines, \(longest.1) of \(Guide.letters) letters")
        case "deactivate": NSApp.hide(nil)
        case "cut": // selections whose edges run through letters, on a made-up screen: in the middle, in a corner of the display, and beside a code
            let size = CGDisplayBounds(CGMainDisplayID()).size, scale: CGFloat = 2, words: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 15), .foregroundColor: NSColor.black]
            let sheet = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
            sheet.scaleBy(x: scale, y: scale)
            sheet.setFillColor(.white); sheet.fill(CGRect(origin: .zero, size: size))
            NSGraphicsContext.current = NSGraphicsContext(cgContext: sheet, flipped: false)
            let line = "website.com/user/username", before = ("website.com/user/" as NSString).size(withAttributes: words).width, all = (line as NSString).size(withAttributes: words)
            for (x, y) in [(400, 300), (0, 0), (size.width - all.width, size.height - all.height)] as [(CGFloat, CGFloat)] { (line as NSString).draw(at: NSPoint(x: x, y: size.height - y - all.height), withAttributes: words) }
            let maker = CIFilter(name: "CIQRCodeGenerator", parameters: ["inputMessage": Data("a code".utf8)])!.outputImage!.transformed(by: .init(scaleX: 5, y: 5))
            sheet.draw(CIContext().createCGImage(maker, from: maker.extent)!, in: CGRect(x: 700, y: size.height - 420, width: 110, height: 110))
            NSGraphicsContext.current = nil
            let screen = sheet.makeImage()!, after = all.width - before
            for (name, rect) in [("middle", CGRect(x: 400 + before - 3, y: 296, width: after + 8, height: all.height + 6)), ("whole", CGRect(x: 396, y: 296, width: all.width + 8, height: all.height + 8)), ("top left", CGRect(x: 0, y: 0, width: ("website" as NSString).size(withAttributes: words).width + 1, height: all.height + 2)),
                                 ("bottom right", CGRect(x: size.width - after - 3, y: size.height - all.height - 2, width: after + 3, height: all.height + 2)), ("with a code", CGRect(x: 400 + before - 3, y: 290, width: 440, height: 150))] {
                print("cut \(name):", await CaptureController.shared.rehearse(screen, rect, scale: scale)?.text(TextOptions()).debugDescription ?? "failed")
            }
        case "askwords": SharedWords.request(); print("words allowed:", SharedWords.isAllowed)
        case "waitwords": // until the Accessibility permission is there
            for _ in 0..<3600 where !SharedWords.isAllowed { try? await Task.sleep(for: .seconds(1)) }
            print("words allowed:", SharedWords.isAllowed); fflush(stdout)
        case "engine": // engine path...: which of these apps have to be told to share their text
            for path in step.dropFirst(7).description.components(separatedBy: "|") { print("engine \((path as NSString).lastPathComponent):", Sharing.Engine(at: URL(fileURLWithPath: path)).map { "\($0)" } ?? "none") }
        case "wake": SharedWords.wake() // as the shortcut does, for the app under the pointer
        case "sharing": // which apps on the screen share their text only when told, and whether they do now
            for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular {
                guard let url = app.bundleURL, let engine = Sharing.Engine(at: url) else { continue }
                print("sharing \(app.localizedName ?? "?"): \(engine), \(Sharing.shared.isOn(app.processIdentifier, engine) ? "on" : "off")")
            }
            fflush(stdout)
        case "words": // words picture.png x y w h: a picture of the whole screen, and an area read off it with and without the apps' own text
            guard let shot = NSImage(contentsOfFile: words[1])?.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return print("no picture") }
            let n = words[2...5].map { Double($0)! }, area = CGRect(x: n[0], y: n[1], width: n[2], height: n[3]), scale = CGFloat(shot.width) / CGDisplayBounds(CGMainDisplayID()).width
            guard let crop = shot.cropping(to: CGRect(x: area.minX * scale, y: area.minY * scale, width: area.width * scale, height: area.height * scale)),
                  var result = try? await Reader.shared.read(crop, model: Preferences.shared.model, language: .automatic, codes: false) else { return print("not read") }
            print("READ\n" + result.text(TextOptions()))
            var answer = SharedWords.Answer(), times: [String] = []
            for _ in 0..<5 { answer = await SharedWords.ask(under: area, on: CGMainDisplayID()).value; times.append(String(format: "%.0f", answer.seconds * 1000)) }
            if ProcessInfo.processInfo.environment["PLUCK_SAY_WORDS"] != nil { for w in answer.words { print("SHARED \(NSStringFromRect(w.frame)) \(w.text.debugDescription)") } }
            let t = CFAbsoluteTimeGetCurrent()
            result.settle(by: answer, at: area.origin, scale: scale)
            print("SETTLED\n" + result.text(TextOptions()))
            print("END asked in \(times.joined(separator: " ")) ms, \(answer.elements) elements, \(answer.words.count) texts\(answer.ranOut ? ", ran out" : ""), compared in \(String(format: "%.1f", (CFAbsoluteTimeGetCurrent() - t) * 1000)) ms")
            fflush(stdout)
        case "look": NSApp.appearance = NSAppearance(named: words[1] == "dark" ? .darkAqua : .aqua)
        case "tall": // tall w...: how tall each pane's content is at a width; the same as at another width when nothing wraps
            func first(_ v: NSView) -> NSScrollView? { v as? NSScrollView ?? v.subviews.lazy.compactMap(first).first }
            let rows = words.dropFirst().map { width in
                SettingsPane.allCases.filter { ![.updates, .about].contains($0) }.map { pane in
                    let host = NSHostingView(rootView: Group { switch pane {
                        case .general: GeneralPane()
                        case .shortcuts: ShortcutsPane()
                        case .terminal: TerminalPane()
                        case .text: TextPane()
                        case .cleanUp: CleanUpPane()
                        default: HistoryPane()
                    } })
                    host.frame = NSRect(x: 0, y: 0, width: Double(width)! - SettingsView.sidebar(false), height: 400)
                    let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
                    window.isReleasedWhenClosed = false
                    window.contentView = host
                    return (host, window)
                }
            }
            try? await Task.sleep(for: .milliseconds(250))
            for row in rows { print("tall", row.map { host, _ in host.layoutSubtreeIfNeeded(); return String(Int(first(host)?.documentView?.frame.height ?? 0)) }.joined(separator: " ")) }
        case "scroll": // scroll title lines: turns the wheel over the largest thing that scrolls in a window
            func all(_ v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(all) }
            guard let root = NSApp.windows.first(where: { $0.title == words[1] })?.contentView, let v = all(root).max(by: { $0.frame.height < $1.frame.height }),
                  let turn = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: -Int32(words[2])!, wheel2: 0, wheel3: 0).flatMap(NSEvent.init(cgEvent:)) else { return print("nothing scrolls") }
            let before = v.contentView.bounds.minY
            // On a busy Mac the first turn can come before the pane has its height.
            for _ in 0..<4 where v.contentView.bounds.minY == before { v.scrollWheel(with: turn); try? await Task.sleep(for: .milliseconds(500)) }
            if CGDisplayIsAsleep(CGMainDisplayID()) != 0 { print("the display is asleep, and nothing moves then") }
            print("scrolled \(Int(v.contentView.bounds.minY - before)) of \(Int((v.documentView?.frame.height ?? 0) - v.contentView.bounds.height)), \(v.scrollerStyle == .overlay ? "thin" : "wide") bar")
        case "backdrop": // flat bands of known colours behind everything, to measure what shows through
            let screen = NSScreen.screens[0].frame, back = NSWindow(contentRect: screen, styleMask: [.borderless], backing: .buffered, defer: false)
            let colours: [NSColor] = [.white, .black, NSColor(srgbRed: 0.957, green: 0.643, blue: 0.373, alpha: 1), NSColor(srgbRed: 0.541, green: 0.247, blue: 0.42, alpha: 1)]
            back.contentView = NSImageView(image: NSImage(size: screen.size, flipped: true) { r in
                for (i, c) in colours.enumerated() { c.setFill(); NSRect(x: 0, y: r.height / 4 * CGFloat(i), width: r.width, height: r.height / 4 + 1).fill() }
                return true
            })
            (back.level, back.isReleasedWhenClosed) = (NSWindow.Level(-1), false)
            back.orderFrontRegardless()
            backdrop = back
        case "opened": // opened title: how large a window came up
            guard let w = NSApp.windows.first(where: { $0.title == words[1] }) else { return print("no window") }
            print("opened \(words[1]) \(Int(w.frame.width)) x \(Int(w.frame.height))")
        case "size": // size title w h: as if dragged, so never smaller than the window allows
            guard let w = NSApp.windows.first(where: { $0.title == words[1] }) else { return print("no window") }
            let least = w.contentMinSize
            w.setContentSize(NSSize(width: max(least.width, Double(words[2])!), height: max(least.height, Double(words[3])!)))
            print("size \(Int(w.frame.width)) x \(Int(w.frame.height)), least \(Int(least.width)) x \(Int(least.height))")
        case "history": Windows.shared.showHistory()
        case "windowsclosed", "windowskept": // opens every tab and the history out of sight, closes both, and says what is left of them. windowskept only hides them, to compare
            var left: [() -> NSWindow?] = []
            for pane in SettingsPane.allCases { Windows.shared.showSettings(pane); try? await Task.sleep(for: .milliseconds(150)) }
            Windows.shared.showHistory()
            Windows.shared.showGuide()
            if let dot = NSImage(named: NSImage.applicationIconName)?.tiffRepresentation { Windows.shared.showFiles(SheetDesk(dot, "x")) }
            try? await Task.sleep(for: .milliseconds(300))
            print("open \(footprint) MB")
            for w in NSApp.windows where w.styleMask.contains(.titled) { left.append { [weak w] in w }; if words[0] == "windowskept" { w.orderOut(nil) } else { w.close() } }
            await wait(3) { left.allSatisfy { $0() == nil } }
            print("closed \(left.count), still there \(left.filter { $0() != nil }.count)")
        case "welcome": Windows.shared.showWelcome()
        case "skipwelcome": Windows.shared.skipWelcome()
        case "arrow": // arrow left|right: the key, pressed in the welcome
            let key = words[1] == "left" ? NSLeftArrowFunctionKey : NSRightArrowFunctionKey, sign = String(UnicodeScalar(UInt16(key))!)
            guard let w = NSApp.windows.first(where: { $0.title == "Welcome to Pluck" }), let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad], timestamp: 0, windowNumber: w.windowNumber, context: nil, characters: sign, charactersIgnoringModifiers: sign, isARepeat: false, keyCode: words[1] == "left" ? 123 : 124) else { return print("no welcome") }
            let before = Preferences.shared.welcomeStep, isTaken = w.performKeyEquivalent(with: e)
            await wait(0.3) { Preferences.shared.welcomeStep != before }
            w.contentView?.layoutSubtreeIfNeeded()  // Or the next key can reach buttons that don't know the new step yet.
            print("arrow \(words[1]) \(isTaken ? "taken" : "ignored"), step \(Preferences.shared.welcomeStep)")
        case "welcomes": print("welcome begins at \(WelcomeView.next), done \(Preferences.shared.hasWelcomed), exact \(Preferences.shared.usesExactText)")
        case "card":
            let area = NSRect(x: 500, y: 500, width: 300, height: 60)
            if words[1] == "text" { ResultCard.shared.show(.copied(Entry(text: step.dropFirst(10).replacingOccurrences(of: "|", with: "\n")), .text, isKept: true), near: area) }
            else if words[1] == "none" { ResultCard.shared.show(.nothing, near: area) }
            else { ResultCard.shared.show(.working, near: area) }
        case "knobs": print("wrong: \(Knobs.wrongStandards.joined(separator: ", "))")
        case "terminal": // terminal [app]: what the tab says, copies and runs
            let app = words.count > 1 ? words[1...].joined(separator: " ") : Bundle.main.bundlePath
            print("state: \(InTerminal.state(of: app).rawValue)\nsetup: \(InTerminal.setup(for: app))")
            InTerminal.groups.flatMap { $0.examples.flatMap { [$0] + $0.more } }.forEach { print("command: \($0.typed)") }
            try? Data(InTerminal.script(for: app).utf8).write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "setup.command"))
            try? Data(InTerminal.undoScript.utf8).write(to: URL(fileURLWithPath: NSTemporaryDirectory() + "unlink.command"))
        case "copy": Clipboard.copy(step.dropFirst(5).description)
        case "seed":
            for text in ["npm run build -- --watch", "Meeting moved to 3:45 PM on Thursday; bring the Q3 report.", "https://example.com/help?id=42", "func render(_ size: CGSize) -> CGImage? {\n    guard let ctx = makeContext(size) else { return nil }\n    return ctx.makeImage()\n}", "The ferry leaves at nine, so be at the pier by half past eight."] { History.shared.add(text) }
        case "shot": // shot file window-title, or shot file x y w h
            let shot = Process()
            shot.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            if words.count == 6 { shot.arguments = ["-x", "-C", "-R" + words[2...5].joined(separator: ","), words[1]] }
            else {
                let title = words.dropFirst(2).joined(separator: " ")
                guard let w = NSApp.windows.first(where: { $0.isVisible && ($0.title == title || "\(type(of: $0))" == title) }) else { return print("no window \(title)") }
                shot.arguments = ["-x", "-o", "-l\(w.windowNumber)", words[1]]
            }
            await withCheckedContinuation { c in
                shot.terminationHandler = { _ in c.resume() }
                do { try shot.run() } catch { c.resume() }
            }
        case "move": // move title x y: put a window at a known place, measured from the top left
            guard let w = NSApp.windows.first(where: { $0.isVisible && $0.title == words[1...].dropLast(2).joined(separator: " ") }) else { return print("no window") }
            w.setFrameTopLeftPoint(NSPoint(x: Double(words[words.count - 2])!, y: NSScreen.screens[0].frame.height - Double(words[words.count - 1])!))
        case "drag", "press":
            // drag x y w h [steps] in points from the top left of the main screen; press leaves the button down.
            let n = words[1...4].map { Double($0)! }, count = words.count > 5 ? Int(words[5])! : 12
            guard let panel = overlays.first(where: { $0.displayID == NSScreen.screens[0].displayID }) else { return print("no overlay") }
            func event(_ type: NSEvent.EventType, _ x: Double, _ y: Double) -> NSEvent {
                NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: panel.frame.height - y), modifierFlags: held, timestamp: ProcessInfo.processInfo.systemUptime,
                                   windowNumber: panel.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
            }
            panel.sendEvent(event(.leftMouseDown, n[0], n[1]))
            for i in 1...count {
                let t = Double(i) / Double(count)
                panel.sendEvent(event(.leftMouseDragged, n[0] + n[2] * t, n[1] + n[3] * t))
                try? await Task.sleep(for: .milliseconds(8))
            }
            if words[0] == "drag" { panel.sendEvent(event(.leftMouseUp, n[0] + n[2], n[1] + n[3])) }
        case "hotkey": // What macOS sends when the shortcut is pressed, delivered the same way.
            print("shortcuts refused by macOS: \(HotKeys.shared.failed.count)")
            var event: EventRef?, id = EventHotKeyID(signature: 0x504C_434B, id: 0)
            CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
            SetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), MemoryLayout<EventHotKeyID>.size, &id)
            SendEventToEventTarget(event, GetApplicationEventTarget())
        case "modifiers": // modifiers none|shift|option
            let flags: NSEvent.ModifierFlags = words[1] == "shift" ? .shift : words[1] == "option" ? .option : []
            let e = NSEvent.keyEvent(with: .flagsChanged, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: 56)!
            overlays.first?.surface.flagsChanged(with: e)
            held = flags
        case "appearance": NSApp.appearance = NSAppearance(named: words[1] == "light" ? .aqua : .darkAqua)
        case "escape":
            let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: 0, context: nil, characters: "\u{1b}", charactersIgnoringModifiers: "\u{1b}", isARepeat: false, keyCode: 53)!
            overlays.first?.surface.keyDown(with: e)
        case "file": cards = []; (NSApp.delegate as? AppDelegate)?.application(NSApp, open: [URL(fileURLWithPath: words[1...].joined(separator: " "))])
        case "until": // until the clipboard changes
            let before = Place.clipboard.changeCount
            while Place.clipboard.changeCount == before, CFAbsoluteTimeGetCurrent() - started < 10 { try? await Task.sleep(for: .milliseconds(1)) }
            print("clipboard after \(Int((CFAbsoluteTimeGetCurrent() - started) * 1000)) ms")
        case "paste": print("clipboard: [\(Place.clipboard.string(forType: .string) ?? "nothing")]")
        case "state": print("overlays \(overlays.count) ink \(NSApp.windows.filter { $0 is InkPanel && $0.isVisible }.count) keywindow \(NSApp.keyWindow.map { "\(type(of: $0))" } ?? "none") key \(overlays.contains(where: \.isKeyWindow)) active \(NSApp.isActive) selecting \(CaptureController.shared.isSelecting) cursor \(NSCursor.currentSystem?.image.size ?? .zero) front \(NSWorkspace.shared.frontmostApplication?.localizedName ?? "-")")
        case "inuse": // what the app itself still holds, without what macOS keeps for pictures or hasn't taken back
            var all = malloc_statistics_t()
            malloc_zone_statistics(nil, &all)
            print("inuse \(all.size_in_use / 1024) KB")
        case "memory": print("memory \(footprint) MB"); memoryAtFirst = memoryAtFirst ?? footprint
        case "under": // under megabytes seconds: until no more than that is in use, or the time is over. +megabytes: that much more than `memory` said the first time
            let most = words[1].hasPrefix("+") ? (memoryAtFirst ?? 0) + UInt64(words[1].dropFirst())! : UInt64(words[1])!
            await wait(Double(words[2])!) { footprint <= most }
        case "windows": for w in NSApp.windows where w.isVisible { print("window \(w.windowNumber) \(type(of: w)) \(w.title) \(w.frame)") }
        case "loading": // loads the small model over and over, so that quitting falls into it. `loading still` quits as if nothing waited for it
            for _ in 0..<3 { Thread.detachNewThread { let place = Reader.directory(.fast); while true { autoreleasepool { _ = try? Engine(directory: place) } } } }
            try? await Task.sleep(for: .milliseconds(150))
            if words.last == "still" { exit(0) }
        case "quit": NSApp.terminate(nil)
        default: print("unknown step \(step)")
        }
    }
}
#endif

#if DEBUG
/// A window with a picture in it, for the README.
/// What lies behind the poster in the film: a desk, a note that the text is pasted into, the keys as they are pressed, and the number of the frame.
private struct FilmScene: View {
    final class Now: ObservableObject { @Published var keys: [String] = []; @Published var words = ""; @Published var frame = 0; @Published var pointer = CGPoint.zero }
    @ObservedObject var now: Now
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let isDark = scheme == .dark
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: isDark ? [Color(red: 0.16, green: 0.18, blue: 0.24), Color(red: 0.09, green: 0.10, blue: 0.14)] : [Color(red: 0.87, green: 0.91, blue: 0.95), Color(red: 0.77, green: 0.84, blue: 0.91)], startPoint: .top, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 0) {
                TitleBar(title: "Note")
                HStack(alignment: .bottom, spacing: 1) {
                    Text(now.words.isEmpty ? " " : now.words).font(.system(size: 14)).lineSpacing(5)
                    if now.words.isEmpty { Rectangle().fill(Color.accentColor).frame(width: 2, height: 17) }
                }
                .padding(.horizontal, 14).padding(.top, 12)
                Spacer(minLength: 0)
            }
            .frame(width: 282, height: 248, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isDark ? Color(white: 0.16) : .white).shadow(color: .black.opacity(0.18), radius: 10, y: 4))
            .offset(x: 554, y: 76)
            // The poster lies on this one, in a window of its own.
            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(white: 0.5)).frame(width: 498, height: 246).shadow(color: .black.opacity(0.18), radius: 10, y: 4).offset(x: 25, y: 77)
        }
        .frame(width: 860, height: 400).padding(.bottom, 60).frame(height: 460, alignment: .top)
        .overlay(alignment: .bottomLeading) { HStack(spacing: 0) { ForEach(0..<8) { bit in Rectangle().fill(now.frame >> bit & 1 == 1 ? Color.black : .white).frame(width: 20, height: 20) } } }
        .background(Color(white: 0.5))
    }
}

private struct TitleBar: View {
    var title: String
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 8) {
            ForEach([Color(red: 1, green: 0.37, blue: 0.34), Color(red: 1, green: 0.74, blue: 0.18), Color(red: 0.16, green: 0.78, blue: 0.25)], id: \.self) { Circle().fill($0).frame(width: 12, height: 12) }
            Text(title).font(.system(size: 13, weight: .semibold)).padding(.leading, 8)
            Spacer()
        }
        .padding(.horizontal, 12).frame(height: 30).background(Color(white: scheme == .dark ? 0.22 : 0.94))
    }
}

private struct FilmKeys: View {
    @ObservedObject var now: FilmScene.Now
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        HStack(spacing: 6) { ForEach(now.keys, id: \.self) { k in Text(k).font(.system(size: 20, weight: .semibold)).frame(width: 40, height: 40).background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(scheme == .dark ? Color(white: 0.24) : .white).shadow(color: .black.opacity(0.2), radius: 3, y: 1)) } }
            .frame(width: 860, height: 70)
    }
}

private struct Poster: View {
    var body: some View {
        VStack(spacing: 0) {
            TitleBar(title: "Poster.png")
            VStack(spacing: 5) {
                Text("Harbor Market").font(.custom("Georgia-Bold", size: 40)).padding(.bottom, 8)
                Text("Every Saturday, 9 to 4").font(.custom("Georgia", size: 21))
                Text("Pier 7, rain or shine").font(.custom("Georgia", size: 21))
            }
            .foregroundStyle(Color(red: 1, green: 0.96, blue: 0.88))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LinearGradient(colors: [Color(red: 0.06, green: 0.27, blue: 0.34), Color(red: 0.13, green: 0.43, blue: 0.45)], startPoint: .top, endPoint: .bottom))
        }
        .frame(width: 500, height: 248)
    }
}

/// Something for the notification to lie on.
private struct MadeUpDesk: View {
    var isOpposite = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let isDark = (scheme == .dark) != isOpposite
        let colours: [Color] = isDark ? [Color(red: 0.62, green: 0.25, blue: 0.40), Color(red: 0.16, green: 0.12, blue: 0.30), Color(red: 0.10, green: 0.48, blue: 0.62)]
            : [Color(red: 1, green: 0.72, blue: 0.80), Color(red: 0.90, green: 0.88, blue: 0.97), Color(red: 0.55, green: 0.86, blue: 0.95)]
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: colours, startPoint: .topLeading, endPoint: .bottomTrailing)
            Text(String(repeating: "The ferry leaves at nine, so be at the pier by half past eight. Bring a coat, because the wind picks up once you pass the lighthouse. ", count: 9))
                .font(.system(size: 16, design: .serif)).lineSpacing(6).foregroundStyle(isDark ? Color(white: 0.85) : Color(white: 0.12)).padding(24).frame(width: 540, height: 520, alignment: .topLeading)
                .background(isDark ? Color(white: 0.11) : .white).padding(20)
        }
    }
}
#endif
