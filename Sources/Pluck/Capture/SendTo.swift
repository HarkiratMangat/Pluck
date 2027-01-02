import AppKit
import PluckCore
import UniformTypeIdentifiers

/// Hands a capture to another app on this Mac.
@MainActor
enum SendTo {
    struct App { var name: String, url: URL; var icon: NSImage { let i = NSWorkspace.shared.icon(forFile: url.path); i.size = NSSize(width: 20, height: 20); return i } }

    static var notes: App? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Notes").map(app) }
    /// The one this Mac opens such files with. Code always goes to the one for plain text: asked by its own ending, macOS plays .ts as a film and runs .command.
    static func fitting(_ kind: Kind) -> App? {
        guard kind != .formula else { return nil }
        return NSWorkspace.shared.urlForApplication(toOpen: kind == .table ? UTType.commaSeparatedText : .plainText).map(app)
    }
    private static func app(_ url: URL) -> App {
        let name = FileManager.default.displayName(atPath: url.path)
        return App(name: name.hasSuffix(".app") ? String(name.dropLast(4)) : name, url: url)
    }

    // MARK: Files that only the other app needs

    static let folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(Place.folder) Sent", isDirectory: true)

    /// Locked, so that nobody goes on writing in a file that goes away. Other accounts can't get at it.
    static func file(_ name: String, _ data: Data) -> URL? {
        tidy()
        let files = FileManager.default, place = folder.appendingPathComponent(UUID().uuidString, isDirectory: true), url = place.appendingPathComponent(name)
        do {
            try files.createDirectory(at: place, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try data.write(to: url, options: .withoutOverwriting)
            try files.setAttributes([.posixPermissions: 0o400], ofItemAtPath: url.path)
            return url
        } catch { return nil }
    }

    /// What was sent more than a day ago. The app that got it has read it long since.
    static func tidy(olderThan age: TimeInterval = 86_400) {
        let files = FileManager.default
        for place in (try? files.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] {
            if let day = try? place.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, -day.timeIntervalSinceNow >= age { try? files.removeItem(at: place) }
        }
    }

    static func open(_ url: URL?, with app: App) -> Bool {
        guard let url else { NSSound.beep(); return false }
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { print("sent \(url.lastPathComponent) to \(app.name)"); return true }
        #endif
        let setup = NSWorkspace.OpenConfiguration()
        // Or it would be in the list of recent files for good.
        setup.addsToRecentItems = false
        NSWorkspace.shared.open([url], withApplicationAt: app.url, configuration: setup)
        return true
    }

    /// Words go through the window that Notes shares with every app, which asks for the note. It takes no tables, so those go as a page, which Notes imports.
    static func toNotes(_ text: String, html: String?, name: String, _ done: @escaping () -> Void) {
        if let html, let notes { if open(file("\(name).html", Data("<!doctype html><html><head><meta charset=\"utf-8\"><title>\(name.replacingOccurrences(of: "<", with: ""))</title></head><body>\(html)</body></html>".utf8)), with: notes) { done() }; return }
        #if DEBUG
        if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { print("sent \(text.count) characters to Notes"); return done() }
        #endif
        guard let service = NSSharingService(named: .init("com.apple.Notes.SharingExtension")), service.canPerform(withItems: [text]) else { return NSSound.beep() }
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        waiting = Waiting(service: service) { isDone in waiting = nil; Focus.giveBack(); if isDone { done() } }
        service.delegate = waiting
        service.perform(withItems: [text])
    }

    /// The Mac's own list of where to share it. It only comes for the app in front, so Pluck steps forward, and back again when nothing was chosen.
    static func share(_ text: String, at place: NSRect, of view: NSView, _ done: @escaping () -> Void = {}) {
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        let picker = NSSharingServicePicker(items: [text])
        waiting = Waiting(picker: picker) { isChosen in waiting = nil; if !isChosen { Focus.giveBack() }; done() }
        picker.delegate = waiting
        DispatchQueue.main.async { picker.show(relativeTo: place, of: view, preferredEdge: .minY) }
    }

    /// Hears from macOS how it ended, and is kept until then.
    private static var waiting: Waiting?
    private final class Waiting: NSObject, NSSharingServiceDelegate, NSSharingServicePickerDelegate {
        private let service: NSSharingService?, picker: NSSharingServicePicker?, end: @MainActor (Bool) -> Void
        init(service: NSSharingService? = nil, picker: NSSharingServicePicker? = nil, _ end: @escaping @MainActor (Bool) -> Void) { (self.service, self.picker, self.end) = (service, picker, end) }
        /// macOS tells it on the main thread, and only doesn't promise so.
        private func finish(_ isDone: Bool) { let end = end; DispatchQueue.main.async { MainActor.assumeIsolated { end(isDone) } } }
        func sharingService(_ service: NSSharingService, didShareItems items: [Any]) { finish(true) }
        func sharingService(_ service: NSSharingService, didFailToShareItems items: [Any], error: Error) { finish(false) }
        func sharingServicePicker(_ picker: NSSharingServicePicker, didChoose service: NSSharingService?) { finish(service != nil) }
    }
}
