import AppKit
import Carbon.HIToolbox

/// Presses ⌘V in the app that was in front when the capture began, for Capture and Paste. macOS lets an app press keys only
/// with the Accessibility permission. Without it the text is on the clipboard all the same.
@MainActor
enum Paster {
    enum Outcome { case pasted, notAllowed, movedOn }
    #if DEBUG
    /// In the quiet tests no key is ever pressed.
    static var pretend: Bool?
    static var pressed: [CGEvent] = []
    #endif

    static var isAllowed: Bool {
        #if DEBUG
        if let pretend { return pretend }
        #endif
        return SharedWords.isAllowed
    }

    static func paste(into app: pid_t) -> Outcome {
        guard isAllowed else { return .notAllowed }
        // Whoever has gone to another app meanwhile doesn't want it there.
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app else { return .movedOn }
        let keys = keys()
        guard keys.count == 2 else { return .notAllowed }
        let written = Place.clipboard.changeCount
        // The selection has only just given the keyboard back.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
            #if DEBUG
            if ProcessInfo.processInfo.environment["PLUCK_QUIET"] != nil { return pressed = keys }
            #endif
            // A moment is enough to go elsewhere, or for something else to be copied.
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == app, Place.clipboard.changeCount == written else { return }
            keys.forEach { $0.post(tap: .cgSessionEventTap) }
        }
        return .pasted
    }

    /// ⌘V, down and up. V lies elsewhere on other keyboards, such as Dvorak.
    private static func keys() -> [CGEvent] {
        let v = (0..<UInt32(50)).first { Shortcut(key: $0, modifiers: []).character.lowercased() == "v" } ?? UInt32(kVK_ANSI_V)
        let source = CGEventSource(stateID: .combinedSessionState)
        return [true, false].compactMap { isDown in
            let e = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(v), keyDown: isDown)
            e?.flags = .maskCommand  // And nothing else, whatever is still held.
            return e
        }
    }
}
