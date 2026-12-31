import SwiftUI

/// What works on the text: at the left, and slides along with it.
struct HistoryTools: View {
    @ObservedObject var desk: HistoryDesk
    var body: some View {
        HeaderGroup {
            tool(.bold, "Bold ⌘B", isOn: desk.on.contains(.bold)) { desk.use(.look(.bold)) }
            tool(.italic, "Italic ⌘I", isOn: desk.on.contains(.italic)) { desk.use(.look(.italic)) }
            tool(.underline, "Underline ⌘U", isOn: desk.on.contains(.underline)) { desk.use(.look(.underline)) }
            MenuTool(icon: .format, name: "More Formatting", anchor: { desk.stage?.linkAnchor = $0 }) { desk.menu(.more) }
            MenuTool(icon: .bullets, name: "Lists") { desk.menu(.lists) }
            MenuTool(icon: .cleanUp, name: "Tidy") { desk.menu(.tidy) }
            // Only on a Mac that has them.
            if Writing.hasWritingTools { tool(.writingTools, "Writing Tools") { desk.use(.writingTools) } }
        }
        .disabled(desk.ids.count != 1)
        .fixedSize()
    }
    private func tool(_ icon: Icon, _ name: String, isOn: Bool = false, _ act: @escaping () -> Void) -> some View { HeaderButton(icon: icon, name: name, isOn: isOn, act: act) }
}

/// What works on the capture, at the right.
struct HistoryActions: View {
    @ObservedObject var desk: HistoryDesk
    var body: some View {
        let isPinned = desk.allPinned
        HStack(spacing: 10) {
            HeaderGroup {
                if let link = desk.current?.link { HeaderButton(icon: .open, name: link.scheme == "mailto" ? "Write Email" : "Open Link") { NSWorkspace.shared.open(link) } }
                HeaderButton(icon: desk.hasCopied ? .done : .copy, name: "Copy ⇧⌘C") { desk.copy(desk.ids) }
                MenuTool(icon: nil, name: "Copy As", anchor: { desk.stage?.shareAnchor = $0 }) { desk.menu(.copy) }
            }
            HeaderGroup { HeaderButton(icon: isPinned ? .pinned : .pin, name: isPinned ? "Unpin" : "Pin") { desk.pin(desk.ids) } }
            HeaderGroup { HeaderButton(icon: .delete, name: "Delete ⌫") { desk.delete(desk.ids) } }
        }
        .disabled(desk.ids.isEmpty)
        .fixedSize()
    }
}

private struct HeaderGroup<Tools: View>: View {
    @ViewBuilder var tools: Tools
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        HStack(spacing: 1) { tools }.padding(2)
            .glassGround(Capsule(), isEnabled: isEnabled, before: RoundedRectangle(cornerRadius: 9, style: .continuous).fill(HeaderLook.group)
                .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.primary.opacity(0.07), lineWidth: 0.5)))
    }
}

/// macOS shows the icons of its toolbars at a quarter of their strength here, which looks switched off. These are at full.
private struct HeaderButton: View {
    var icon: Icon, name: String, isOn = false
    var act: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: act) { IconView(icon).frame(width: 32, height: 26) }
            .buttonStyle(HeaderStyle(isOn: isOn, isOver: isOver)).onHover { isOver = $0 }.hoverFade(isOver)
            .hint(name, .bottom, isSpoken: false).accessibilityLabel(name.components(separatedBy: " ⇧")[0].components(separatedBy: " ⌘")[0].components(separatedBy: " ⌫")[0]).accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct HeaderStyle: ButtonStyle {
    var isOn: Bool, isOver: Bool
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(Color(nsColor: .labelColor))
            .background(RoundedRectangle(cornerRadius: GlassParts.isHere ? 13 : 7, style: .continuous).fill(isEnabled ? HeaderLook.ground(isPressed: configuration.isPressed || isOn, isOver: isOver) : .clear))
            .contentShape(Rectangle()).opacity(isEnabled ? 1 : 0.35)
    }
}

/// Opens one of the Mac's own menus below itself.
private struct MenuTool: View {
    var icon: Icon?, name: String
    var anchor: (NSView) -> Void = { _ in }
    var menu: () -> NSMenu
    @State private var isOver = false
    @State private var isOpen = false
    @State private var spot = Spot()
    final class Spot { weak var view: NSView? }

    var body: some View {
        Button {
            guard let view = spot.view else { return }
            isOpen = true
            menu().popUp(positioning: nil, at: NSPoint(x: -4, y: view.isFlipped ? view.bounds.maxY + 6 : -6), in: view)
            isOpen = false
        } label: {
            HStack(spacing: 0) {
                if let icon { IconView(icon) }
                ControlIcon(.opensList).opacity(0.6).scaleEffect(0.9)
            }
            .frame(width: icon == nil ? 18 : 40, height: 26)
        }
        .buttonStyle(HeaderStyle(isOn: isOpen, isOver: isOver)).onHover { isOver = $0 }.hoverFade(isOver)
        .background(Anchor { spot.view = $0; anchor($0) })
        .hint(name, .bottom, isSpoken: false).accessibilityLabel(name)
    }
    private struct Anchor: NSViewRepresentable {
        var found: (NSView) -> Void
        func makeNSView(context: Context) -> NSView { let v = NSView(); found(v); return v }
        func updateNSView(_ v: NSView, context: Context) {}
    }
}

/// Asks where a link should lead.
struct LinkSheet: View {
    var words: String, old: String?
    var done: (String?) -> Void, close: () -> Void
    @State private var typed: String
    @FocusState private var isTyping: Bool

    init(words: String, old: String?, done: @escaping (String?) -> Void, close: @escaping () -> Void) {
        (self.words, self.old, self.done, self.close) = (words, old, done, close)
        let isAddress = words.range(of: #"[.@][^\s.]"#, options: .regularExpression) != nil && Tidy.address(words) != nil
        _typed = State(initialValue: old?.replacingOccurrences(of: "mailto:", with: "") ?? (isAddress ? words : ""))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(words.isEmpty ? "Link" : "Link for “\(words.count > 30 ? words.prefix(29) + "…" : words)”").font(.system(size: 13, weight: .semibold)).lineLimit(1)
            TextField("Address", text: $typed, prompt: Text("example.com")).labelsHidden().textFieldStyle(.roundedBorder).focused($isTyping).onSubmit(finish)
            HStack(spacing: 7) {
                if old != nil { Button("Remove") { done(nil) }.hint("Take the link off these words.") }
                Spacer()
                Button("Cancel", action: close).keyboardShortcut(.cancelAction)
                Button(old == nil ? "Add" : "Change", action: finish).keyboardShortcut(.defaultAction).glassMain().disabled(Tidy.address(typed) == nil)
            }
            .glassButtons().padding(.top, 4)
        }
        .padding(12).frame(width: 270)
        .onAppear { isTyping = true }
    }
    private func finish() { if let address = Tidy.address(typed) { done(address) } }
}

/// A few words at the top right, with a way back after something was deleted.
struct HistoryNote: View {
    @ObservedObject var desk: HistoryDesk
    var body: some View {
        ZStack(alignment: .topTrailing) {
            Color.clear
            if let note = desk.note {
                HStack(spacing: 10) {
                    Text(note.says)
                    if note.canUndo { Button("Undo") { desk.undoDelete() }.buttonStyle(UndoStyle()).hint("Bring back what you deleted.") }
                }
                .font(.system(size: 13)).padding(.leading, 13).padding(.trailing, note.canUndo ? 7 : 13).frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: Ink.bubble)).shadow(color: .black.opacity(0.22), radius: 8, y: 4))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(.primary.opacity(0.12), lineWidth: 0.5))
                .padding(12)
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.14), value: desk.note)
    }
    private struct UndoStyle: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.fontWeight(.semibold).padding(.horizontal, 8).frame(height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(configuration.isPressed ? HeaderLook.pressed : HeaderLook.over)).contentShape(Rectangle())
        }
    }
}
