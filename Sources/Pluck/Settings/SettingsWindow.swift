import SwiftUI

enum SettingsPane: Int, CaseIterable, Identifiable {
    case general, shortcuts, text, cleanUp, history, about
    var id: Int { rawValue }
    var title: String { ["General", "Shortcuts", "Text", "Clean Up", "History", "About"][rawValue] }
    var symbol: String { ["gearshape", "command", "text.alignleft", "wand.and.stars", "clock", "info.circle"][rawValue] }
    var ink: Color { Color(nsColor: [Ink.cyan, Ink.magenta, Ink.yellow, Ink.green, Ink.violet, Ink.grey][rawValue]) }
}

@MainActor
final class SettingsPlace: ObservableObject {
    @Published var pane = SettingsPane.general
    /// Where the three window buttons end, and the line they stand on.
    @Published fileprivate(set) var buttons = CGPoint(x: 80, y: 26)

    func move(_ by: Int) { if let next = SettingsPane(rawValue: pane.rawValue + by) { pane = next } }
    func readButtons(of window: NSWindow) {
        guard let zoom = window.standardWindowButton(.zoomButton), let whole = window.contentView?.superview else { return }
        let r = zoom.convert(zoom.bounds, to: whole), y = whole.isFlipped ? r.midY : whole.bounds.height - r.midY
        if r.maxX > 0, buttons != CGPoint(x: r.maxX, y: y) { buttons = CGPoint(x: r.maxX, y: y) }
    }
}

struct SettingsView: View {
    @ObservedObject var place: SettingsPlace
    @Environment(\.colorScheme) private var scheme

    /// Every row fits on its line at this size, and half of a small screen is enough for it.
    static let smallest = NSSize(width: 700, height: 460), usual = NSSize(width: 760, height: 640)
    static let sidebar: CGFloat = 184, bar: CGFloat = 52
    /// Beyond this, a switch would stand too far from its words.
    private static let widest: CGFloat = 700

    var body: some View {
        HStack(spacing: 0) {
            SettingsSidebar(place: place).frame(width: Self.sidebar)
            VStack(alignment: .leading, spacing: 0) {
                Text(place.pane.title).font(.system(size: 19, weight: .semibold)).padding(.leading, 22).frame(height: Self.bar)
                    .accessibilityAddTraits(.isHeader)
                pane.frame(maxWidth: .infinity, maxHeight: .infinity)
                    // Scrolled rows fade out below the title. Left alone, they would run up over it.
                    .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8); Color.black } }
            }
            .frame(maxWidth: Self.widest).frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Rectangle().fill(scheme == .dark ? .black.opacity(0.18) : .white.opacity(0.32)) }
            .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.10)).frame(width: 1) }
        }
        .frame(minWidth: Self.smallest.width, maxWidth: .infinity, minHeight: Self.smallest.height, maxHeight: .infinity)
        .background { Glass(ink: place.pane.ink, from: .topLeading, reach: 330) }
        .ignoresSafeArea()
    }

    @ViewBuilder private var pane: some View {
        switch place.pane {
        case .general: GeneralPane()
        case .shortcuts: ShortcutsPane()
        case .text: TextPane()
        case .cleanUp: CleanUpPane()
        case .history: HistoryPane()
        case .about: AboutPane()
        }
    }
}

private struct SettingsSidebar: View {
    @ObservedObject var place: SettingsPlace
    @FocusState private var hasKeys: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Beside the window's own buttons, on their line.
            Text("Pluck").font(.system(size: 13, weight: .semibold)).frame(height: place.buttons.y * 2).padding(.leading, place.buttons.x + 11)
                .frame(height: SettingsView.bar, alignment: .top)
            VStack(spacing: 3) {
                ForEach(SettingsPane.allCases) { pane in
                    Button { place.pane = pane } label: { Label(pane.title, systemImage: pane.symbol) }
                        .buttonStyle(SidebarRow(ink: pane.ink, isChosen: pane == place.pane))
                        .keyboardShortcut(KeyEquivalent(Character("\(pane.rawValue + 1)")), modifiers: .command)
                        .accessibilityAddTraits(pane == place.pane ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10).padding(.top, 4)
            // The arrow keys go through the list, as in any sidebar.
            .focusable().focused($hasKeys).focusEffectDisabled()
            .onMoveCommand { if $0 == .up { place.move(-1) } else if $0 == .down { place.move(1) } }
            .accessibilityElement(children: .contain).accessibilityLabel("Settings")
            Spacer(minLength: 12)
            HStack {
                Text("Version \(Updater.version)").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).lineLimit(1)
                Spacer(minLength: 6)
                Button { NSApp.terminate(nil) } label: { HStack(spacing: 6) { Text("Quit").fontWeight(.medium); Text("⌘Q").opacity(0.75) } }
                    .buttonStyle(QuitPill()).accessibilityLabel("Quit Pluck")
            }
            .padding(.leading, 20).padding(.trailing, 12).padding(.bottom, 12)
        }
        .onAppear { hasKeys = true }
    }
}

private struct SidebarRow: ButtonStyle {
    var ink: Color
    var isChosen: Bool
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        HStack(spacing: 10) {
            configuration.label.labelStyle(SidebarLabel(ink: ink))
            Spacer(minLength: 0)
        }
        .fontWeight(isChosen ? .semibold : .regular)
        .padding(.horizontal, 11).frame(height: 32)
        .background(shape.fill(ink.opacity(configuration.isPressed ? 0.20 : isOver && !isChosen ? 0.12 : 0)))
        .overlay { if isChosen { CornerMarks().stroke(ink.opacity(0.62), style: StrokeStyle(lineWidth: 1.25, lineCap: .round)) } }
        .contentShape(shape)
        .onHover { isOver = $0 }
    }
}

private struct SidebarLabel: LabelStyle {
    var ink: Color
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 10) {
            configuration.icon.font(.system(size: 14, weight: .medium)).foregroundStyle(ink).frame(width: 20)
            configuration.title.font(.system(size: 13)).lineLimit(1)
        }
    }
}

/// Crop marks drawn close round a row: short, thin, and following its rounded corners.
private struct CornerMarks: Shape {
    var arm: CGFloat = 4, radius: CGFloat = 5
    func path(in rect: CGRect) -> Path {
        let r = rect.insetBy(dx: 0.625, dy: 0.625)
        var p = Path()
        for (x, dx) in [(r.minX, 1.0), (r.maxX, -1.0)] {
            for (y, dy) in [(r.minY, 1.0), (r.maxY, -1.0)] {
                p.move(to: CGPoint(x: x, y: y + dy * (radius + arm)))
                p.addLine(to: CGPoint(x: x, y: y + dy * radius))
                p.addQuadCurve(to: CGPoint(x: x + dx * radius, y: y), control: CGPoint(x: x, y: y))
                p.addLine(to: CGPoint(x: x + dx * (radius + arm), y: y))
            }
        }
        return p
    }
}

/// The same red pill as at the foot of the menu.
private struct QuitPill: ButtonStyle {
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12)).foregroundStyle(Color(nsColor: Ink.quit)).fixedSize()
            .padding(.horizontal, 10).frame(height: 22)
            .background(Capsule().fill(Color(nsColor: .systemRed).opacity(configuration.isPressed ? 0.40 : isOver ? 0.30 : 0.15)))
            .contentShape(Capsule())
            .onHover { isOver = $0 }
    }
}
