import AppKit
import PluckCore
import ScreenCaptureKit

/// What this one capture should do differently from the settings.
struct Intent: Equatable {
    var joinsLines = false
    var addsToClipboard = false
    var isUnsaved = false
    var isFormula = false
    /// The app that gets the text typed in as well.
    var pastesInto: pid_t?
    var source = Source.screen
    enum Source { case screen, lastArea, image, document }
}

@MainActor
final class CaptureController: NSObject, OverlayDelegate {
    static let shared = CaptureController()
    var needsPermission: () -> Void = {}

    private var panels: [OverlayPanel] = []
    private var fading: [InkPanel] = []
    private var intent = Intent()
    private var content: Task<SCShareableContent, Error>?
    private var frozen: [CGDirectDisplayID: CGImage] = [:]
    /// Which windows were where when the screen was frozen.
    private var frozenWindows: [[CFString: Any]]?
    private var early: (rect: CGRect, display: CGDirectDisplayID, taken: Date, work: Task<Result, Error>)?
    private var session = 0
    private var isStarting = false
    /// Whoever wants to be told what came of this capture: its text, empty when there was none, and nil when it was cancelled.
    private var asker: ((Swift.Result<String?, Error>) -> Void)?
    private func tell(_ outcome: Swift.Result<String?, Error>) { let a = asker; asker = nil; a?(outcome) }
    var isSelecting: Bool { !panels.isEmpty || isStarting }

    override private init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [NSWorkspace.sessionDidResignActiveNotification, NSWorkspace.screensDidSleepNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(screensChanged), name: name, object: nil)
        }
    }

    // MARK: Selecting

    func begin(_ intent: Intent = Intent(), then asker: ((Swift.Result<String?, Error>) -> Void)? = nil) {
        // The shortcut again means "never mind".
        if isSelecting { cancel(); asker?(.success(nil)); return }
        #if DEBUG
        // For the tests of the command: a picture in place of the screen, selected whole.
        if asker != nil, let path = ProcessInfo.processInfo.environment["PLUCK_SCREEN"], let image = ImageFile.load(URL(fileURLWithPath: path)) {
            self.asker = asker
            let all = CGRect(x: 0, y: 0, width: image.width, height: image.height), id = CGMainDisplayID()
            frozen = [id: image]
            let work = read(all, display: id, scale: 1, isFormula: intent.isFormula)
            frozen = [:]
            return finish(work, rect: all, on: id, near: .zero, intent: intent)
        }
        #endif
        guard ScreenGrabber.isAllowed else { needsPermission(); asker?(.success(nil)); return }
        self.asker = asker
        self.intent = intent
        session += 1
        early = nil
        frozen = [:]
        Reader.shared.prepare(Preferences.shared.model)
        ResultCard.shared.hide()

        guard Preferences.shared.freezesScreen else {
            if Preferences.shared.usesExactText, SharedWords.isAllowed { SharedWords.wake() }
            return present()
        }
        isStarting = true
        let current = session, hidden = leftovers
        Task {
            do {
                let content = try await ScreenGrabber.content()
                let windows = Exclusions.windowList()
                let screens = NSScreen.screens.map { ($0.displayID, $0.backingScaleFactor) }
                let images = try await withThrowingTaskGroup(of: (CGDirectDisplayID, CGImage).self) { group in
                    for (id, scale) in screens {
                        group.addTask { (id, try await ScreenGrabber.image(of: id, rect: nil, scale: scale, hiding: hidden, in: content)) }
                    }
                    return try await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
                }
                guard current == session, isStarting else { return }
                isStarting = false
                frozen = images
                frozenWindows = windows
                present()
            } catch {
                guard current == session else { return }
                isStarting = false
                tell(.failure(error))
                fail(error, near: nil)
            }
        }
    }

    private func present() {
        let pointer = NSEvent.mouseLocation
        panels = NSScreen.screens.map { screen in
            let panel = OverlayPanel(screen: screen, frozen: frozen[screen.displayID])
            panel.surface.delegate = self
            return panel
        }
        Background.allowCursor()
        panels.forEach { $0.show() }
        let under = panels.first { NSMouseInRect(pointer, $0.frame, false) } ?? panels.first
        under?.makeKey()
        under?.makeFirstResponder(under?.surface)
        Ink.crosshair.set()
        // Captures that were started to add or to join have their key already.
        if !intent.addsToClipboard, !intent.joinsLines, !intent.isFormula, intent.pastesInto == nil, let screen = under.flatMap({ NSScreen.with($0.displayID) }) { KeysTip.shared.offer(on: screen) }
        // Windows below may still be handing the pointer back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { [weak self] in if self?.panels.isEmpty == false { Ink.crosshair.set() } }
        if frozen.isEmpty {
            // Looked up now, while the area is being drawn, so that release only has to take the picture.
            // One throwaway pixel wakes the system's capture service, which otherwise costs the first real picture 100 ms.
            let id = under?.displayID ?? CGMainDisplayID()
            content = Task {
                let found = try await ScreenGrabber.content()
                Task { _ = try? await ScreenGrabber.image(of: id, rect: CGRect(x: 0, y: 0, width: 1, height: 1), scale: 1, hiding: [], in: found) }
                return found
            }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(lostKeyboard(_:)), name: NSWindow.didResignKeyNotification, object: nil)
    }

    func beginFormula() {
        // Without the model there is nothing to capture with, and this is where it is to be had.
        guard isSelecting || FormulaReader.isHere else { return Windows.shared.showSettings(.text) }
        begin(Intent(isFormula: true))
    }

    func cancel() {
        session += 1
        isStarting = false
        early?.work.cancel()
        early = nil
        dismissPanels()
        NSCursor.arrow.set()
        tell(.success(nil))
    }

    private func dismissPanels() {
        NotificationCenter.default.removeObserver(self, name: NSWindow.didResignKeyNotification, object: nil)
        KeysTip.shared.hide()
        for panel in panels {
            // Until its shade has lifted it must not end up in a picture.
            let ink = panel.inkPanel
            fading.append(ink)
            panel.hide { [weak self] in self?.fading.removeAll { $0 === ink } }
        }
        panels = []
        content = nil
        frozen = [:]
        frozenWindows = nil
    }

    @objc private func screensChanged() { if isSelecting { cancel() } }

    @objc private func lostKeyboard(_ note: Notification) {
        guard let panel = note.object as? OverlayPanel, panels.contains(panel) else { return }
        // Moving between displays hands the keyboard from one overlay to the next. Anything else took it away.
        DispatchQueue.main.async { [weak self] in
            guard let self, !panels.isEmpty, !panels.contains(where: \.isKeyWindow) else { return }
            cancel()
        }
    }

    // MARK: OverlayDelegate

    func overlayDidCancel() { cancel() }

    func overlayHint(for modifiers: NSEvent.ModifierFlags) -> String? {
        let result = resolved(modifiers)
        guard result != intent else { return nil }
        var parts: [String] = []
        if result.addsToClipboard { parts.append(HeldKeys.shift) }
        if result.joinsLines != intent.joinsLines { parts.append(HeldKeys.option(joins: result.joinsLines == Preferences.shared.keepLineBreaks)) }
        return parts.joined(separator: " · ")
    }

    private func resolved(_ modifiers: NSEvent.ModifierFlags) -> Intent {
        var i = intent
        if i.isFormula { return i }
        if modifiers.contains(.option) { i.joinsLines.toggle() }
        // Pasting would bring what was copied before along.
        if modifiers.contains(.shift), i.pastesInto == nil { i.addsToClipboard = true }
        return i
    }

    func overlay(_ view: OverlayView, isResting rect: CGRect) {
        guard let panel = view.window as? OverlayPanel, early?.rect != rect, !intent.isFormula else { return }
        early?.work.cancel()
        early = (rect, panel.displayID, .now, read(rect, display: panel.displayID, scale: panel.backingScaleFactor))
    }

    func overlay(_ view: OverlayView, didSelect rect: CGRect, modifiers: NSEvent.ModifierFlags) {
        guard let panel = view.window as? OverlayPanel else { return cancel() }
        Trace.start()
        let final = resolved(modifiers)
        // Held still for long enough, the picture may no longer match a moving screen.
        let ready = early.flatMap { $0.rect == rect && $0.display == panel.displayID && $0.taken.timeIntervalSinceNow > -1.5 ? $0.work : nil }
        // An outdated one would only stand in the way of the one that counts.
        if ready == nil { early?.work.cancel() }
        let work = ready ?? read(rect, display: panel.displayID, scale: panel.backingScaleFactor, isFormula: final.isFormula)
        early = nil
        if !final.isFormula { Preferences.shared.lastArea = (panel.displayID, rect) }

        // Gone the moment the button is up. Whatever comes next happens out of sight, and the notification reports it.
        let area = CGRect(x: panel.frame.minX + rect.minX, y: panel.frame.maxY - rect.maxY, width: rect.width, height: rect.height)
        dismissPanels()
        NSCursor.arrow.set()
        finish(work, rect: rect, on: panel.displayID, near: area, intent: final)
    }

    // MARK: Reading

    /// What an earlier capture may still have on screen.
    private var leftovers: Set<CGWindowID> { Set(fading.map { CGWindowID($0.windowNumber) } + [ResultCard.shared.windowID, KeysTip.shared.windowID].compactMap { $0 }) }

    /// The picture shows this much more than the selection on every side, in points. A letter that the edge runs through
    /// can then be seen whole. What lies out there is never read otherwise.
    private static let around: CGFloat = 32

    private func read(_ rect: CGRect, display: CGDirectDisplayID, scale: CGFloat, isFormula: Bool = false) -> Task<Result, Error> {
        let more = rect.insetBy(dx: -Self.around, dy: -Self.around).intersection(CGRect(origin: .zero, size: CGDisplayBounds(display).size))
        func pixels(_ r: CGRect) -> CGRect { CGRect(x: r.minX * scale, y: r.minY * scale, width: r.width * scale, height: r.height * scale).integral }
        let area = pixels(rect.offsetBy(dx: -more.minX, dy: -more.minY))
        let needsApps = Exclusions.shared.needsApps, frozenWindows = frozenWindows
        let hidden = Set(panels.flatMap(\.windowIDs)).union(leftovers)
        let still = frozen[display], content = content
        let model = Preferences.shared.model, codes = Preferences.shared.readsCodes, language = Preferences.shared.language
        let exact = !isFormula && Preferences.shared.usesExactText && SharedWords.isAllowed
        return Task {
            let image: CGImage, owners: Set<String>
            // A frozen screen shows a moment that the apps have left behind.
            let words = still == nil && exact ? SharedWords.ask(under: rect, on: display) : nil
            defer { words?.cancel() }
            if let still {
                guard let crop = still.cropping(to: pixels(more)) else { throw ScreenGrabber.GrabError.displayGone }
                image = crop
                owners = needsApps ? Exclusions.owners(of: rect, on: display, in: frozenWindows) : []
            } else {
                let found: SCShareableContent
                if let content { found = try await content.value } else { found = try await ScreenGrabber.content() }
                // Asked before and after, since a window can come or go around the moment of the picture.
                let before = needsApps ? Exclusions.owners(of: rect, on: display) : []
                image = try await ScreenGrabber.image(of: display, rect: more, scale: scale, hiding: hidden, in: found)
                owners = needsApps ? before.union(Exclusions.owners(of: rect, on: display)) : []
            }
            Trace.mark("picture taken")
            try Task.checkCancellation()
            if isFormula {
                var result = try await FormulaReader.result(image.cropping(to: area) ?? image, model: model, language: language)
                result.owners = owners
                return result
            }
            var result = try await Reader.shared.read(image, area: area, model: model, language: language, codes: codes)
            result.owners = owners
            var isExact = false
            if let words {
                let answer = await SharedWords.answer(of: words, within: 0.05)
                Trace.mark("apps answered")
                result.settle(by: answer, at: rect.offsetBy(dx: CGDisplayBounds(display).minX, dy: CGDisplayBounds(display).minY).origin, scale: scale)
                Trace.mark("words compared")
                isExact = !answer.words.isEmpty
            }
            // Handwriting, a photo, Arabic. Ordinary text never gets here, so it never waits.
            if !isExact, !result.page.isEmpty, result.page.isDoubtful || ExtraReader.isOn && result.page.wantsExtraReader(below: ExtraReader.limit), let part = image.cropping(to: area) {
                await result.improve(with: part, seen: await MacReader.shared.look(at: part), from: result.shift)
                Trace.mark("others asked")
            }
            return result
        }
    }

    #if DEBUG
    /// Reads an area of a made-up screen, by the same way as a real one that was frozen.
    func rehearse(_ screen: CGImage, _ rect: CGRect, scale: CGFloat) async -> Result? {
        frozen = [CGMainDisplayID(): screen]
        defer { frozen = [:] }
        return try? await read(rect, display: CGMainDisplayID(), scale: scale).value
    }
    #endif

    private func finish(_ work: Task<Result, Error>, rect: CGRect, on display: CGDirectDisplayID, near area: CGRect, intent: Intent) {
        let asker = asker
        self.asker = nil
        let slow = Task {
            try await Task.sleep(for: .milliseconds(450))
            if !Task.isCancelled, Preferences.shared.showsResult { ResultCard.shared.show(.working, near: area) }
        }
        Task {
            defer { slow.cancel() }
            do {
                let result = try await work.value
                Trace.mark("text read")
                slow.cancel()
                let text = Delivery.deliver(result, intent: intent, near: area, owners: result.owners)
                asker?(.success(text ?? ""))
            } catch {
                slow.cancel()
                asker?(.failure(error))
                fail(error, near: area)
            }
        }
    }

    private func fail(_ error: Error, near area: CGRect?) {
        if error is CancellationError { return }
        guard ScreenGrabber.isAllowed, (error as? SCStreamError)?.code != .userDeclined else {
            ResultCard.shared.hide()
            return needsPermission()
        }
        ResultCard.shared.show(.failure("The text could not be read", error.localizedDescription), near: area)
    }

    // MARK: Without drawing an area

    func again() {
        if isSelecting { return cancel() }
        guard ScreenGrabber.isAllowed else { return needsPermission() }
        guard let last = Preferences.shared.lastArea, let screen = NSScreen.with(last.display),
              CGRect(origin: .zero, size: screen.frame.size).contains(last.rect) else { return begin() }
        ResultCard.shared.hide()
        let work = read(last.rect, display: last.display, scale: screen.backingScaleFactor)
        let panel = InkPanel(screen: screen, frozen: nil)
        panel.ink.outline(last.rect)
        fading.append(panel)
        Task {
            // Shown only once the picture is safely taken, since it is not on the list of windows to leave out.
            _ = try? await work.value
            panel.orderFrontRegardless()
            panel.ink.fadeAway {
                panel.orderOut(nil)
                self.fading.removeAll { $0 === panel }
            }
        }
        let area = CGRect(x: screen.frame.minX + last.rect.minX, y: screen.frame.maxY - last.rect.maxY, width: last.rect.width, height: last.rect.height)
        finish(work, rect: last.rect, on: last.display, near: area, intent: Intent(source: .lastArea))
    }

    func read(_ image: CGImage) { read([{ image }]) }
    #if DEBUG
    /// So that pasting can be tried with a file, without the screen.
    static var pastesFiles: pid_t?
    #endif

    func read(_ pages: [() -> CGImage?]) {
        if Preferences.shared.showsResult { ResultCard.shared.show(.working, near: nil) }
        let model = Preferences.shared.model, codes = Preferences.shared.readsCodes, language = Preferences.shared.language
        Task {
            do {
                var results: [Result] = []
                for page in pages {
                    guard let image = page() else { continue }
                    // A picture can show anything, so macOS is asked at the same time and not only in doubt.
                    async let seen = MacReader.shared.look(at: image)
                    var result = try await Reader.shared.read(image, model: model, language: language, codes: codes)
                    let found = await seen
                    await result.improve(with: image, seen: found)
                    results.append(result)
                }
                guard let first = results.first else { return ResultCard.shared.show(.failure("Image can’t be opened", "Try another picture", .browse), near: nil) }
                // Codes know their place on one page only, so they count when there is one.
                var intent = Intent(source: .image)
                #if DEBUG
                intent.pastesInto = Self.pastesFiles
                #endif
                _ = Delivery.deliver(results.count == 1 ? first : Self.joined(results), intent: intent, near: nil, owners: nil)
            }
            catch { ResultCard.shared.show(.failure("The image could not be read", error.localizedDescription), near: nil) }
        }
    }

    /// Several pages as one, and one after the other as they stood before.
    static func joined(_ pages: [Result]) -> Result {
        let steps = pages.map(\.earlier.count).max() ?? 0
        return Result(page: Page(joining: pages.map(\.page)), earlier: (0..<steps).map { k in Page(joining: pages.map { $0.earlier.indices.contains(k) ? $0.earlier[k] : $0.page }) })
    }

    /// The picture or PDF that was copied, or the files.
    static func clipboardDesk() -> SheetDesk? {
        let board = Place.clipboard
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty { let desk = SheetDesk(urls); if !desk.sheets.isEmpty { return desk } }
        for type in [NSPasteboard.PasteboardType.pdf, .png, .tiff] { if let data = board.data(forType: type) { let desk = SheetDesk(data, "From the clipboard"); if !desk.sheets.isEmpty { return desk } } }
        return nil
    }

    static var clipboardHasImage: Bool {
        let board = Place.clipboard
        return board.availableType(from: [.png, .tiff, .pdf]) != nil
            || board.canReadObject(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: ["public.image", "com.adobe.pdf"]])
    }
}

/// An app that is not in front may not change the pointer unless it says so first. Pluck stays out of the way on purpose,
/// so it has to ask. The call is private but old and harmless; if it ever disappears the ordinary arrow shows instead.
enum Background {
    private static var asked = false
    static func allowCursor() {
        guard !asked else { return }
        asked = true
        typealias Connection = @convention(c) () -> Int32
        typealias SetProperty = @convention(c) (Int32, Int32, CFString, CFTypeRef) -> Int32
        guard let here = dlopen(nil, RTLD_LAZY), let connection = dlsym(here, "CGSMainConnectionID") ?? dlsym(here, "_CGSDefaultConnection"),
              let property = dlsym(here, "CGSSetConnectionProperty") else { return }
        let id = unsafeBitCast(connection, to: Connection.self)()
        _ = unsafeBitCast(property, to: SetProperty.self)(id, id, "SetsCursorInBackground" as CFString, kCFBooleanTrue)
    }
}

extension Notification.Name { static let textDelivered = Notification.Name("PluckTextDelivered") }

/// Puts the text where it is wanted and says so.
@MainActor
enum Delivery {
    /// Gives back the text, or nil when there was none. `as` is for text that is laid out already, and as it stood before.
    static func deliver(_ result: Result, intent: Intent, near area: CGRect?, owners: Set<String>?, as said: (text: String, judged: [String])? = nil) -> String? {
        let preferences = Preferences.shared
        var options = preferences.textOptions
        if intent.joinsLines { options.keepLineBreaks.toggle() }
        // LaTeX is left as it is. Clean Up would take its signs apart.
        let text = said?.text ?? result.formula ?? result.text(options)
        Trace.mark("laid out")
        guard !text.isEmpty else {
            // Another area is only a way out where there was one.
            ResultCard.shared.show([.image, .document].contains(intent.source) ? .failure("No text found", "Try another picture", .browse) : .nothing, near: area)
            return nil
        }
        let board = Place.clipboard
        var full = text, added = false
        // Something private stays private when more is added to it.
        let marks = ["org.nspasteboard.ConcealedType", "org.nspasteboard.TransientType"].map { NSPasteboard.PasteboardType($0) }.filter { board.types?.contains($0) == true }
        if intent.addsToClipboard, let existing = board.string(forType: .string), !existing.isEmpty {
            full = existing + preferences.joiner.string + text
            added = true
        }
        // Decided before anything is written, so clipboard managers never see the text without its marks.
        // Judged as it stood on the screen too: a replacement or a table's bars could hide what makes it private.
        var untouched = options
        (untouched.tables, untouched.polish) = (.text, Polish())
        // And as it stood each time before an app, macOS or the extra reader had its say.
        let before = said?.judged ?? result.earlier.map { page in var r = result; r.page = page; return r.text(untouched) }
        let isPrivate = intent.isUnsaved || ([text, options == untouched && result.formula == nil ? text : result.text(untouched)] + before).contains { Exclusions.shared.reason(for: $0, owners: owners) != nil }
        let isKept = preferences.historyLimit > 0 && !isPrivate
        var types: [NSPasteboard.PasteboardType] = added ? marks : []
        let concealed = NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType")
        if isPrivate, preferences.hidesUnsaved, !types.contains(concealed) { types.append(concealed) }
        let item = NSPasteboardItem()
        for type in types { item.setData(Data(), forType: type) }
        item.setString(full, forType: .string)
        board.clearContents()
        board.writeObjects([item])
        Trace.mark("on the clipboard")
        NotificationCenter.default.post(name: .textDelivered, object: nil)
        // After the text is on the clipboard, so that nobody waits for it.
        let parts = result.parts(options)
        let entry = isKept ? History.shared.add(text, parts: parts) : Entry(text: text, parts: parts, isSecret: isPrivate ? true : nil)
        Chime.play(preferences.sound)
        // Nobody can see what a QR code says before it is typed, and in Terminal it could run. Such text is only copied.
        let outcome = result.codes.isEmpty ? intent.pastesInto.map(Paster.paste) : nil
        let what: Copied = if added { .added }
            else if outcome == .pasted { .pasted }
            else if result.formula != nil { .formula }
            else if let link = entry.link { link.scheme == "mailto" ? .email(link) : .link(link) }
            else if result.isOnlyCode { .code }
            else if result.page.holdsTable(options) { .table(options.tables) }
            else if let parts, parts.kind == .code { .program(parts.language) }
            else { [.screen: .text, .lastArea: .lastArea, .image: .image, .document: .document][intent.source]! }
        // With history off nothing is ever saved, and nobody needs to hear so each time.
        let message = outcome == .notAllowed ? .note("Copied, not pasted", "Allow Accessibility first", .missing, Ink.yellow, .allow)
            : ResultCard.Message.copied(entry, what, isKept: isKept, isPrivate: isPrivate && preferences.historyLimit > 0)
        // That nothing was pasted is said whatever the settings are.
        if preferences.showsResult || outcome == .notAllowed { ResultCard.shared.show(message, near: area) } else { ResultCard.shared.happened(message); ResultCard.shared.hide() }
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [
            .announcement: (added ? "Added to clipboard: " : outcome == .pasted ? "Pasted: " : "Copied: ") + text.prefix(200), .priority: NSAccessibilityPriorityLevel.high.rawValue,
        ])
        Trace.mark("shown")
        return text
    }
}
