import AppKit

/// Where Pluck keeps things. Debug builds have their own set, and those started with PLUCK_REHEARSAL yet another, so that tests
/// leave alone what someone who tries the test build by hand has in it.
enum Place {
    #if DEBUG
    static let isDriven = ProcessInfo.processInfo.environment["PLUCK_REHEARSAL"] != nil
    /// Tests that run side by side have a set each.
    static let group = ProcessInfo.processInfo.environment["PLUCK_PLACE"].map { $0.isEmpty ? "" : "." + $0 } ?? ""
    static let isRehearsal = isDriven || Bundle.main.bundleIdentifier == "app.pluck.rehearsal"
    #else
    static let isDriven = false, isRehearsal = false, group = ""
    #endif
    static let defaults = isRehearsal ? UserDefaults(suiteName: isDriven ? "app.pluck.rehearsal.data" + group : "app.pluck.nightly.data")! : .standard
    /// Someone who opens the test build by hand wants to paste what it copies. PLUCK_CLIPBOARD=real is for trying ⌘V in another app.
    static let clipboard = isDriven && ProcessInfo.processInfo.environment["PLUCK_CLIPBOARD"] != "real" ? NSPasteboard(name: .init("app.pluck.rehearsal" + group)) : .general
    /// A window opens where and as large as it was left. macOS keeps that with the app's own settings, whatever `defaults` is, so a
    /// test would leave its sizes to whoever opens the test build by hand.
    @MainActor static func remember(_ window: NSWindow, _ name: String) { if !isDriven { window.setFrameAutosaveName(name) } }
    static let folder = isDriven ? "Pluck Rehearsal" + (group.isEmpty ? "" : " " + group.dropFirst()) : isRehearsal ? "Pluck Nightly" : "Pluck"
}

/// Prints how long after the mouse button came up each step finished. Compiled out of release builds.
enum Trace {
    #if DEBUG
    static var zero = CFAbsoluteTimeGetCurrent()
    static func start() { zero = CFAbsoluteTimeGetCurrent() }
    static func mark(_ name: String) { print("  \(name) +\(Int((CFAbsoluteTimeGetCurrent() - zero) * 1000)) ms") }
    #else
    @inline(__always) static func start() {}
    @inline(__always) static func mark(_ name: @autoclosure () -> String) {}
    #endif
}
