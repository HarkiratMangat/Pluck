import AppKit
import ServiceManagement
import SwiftUI

/// The app that was in front before Pluck. macOS does not go back to it by itself when an app without a Dock icon closes its
/// last window, and typing would go nowhere.
@MainActor
enum Focus {
    private static var before: NSRunningApplication?
    private static var watch: Any?, hold: Any?

    static func start() {
        watch = NotificationCenter.default.addObserver(forName: NSApplication.willBecomeActiveNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { remember() }
        }
        hold = NotificationCenter.default.addObserver(forName: NSApplication.didResignActiveNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { holdPlace() }
        }
    }

    /// Without a Dock icon Pluck has no menu bar of its own: the one up there still belongs to the app that was in front before. A
    /// click anywhere in it, on another app's icon too, gives that app the front again, and its windows would cover Pluck's.
    private static func holdPlace() {
        let pointer = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: 0, dy: -1).contains(pointer) }), pointer.y >= screen.visibleFrame.maxY else { return }
        guard let owner = NSWorkspace.shared.menuBarOwningApplication, owner != .current else { return }
        goBefore(owner.processIdentifier)
        // Its windows may come only now.
        for wait in [0.03, 0.12] { DispatchQueue.main.asyncAfter(deadline: .now() + wait) { if !NSApp.isActive { goBefore(owner.processIdentifier) } } }
    }
    /// Only before that app. What another one opens from its icon may well lie on top.
    private static func goBefore(_ app: pid_t) {
        let order = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        guard let theirs = order.first(where: { $0[kCGWindowOwnerPID] as? pid_t == app && $0[kCGWindowLayer] as? Int == 0 })?[kCGWindowNumber] as? Int else { return }
        let above = Set(order.prefix { $0[kCGWindowNumber] as? Int != theirs }.compactMap { $0[kCGWindowNumber] as? Int })
        for window in NSApp.orderedWindows.reversed() where window.isVisible && window.level == .normal && window.styleMask.contains(.titled) && !above.contains(window.windowNumber) {
            window.order(.above, relativeTo: theirs)
        }
    }
    static func remember() { if let front = NSWorkspace.shared.frontmostApplication, front != .current { before = front } }

    static func giveBack() {
        guard NSApp.isActive, !NSApp.windows.contains(where: { $0.isVisible && $0.styleMask.contains(.titled) }), let before, !before.isTerminated else { return }
        NSApp.yieldActivation(to: before)
        before.activate(from: .current)
    }
}

/// Makes windows when they are asked for, lets go of them when they close, and brings them forward over whatever app is in front.
@MainActor
final class Windows: NSObject, NSWindowDelegate {
    static let shared = Windows()
    private var settings: NSWindow?
    private var history: NSWindow?
    private var welcome: NSWindow?
    private var guide: NSWindow?
    private var files: NSWindow?
    /// What is being chosen from, while that window is open.
    private(set) var fileDesk: SheetDesk?
    private(set) lazy var desk = HistoryDesk()
    var isQuitting = false
    var isWelcoming: Bool { welcome?.isVisible == true }
    /// Settings opens again on the pane it was closed on.
    let place = SettingsPlace()
    /// And the guide with the command that stood there.
    private lazy var guidePlace = GuidePlace()

    func showSettings(_ pane: SettingsPane? = nil) {
        if let pane { place.pane = pane }
        if settings == nil {
            let host = NSHostingController(rootView: SettingsView(place: place))
            host.sizingOptions = [.minSize]  // Otherwise the window has its own size, the same for every pane.
            let window = NSWindow(contentViewController: host)
            window.title = "Settings"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.titlebarSeparatorStyle = .none
            window.toolbar = NSToolbar()  // Empty. It gives the window buttons room.
            window.toolbarStyle = .unified
            window.collectionBehavior.insert(.fullScreenNone)
            window.setContentSize(NSSize(width: SettingsView.usual.width, height: min(SettingsView.usual.height, (NSScreen.main?.visibleFrame.height ?? 800) - 40)))
            window.center()
            Place.remember(window, "Settings")
            window.delegate = self
            settings = window
        }
        front(settings)
    }

    func showHistory(_ entry: Entry? = nil) {
        if let entry { desk.search = ""; desk.isPicking = false; desk.only(entry.id) } else if desk.ids.isEmpty { desk.only(desk.order.first) }
        if history == nil {
            let window = Self.sheet("History", NSRect(origin: .zero, size: HistoryStage.usual))
            window.contentView = HistoryStage(desk: desk)
            Place.remember(window, "History")
            window.contentMinSize = HistoryStage.smallest
            if window.frame.width < HistoryStage.smallest.width || window.frame.height < HistoryStage.smallest.height {
                window.setContentSize(NSSize(width: max(window.frame.width, HistoryStage.smallest.width), height: max(window.frame.height, HistoryStage.smallest.height)))
            }
            window.delegate = self
            history = window
        }
        front(history)
    }

    /// False when there is nothing in it that Pluck can read.
    @discardableResult
    func showFiles(_ desk: SheetDesk) -> Bool {
        guard !desk.sheets.isEmpty else { return false }
        fileDesk?.stop()
        fileDesk = desk
        if files == nil {
            let window = Self.sheet("Choose What to Read", NSRect(origin: .zero, size: NSSize(width: SheetsView.usual.width, height: min(SheetsView.usual.height, (NSScreen.main?.visibleFrame.height ?? 800) - 40))))
            window.contentMinSize = SheetsView.smallest
            Place.remember(window, "Files")
            window.delegate = self
            files = window
        }
        let host = NSHostingView(rootView: SheetsView(desk: desk) { [weak self] in self?.files?.close() }.id(ObjectIdentifier(desk)))
        host.sizingOptions = []
        files?.contentView = host
        front(files)
        return true
    }

    func showGuide() {
        if guide == nil {
            let window = Self.sheet("Guide", NSRect(origin: .zero, size: NSSize(width: GuideView.usual.width, height: min(GuideView.usual.height, (NSScreen.main?.visibleFrame.height ?? 800) - 40))))
            let host = NSHostingView(rootView: GuideView(place: guidePlace))
            host.sizingOptions = [.minSize]
            window.contentView = host
            Place.remember(window, "Guide")
            window.delegate = self
            guide = window
        }
        front(guide)
    }

    /// See-through from edge to edge, with room for the window's buttons.
    private static func sheet(_ title: String, _ frame: NSRect) -> NSWindow {
        let window = NSWindow(contentRect: frame, styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: true)
        window.title = title
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.titlebarSeparatorStyle = .none
        window.toolbar = NSToolbar()  // Empty. It gives the window buttons room.
        window.toolbarStyle = .unified
        window.collectionBehavior.insert(.fullScreenNone)
        window.center()
        return window
    }

    /// Seen, as far as Pluck is concerned, whatever is still missing. Without the first permission it comes back all the same
    /// when Pluck starts, since nothing works without that.
    func skipWelcome() {
        Preferences.shared.hasWelcomed = true
        welcome?.close()
        Preferences.shared.welcomeStep = 0
    }

    func showWelcome() {
        if welcome == nil {
            let host = NSHostingController(rootView: WelcomeView(close: { [weak self] in self?.welcome?.close() }, skip: { [weak self] in self?.skipWelcome() }))
            host.safeAreaRegions = []  // The picture runs up under the title bar.
            let window = NSWindow(contentViewController: host)
            window.title = "Welcome to Pluck"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]  // Out of the way while System Settings is needed.
            window.isMovableByWindowBackground = true
            window.standardWindowButton(.zoomButton)?.isHidden = true
            window.delegate = self
            // It gets its size only when it is first drawn, and would lie off to one side.
            window.setContentSize(host.view.fittingSize)
            window.center()
            welcome = window
        }
        front(welcome)
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return }
        #endif
        // After a restart System Settings is still in front, and macOS may not let Pluck go before it.
        welcome?.orderFrontRegardless()
        // Return already means the blue button. A ring round the other one would say something else.
        DispatchQueue.main.async { self.welcome?.makeFirstResponder(nil) }
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        // Closed by hand, after the permission. macOS closing it to restart Pluck doesn't count: the welcome goes on after that.
        if window === welcome, ScreenGrabber.isAllowed, !isQuitting { Preferences.shared.hasWelcomed = true; Preferences.shared.welcomeStep = 0 }
        if window === history { desk.stage?.close() }
        if window === files { fileDesk?.stop(); fileDesk = nil }
        // Kept, they would hold on to some 15 MB between captures.
        DispatchQueue.main.async {
            if window === self.welcome { self.welcome = nil }
            if window === self.settings { self.settings = nil }
            if window === self.history { self.history = nil }
            if window === self.guide { self.guide = nil }
            if window === self.files { self.files = nil }
            Focus.giveBack()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { malloc_zone_pressure_relief(nil, 0) }
        }
    }

    func windowWillResize(_ window: NSWindow, to size: NSSize) -> NSSize {
        guard window === settings else { return size }
        let least = SettingsView.smallest(place.isCollapsed)
        return NSSize(width: max(size.width, least.width), height: max(size.height, least.height))
    }

    /// The window keeps its width, unless the pane would get too narrow.
    func collapseSettings(_ place: SettingsPlace) {
        let isCalm = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, willCollapse = !place.isCollapsed, least = SettingsView.smallest(willCollapse).width
        if let window = settings, place === self.place, window.frame.width < least {
            var frame = window.frame
            frame.size.width = least
            if let screen = window.screen?.visibleFrame { frame.origin.x = max(screen.minX, min(frame.minX, screen.maxX - least)) }
            NSAnimationContext.runAnimationGroup { $0.duration = isCalm ? 0 : 0.24; window.animator().setFrame(frame, display: true) }
        }
        withAnimation(isCalm ? nil : SettingsView.turn) { place.isCollapsed = willCollapse }
    }

    private func front(_ window: NSWindow?) {
        guard let window else { return }
        window.isReleasedWhenClosed = false
        window.collectionBehavior.insert(.moveToActiveSpace)
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return }
        #endif
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

/// Lies on top without the keyboard, and its buttons work with the first click all the same.
private final class FirstClickView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum LoginItem {
    /// macOS takes a while to say, so nothing that is drawn waits for it.
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    /// What macOS said last.
    @MainActor private(set) static var wasOn = false
    @MainActor static func look() async -> Bool {
        wasOn = await Task.detached(priority: .userInitiated) { isOn }.value
        return wasOn
    }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
    static func set(_ on: Bool) throws { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
}

/// Screen recording is granted in System Settings and noticed here.
@MainActor
final class Permission: ObservableObject {
    @Published private(set) var isGranted: Bool
    /// Granted, but only a fresh start of the app will feel it.
    @Published private(set) var needsRestart = false
    private var timer: Timer?
    private var checking = false, isWatching = false
    /// What macOS said last. A tab of Settings starts from that and asks in the background, since the answer takes 10 ms or more.
    private static var last: Bool?

    init(asksFirst: Bool = false) {
        let known = asksFirst ? nil : Self.last
        isGranted = known ?? ScreenGrabber.isAllowed
        Self.last = isGranted
    }

    func watch() {
        isWatching = true
        look()
    }

    func stop() { isWatching = false; timer?.invalidate(); timer = nil }

    private func look() {
        Task { [weak self] in
            let isAllowed = await Task.detached(priority: .userInitiated) { ScreenGrabber.isAllowed }.value
            Self.last = isAllowed
            self?.heard(isAllowed)
        }
    }

    private func heard(_ isAllowed: Bool) {
        guard isWatching else { return }
        if isGranted != isAllowed { isGranted = isAllowed }
        if isAllowed { needsRestart = false; return stop() }
        if timer == nil {
            let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.look() } }
            RunLoop.main.add(t, forMode: .common)
            timer = t
        }
        guard !checking, let me = Bundle.main.executableURL else { return }
        checking = true
        let probe = Process()
        probe.executableURL = me
        probe.arguments = ["--preflight"]
        probe.terminationHandler = { [weak self] p in
            let allowed = p.terminationStatus == 0 && p.terminationReason == .exit
            DispatchQueue.main.async {
                self?.checking = false
                self?.needsRestart = allowed && !ScreenGrabber.isAllowed
            }
        }
        do { try probe.run() } catch { checking = false }
    }

    /// The system's own dialog appears once per app; after that only System Settings can change the answer.
    static func ask() {
        if !CGRequestScreenCaptureAccess() {
            NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")!)
        }
    }

    static func restart() {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; open \"$2\" --args --welcome", "sh", "\(ProcessInfo.processInfo.processIdentifier)", Bundle.main.bundlePath]
        try? task.run()
        NSApp.terminate(nil)
    }
}
