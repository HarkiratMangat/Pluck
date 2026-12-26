import AppKit
import ApplicationServices

/// Chrome, and everything built on it, shares its text only while it is told that somebody reads it. That costs the app
/// some memory, so it is told when a capture needs it, and told to stop once no capture has for a while.
final class Sharing: @unchecked Sendable {
    static let shared = Sharing()
    #if DEBUG
    static let pause = Double(ProcessInfo.processInfo.environment["PLUCK_SHARING_PAUSE"] ?? "") ?? 300
    #else
    static let pause = 300.0
    #endif

    enum Engine: String {
        case chrome = "AXEnhancedUserInterface", electron = "AXManualAccessibility"

        /// Told apart by what is inside the app, so that a browser nobody has heard of yet works too.
        init?(at app: URL) {
            let folder = app.appendingPathComponent("Contents/Frameworks")
            let parts = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
            if parts.contains("Electron Framework.framework") { self = .electron; return }
            // Apps that only show a page now and then, like Spotify, have the embedded one, which does not listen.
            guard parts.contains(where: { $0.hasSuffix(".framework") && $0 != "Chromium Embedded Framework.framework"
                && FileManager.default.fileExists(atPath: folder.appendingPathComponent($0 + "/Resources/icudtl.dat").path) }) else { return nil }
            self = .chrome
        }
    }

    private struct Told { var app: URL, engine: Engine, last: CFAbsoluteTime }
    private let lock = NSLock()
    private var engines: [URL: Engine?] = [:]
    private var told: [pid_t: Told] = [:]
    private var isWaiting = false

    /// Takes a moment, as it asks the app. Not on the main thread.
    func start(_ apps: some Sequence<pid_t>) {
        for pid in apps {
            guard let app = NSRunningApplication(processIdentifier: pid)?.bundleURL else { continue }
            let now = CFAbsoluteTimeGetCurrent()
            let engine: Engine? = lock.withLock {
                if told[pid]?.app == app { told[pid]?.last = now; return nil }
                if let known = engines[app] { return known }
                let found = Engine(at: app)
                engines[app] = .some(found)
                return found
            }
            // What VoiceOver or another tool has switched on is theirs to switch off.
            guard let engine, !Self.isRead, !isOn(pid, engine) else { continue }
            tell(pid, engine, true)
            lock.withLock { told[pid] = Told(app: app, engine: engine, last: now) }
            wait(Self.pause)
        }
    }

    /// Those not needed for a while, or all of them.
    func stop(after pause: Double = 0) {
        let now = CFAbsoluteTimeGetCurrent()
        let done = lock.withLock {
            let done = told.filter { now - $0.value.last >= pause }
            done.keys.forEach { told[$0] = nil }
            return done
        }
        guard !done.isEmpty, !Self.isRead else { return }
        // The number of an app that has quit may belong to another one by now.
        for (pid, t) in done where NSRunningApplication(processIdentifier: pid)?.bundleURL == t.app { tell(pid, t.engine, false) }
    }

    private func wait(_ seconds: Double) {
        guard lock.withLock({ defer { isWaiting = true }; return !isWaiting }) else { return }
        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + seconds) { [self] in
            stop(after: Self.pause - 1)
            let next = lock.withLock { () -> Double? in
                isWaiting = false
                return told.values.map(\.last).min().map { max(1, $0 + Self.pause - CFAbsoluteTimeGetCurrent()) }
            }
            if let next { wait(next) }
        }
    }

    private static var isRead: Bool { NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled }

    func isOn(_ pid: pid_t, _ engine: Engine) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        func value<T>(_ name: String, of element: AXUIElement) -> T? {
            var value: CFTypeRef?
            return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value as? T : nil
        }
        if engine == .chrome { return value(engine.rawValue, of: app) ?? false }
        // Electron doesn't say. A page with something in it does.
        var queue: [AXUIElement] = value(kAXWindowsAttribute, of: app) ?? [], next = 0
        while next < queue.count, next < 60 {
            let element = queue[next], inside: [AXUIElement] = value(kAXChildrenAttribute, of: element) ?? []
            next += 1
            if !inside.isEmpty, value(kAXRoleAttribute, of: element) == "AXWebArea" { return true }
            queue += inside
        }
        return false
    }

    /// What the app answers says nothing: Chrome says it doesn't know this, and does it.
    private func tell(_ pid: pid_t, _ engine: Engine, _ isOn: Bool) {
        let answer = AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), engine.rawValue as CFString, isOn as CFBoolean)
        #if DEBUG
        print("sharing \(isOn ? "on" : "off"): \(engine) \(pid), answer \(answer.rawValue)"); fflush(stdout)
        #endif
    }
}
