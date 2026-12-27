import AppKit
import ApplicationServices
import PluckCore

/// Asks the apps under an area what they show there. Needs the Accessibility permission.
enum SharedWords {
    static var isAllowed: Bool { AXIsProcessTrusted() }

    /// macOS shows its own dialog the first time. After that only System Settings can change the answer.
    static func request() { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }

    struct Limits { var time = 0.12, elements = 1200, characters = 6000 }
    struct Answer { var words: [(text: String, frame: CGRect)] = []; var elements = 0, seconds = 0.0, ranOut = false }

    /// Asked while the picture is being taken and read, so that the answer is there when the reading is done.
    static func ask(under rect: CGRect, on display: CGDirectDisplayID, limits: Limits = Limits()) -> Task<Answer, Never> {
        Task.detached(priority: .userInitiated) {
            guard let windows = Exclusions.windowList() else { return Answer() }
            let origin = CGDisplayBounds(display).origin, apps = Exclusions.windows(under: rect, on: display, in: windows)
            keepShort()
            Sharing.shared.start(apps.keys)
            return ask(apps, in: rect.offsetBy(dx: origin.x, dy: origin.y), limits: limits)
        }
    }

    /// Browsers put their text together only once somebody asks, and that takes a moment. Asked when the shortcut is
    /// pressed, they have it by the time an area is drawn.
    static func wake() {
        let point = NSEvent.mouseLocation, screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        guard let screen else { return }
        let id = screen.displayID, frame = screen.frame
        Task.detached(priority: .userInitiated) {
            guard let windows = Exclusions.windowList() else { return }
            keepShort()
            // Chrome and its like cost memory while they share, so only the one under the pointer is told this early.
            let spot = CGRect(x: point.x - frame.minX - 1, y: frame.maxY - point.y - 1, width: 2, height: 2)
            Sharing.shared.start(Exclusions.windows(under: spot, on: id, in: windows).keys)
            _ = ask(Exclusions.windows(under: CGRect(origin: .zero, size: frame.size), on: id, in: windows), in: CGDisplayBounds(id), limits: Limits(time: 0.3, elements: 300))
        }
    }

    /// Counts for every element of every app. An app that is busy is not waited for.
    static func keepShort() { AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.04) }

    /// What has been answered by then, or nothing. An app that hangs can hold up its own answer and not the capture.
    static func answer(of task: Task<Answer, Never>, within seconds: Double) async -> Answer {
        let once = Once()
        return await withCheckedContinuation { done in
            Task { let a = await task.value; if once.first() { done.resume(returning: a) } }
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + seconds) { if once.first() { task.cancel(); done.resume(returning: Answer()) } }
        }
    }

    /// `area` is in points from the top left of the main display, as macOS counts windows.
    static func ask(_ apps: [pid_t: [CGRect]], in area: CGRect, limits: Limits = Limits()) -> Answer {
        let start = CFAbsoluteTimeGetCurrent(), end = start + limits.time
        var answer = Answer()
        keepShort()
        for (pid, frames) in apps {
            let app = AXUIElementCreateApplication(pid)
            var windows: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows) == .success, let list = windows as? [AXUIElement] else { continue }
            // A window behind the others is not what was selected.
            let framed = list.compactMap { w in frame(of: w).map { (w, $0) } }
            var queue = framed.filter { _, f in frames.contains { abs($0.minX - f.minX) < 3 && abs($0.minY - f.minY) < 3 && abs($0.width - f.width) < 3 && abs($0.height - f.height) < 3 } }.map(\.0)
            // A sheet is no window of its own to the app, but a part of the one it hangs from.
            if queue.isEmpty, let parent = framed.first(where: { _, f in frames.contains { f.insetBy(dx: -3, dy: -3).contains($0) } }) { queue = [parent.0] }
            var next = 0
            while next < queue.count {
                if Task.isCancelled || answer.elements >= limits.elements || CFAbsoluteTimeGetCurrent() > end { answer.ranOut = true; break }
                let element = queue[next]
                next += 1
                answer.elements += 1
                look(at: element, in: area, limits, &queue, &answer)
            }
            if answer.ranOut { break }
        }
        answer.seconds = CFAbsoluteTimeGetCurrent() - start
        return answer
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var value: CFTypeRef?, frame = CGRect.null
        guard AXUIElementCopyAttributeValue(element, "AXFrame" as CFString, &value) == .success, let value, CFGetTypeID(value) == AXValueGetTypeID(),
              AXValueGetValue(value as! AXValue, .cgRect, &frame) else { return nil }
        return frame
    }

    private static let wanted = [kAXRoleAttribute, "AXFrame", kAXSubroleAttribute, kAXValueAttribute, kAXTitleAttribute, kAXDescriptionAttribute, kAXNumberOfCharactersAttribute, kAXVisibleChildrenAttribute, kAXChildrenAttribute] as CFArray

    private static func look(at element: AXUIElement, in area: CGRect, _ limits: Limits, _ queue: inout [AXUIElement], _ answer: inout Answer) {
        var values: CFArray?
        guard AXUIElementCopyMultipleAttributeValues(element, wanted, [], &values) == .success, let v = values as? [AnyObject], v.count == 9 else { return }
        var frame = CGRect.null
        if CFGetTypeID(v[1]) == AXValueGetTypeID() { AXValueGetValue(v[1] as! AXValue, .cgRect, &frame) }
        let role = v[0] as? String ?? ""
        // An app is never inside an app, except when it says so by mistake and leads round in circles.
        if role == kAXApplicationRole { return }
        // Something without a size may still hold what has one.
        let hasSize = !frame.isNull && frame.width > 0 && frame.height > 0
        if hasSize, !frame.intersects(area) { return }
        // Passwords are nobody's business.
        if v[2] as? String == kAXSecureTextFieldSubrole { return }
        if hasSize {
            if let count = v[6] as? Int, count > limits.characters {
                if let text = visible(element) { answer.words.append((text, frame)) }
            } else {
                // What it holds before what it is called, and that before what is said about it.
                if let text = (3...5).lazy.compactMap({ v[$0] as? String }).first(where: { !$0.isEmpty }) { answer.words.append((text, frame)) }
            }
        }
        if role == kAXStaticTextRole || role == kAXTextAreaRole || role == kAXTextFieldRole { return }
        if let children = (v[7] as? [AXUIElement]).flatMap({ $0.isEmpty ? nil : $0 }) ?? (v[8] as? [AXUIElement]) { queue += children }
    }

    /// Only what is scrolled into sight, of a long text.
    private static func visible(_ element: AXUIElement) -> String? {
        var range: CFTypeRef?, text: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, kAXVisibleCharacterRangeAttribute as CFString, &range) == .success, let range,
              AXUIElementCopyParameterizedAttributeValue(element, kAXStringForRangeParameterizedAttribute as CFString, range, &text) == .success else { return nil }
        return text as? String
    }
}

extension Result {
    /// `corner` is the top left of the area that was read, in points on the screen.
    mutating func settle(by answer: SharedWords.Answer, at corner: CGPoint, scale: CGFloat) {
        earlier.append(page)
        page = page.settled(by: answer.words.map { text, f in
            SharedText(text, CGRect(x: (f.minX - corner.x) * scale + shift.x, y: (f.minY - corner.y) * scale + shift.y, width: f.width * scale, height: f.height * scale))
        })
    }
}

/// Lets the first of several answers through.
final class Once: @unchecked Sendable {
    private let lock = NSLock()
    private var isUsed = false
    func first() -> Bool { lock.withLock { defer { isUsed = true }; return !isUsed } }
}
