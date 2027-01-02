import SwiftUI

/// The captures, in groups by day, with a field to search in and what can be done with all of them.
struct HistorySidebar: View {
    @ObservedObject var desk: HistoryDesk
    @ObservedObject private var history = History.shared
    @ObservedObject private var preferences = Preferences.shared
    @FocusState private var focus: Place?
    private enum Place { case search, list }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("History").font(.system(size: 19, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                SelectPill(isPicking: desk.isPicking) { desk.togglePicking() }.disabled(history.entries.isEmpty)
            }
            .frame(height: 24).padding(.leading, 16).padding(.trailing, 8).padding(.bottom, 8)
            field.padding(.horizontal, 9).padding(.top, 7).padding(.bottom, 6)
            list
            Rectangle().fill(.primary.opacity(0.10)).frame(height: 1)
            foot.frame(height: HistoryStage.footLine * 2).padding(.leading, 16).padding(.trailing, 8)
        }
        .frame(width: 240)
        .onChange(of: desk.wantsSearch) { focus = .search }
        .onChange(of: desk.wantsKeys) { focus = .list }
    }

    private var field: some View {
        HStack(spacing: 5) {
            ControlIcon(.nothing).foregroundStyle(Ink.detail)
            TextField("Search", text: $desk.search).textFieldStyle(.plain).focused($focus, equals: .search)
                .onSubmit { desk.only(desk.order.first); focus = .list }
                .onExitCommand { if desk.search.isEmpty { focus = .list; desk.stage?.tuckAway() } else { desk.search = "" } }
            if !desk.search.isEmpty {
                Button { desk.search = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 13)) }.buttonStyle(Cross()).hint("Clear search", isSpoken: false).accessibilityLabel("Clear search")
            }
        }
        .font(.system(size: 13)).padding(.horizontal, 6).frame(height: 26)
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Field.ground))
        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(.primary.opacity(0.08), lineWidth: 0.5))
        .overlay(RoundedRectangle(cornerRadius: 7.5, style: .continuous).strokeBorder(Color.accentColor.opacity(focus == .search ? 0.5 : 0), lineWidth: 3).padding(-3))
        .contentShape(Rectangle()).onTapGesture { focus = .search }
    }
    private enum Field { static let ground = Color(nsColor: Ink.tone(.init(white: 1, alpha: 1), .init(white: 1, alpha: 0.08))) }

    private enum Line: Identifiable {
        case heading(String, isFirst: Bool), capture(Entry)
        var id: AnyHashable { switch self { case .heading(let title, _): title; case .capture(let entry): entry.id } }
    }
    private var lines: [Line] { desk.groups.flatMap { g in [.heading(g.title, isFirst: g.id == desk.groups.first?.id)] + g.entries.map(Line.capture) } }

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    // One run of rows, headings and all. In a list of its own for each group, a capture that is pinned would move
                    // from one list to another, and SwiftUI then goes on showing it as it was.
                    ForEach(lines) { line in
                        switch line {
                        case .heading(let title, let isFirst):
                            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.detail).accessibilityAddTraits(.isHeader)
                                .padding(.leading, 6).padding(.top, isFirst ? 4 : 12).padding(.bottom, 3)
                        case .capture(let entry):
                            CaptureRow(desk: desk, entry: entry, isChosen: desk.ids.contains(entry.id), isMany: desk.isMany, isAside: desk.aside == entry.id, isTaken: desk.taken == entry.id)
                        }
                    }
                }
                .padding(.horizontal, 10).padding(.bottom, 10)
            }
            .overlay { empty }
            .focusable(!history.entries.isEmpty).focused($focus, equals: .list).focusEffectDisabled()
            .onKeyPress(keys: [.upArrow, .downArrow], phases: [.down, .repeat]) { key in
                desk.step(key.key == .downArrow ? 1 : -1, grows: key.modifiers.contains(.shift))
                if let at = desk.cursor { scroll.scrollTo(AnyHashable(at)) }
                return .handled
            }
            // The key of a Mac sends 7F, which SwiftUI doesn't take for its own .delete.
            .onKeyPress(keys: [.delete, .deleteForward, KeyEquivalent("\u{7F}")]) { _ in desk.delete(desk.ids); return .handled }
            .onKeyPress(.return) { desk.copy(desk.ids, saysSo: true); return .handled }
            .onKeyPress(.space) { guard desk.isPicking, let at = desk.cursor else { return .ignored }; desk.click(at, []); return .handled }
            .onKeyPress(.escape) { if desk.isPicking { desk.togglePicking() } else { desk.stage?.tuckAway() }; return .handled }
            .onCommand(#selector(NSText.selectAll(_:))) { desk.pickAll() }
            .onCommand(#selector(NSText.copy(_:))) { desk.copy(desk.ids, saysSo: true) }
            .accessibilityLabel("Captures")
            .onAppear { DispatchQueue.main.async { focus = .list }; if let first = desk.ids.first { scroll.scrollTo(AnyHashable(first), anchor: .center) } }
        }
    }

    @ViewBuilder private var foot: some View {
        HStack(spacing: 2) {
            if desk.isMany {
                Text("\(desk.ids.count) selected").foregroundStyle(Ink.detail)
                Spacer()
                FootButton { desk.pickAll() } label: { Text(desk.ids.count == desk.order.count ? "None" : "All") }.hint(desk.ids.count == desk.order.count ? "Choose none" : "Choose every capture in the list")
                Group {
                    FootButton(isIcon: true) { desk.copy(desk.ids, saysSo: true) } label: { IconView(.copy) }.hint("Copy", isSpoken: false).accessibilityLabel("Copy")
                    FootButton(isIcon: true) { desk.pin(desk.ids) } label: { IconView(desk.allPinned ? .pinned : .pin) }.hint(desk.allPinned ? "Unpin" : "Pin", isSpoken: false).accessibilityLabel(desk.allPinned ? "Unpin" : "Pin")
                    FootButton(isIcon: true) { desk.delete(desk.ids) } label: { IconView(.delete) }.hint("Delete", isSpoken: false).accessibilityLabel("Delete")
                }
                .disabled(desk.ids.isEmpty)
            } else {
                Text(history.entries.count == 1 ? "1 capture" : "\(history.entries.count) captures").foregroundStyle(Ink.detail)
                Spacer()
                FootButton { desk.clear() } label: { Text("Clear History…").foregroundStyle(Ink.detail) }.disabled(history.entries.isEmpty).hint("Delete saved captures. You’re asked first.")
            }
        }
        .font(.system(size: 11))
    }

    @ViewBuilder private var empty: some View {
        if history.entries.isEmpty {
            VStack(spacing: 6) {
                Text(preferences.historyLimit == 0 ? "History is off" : "Nothing captured yet").fontWeight(.medium)
                Text(preferences.historyLimit == 0 ? "Turn it on in Settings to keep your captures." : preferences.shortcuts[.capture].map { "Press \($0.symbols.joined()) and drag across some text." } ?? "Choose Capture Text from the menu bar.")
                    .font(.system(size: 11)).foregroundStyle(Ink.detail).multilineTextAlignment(.center)
            }
            .padding(24)
        } else if desk.groups.isEmpty {
            Text("No captures contain “\(desk.search)”").foregroundStyle(Ink.detail).multilineTextAlignment(.center).padding(24)
        }
    }
}

/// Starts picking several, and is then the way out.
private struct SelectPill: View {
    var isPicking: Bool
    var act: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: act) {
            HStack(spacing: 3) {
                if !isPicking { Image(nsImage: Icon.select.image(.condensed, canvas: NSSize(width: 14, height: 14))).renderingMode(.template).accessibilityHidden(true) }
                Text(isPicking ? "Done" : "Select")
            }
        }
        .buttonStyle(Style(isPicking: isPicking, isOver: isOver)).onHover { isOver = $0 }.hoverFade(isOver).hint(isPicking ? "Stop choosing" : "Choose several captures to copy, pin or delete")
    }
    private struct Style: ButtonStyle {
        var isPicking: Bool, isOver: Bool
        @Environment(\.isEnabled) private var isEnabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(size: 12, weight: isPicking ? .semibold : .medium)).foregroundStyle(isPicking ? Color.white : .primary)
                .padding(.leading, isPicking ? 12 : 7).padding(.trailing, isPicking ? 12 : 10).frame(height: 24)
                .glassGround(Capsule(), tint: isPicking ? .accentColor : nil, isEnabled: isEnabled, before: Capsule().fill(isPicking ? AnyShapeStyle(Color.accentColor.opacity(configuration.isPressed ? 0.8 : 1)) : AnyShapeStyle(HeaderLook.ground(isPressed: configuration.isPressed, isOver: isOver, isAtRest: true))))
                .contentShape(Capsule()).opacity(isEnabled ? 1 : 0.4)
        }
    }
}

private struct FootButton<Words: View>: View {
    var isIcon = false
    var act: () -> Void
    @ViewBuilder var label: Words
    @State private var isOver = false
    var body: some View { Button(action: act) { label }.buttonStyle(Style(isOver: isOver, isIcon: isIcon)).onHover { isOver = $0 }.hoverFade(isOver) }
    private struct Style: ButtonStyle {
        var isOver: Bool, isIcon: Bool
        @Environment(\.isEnabled) private var isEnabled
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.font(.system(size: 11)).padding(.horizontal, isIcon ? 2 : 8).frame(minHeight: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isEnabled ? HeaderLook.ground(isPressed: configuration.isPressed, isOver: isOver) : .clear))
                .contentShape(Rectangle()).opacity(isEnabled ? 1 : 0.4)
        }
    }
}

/// One capture. Dragged to the left it uncovers what can be done with it.
private struct CaptureRow: View {
    let desk: HistoryDesk
    let entry: Entry
    var isChosen: Bool, isMany: Bool, isAside: Bool, isTaken: Bool
    @State private var isOver = false

    private var icon: Icon { entry.link.map { $0.scheme == "mailto" ? .email : .link } ?? { switch entry.parts?.kind { case .code: .upkeep; case .formula: .formula; case .table: .table; default: Tidy.isTable(entry.text) ? .table : .text } }() }

    var body: some View {
        let preview = entry.preview
        Aside(desk: desk, entry: entry, isAside: isAside) {
            HStack(alignment: .top, spacing: 5) {
                if isMany { PickBox(isOn: isChosen).frame(width: 24, height: 22).padding(.top, -2).padding(.bottom, -4) }
                else { TakeButton(icon: icon, isTaken: isTaken, isChosen: isChosen) { desk.take(entry.id) }.padding(.top, -2).padding(.bottom, -4) }
                Text(preview.isEmpty ? "Empty" : preview).font(.system(size: 13)).lineLimit(2).foregroundStyle(preview.isEmpty ? Ink.detail : .primary)
                    .frame(maxWidth: .infinity, minHeight: 16, alignment: .topLeading).padding(.trailing, entry.isPinned ? 20 : 0)
            }
            .padding(.leading, 2).padding(.trailing, 8).padding(.vertical, 7)
            .overlay(alignment: .topTrailing) { if entry.isPinned { Unpin { desk.pin([entry.id]) }.padding(.top, 4).padding(.trailing, 2) } }
        }
        .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isChosen ? HeaderLook.picked : .clear))
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contentShape(Rectangle())
        .onHover { if $0 { desk.stage?.under = entry.id } else if desk.stage?.under == entry.id { desk.stage?.under = nil } }
        .onTapGesture {
            let event = NSApp.currentEvent
            // A second click copies.
            if event?.clickCount == 2, !desk.isPicking { desk.take(entry.id) } else { desk.click(entry.id, event?.modifierFlags ?? []) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel((entry.isPinned ? "Pinned. " : "") + (preview.isEmpty ? "Empty" : preview))
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { desk.click(entry.id, []) }
        .accessibilityAction(named: "Copy") { desk.take(entry.id) }
        .accessibilityAction(named: entry.isPinned ? "Unpin" : "Pin") { desk.pin([entry.id]) }
        .accessibilityAction(named: "Delete") { desk.delete([entry.id]) }
    }
}

/// Follows the hand, and only for the row that is swiped.
private struct Aside<Front: View>: View {
    @ObservedObject var desk: HistoryDesk
    let entry: Entry
    var isAside: Bool
    @ViewBuilder var front: Front
    @State private var began: CGFloat?

    var body: some View {
        let x = isAside ? desk.pull : 0
        front.offset(x: -x)
            .overlay(alignment: .trailing) {
                if x > 0 {
                    HStack(spacing: 3) {
                        tile(.copy, Ink.swipeCopy, "Copy") { desk.settle(nil); desk.copy([entry.id], saysSo: true) }
                        tile(entry.isPinned ? .pinned : .pin, Ink.swipePin, entry.isPinned ? "Unpin" : "Pin") { desk.pin([entry.id]) }
                        tile(.delete, Ink.swipeDelete, "Delete") { desk.delete([entry.id]) }
                    }
                    .padding(.leading, 3).frame(width: x).clipped()
                }
            }
            .gesture(DragGesture(minimumDistance: 6).onChanged { d in
                if began == nil { guard abs(d.translation.width) > abs(d.translation.height) else { return }; began = isAside ? HistoryDesk.wide : 0 }
                desk.drag(entry.id, to: (began ?? 0) - d.translation.width)
            }.onEnded { _ in if began != nil { began = nil; desk.let_go(entry.id) } })
    }
    private func tile(_ icon: Icon, _ ink: NSColor, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { IconView(icon).foregroundStyle(.white).frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity) }
            .buttonStyle(Tile(ink: ink)).hint(name, isSpoken: false).accessibilityLabel(name)
    }
}

/// What lies behind a swiped capture. White has to be read on it, so it answers by turning deeper, never lighter.
private struct Tile: ButtonStyle {
    var ink: NSColor
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        configuration.label.background { shape.fill(Color(nsColor: ink)).overlay(shape.fill(.black.opacity(configuration.isPressed ? 0.24 : isOver ? 0.12 : 0))) }
            .clipped().contentShape(Rectangle()).onHover { isOver = $0 }.hoverFade(isOver)
    }
}

/// Empties the search field. As faint as macOS's own at rest.
private struct Cross: ButtonStyle {
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.primary.opacity(configuration.isPressed ? 0.85 : isOver ? 0.55 : 0.26)).contentShape(Rectangle()).onHover { isOver = $0 }.hoverFade(isOver)
    }
}

/// What a capture is. Under the pointer it offers to copy, and says so once it has.
private struct TakeButton: View {
    var icon: Icon, isTaken: Bool, isChosen: Bool
    var act: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: act) {
            ListIcon(isTaken ? .done : isOver ? .copy : icon)
                .foregroundStyle(isTaken ? Color(nsColor: Ink.green) : isOver || isChosen ? Color.primary : Ink.detail)
                .frame(width: 24, height: 22)
        }
        .buttonStyle(ToolStyle()).onHover { isOver = $0 }.hoverFade(isOver).hint("Copy")
    }
}
/// A regular icon in a row of text.
struct ListIcon: View {
    var icon: Icon
    init(_ icon: Icon) { self.icon = icon }
    var body: some View { Image(nsImage: icon.image(canvas: NSSize(width: 24, height: 22))).renderingMode(.template) }
}

private struct Unpin: View {
    var act: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: act) {
            IconView(isOver ? .unpin : .pinned).foregroundStyle(isOver ? Color.primary : Ink.detail).scaleEffect(0.77).frame(width: 26, height: 24)
        }
        .buttonStyle(ToolStyle()).onHover { isOver = $0 }.hoverFade(isOver).hint("Unpin")
    }
}

private struct PickBox: View {
    var isOn: Bool
    var body: some View {
        ZStack {
            if isOn { Circle().fill(Color.accentColor); ControlIcon(.done).foregroundStyle(.white).scaleEffect(0.8) } else { Circle().strokeBorder(Ink.detail, lineWidth: 1.25) }
        }
        .frame(width: 16, height: 16)
    }
}

/// The grounds of the header and of what is chosen: white in dark mode, black in light mode.
enum HeaderLook {
    private static func ground(_ dark: CGFloat, _ light: CGFloat) -> Color { Color(nsColor: Ink.tone(NSColor(white: 0, alpha: light), NSColor(white: 1, alpha: dark))) }
    static let group = ground(0.08, 0.05), over = ground(0.12, 0.08), pressed = ground(0.20, 0.14), picked = ground(0.14, 0.09)
    static func ground(isPressed: Bool, isOver: Bool, isAtRest: Bool = false) -> Color { isPressed ? pressed : isOver ? (isAtRest ? picked : over) : isAtRest ? group : .clear }
}
