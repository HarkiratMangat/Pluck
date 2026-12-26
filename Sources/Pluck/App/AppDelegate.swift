import AppKit
import Combine
import PluckCore
import UniformTypeIdentifiers

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSMenuItemValidation, NSServicesMenuRequestor {
    private var lit: (item: NSMenuItem, wasTemplate: Bool)?
    private var status: NSStatusItem?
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
        NotificationCenter.default.publisher(for: .textDelivered).sink { [weak self] _ in MainActor.assumeIsolated { self?.mark?.copied() } }.store(in: &watching)
        ResultCard.shared.openEntry = { Windows.shared.showHistory($0) }
        if !preferences.hasWelcomed || !ScreenGrabber.isAllowed || CommandLine.arguments.contains("--welcome") {
            #if DEBUG
            if ProcessInfo.processInfo.environment["PLUCK_QUIET"] == nil { Windows.shared.showWelcome() }
            #else
            Windows.shared.showWelcome()
            #endif
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { _ = History.shared; Chime.warm(Preferences.shared.sound); ResultCard.shared.warm() }
        if CommandLine.arguments.contains("--updated") { ResultCard.shared.show(.note("Pluck \(Updater.version) installed", "Settings and history kept", symbol: "checkmark", Ink.green), near: nil) }
        EmojiTable.folder = History.folder
        EmojiTable.maker = Bundle.main.executableURL
        // Once per version of macOS, and out of the way of starting up.
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 3) { EmojiTable.makeIfMissing() }
        #if DEBUG
        Rehearsal.runIfAsked()
        #endif
    }

    /// Opening the app a second time is how people look for it when the icon is hidden or lost behind the notch.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { Windows.shared.showSettings() }
        return true
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        let files = urls.filter(\.isFileURL)
        guard files.count > 1 else { return files.first.map(readFile) ?? () }
        CaptureController.shared.read(files.map { url in { ImageFile.load(url) } })
    }

    func applicationWillTerminate(_ notification: Notification) { History.shared.flush(); Sharing.shared.stop() }
    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private func perform(_ action: Action) {
        switch action {
        case .capture: CaptureController.shared.begin()
        case .captureJoined: CaptureController.shared.begin(Intent(joinsLines: preferences.keepLineBreaks))
        case .captureAdding: CaptureController.shared.begin(Intent(addsToClipboard: true))
        case .captureUnsaved: CaptureController.shared.begin(Intent(isUnsaved: true))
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
            let menu = NSMenu()
            menu.delegate = self
            item.menu = menu
            status = item
            mark = MenuMark(item.button)
        } else if !visible, let item = status {
            NSStatusBar.system.removeStatusItem(item)
            status = nil
            mark = nil
        }
    }

    #if DEBUG
    var statusMenu: NSMenu? { status?.menu }
    func openMenu() { status?.button?.performClick(nil) }
    /// Opens a submenu the way a click does, for pictures.
    func openSubmenu(_ title: String) { status?.menu?.items.first { $0.title == title }.map { item in item.submenu?.popUp(positioning: nil, at: NSPoint(x: 700, y: 850), in: nil) } }
    func closeMenu() { status?.menu?.cancelTracking(); status?.menu?.items.forEach { $0.submenu?.cancelTracking() } }
    #endif

    func menuNeedsUpdate(_ menu: NSMenu) {
        if menu === phones { return PhoneMenu.add(to: menu) }
        guard menu === status?.menu else { return }
        menu.removeAllItems()
        /// The one everyday action is twice as tall.
        func enlarge(_ item: NSMenuItem, _ symbol: String) {
            // The line of text is what makes the row tall. A tall icon would leave the title at its foot.
            let line = NSMutableParagraphStyle()
            line.minimumLineHeight = 34
            item.attributedTitle = NSAttributedString(string: item.title, attributes: [.font: NSFont.systemFont(ofSize: 15, weight: .semibold), .paragraphStyle: line, .baselineOffset: 7.25])
            item.image = MenuIcon.image(symbol, Ink.cyan, isBig: true)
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
            enlarge(menu.items.last!, "text.viewfinder")
            if preferences.historyLimit > 0 {
                // Takes the place of the first row while Option is held. With Option in the shortcut already it can't, and gets a row.
                let first = menu.items.last!, canSwap = !first.keyEquivalentModifierMask.contains(.option)
                let unsaved = NSMenuItem(title: "Capture Without Saving", action: #selector(captureUnsaved), keyEquivalent: canSwap ? first.keyEquivalent : "")
                if canSwap { unsaved.keyEquivalentModifierMask = first.keyEquivalentModifierMask.union(.option) }
                unsaved.isAlternate = canSwap
                unsaved.target = self
                if canSwap { enlarge(unsaved, "eye.slash") } else { unsaved.image = MenuIcon.image("eye.slash", Ink.cyan) }
                menu.addItem(unsaved)
            }
            menu.addItem(.separator())
            // Without a last area the row is off, and so is its colour.
            add("Capture Last Area", #selector(captureAgain), .captureAgain, icon: MenuIcon.image("arrow.counterclockwise", preferences.lastArea == nil ? nil : Ink.cyan))
        } else {
            add("Allow Screen Recording…", #selector(allow))
            enlarge(menu.items.last!, "text.viewfinder")
            menu.addItem(.separator())
        }
        if preferences.historyLimit > 0 {
            let recent = submenu("Copy Recent", MenuIcon.image("clock", Ink.magenta))
            for entry in History.shared.entries.filter({ !$0.preview.isEmpty }).prefix(8) {
                let preview = entry.preview
                add(preview.count > 36 ? preview.prefix(35).trimmingCharacters(in: .whitespaces) + "…" : preview, #selector(copyEntry(_:)), to: recent)
                recent.items.last?.representedObject = entry.text
                recent.items.last?.toolTip = String(entry.text.prefix(600))
            }
            if !recent.items.isEmpty { recent.addItem(.separator()) }
            add("Show History", #selector(showHistory), .history, to: recent)
        }
        let read = submenu("OCR an Image", MenuIcon.image("photo", Ink.yellow))
        add("From Clipboard", #selector(readClipboard), to: read)
        add("From File…", #selector(chooseFile), to: read)
        // The phones wait until this menu opens: asking for them takes a moment, and most people never need them.
        read.delegate = self
        phones = read
        menu.addItem(.separator())
        add("About Pluck", #selector(showAbout), icon: MenuIcon.image("info.circle", Ink.grey))
        add("Check for Updates…", #selector(checkForUpdates), icon: MenuIcon.image("arrow.down.circle", Ink.grey))
        add("Settings…", #selector(showSettings), key: ",", icon: MenuIcon.image("gearshape", Ink.grey))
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
        guard menu === status?.menu else { return }
        lit?.item.image?.isTemplate = lit?.wasTemplate ?? false
        lit = item.flatMap { i in i.image.map { (i, $0.isTemplate) } }
        item?.image?.isTemplate = true
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(readClipboard): CaptureController.clipboardHasImage
        case #selector(captureAgain): preferences.lastArea != nil
        default: true
        }
    }

    // The menu needs a moment to leave the screen, or it ends up in the picture.
    @objc private func captureUnsaved() { afterMenu { CaptureController.shared.begin(Intent(isUnsaved: true)) } }
    @objc private func capture() { afterMenu { CaptureController.shared.begin() } }
    @objc private func captureAgain() { afterMenu { CaptureController.shared.again() } }
    @objc private func allow() { Windows.shared.showWelcome() }
    @objc private func readClipboard() { CaptureController.shared.readClipboardImage() }
    @objc private func copyEntry(_ item: NSMenuItem) { 
        guard let text = item.representedObject as? String else { return }
        Clipboard.copy(text)
        mark?.copied()
    }
    @objc private func showHistory() { Windows.shared.showHistory() }
    @objc private func showSettings() { Windows.shared.showSettings() }
    @objc private func showAbout() { Windows.shared.showSettings(.about) }
    @objc private func checkForUpdates() {
        Windows.shared.showSettings(.about)
        Updater.shared.check()
    }
    @objc private func quit() { NSApp.terminate(nil) }
    @objc func openBluetooth() { if let url = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") { NSWorkspace.shared.open(url) } }

    private func afterMenu(_ work: @escaping @MainActor () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { MainActor.assumeIsolated(work) }
    }

    @objc private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.message = "Choose an image to read the text from."
        panel.prompt = "Read"
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        defer { Focus.giveBack() }
        guard panel.runModal() == .OK, let url = panel.url else { return }
        readFile(url)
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
        let pages = ImageFile.pages(on: board)
        guard Thread.isMainThread else { return DispatchQueue.main.sync { MainActor.assumeIsolated { read(pages) } } }
        return MainActor.assumeIsolated { read(pages) }
    }

    private func read(_ pages: [() -> CGImage?]) -> Bool {
        guard !pages.isEmpty else {
            ResultCard.shared.show(.failure("Image can’t be opened", "Try taking it again"), near: nil)
            return false
        }
        CaptureController.shared.read(pages)
        return true
    }

    private func readFile(_ url: URL) {
        guard let image = ImageFile.load(url) else {
            return ResultCard.shared.show(.failure("Image can’t be opened", "Choose a PNG, JPEG, HEIC or other image", symbol: "exclamationmark"), near: nil)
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
