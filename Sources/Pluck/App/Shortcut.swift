import AppKit
import Carbon.HIToolbox

enum Action: String, CaseIterable, Identifiable {
    case capture, capturePasting, captureJoined, captureAdding, captureAgain, captureUnsaved, captureFormula, history
    var id: String { rawValue }

    var title: String {
        switch self {
        case .capture: "Capture Text"
        case .capturePasting: "Capture and Paste"
        case .captureJoined: "Capture Without Line Breaks"
        case .captureAdding: "Capture and Add to What You Copied"
        case .captureAgain: "Capture Last Area"
        case .captureUnsaved: "Capture Without Saving"
        case .captureFormula: "Capture Formula"
        case .history: "Show History"
        }
    }
}

struct Shortcut: Equatable, Hashable {
    var key: UInt32
    var modifiers: NSEvent.ModifierFlags

    static func == (a: Shortcut, b: Shortcut) -> Bool { a.key == b.key && a.modifiers == b.modifiers }
    func hash(into hasher: inout Hasher) { hasher.combine(key); hasher.combine(modifiers.rawValue) }

    static let standard = Shortcut(key: UInt32(kVK_ANSI_2), modifiers: [.command, .shift])
    static let allowed: NSEvent.ModifierFlags = [.command, .shift, .option, .control]

    var stored: String { "\(key):\(modifiers.rawValue)" }

    init(key: UInt32, modifiers: NSEvent.ModifierFlags) {
        self.key = key
        self.modifiers = modifiers.intersection(Self.allowed)
    }

    init?(stored: String) {
        let parts = stored.split(separator: ":")
        guard parts.count == 2, let key = UInt32(parts[0]), let raw = UInt(parts[1]) else { return nil }
        self.init(key: key, modifiers: .init(rawValue: raw))
    }

    var carbonModifiers: UInt32 {
        var m = 0
        if modifiers.contains(.command) { m |= cmdKey }
        if modifiers.contains(.shift) { m |= shiftKey }
        if modifiers.contains(.option) { m |= optionKey }
        if modifiers.contains(.control) { m |= controlKey }
        return UInt32(m)
    }

    var isFunctionKey: Bool { Self.functionKeys[Int(key)] != nil }

    /// Without ⌘, ⌥ or ⌃ a shortcut would swallow ordinary typing. Function keys are the exception.
    var isUsable: Bool { isFunctionKey || !modifiers.isDisjoint(with: [.command, .option, .control]) }

    var symbols: [String] {
        var s: [String] = []
        if modifiers.contains(.control) { s.append("⌃") }
        if modifiers.contains(.option) { s.append("⌥") }
        if modifiers.contains(.shift) { s.append("⇧") }
        if modifiers.contains(.command) { s.append("⌘") }
        return s + [keyName]
    }

    var keyName: String {
        if let name = Self.functionKeys[Int(key)] ?? Self.namedKeys[Int(key)] { return name }
        return character.uppercased()
    }

    /// What the key types in the current keyboard layout.
    var character: String {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        var dead: UInt32 = 0, length = 0
        var chars = [UniChar](repeating: 0, count: 4)
        data.withUnsafeBytes {
            _ = UCKeyTranslate($0.bindMemory(to: UCKeyboardLayout.self).baseAddress!, UInt16(key), UInt16(kUCKeyActionDisplay), 0,
                               UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
        }
        return length > 0 ? String(utf16CodeUnits: chars, count: length) : "?"
    }

    /// For showing the shortcut beside a menu item.
    var menuKey: String {
        if let f = Self.functionKeys[Int(key)], let n = Int(f.dropFirst()) { return String(UnicodeScalar(NSF1FunctionKey + n - 1)!) }
        if key == UInt32(kVK_Space) { return " " }
        if let sign = Self.menuKeys[Int(key)] { return sign }
        return Self.namedKeys[Int(key)] == nil ? character.lowercased() : ""
    }
    private static let menuKeys: [Int: String] = [
        kVK_Return: "\r", kVK_Tab: "\t", kVK_Delete: "\u{8}", kVK_ForwardDelete: "\u{7F}", kVK_Escape: "\u{1B}", kVK_Home: "\u{F729}", kVK_End: "\u{F72B}",
        kVK_PageUp: "\u{F72C}", kVK_PageDown: "\u{F72D}", kVK_LeftArrow: "\u{F702}", kVK_RightArrow: "\u{F703}", kVK_UpArrow: "\u{F700}", kVK_DownArrow: "\u{F701}",
    ]

    private static let functionKeys: [Int: String] = [
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]
    private static let namedKeys: [Int: String] = [
        kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "⎋", kVK_Home: "↖", kVK_End: "↘",
        kVK_PageUp: "⇞", kVK_PageDown: "⇟", kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
    ]

    /// Whether macOS itself is using this combination (Mission Control, screenshots, Spotlight and so on).
    var isTakenBySystem: Bool {
        var list: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&list) == noErr, let entries = list?.takeRetainedValue() as? [[String: Any]] else { return false }
        return entries.contains {
            $0[kHISymbolicHotKeyEnabled] as? Bool == true && $0[kHISymbolicHotKeyCode] as? Int == Int(key)
                && $0[kHISymbolicHotKeyModifiers] as? Int == Int(carbonModifiers)
        }
    }
}

/// System-wide shortcuts. Carbon is still the only way to get them without asking for Accessibility access.
final class HotKeys {
    static let shared = HotKeys()
    var perform: (Action) -> Void = { _ in }
    private(set) var failed: Set<Action> = []
    private var registered: [EventHotKeyRef] = []
    private let signature: OSType = 0x504C_434B

    private init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let actions = Action.allCases
            if Int(id.id) < actions.count { HotKeys.shared.perform(actions[Int(id.id)]) }
            return noErr
        }, 1, &spec, nil, nil)
    }

    func register(_ shortcuts: [Action: Shortcut]) {
        suspend()
        failed = []
        for (i, action) in Action.allCases.enumerated() {
            guard let s = shortcuts[action] else { continue }
            var ref: EventHotKeyRef?
            let status = RegisterEventHotKey(s.key, s.carbonModifiers, EventHotKeyID(signature: signature, id: UInt32(i)), GetApplicationEventTarget(), 0, &ref)
            if status == noErr, let ref { registered.append(ref) } else { failed.insert(action) }
        }
    }

    /// Lets the shortcut field see combinations that would otherwise fire.
    func suspend() {
        registered.forEach { UnregisterEventHotKey($0) }
        registered = []
    }
}
