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

    func move(_ by: Int) { if let next = SettingsPane(rawValue: pane.rawValue + by) { pane = next } }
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
            // The window's own buttons have the first line to themselves.
            Text("Pluck").font(.system(size: 25, weight: .bold, design: .serif)).accessibilityAddTraits(.isHeader)
                .frame(height: 38).padding(.leading, 21).padding(.top, SettingsView.bar - 4).padding(.bottom, 10)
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
                Text("Version \(Updater.version)").font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.detail).lineLimit(1)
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
    private static let trim = CGSize(width: 6, height: 4)
    @State private var isOver = false
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        // A slip of paper cut to size. The one that is chosen lies between crop marks, as the letter does in the app's icon.
        let slip = RoundedRectangle(cornerRadius: 1.5), paper = Color.white.opacity(scheme == .dark ? 0.08 : 0.62)
        HStack(spacing: 10) {
            configuration.label.labelStyle(SidebarLabel(ink: ink))
            Spacer(minLength: 0)
        }
        .fontWeight(isChosen ? .semibold : .regular)
        .padding(.horizontal, 11).frame(height: 32)
        .background {
            slip.fill(isChosen ? paper : ink.opacity(configuration.isPressed ? 0.20 : isOver ? 0.12 : 0)).padding(.horizontal, Self.trim.width).padding(.vertical, Self.trim.height)
        }
        .overlay { if isChosen { CropMarks(gap: 1.5, length: 5, inset: Self.trim).stroke(ink.opacity(0.65), lineWidth: 1.5) } }
        .contentShape(Rectangle())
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
