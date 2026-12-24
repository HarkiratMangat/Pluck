import SwiftUI

/// The parts of a settings pane. A grouped Form draws its boxes and lines itself, in greys that get lost on see-through ground
/// and that nothing can change, so these are Pluck's own.
struct Pane<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .labeledContentStyle(RowStyle()).toggleStyle(RowSwitch()).textFieldStyle(.roundedBorder)
                .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// Rows in a box, with a line between each two.
struct Card<Rows: View, Foot: View>: View {
    var title: String?, detail: String?
    var rows: Rows, foot: Foot
    init(_ title: String? = nil, _ detail: String? = nil, @ViewBuilder rows: () -> Rows, @ViewBuilder footer: () -> Foot = { EmptyView() }) {
        (self.title, self.detail, self.rows, foot) = (title, detail, rows(), footer())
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
            VStack(spacing: 0) { Lined(line: isDark ? .white.opacity(0.10 * more) : .black.opacity(0.10 * more)) { rows } }
                .background(shape.fill(.white.opacity(isDark ? 0.05 : 0.5)))
                .overlay(shape.strokeBorder(isDark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), lineWidth: 0.5).allowsHitTesting(false))
            foot
        }
    }
}

/// What an option does to some text: a caption, and the text on a lighter piece of the same glass.
struct Example<Text: View>: View {
    var title: String
    var text: Text
    init(_ title: String, @ViewBuilder text: () -> Text) { (self.title, self.text) = (title, text()) }
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous), more = contrast == .increased ? 3.0 : 1
        VStack(alignment: .leading, spacing: 6) {
            SwiftUI.Text(title).font(.caption).foregroundStyle(Ink.detail)
            text.padding(10)
                .background(shape.fill(Color(nsColor: .textBackgroundColor).opacity(0.5)))
                .overlay(shape.strokeBorder(scheme == .dark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), lineWidth: 0.5).allowsHitTesting(false))
        }
        .accessibilityElement(children: .combine)
    }
}

private struct Lined<Rows: View>: View {
    var line: Color
    @ViewBuilder var rows: Rows

    var body: some View {
        if #available(macOS 15, *) {
            Group(subviews: rows) { all in
                ForEach(all) { row in
                    if row.id != all.first?.id { line.frame(height: 1) }
                    Self.fit(row)
                }
            }
        } else {
            _VariadicView.Tree(Old(line: line)) { rows }
        }
    }
    static func fit(_ row: some View) -> some View {
        row.frame(maxWidth: .infinity, minHeight: 20, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 8)
    }
    /// The same for macOS 14, which has no other way to go through the rows.
    private struct Old: _VariadicView_MultiViewRoot {
        var line: Color
        func body(children: _VariadicView.Children) -> some View {
            ForEach(children) { row in
                if row.id != children.first?.id { line.frame(height: 1) }
                Lined.fit(row)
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

private struct RowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View { Row { configuration.label } thing: { configuration.content.foregroundStyle(Ink.detail) } }
}

private struct RowSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Row { configuration.label } thing: {
            Toggle(isOn: configuration.$isOn) { configuration.label }.labelsHidden().toggleStyle(.switch).controlSize(.mini)
        }
    }
}

/// A row that opens a menu to choose from.
struct Choice<Value: Hashable, Options: View, Words: View>: View {
    @Binding var selection: Value
    @ViewBuilder var options: Options
    @ViewBuilder var label: Words
    var body: some View {
        Row { label } thing: {
            Picker(selection: $selection) { options } label: { label }.labelsHidden().pickerStyle(.menu).buttonStyle(.borderless).fixedSize().padding(.trailing, -5)
        }
    }
}
extension Choice where Words == Text {
    init(_ title: String, selection: Binding<Value>, @ViewBuilder options: () -> Options) { self.init(selection: selection, options: options) { Text(title) } }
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
