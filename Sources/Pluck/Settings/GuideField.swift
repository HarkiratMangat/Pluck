import SwiftUI

/// The command, to be typed in. What is somebody's own, such as a file or some pages, is in color with dots below it: a click on a choice
/// selects it, and Tab goes from one to the next.
struct CommandField: NSViewRepresentable {
    var text: String, values: [NSRange]
    /// Counts up when something is to be selected, so that the same place can be asked for twice.
    var wish: (count: Int, range: NSRange)?
    var typed: (String) -> Void, focused: (Bool) -> Void

    final class Box: NSScrollView {
        let area: CommandText
        init() {
            // The older of macOS's two ways to lay out text. Only there can lines be kept from breaking inside an option.
            let storage = NSTextStorage(), layout = NSLayoutManager(), container = NSTextContainer(size: NSSize(width: 100, height: CGFloat.greatestFiniteMagnitude))
            storage.addLayoutManager(layout); layout.addTextContainer(container)
            container.widthTracksTextView = true; container.lineFragmentPadding = 0
            area = CommandText(frame: .zero, textContainer: container)
            super.init(frame: .zero)
            documentView = area
            area.isVerticallyResizable = true; area.autoresizingMask = .width; area.minSize = .zero; area.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
            area.textContainerInset = NSSize(width: 10, height: 7)
            drawsBackground = false; hasVerticalScroller = true; autohidesScrollers = true; borderType = .noBorder
            verticalScrollElasticity = .none
            layout.delegate = area
        }
        required init?(coder: NSCoder) { nil }
        func height(_ width: CGFloat) -> CGFloat {
            let layout = area.layoutManager!, container = area.textContainer!
            if abs(frame.width - width) > 0.5 || area.frame.width != width { area.setFrameSize(NSSize(width: width, height: area.frame.height)) }
            layout.ensureLayout(for: container)
            return layout.usedRect(for: container).height
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeNSView(context: Context) -> Box { let box = Box(); box.area.delegate = context.coordinator; context.coordinator.parent = self; box.area.focused = { context.coordinator.parent?.focused($0) }; update(box, context.coordinator); return box }
    func updateNSView(_ box: Box, context: Context) { context.coordinator.parent = self; update(box, context.coordinator) }
    /// One to three lines. More than that scrolls.
    func sizeThatFits(_ proposal: ProposedViewSize, nsView: Box, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 40 else { return nil }
        let line: CGFloat = CommandText.line
        return CGSize(width: width, height: min(max(nsView.height(width), line), 3 * line).rounded(.up) + 14)
    }

    private func update(_ box: Box, _ c: Coordinator) {
        let area = box.area
        if area.string != text {
            // By way of the text view, so that ⌘Z takes back a click as well.
            c.isOurs = true
            let all = NSRange(location: 0, length: (area.string as NSString).length)
            if area.shouldChangeText(in: all, replacementString: text) { area.textStorage?.replaceCharacters(in: all, with: NSAttributedString(string: text, attributes: CommandText.look)); area.didChangeText() }
            c.isOurs = false
        }
        area.mark(values)
        if let wish, wish.count != c.granted {
            c.granted = wish.count
            DispatchQueue.main.async { guard let window = area.window, NSMaxRange(wish.range) <= (area.string as NSString).length else { return }; window.makeFirstResponder(area); area.setSelectedRange(wish.range); area.scrollRangeToVisible(wish.range) }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: CommandField?, isOurs = false, granted = 0
        func textDidChange(_ n: Notification) { if !isOurs, let area = n.object as? NSTextView { parent?.typed(area.string) } }
    }
}

final class CommandText: NSTextView, NSLayoutManagerDelegate {
    static let line: CGFloat = 18
    static let look: [NSAttributedString.Key: Any] = {
        let style = NSMutableParagraphStyle(); style.minimumLineHeight = line; style.maximumLineHeight = line
        return [.font: NSFont.monospacedSystemFont(ofSize: 13, weight: .regular), .foregroundColor: NSColor.labelColor, .paragraphStyle: style]
    }()
    var focused: (Bool) -> Void = { _ in }
    private var values: [NSRange] = []

    override init(frame: NSRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        isRichText = false; allowsUndo = true; drawsBackground = false; usesFontPanel = false; importsGraphics = false
        typingAttributes = Self.look; font = Self.look[.font] as? NSFont
        // Two hyphens have to stay two hyphens.
        isAutomaticDashSubstitutionEnabled = false; isAutomaticQuoteSubstitutionEnabled = false; isAutomaticTextReplacementEnabled = false; isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false; isGrammarCheckingEnabled = false; isAutomaticLinkDetectionEnabled = false; isAutomaticDataDetectionEnabled = false; isAutomaticTextCompletionEnabled = false
        if #available(macOS 15, *) { writingToolsBehavior = .none }
        setAccessibilityLabel("Command")
    }
    required init?(coder: NSCoder) { nil }

    func mark(_ ranges: [NSRange]) {
        values = ranges
        guard let layout = layoutManager else { return }
        let n = (string as NSString).length, all = NSRange(location: 0, length: n)
        for key in [NSAttributedString.Key.foregroundColor, .underlineStyle, .underlineColor] { layout.removeTemporaryAttribute(key, forCharacterRange: all) }
        for r in ranges where NSMaxRange(r) <= n { layout.addTemporaryAttributes([.foregroundColor: Ink.limeWords, .underlineStyle: NSUnderlineStyle.single.rawValue | NSUnderlineStyle.patternDot.rawValue, .underlineColor: Ink.limeWords.withAlphaComponent(0.7)], forCharacterRange: r) }
    }

    // A file goes to the whole window, which knows what kind it is.
    override func updateDragTypeRegistration() { unregisterDraggedTypes() }
    override func paste(_ sender: Any?) {
        guard let s = NSPasteboard.general.string(forType: .string) else { return }
        insertText(s.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.joined(separator: " ").filter { Guide.isHarmless(String($0)) }, replacementRange: selectedRange())
    }
    override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
    override func pasteAsRichText(_ sender: Any?) { paste(sender) }
    /// From one thing to fill in to the next, and then out of the field.
    override func insertTab(_ sender: Any?) { go(values.first { $0.location > selectedRange().location || $0.location == selectedRange().location && selectedRange().length == 0 }) { window?.selectNextKeyView(nil) } }
    override func insertBacktab(_ sender: Any?) { go(values.last { $0.location < selectedRange().location }) { window?.selectPreviousKeyView(nil) } }
    private func go(_ r: NSRange?, else leave: () -> Void) { if let r { setSelectedRange(r); scrollRangeToVisible(r) } else { leave() } }
    override func insertNewline(_ sender: Any?) { window?.makeFirstResponder(nil) }
    override func cancelOperation(_ sender: Any?) { window?.makeFirstResponder(nil) }
    override func complete(_ sender: Any?) {}
    override func becomeFirstResponder() -> Bool { let did = super.becomeFirstResponder(); if did { focused(true) }; return did }
    override func resignFirstResponder() -> Bool { let did = super.resignFirstResponder(); if did { focused(false); setSelectedRange(NSRange(location: 0, length: 0)) }; return did }

    func layoutManager(_ layoutManager: NSLayoutManager, shouldBreakLineByWordBeforeCharacterAt i: Int) -> Bool {
        let s = string as NSString
        // Only where there is a space, and not between an option and what belongs to it.
        guard i > 0, i < s.length, s.character(at: i - 1) == 32 else { return false }
        return !values.contains { $0.location == i && s.substring(to: i).hasSuffix("-o ") || $0.location == i && s.substring(to: i).range(of: "--[a-z]+ $", options: .regularExpression) != nil }
    }
}
