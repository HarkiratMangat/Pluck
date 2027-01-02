import AppKit
import Combine
import PluckCore
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation, NSServicesMenuRequestor {
    private var lit: (item: NSMenuItem, wasTemplate: Bool)?
    private var status: NSStatusItem?
    let statusMenu = NSMenu()
    private weak var phones: NSMenu?
    private var mark: MenuMark?
    private var watching: Set<AnyCancellable> = []
    private let preferences = Preferences.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Thin scroll bars with a mouse too, since the wide ones bring a white strip onto see-through windows. Only a default:
        // whoever asked macOS to always show them still gets them.
        UserDefaults.standard.register(defaults: ["AppleShowScrollBars": "WhenScrolling"])
        NSApp.mainMenu = Self.mainMenu()
        Focus.start()
        HotKeys.shared.perform = { action in MainActor.assumeIsolated { self.perform(action) } }
        preferences.$shortcuts.sink { HotKeys.shared.register($0) }.store(in: &watching)
        preferences.$showsMenuIcon.sink { [weak self] in self?.showIcon($0) }.store(in: &watching)
        CaptureController.shared.needsPermission = { Windows.shared.showWelcome() }
        preferences.$clicksToCapture.sink { [weak self] in self?.setClick($0) }.store(in: &watching)
        ResultCard.shared.happened = { [weak self] in if let icon = $0.icon { self?.mark?.say(icon, $0.ink, isProblem: $0.isProblem) } }
        ResultCard.shared.openEntry = { Windows.shared.showHistory($0) }
        ResultCard.shared.openUpdates = { Windows.shared.showSettings(.updates) }
        ResultCard.shared.perform = { [weak self] act in
            switch act {
            case .allow: SharedWords.request()
            case .again: CaptureController.shared.begin()
            case .browse: self?.chooseFile()
            case .news: Windows.shared.showSettings(.updates)
            case .find(let url): NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        // Reading a file needs no permission, and the welcome would lie over it. It comes with the next start, or the first capture.
        if !Desk.opensQuietly && !hasFiles && (!preferences.hasWelcomed || !ScreenGrabber.isAllowed) || CommandLine.arguments.contains("--welcome") {
            #if DEBUG
            if ProcessInfo.processInfo.environment["PLUCK_QUIET"] == nil { Windows.shared.showWelcome() }
            #else
            Windows.shared.showWelcome()
            #endif
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { _ = History.shared; SendTo.tidy(); Chime.warm(Preferences.shared.sound); ResultCard.shared.warm(); Task { _ = await LoginItem.look() } }
        if CommandLine.arguments.contains("--updated") { ResultCard.shared.show(.note("Pluck \(Updater.version) installed", "Settings and history kept", .done, Ink.green, .news), near: nil) }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.6) { Icon.warm() }
        EmojiTable.folder = History.folder
        // Only asked when lines are joined and one ends in a hyphen.
        Split.isWord = { word in
            func ask() -> Bool { word.count > 1 && NSSpellChecker.shared.checkSpelling(of: word, startingAt: 0).location == NSNotFound }
            return Thread.isMainThread ? ask() : DispatchQueue.main.sync(execute: ask)
        }
        EmojiTable.maker = Bundle.main.executableURL
        // Once per version of macOS, and out of the way of starting up.
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) { EmojiTable.makeIfMissing() }
        Updater.shared.start()
        Desk.shared.open()
        #if DEBUG
        Rehearsal.runIfAsked()
        #endif
    }

    /// Opening the app a second time is how people look for it when the icon is hidden or lost behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if Desk.shared.isOpening { return true }
        Desk.shared.wasUsed()
        if !hasVisibleWindows { Windows.shared.showSettings() }
        return true
    }

    /// Started for a file that somebody chose to open. macOS hands it over before the start is finished.
    private var hasFiles = false
    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        hasFiles = true
        // As a picture it would give its first page alone.
        if files.contains(where: ImageFile.holdsPages), Windows.shared.showFiles(SheetDesk(files)) { return }
        guard files.count > 1 else { return files.first.map(readFile) ?? () }
        CaptureController.shared.read(files.map { url in { ImageFile.load(url) } })
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply { Windows.shared.isQuitting = true; return .terminateNow }
    func applicationWillTerminate(_ notification: Notification) { Desk.shared.close(); History.shared.flush(); Updater.shared.sweep(); Sharing.shared.stop(); Self.leaveAtOnce() }
    /// Otherwise macOS would clear away what ONNX Runtime relies on while a page is still being read, and quitting would end in a crash. Asked for last, so it
    /// comes first, when AppKit is done with everything.
    private static func leaveAtOnce() { atexit { fflush(nil); _exit(0) } }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private func perform(_ action: Action) {
        Desk.shared.wasUsed()
        switch action {
        case .capture: CaptureController.shared.begin()
        case .capturePasting: CaptureController.shared.begin(Intent(pastesInto: NSWorkspace.shared.frontmostApplication?.processIdentifier))
        case .captureJoined: CaptureController.shared.begin(Intent(joinsLines: preferences.keepLineBreaks))
        case .captureAdding: CaptureController.shared.begin(Intent(addsToClipboard: true))
        case .captureUnsaved: CaptureController.shared.begin(Intent(isUnsaved: true))
        case .captureFormula: CaptureController.shared.beginFormula()
        case .captureAgain: CaptureController.shared.again()
        case .history: Windows.shared.showHistory()
        }
    }

    // MARK: Menu bar

    private func showIcon(_ visible: Bool) {
        if visible, status == nil {
            let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
            item.button?.image = Ink.menuIcon
            item.button?.toolTip = "Pluck"
            item.button?.target = self
            item.button?.action = #selector(clicked)
            item.button?.sendAction(on: [.leftMouseUp, .rightMouseDown])
            item.button?.setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Open Menu") { [weak self] in self?.openMenu(); return true }])
            statusMenu.delegate = self
            status = item
            mark = MenuMark(item.button)
            setClick(preferences.clicksToCapture)
        } else if !visible, let item = status {
            NSStatusBar.system.removeStatusItem(item)
            status = nil
            mark = nil
        }
    }

    /// With a menu of its own macOS opens it at every click. Without one the click comes here.
    private func setClick(_ captures: Bool) { status?.menu = captures ? nil : statusMenu }

    @objc private func clicked() {
        let event = NSApp.currentEvent, isOther = event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true
        // An area is drawn with the mouse, so with VoiceOver on the menu is of more use.
        if isOther || NSWorkspace.shared.isVoiceOverEnabled { openMenu() } else { CaptureController.shared.begin() }
    }

    func openMenu() {
        status?.menu = statusMenu
        status?.button?.performClick(nil)
        setClick(preferences.clicksToCapture)
    }

    #if DEBUG
    var clickOpensMenu: Bool { status?.menu != nil }
    /// Opens a submenu the way a click does, for pictures.
    func openSubmenu(_ title: String) { statusMenu.items.first { $0.title == title }.map { item in item.submenu?.popUp(positioning: nil, at: NSPoint(x: 700, y: 850), in: nil) } }
    func closeMenu() { statusMenu.cancelTracking(); statusMenu.items.forEach { $0.submenu?.cancelTracking() } }
    #endif

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === phones { return PhoneMenu.add(to: menu) }
        guard menu === statusMenu else { return }
        Desk.shared.wasUsed()
        menu.removeAllItems()
        func row(_ icon: Icon, _ ink: NSColor?) -> NSImage { icon.image(.regular, ink, canvas: NSSize(width: 26, height: 18)) }
        /// The one everyday action is twice as tall, and the only one between crop marks.
        func enlarge(_ item: NSMenuItem, _ image: NSImage) {
            // The line of text is what makes the row tall. A tall icon would leave the title at its foot.
            let line = NSMutableParagraphStyle()
            line.minimumLineHeight = 34
            item.attributedTitle = NSAttributedString(string: item.title, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .paragraphStyle: line, .baselineOffset: 7.25])
            item.image = image
        }
        func add(_ title: String, _ selector: Selector, _ action: Action? = nil, key: String = "", icon: NSImage? = nil, to target: NSMenu? = nil) {
            let item = NSMenuItem(title: title, action: selector, keyEquivalent: key)
            item.target = self
            item.image = icon
            if let action, let s = preferences.shortcuts[action] {
                item.keyEquivalent = s.menuKey
                item.keyEquivalentModifierMask = s.modifiers
            }
            (target ?? menu).addItem(item)
        }
        func submenu(_ title: String, _ icon: NSImage?) -> NSMenu {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: ""), inner = NSMenu()
            item.image = icon
            item.submenu = inner
            menu.addItem(item)
            return inner
        }
        // Short on purpose: the shortcut does the everyday work, and whatever is occasional waits one level down.
        if ScreenGrabber.isAllowed {
            add("Capture Text", #selector(capture), .capture)
            enlarge(menu.items.last!, Icon.text.image(.condensed, Ink.cyan, marks: .small))
            menu.addItem(.separator())
            // Without a last area the row is off, and so is its colour.
            add("Capture Last Area", #selector(captureAgain), .captureAgain, icon: row(.again, preferences.lastArea == nil ? nil : Ink.cyan))
            // With history off nothing is ever saved.
            if preferences.historyLimit > 0 { add("Capture Without Saving", #selector(captureUnsaved), .captureUnsaved, icon: row(.unsaved, Ink.magenta)) }
            // Only for whoever has downloaded it.
            if FormulaReader.isHere { add("Capture Formula", #selector(captureFormula), .captureFormula, icon: row(.formula, Ink.cyan)) }
        } else {
            add("Allow Screen Recording…", #selector(allow))
            enlarge(menu.items.last!, Icon.text.image(.condensed, Ink.cyan, marks: .small))
            menu.addItem(.separator())
        }
        let read = submenu("Capture from File", row(.picture, Ink.yellow))
        add("Browse…", #selector(chooseFile), to: read)
        add("From Clipboard…", #selector(readClipboard), to: read)
        // The phones wait until this menu opens: asking for them takes a moment, and most people never need them.
        read.delegate = self
        phones = read
        if preferences.historyLimit > 0 {
            let recent = submenu("History", row(.history, Ink.violet))
            let all = History.shared.entries.filter { !$0.preview.isEmpty }, pinned = all.filter(\.isPinned).prefix(8)
            // Pinned ones first, as in the window, and then the newest.
            for entry in pinned + all.filter({ !$0.isPinned }).prefix(8) {
                if !entry.isPinned, recent.items.last?.image != nil { recent.addItem(.separator()) }
                let preview = entry.preview
                add(preview.count > 36 ? preview.prefix(35).trimmingCharacters(in: .whitespaces) + "…" : preview, #selector(copyEntry(_:)), icon: entry.isPinned ? row(.pinned, nil) : nil, to: recent)
                recent.items.last?.representedObject = entry.text
                recent.items.last?.toolTip = String(entry.text.prefix(600))
            }
            if !recent.items.isEmpty { recent.addItem(.separator()) }
            add("Show History", #selector(showHistory), .history, to: recent)
        }
        menu.addItem(.separator())
        add("About Pluck", #selector(showAbout), icon: row(.info, Ink.grey))
        let waiting = preferences.blocksInternet ? nil : Updater.shared.waiting
        add(preferences.blocksInternet ? "Check for Updates: Off the Grid" : waiting.map { "Update to \($0)…" } ?? "Check for Updates…", #selector(checkForUpdates), icon: row(.update, waiting == nil ? Ink.grey : Ink.teal))
        add("Settings…", #selector(showSettings), key: ",", icon: row(.gear, Ink.grey))
        menu.addItem(.separator())
        // The shortcut belongs to a hidden row: one with a view of its own does not answer to it.
        add("Quit Pluck", #selector(quit), key: "q")
        menu.items.last!.isHidden = true
        menu.items.last!.allowsKeyEquivalentWhenHidden = true
        let footer = NSMenuItem(title: "Quit Pluck", action: #selector(quit), keyEquivalent: "")
        footer.target = self
        footer.view = MenuFooter { [weak self] in self?.quit() }
        menu.addItem(footer)
    }

    func menu(_ menu: NSMenu, willHighlight item: NSMenuItem?) {
        (menu.items.last?.view as? MenuFooter)?.isChosen = item?.view is MenuFooter
        // The chosen row turns the accent colour, where only a white icon shows. While a submenu is used, the row above stays chosen.
        guard menu === statusMenu else { return }
        lit?.item.image?.isTemplate = lit?.wasTemplate ?? false
        lit = item.flatMap { i in i.image.map { (i, $0.isTemplate) } }
        item?.image?.isTemplate = true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(readClipboard): CaptureController.clipboardHasImage
        case #selector(captureAgain): preferences.lastArea != nil
        case #selector(checkForUpdates): !preferences.blocksInternet
        default: true
        }
    }

    // The menu needs a moment to leave the screen, or it ends up in the picture.
    @objc private func captureUnsaved() { afterMenu { CaptureController.shared.begin(Intent(isUnsaved: true)) } }
    @objc private func captureFormula() { perform(.captureFormula) }
    @objc private func capture() { afterMenu { CaptureController.shared.begin() } }
    @objc private func captureAgain() { afterMenu { CaptureController.shared.again() } }
    @objc private func allow() { Windows.shared.showWelcome() }
    @objc private func readClipboard() {
        guard let desk = CaptureController.clipboardDesk(), Windows.shared.showFiles(desk) else { return ResultCard.shared.show(.failure("No image on the clipboard", "Copy a picture first", .browse), near: nil) }
    }
    @objc private func copyEntry(_ item: NSMenuItem) { 
        guard let text = item.representedObject as? String else { return }
        Clipboard.copy(text)
        mark?.say(.history, Ink.violet)
    }
    @objc private func showHistory() { Windows.shared.showHistory() }
    @objc private func showSettings() { Windows.shared.showSettings() }
    @objc private func showAbout() { Windows.shared.showSettings(.about) }
    @objc private func checkForUpdates() {
        Windows.shared.showSettings(.updates)
        // Found already, there is nothing to ask.
        if case .available = Updater.shared.state, Updater.shared.waiting != nil { return }
        Updater.shared.check()
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc func openBluetooth() { if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") { NSWorkspace.shared.open(url) } }

    private func afterMenu(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { MainActor.assumeIsolated(work) }
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        (panel.allowedContentTypes, panel.allowsMultipleSelection) = ([.image, .pdf], true)
        panel.message = "Choose pictures or PDFs. Which pages and parts of them are read comes next."
        panel.prompt = "Open"
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, Windows.shared.showFiles(SheetDesk(panel.urls)) else {
            if !panel.urls.isEmpty, panel.url != nil { ResultCard.shared.show(.failure("It can’t be opened", "Choose a picture or a PDF", .browse), near: nil) }
            return Focus.giveBack()
        }
    }

    /// macOS asks who would take a picture from a phone.
    @objc func validRequestor(forSendType send: NSPasteboard.PasteboardType?, returnType: NSPasteboard.PasteboardType?) -> Any? {
        // Not from the menu of a text field in Pluck's own windows: the text goes to the clipboard, not into the field.
        if let click = NSApp.currentEvent, click.window?.styleMask.contains(.titled) == true,
           click.type == .rightMouseDown || click.type == .leftMouseDown && click.modifierFlags.contains(.control) { return nil }
        return send == nil && returnType.map { NSImage.imageTypes.contains($0.rawValue) } == true ? self : nil
    }

    /// macOS doesn't promise on which thread the picture arrives.
    nonisolated func readSelection(from board: NSPasteboard) -> Bool {
        let found = ImageFile.data(on: board)
        guard Thread.isMainThread else { return DispatchQueue.main.sync { MainActor.assumeIsolated { take(found) } } }
        return MainActor.assumeIsolated { take(found) }
    }

    private func take(_ found: Data?) -> Bool {
        if let found, Windows.shared.showFiles(SheetDesk(found, "From iPhone or iPad")) { return true }
        ResultCard.shared.show(.failure("Image can’t be opened", "Try taking it again"), near: nil)
        return false
    }

    private func readFile(_ url: URL) {
        guard let image = ImageFile.load(url) else {
            return ResultCard.shared.show(.failure("Image can’t be opened", "Choose a PNG, JPEG, HEIC or other image", .browse), near: nil)
        }
        CaptureController.shared.read(image)
    }

    /// Never shown for a menu bar app, but without it ⌘C, ⌘V, ⌘Z and ⌘W do nothing in its windows.
    private static func mainMenu() -> NSMenu {
        let main = NSMenu()
        func submenu(_ title: String, _ items: [(String, Selector, String, NSEvent.ModifierFlags)]) {
            let menu = NSMenu(title: title)
            for (name, action, key, modifiers) in items {
                let item = NSMenuItem(title: name, action: action, keyEquivalent: key)
                item.keyEquivalentModifierMask = modifiers
                menu.addItem(item)
            }
            let holder = NSMenuItem()
            holder.submenu = menu
            main.addItem(holder)
        }
        submenu("Pluck", [("Settings…", #selector(showSettings), ",", .command), ("Quit Pluck", #selector(NSApplication.terminate(_:)), "q", .command)])
        submenu("Edit", [
            ("Undo", Selector(("undo:")), "z", .command), ("Redo", Selector(("redo:")), "z", [.command, .shift]),
            ("Cut", #selector(NSText.cut(_:)), "x", .command), ("Copy", #selector(NSText.copy(_:)), "c", .command),
            ("Paste", #selector(NSText.paste(_:)), "v", .command), ("Select All", #selector(NSText.selectAll(_:)), "a", .command),
        ])
        submenu("Window", [("Close", #selector(NSWindow.performClose(_:)), "w", .command), ("Minimize", #selector(NSWindow.performMiniaturize(_:)), "m", .command)])
        return main
    }
}
