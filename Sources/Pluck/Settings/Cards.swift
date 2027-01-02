import SwiftUI

/// The parts of a settings pane. A grouped Form draws its boxes and lines itself, in greys that get lost on see-through ground
/// and that nothing can change, so these are Pluck's own.
struct Pane<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .labeledContentStyle(RowStyle()).toggleStyle(RowSwitch()).textFieldStyle(.roundedBorder).glassButtons()
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Rows in a box, with a line between each two.
struct Card<Rows: View, Foot: View>: View {
    var title: String?, detail: String?
    /// Its rows reach the edges, and bring their own room.
    var isBare: Bool
    var rows: Rows, foot: Foot
    init(_ title: String? = nil, _ detail: String? = nil, isBare: Bool = false, @ViewBuilder rows: () -> Rows, @ViewBuilder footer: () -> Foot = { EmptyView() }) {
        (self.title, self.detail, self.isBare, self.rows, foot) = (title, detail, isBare, rows(), footer())
    }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous), isDark = scheme == .dark, more = contrast == .increased ? 3.0 : 1
        VStack(alignment: .leading, spacing: 7) {
            if let title {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.heading)).accessibilityAddTraits(.isHeader)
                    if let detail { Text(detail).font(.system(size: 11)).foregroundStyle(Ink.detail) }
                }
                .padding(.horizontal, 12)
            }
            VStack(spacing: 0) { Lined(line: isDark ? .white.opacity(0.10 * more) : .black.opacity(0.10 * more), isBare: isBare) { rows } }
                .clipShape(isBare ? AnyShape(shape) : AnyShape(Rectangle().inset(by: -20)))
                .background(shape.fill(.white.opacity(isDark ? 0.05 : 0.5)))
                .overlay(shape.strokeBorder(isDark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), lineWidth: 0.5).allowsHitTesting(false))
            foot
        }
    }
}

/// What the settings beside it do to an example: what is selected on the screen, and the slip that comes out.
/// A recess, and not one more box of rows.
struct Preview<Before: View, After: View, Side: View>: View {
    /// Lights the slip up when it changes.
    var result: String
    @ViewBuilder var before: Before
    @ViewBuilder var after: After
    @ViewBuilder var side: Side
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var light = 0.0

    var body: some View {
        let isDark = scheme == .dark, more = contrast == .increased ? 3.0 : 1, well = RoundedRectangle(cornerRadius: 10, style: .continuous), slip = RoundedRectangle(cornerRadius: 2)
        let edge: Color = isDark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), cyan = Color(nsColor: Ink.cyan)
        VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .bottom, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Preview").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.heading)).accessibilityAddTraits(.isHeader)
                    Text("What these settings do.").font(.system(size: 11)).foregroundStyle(Ink.detail)
                }
                Spacer(minLength: 0)
                side
            }
            .padding(.leading, 12)
            HStack(spacing: 16) {
                column("On screen") { Selected { before } }
                ControlIcon(.becomes).foregroundStyle(Ink.detail).frame(width: 14).offset(y: 12)
                column("Copied") {
                    after.background {
                        slip.fill(isDark ? .white.opacity(0.13) : .white).overlay(slip.fill(cyan.opacity(0.26 * light)))
                            .shadow(color: .black.opacity(isDark ? 0 : 0.22), radius: 2, y: 1)
                    }
                    .overlay(slip.strokeBorder(edge, lineWidth: 0.5).allowsHitTesting(false))
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 18)
            .background(well.fill(.black.opacity(isDark ? 0.22 : 0.06).shadow(.inner(color: .black.opacity(0.18), radius: 1.5, y: 1))))
            .overlay(well.strokeBorder(edge, lineWidth: 0.5).allowsHitTesting(false))
        }
        .onChange(of: result) { _, _ in
            guard !reduceMotion else { return }
            light = 1
            withAnimation(.easeOut(duration: 0.7)) { light = 0 }
        }
    }

    private func column(_ title: String, @ViewBuilder _ text: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.detail)
            text()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

private struct Lined<Rows: View>: View {
    var line: Color, isBare = false
    @ViewBuilder var rows: Rows

    var body: some View {
        if #available(macOS 15, *) {
            Group(subviews: rows) { all in
                ForEach(all) { row in
                    if row.id != all.first?.id { line.frame(height: 1) }
                    if isBare { row } else { Self.fit(row) }
                }
            }
        } else {
            _VariadicView.Tree(Old(line: line, isBare: isBare)) { rows }
        }
    }
    static func fit(_ row: some View) -> some View {
        row.frame(maxWidth: .infinity, minHeight: 20, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8)
    }
    /// The same for macOS 14, which has no other way to go through the rows.
    private struct Old: _VariadicView_MultiViewRoot {
        var line: Color, isBare: Bool
        func body(children: _VariadicView.Children) -> some View {
            ForEach(children) { row in
                if row.id != children.first?.id { line.frame(height: 1) }
                if isBare { row } else { Lined.fit(row) }
            }
        }
    }
}

/// Words on the left, which may take a second line, and what they are about on the right, which never gives way.
private struct Row<Words: View, Thing: View>: View {
    @ViewBuilder var words: Words
    @ViewBuilder var thing: Thing
    var body: some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 2) { words }.font(.system(size: 13)).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            HStack(spacing: 8) { thing }.layoutPriority(1)
        }
    }
}

struct RowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View { Row { configuration.label } thing: { configuration.content.foregroundStyle(Ink.detail) } }
}

struct RowSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row { configuration.label } thing: {
            Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
    }
}

/// A row that opens a list to choose from. One chevron says so, here and everywhere.
struct Choice<Value: Hashable, Options: View, Words: View>: View {
    @Binding var selection: Value
    /// What is chosen now, in words.
    var now: String
    @ViewBuilder var options: Options
    @ViewBuilder var label: Words
    var body: some View { Row { label } thing: { ChoiceButton(selection: $selection, now: now) { options } label: { label } } }
}
/// The button of such a row, for a row that has more than one.
struct ChoiceButton<Value: Hashable, Options: View, Words: View>: View {
    @Binding var selection: Value
    var now: String
    @ViewBuilder var options: Options
    @ViewBuilder var label: Words
    @State private var isOver = false
    @State private var isOpen = false
    var body: some View {
        Menu {
            // macOS makes the rows of a menu from switches, and ours are not for menus.
            Picker(selection: $selection) { options } label: { label }.labelsHidden().pickerStyle(.inline).toggleStyle(.automatic)
        } label: { ListWords(now) }
        // A button style of its own would reach the rows of the menu too. The menu comes up as soon as it is pressed, so open is pressed.
        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize().modifier(ListGround(isPressed: isOpen, isOver: $isOver))
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didBeginTrackingNotification)) { _ in isOpen = isOver }
        .onReceive(NotificationCenter.default.publisher(for: NSMenu.didEndTrackingNotification)) { _ in isOpen = false }
    }
}
extension Choice where Words == Text {
    init(_ title: String, _ now: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) { self.init(selection: selection, now: now, options: options) { Text(title) } }
}
/// The words that are chosen, and the chevron.
struct ListWords: View {
    var words: String
    init(_ words: String) { self.words = words }
    var body: some View {
        HStack(spacing: 5) { Text(words).fontWeight(.medium).foregroundStyle(Color.primary); ControlIcon(.opensList).foregroundStyle(Ink.detail) }
            .font(.system(size: 13)).lineLimit(1).frame(minHeight: 20).contentShape(Rectangle())
    }
}

/// The ground of words that open a list. It reaches 8 out at the sides and 2 above and below, and takes no room.
private struct ListGround: ViewModifier {
    var isPressed: Bool
    @Binding var isOver: Bool
    func body(content: Content) -> some View {
        content.background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(HeaderLook.ground(isPressed: isPressed, isOver: isOver)).padding(.horizontal, -8).padding(.vertical, -2) }
            .onHover { isOver = $0 }.hoverFade(isOver)
    }
}
struct ListStyle: ButtonStyle {
    var isOpen: Bool
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View { configuration.label.modifier(ListGround(isPressed: configuration.isPressed || isOpen, isOver: $isOver)) }
}

/// Takes something out of a list.
struct RemoveButton: View {
    var name = "Remove", hint = "Remove"
    /// Beside a field of glass it is a small one of the same kind, or it would look like a loose icon there.
    var isTwin = false
    var act: () -> Void
    @State private var isOver = false
    var body: some View {
        Group {
            if isTwin, GlassParts.isHere { Button(action: act) { ControlIcon(.remove) }.buttonStyle(Twin(isOver: isOver)) } else if isTwin {
                // As high as a line of text makes the field, and as wide as that.
                Button(action: act) {
                    Text(" ").frame(width: 0).overlay {
                        ControlIcon(.remove).foregroundStyle(isOver ? Color(nsColor: Ink.remove) : Ink.detail).fixedSize()
                            .background { RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(nsColor: Ink.removeOnGlass[isOver ? 1 : 0])).frame(width: 24, height: 24) }
                    }
                }
            } else { Button(action: act) { ControlIcon(.remove) }.buttonStyle(Look(isOver: isOver)) }
        }
            // With every move, not only on coming in: after a removal the next row slides under a pointer that never came in.
            .onContinuousHover { phase in
                let isIn = if case .active = phase { true } else { false }
                if isIn != isOver { isOver = isIn }
            }
            .hoverFade(isOver).accessibilityLabel(name).hint(hint, isSpoken: false)
    }

    /// macOS's own glass button lights up while it is pressed, which turned the red pale. This one goes deeper, as Quit does.
    private struct Twin: ButtonStyle {
        var isOver: Bool
        func makeBody(configuration: Configuration) -> some View {
            let step = configuration.isPressed ? 2 : isOver ? 1 : 0, shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
            configuration.label.foregroundStyle(step > 0 ? Color(nsColor: Ink.remove) : Ink.detail).frame(width: 24, height: 24)
                .background(shape.fill(Color(nsColor: Ink.removeOnGlass[step])))
                .glassGround(shape, isEnabled: false, before: Color.clear).contentShape(shape)
        }
    }

    /// Grey at rest, for a list of red ones would shout. Under the pointer the red of `Ink.remove`. The ground takes no room, so the row stays as it is.
    private struct Look: ButtonStyle {
        var isOver: Bool
        @Environment(\.isEnabled) private var isEnabled
        func makeBody(configuration: Configuration) -> some View {
            let isLit = isEnabled && (isOver || configuration.isPressed)
            configuration.label.foregroundStyle(isLit ? Color(nsColor: Ink.remove) : Ink.detail)
                .background {
                    RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(nsColor: Ink.removeGround[configuration.isPressed ? 2 : isLit ? 1 : 0])).frame(width: 22, height: 22)
                }
                .contentShape(Rectangle().inset(by: -3))
        }
    }
}

/// How something stands, in a word or two on a pill of its ink.
struct StatePill: View {
    var word: String, ink: NSColor
    init(_ word: String, _ ink: NSColor) { (self.word, self.ink) = (word, ink) }
    var body: some View {
        Text(word).font(.system(size: 11, weight: .medium)).foregroundStyle(Color(nsColor: Ink.words(ink))).lineLimit(1)
            .padding(.horizontal, 6).padding(.vertical, 1).background(Capsule().fill(Color(nsColor: ink).opacity(0.20)))
    }
}

struct Labelled: View {
    var title: String, detail: String
    init(_ title: String, _ detail: String) { self.title = title; self.detail = detail }
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
            Text(detail).font(.system(size: 11)).foregroundStyle(Ink.detail)
        }
    }
}
