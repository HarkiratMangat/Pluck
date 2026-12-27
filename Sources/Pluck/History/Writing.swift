import AppKit
import PluckCore

/// The text of one capture, to read, correct and format.
@MainActor
final class Writing: NSTextView, NSTextViewDelegate {
    private(set) var entry: UUID?
    private var isCode = false
    /// Room to the left of the text, and to its right.
    var left: CGFloat = 14 { didSet { if left != oldValue { fit() } } }
    static let right: CGFloat = 14
    var changed: () -> Void = {}, selected: () -> Void = {}, clicked: () -> Void = {}

    convenience init() {
        self.init(usingTextLayoutManager: true)
        delegate = self
        (isRichText, importsGraphics, allowsUndo, drawsBackground, usesFontPanel, usesRuler) = (true, false, true, false, false, false)
        (isAutomaticLinkDetectionEnabled, isAutomaticQuoteSubstitutionEnabled, isAutomaticDashSubstitutionEnabled, isAutomaticTextReplacementEnabled) = (false, false, false, false)
        (isAutomaticSpellingCorrectionEnabled, isAutomaticDataDetectionEnabled, smartInsertDeleteEnabled) = (false, false, false)
        (isVerticallyResizable, isHorizontallyResizable, autoresizingMask) = (true, false, .width)
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textContainer?.lineFragmentPadding = 0
        textContainer?.widthTracksTextView = true
        setAccessibilityLabel("Text of the capture")
        fit()
    }

    private func fit() { textContainerInset = NSSize(width: (left + Self.right) / 2, height: 8) }
    override var textContainerOrigin: NSPoint { NSPoint(x: left, y: 8) }

    func show(_ new: Entry?) {
        entry = new?.id
        isEditable = new != nil
        isSelectable = new != nil
        guard let new else { textStorage?.setAttributedString(NSAttributedString()); return }
        isCode = Setting.isCode(new.text)
        textStorage?.setAttributedString(Setting.attributed(new.text, new.looks ?? [], isCode: isCode))
        typingAttributes = Setting.plain(isCode: isCode)
        undoManager?.removeAllActions(withTarget: textStorage as Any)
        undoManager?.removeAllActions()
        setSelectedRange(NSRange(location: 0, length: 0))
        scroll(.zero)
    }

    var looks: [Look]? { let l = textStorage.map { Setting.looks(of: $0) } ?? []; return l.isEmpty ? nil : l }

    // MARK: Writing

    /// Only the words. What other apps make of them stays there.
    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [.string] }
    override func paste(_ sender: Any?) { pasteAsPlainText(sender) }

    /// While Writing Tools work, the text goes through many steps that nobody wants saved.
    private var isBeingRewritten = false
    func textDidChange(_ notification: Notification) { if !isBeingRewritten { changed() } }
    func textViewDidChangeSelection(_ notification: Notification) { selected() }
    @available(macOS 15.0, *) func textViewWritingToolsWillBegin(_ textView: NSTextView) { isBeingRewritten = true }
    @available(macOS 15.0, *) func textViewWritingToolsDidEnd(_ textView: NSTextView) { isBeingRewritten = false; changed() }

    static var hasWritingTools: Bool {
        if #available(macOS 15.2, *) { return NSWritingToolsCoordinator.isWritingToolsAvailable }
        return false
    }
    func openWritingTools() {
        guard #available(macOS 15.2, *) else { return }
        window?.makeFirstResponder(self)
        if selectedRange().length == 0 { setSelectedRange(whole) }
        showWritingTools(self)
    }

    override func mouseDown(with event: NSEvent) {
        clicked()
        if event.modifierFlags.contains(.command), let url = address(at: event) { NSWorkspace.shared.open(url); return }
        super.mouseDown(with: event)
    }
    private func address(at event: NSEvent) -> URL? {
        guard let window, let storage = textStorage else { return nil }
        let i = characterIndex(for: window.convertPoint(toScreen: event.locationInWindow))
        guard i < storage.length else { return nil }
        return (storage.attribute(.address, at: i, effectiveRange: nil) as? String).flatMap(URL.init(string:))
    }

    /// A list goes on by itself, and ends with an empty item.
    override func insertNewline(_ sender: Any?) {
        let text = string as NSString, here = selectedRange(), line = text.lineRange(for: NSRange(location: here.location, length: 0))
        let words = text.substring(with: line).trimmingCharacters(in: .newlines), start = String(words.prefix { $0 == " " || $0 == "\t" })
        guard !isCode, let mark = Tidy.mark(of: String(words.dropFirst(start.count))), here.location >= line.location + (start + mark as NSString).length else { return super.insertNewline(sender) }
        if words == start + mark || words + " " == start + mark { return insertText("", replacementRange: NSRange(location: line.location, length: (words as NSString).length)) }
        let next = Int(mark.prefix { $0.isNumber }).map { "\($0 + 1)" + mark.drop { $0.isNumber } } ?? mark
        insertText("\n" + start + next, replacementRange: here)
    }

    // MARK: Tools

    private var whole: NSRange { NSRange(location: 0, length: (string as NSString).length) }
    /// A tool works on what is selected, or else on all of the text.
    private var target: NSRange { selectedRange().length > 0 ? selectedRange() : whole }

    func isOn(_ kind: Look.Kind) -> Bool {
        guard let storage = textStorage, storage.length > 0, entry != nil else { return false }
        let r = selectedRange()
        if r.length == 0 { return Setting.has(kind, storage.attributes(at: min(max(0, r.location - 1), storage.length - 1), effectiveRange: nil)) }
        return has(kind, in: r)
    }
    private func has(_ kind: Look.Kind, in range: NSRange) -> Bool {
        var all = true
        textStorage?.enumerateAttributes(in: range) { a, _, stop in if !Setting.has(kind, a) { all = false; stop.pointee = true } }
        return all
    }

    /// One step that Undo takes back.
    private func edit(_ range: NSRange, to new: NSAttributedString, named name: String) {
        guard let storage = textStorage, !storage.attributedSubstring(from: range).isEqual(to: new), shouldChangeText(in: range, replacementString: new.string) else { return }
        let had = selectedRange().length > 0
        storage.replaceCharacters(in: range, with: new)
        didChangeText()
        undoManager?.setActionName(name)
        setSelectedRange(had ? NSRange(location: range.location, length: new.length) : NSRange(location: min(selectedRange().location, (string as NSString).length), length: 0))
        typingAttributes = Setting.plain(isCode: isCode)
        selected()
    }

    func toggle(_ kind: Look.Kind) {
        let range = target
        guard range.length > 0, let storage = textStorage else { return }
        let new = NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range))
        Setting.apply(kind, on: !has(kind, in: range), in: NSRange(location: 0, length: new.length), of: new, isCode: isCode)
        edit(range, to: new, named: "Format")
    }
    func clearFormatting() { let r = target; edit(r, to: NSAttributedString(string: (string as NSString).substring(with: r), attributes: Setting.plain(isCode: isCode)), named: "Clear Formatting") }

    func change(_ name: String, wholeLines: Bool = false, _ work: (String) -> String) {
        guard let storage = textStorage, storage.length > 0 else { return }
        var range = target
        if wholeLines {
            range = (string as NSString).lineRange(for: range)
            // Without the line break at its end, or the line below would seem to be one of them.
            if range.length > 0, range.upperBound <= storage.length, (string as NSString).character(at: range.upperBound - 1) == 10 { range.length -= 1 }
        }
        let old = storage.attributedSubstring(from: range), new = work(old.string)
        guard new != old.string else { return }
        edit(range, to: Setting.carry(old, to: new), named: name)
    }

    // MARK: Links

    /// Where a link would go: on what is selected, on the link or the word at the cursor, or nowhere yet.
    var place: (range: NSRange, words: String, address: String?) {
        guard let storage = textStorage, storage.length > 0 else { return (selectedRange(), "", nil) }
        var r = selectedRange()
        let text = string as NSString, at = min(max(0, r.length > 0 ? r.location : r.location - (r.location == storage.length ? 1 : 0)), storage.length - 1)
        var run = NSRange()
        if let old = storage.attribute(.address, at: at, longestEffectiveRange: &run, in: whole) as? String { return (run, text.substring(with: run), old) }
        if r.length == 0 {
            let space = CharacterSet.whitespacesAndNewlines
            func isWord(_ i: Int) -> Bool { UnicodeScalar(text.character(at: i)).map { !space.contains($0) } ?? true }
            var a = r.location, b = r.location
            while a > 0, isWord(a - 1) { a -= 1 }
            while b < text.length, isWord(b) { b += 1 }
            // The full stop belongs to the sentence.
            while b > a, let last = UnicodeScalar(text.character(at: b - 1)), ".,;:!?)”\"".unicodeScalars.contains(last) { b -= 1 }
            r = NSRange(location: a, length: b - a)
        }
        return (r, text.substring(with: r), nil)
    }

    func link(_ range: NSRange, to address: String?, typed: String) {
        guard let storage = textStorage else { return }
        let new = range.length > 0 ? NSMutableAttributedString(attributedString: storage.attributedSubstring(from: range)) : NSMutableAttributedString(string: typed, attributes: Setting.plain(isCode: isCode))
        Setting.apply(.link, to: address, on: address != nil, in: NSRange(location: 0, length: new.length), of: new, isCode: isCode)
        setSelectedRange(NSRange(location: range.location, length: 0))
        edit(range, to: new, named: address == nil ? "Remove Link" : "Link")
        setSelectedRange(NSRange(location: range.location + new.length, length: 0))
    }

    /// How much there is, or how much of it is selected.
    var measure: String {
        let isPart = selectedRange().length > 0, t = isPart ? (string as NSString).substring(with: selectedRange()) : string
        let words = t.split(whereSeparator: \.isWhitespace).count, characters = t.reduce(0) { $1.isNewline ? $0 : $0 + 1 }, lines = t.isEmpty ? 0 : (t.hasSuffix("\n") ? String(t.dropLast()) : t).components(separatedBy: "\n").count
        func say(_ n: Int, _ one: String) -> String { "\(n.formatted()) \(one)\(n == 1 ? "" : "s")" }
        return "\(say(words, "word")), \(say(characters, "character")), \(say(lines, "line"))\(isPart ? " selected" : "")"
    }
}
