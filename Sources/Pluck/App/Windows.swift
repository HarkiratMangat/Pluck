import AppKit
import ServiceManagement
import SwiftUI

/// The app that was in front before Pluck. macOS does not go back to it by itself when an app without a Dock icon closes its
/// last window, and typing would go nowhere.
@MainActor
enum Focus {
    private static var before: NSRunningApplication?
    private static var watch: Any?

    static func start() {
        watch = NotificationCenter.default.addObserver(forName: NSApplication.willBecomeActiveNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { remember() }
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
    private let selection = HistorySelection()
    /// Where Settings was, and on which tab, for when it is opened again.
    private var lastPlace: (pane: Int, corner: NSPoint)?

    func showSettings(_ pane: SettingsPane? = nil) {
        if settings == nil {
            let tabs = SettingsTabs()
            let window = NSWindow(contentViewController: tabs)
            window.styleMask = [.titled, .closable, .miniaturizable]
            window.toolbarStyle = .preference
            window.delegate = self
            window.center()
            // High enough for the tallest tab, so that the tabs stay where they are while going through them.
            if let room = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame {
                window.setFrameTopLeftPoint(NSPoint(x: window.frame.minX, y: min(room.maxY, max(window.frame.maxY, room.minY + 940))))
            }
            if let last = lastPlace {
                tabs.selectedTabViewItemIndex = last.pane
                window.setFrameTopLeftPoint(last.corner)
            }
            settings = window
        }
        if let pane { (settings?.contentViewController as? SettingsTabs)?.selectedTabViewItemIndex = pane.rawValue }
        front(settings)
    }

    func showHistory(_ entry: Entry? = nil) {
        if let entry { selection.ids = [entry.id] } else if selection.ids.isEmpty, let first = History.shared.entries.first { selection.ids = [first.id] }
        if history == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: HistoryView(selection: selection)))
            window.title = "History"
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.setContentSize(NSSize(width: 760, height: 460))
            window.center()
            window.setFrameAutosaveName("History")
            window.delegate = self
            history = window
        }
        front(history)
    }

    func showWelcome() {
        if welcome == nil {
            let host = NSHostingController(rootView: WelcomeView(close: { [weak self] in self?.welcome?.close() }))
            host.safeAreaRegions = []  // The picture runs up under the title bar.
            let window = NSWindow(contentViewController: host)
            window.title = "Welcome to Pluck"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.styleMask = [.titled, .closable, .fullSizeContentView]
            window.isMovableByWindowBackground = true
            for button in [NSWindow.ButtonType.miniaturizeButton, .zoomButton] { window.standardWindowButton(button)?.isHidden = true }
            window.delegate = self
            window.center()
            welcome = window
        }
        front(welcome)
    }

    func windowWillClose(_ notification: Notification) {
        guard let window = notification.object as? NSWindow else { return }
        if window === welcome { Preferences.shared.hasWelcomed = true }
        if window === settings, let tabs = window.contentViewController as? SettingsTabs { lastPlace = (tabs.selectedTabViewItemIndex, NSPoint(x: window.frame.minX, y: window.frame.maxY)) }
        // Kept, they would hold on to some 15 MB between captures.
        DispatchQueue.main.async {
            if window === self.welcome { self.welcome = nil }
            if window === self.settings { self.settings = nil }
            if window === self.history { self.history = nil }
            Focus.giveBack()
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { malloc_zone_pressure_relief(nil, 0) }
        }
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

enum SettingsPane: Int, CaseIterable {
    case general, shortcuts, text, cleanUp, history, about
    var title: String { ["General", "Shortcuts", "Text", "Clean Up", "History", "About"][rawValue] }
    var symbol: String { ["gearshape", "command", "text.alignleft", "wand.and.stars", "clock", "info.circle"][rawValue] }
}

final class SettingsTabs: NSTabViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        tabStyle = .toolbar
        NotificationCenter.default.addObserver(self, selector: #selector(keepAboveDock(_:)), name: NSWindow.didResizeNotification, object: nil)
        for pane in SettingsPane.allCases {
            let host: NSViewController
            switch pane {
            case .general: host = NSHostingController(rootView: GeneralPane())
            case .shortcuts: host = NSHostingController(rootView: ShortcutsPane())
            case .text: host = NSHostingController(rootView: TextPane())
            case .cleanUp: host = NSHostingController(rootView: CleanUpPane())
            case .history: host = NSHostingController(rootView: HistoryPane())
            case .about: host = NSHostingController(rootView: AboutPane())
            }
            (host as? any SizedHost)?.fitWindowToContent()
            host.title = pane.title
            let item = NSTabViewItem(viewController: host)
            item.label = pane.title
            item.image = NSImage(systemSymbolName: pane.symbol, accessibilityDescription: pane.title)
            addTabViewItem(item)
        }
    }
}

extension SettingsTabs {
    /// A taller tab grows downwards. On a small screen that would put its end under the Dock.
    @objc fileprivate func keepAboveDock(_ note: Notification) {
        guard let window = note.object as? NSWindow, window === view.window, let room = window.screen?.visibleFrame, window.frame.minY < room.minY else { return }
        window.setFrameOrigin(NSPoint(x: window.frame.minX, y: min(room.minY, room.maxY - window.frame.height)))
    }
}

private protocol SizedHost { func fitWindowToContent() }
extension NSHostingController: SizedHost { fileprivate func fitWindowToContent() { sizingOptions = [.preferredContentSize] } }

enum LoginItem {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }
    static var needsApproval: Bool { SMAppService.mainApp.status == .requiresApproval }
    static func set(_ on: Bool) throws { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
}

/// Screen recording is granted in System Settings and noticed here.
@MainActor
final class Permission: ObservableObject {
    @Published private(set) var isGranted = ScreenGrabber.isAllowed
    /// Granted, but only a fresh start of the app will feel it.
    @Published private(set) var needsRestart = false
    private var timer: Timer?
    private var checking = false

    func watch() {
        check()
        guard timer == nil, !isGranted else { return }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.check() } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() { timer?.invalidate(); timer = nil }

    private func check() {
        if ScreenGrabber.isAllowed { isGranted = true; needsRestart = false; return stop() }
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
