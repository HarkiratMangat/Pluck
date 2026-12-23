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
    static func ask(under rect: CGRect, on display: CGDirectDisplayID) -> Task<Answer, Never> {
        Task.detached(priority: .userInitiated) {
            guard let windows = Exclusions.windowList() else { return Answer() }
            let origin = CGDisplayBounds(display).origin
            return ask(Array(Exclusions.processes(under: rect, on: display, in: windows)), in: rect.offsetBy(dx: origin.x, dy: origin.y))
        }
    }

    /// `area` is in points from the top left of the main display, as macOS counts windows.
    static func ask(_ apps: [pid_t], in area: CGRect, limits: Limits = Limits()) -> Answer {
        let start = CFAbsoluteTimeGetCurrent(), end = start + limits.time
        var answer = Answer()
        for pid in apps {
            let app = AXUIElementCreateApplication(pid)
            // An app that is busy is not waited for.
            AXUIElementSetMessagingTimeout(app, Float(limits.time))
            var windows: CFTypeRef?
            guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &windows) == .success, let list = windows as? [AXUIElement] else { continue }
            var queue = list, next = 0
            while next < queue.count {
                if answer.elements >= limits.elements || CFAbsoluteTimeGetCurrent() > end { answer.ranOut = true; break }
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
                for i in 3...5 { if let text = v[i] as? String, !text.isEmpty { answer.words.append((text, frame)) } }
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
        page = page.settled(by: answer.words.map { text, f in
            SharedText(text, CGRect(x: (f.minX - corner.x) * scale + shift.x, y: (f.minY - corner.y) * scale + shift.y, width: f.width * scale, height: f.height * scale))
        })
    }
}
