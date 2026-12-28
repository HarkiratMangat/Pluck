import SwiftUI

enum SettingsPane: Int, CaseIterable, Identifiable {
    case general, text, cleanUp, history, shortcuts, about
    var id: Int { rawValue }
    var title: String { ["General", "Text", "Clean Up", "History", "Shortcuts", "About"][rawValue] }
    var icon: Icon { [.gear, .text, .cleanUp, .history, .shortcuts, .info][rawValue] }
    var ink: Color { Color(nsColor: [Ink.cyan, Ink.yellow, Ink.green, Ink.violet, Ink.magenta, Ink.grey][rawValue]) }
}

@MainActor
final class SettingsPlace: ObservableObject {
    @Published var pane = SettingsPane.general
    /// Only icons in the sidebar. Kept after quitting too.
    @Published var isCollapsed = Place.defaults.bool(forKey: "settingsCollapsed") { didSet { Place.defaults.set(isCollapsed, forKey: "settingsCollapsed") } }

    /// Slower in tests, to see what happens on the way.
    static var pace = 1.0
    /// Marks, slip and ink all settle on this one curve, so that it is one movement to the eye. No bounce.
    static var settle: Animation { .smooth(duration: 0.22 * pace) }

    /// Someone went to another tab. Its ink soaks into the sidebar, and the pane is there at once and comes up softly.
    func choose(_ next: SettingsPane) {
        guard next != pane else { return }
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : Self.settle) { pane = next }
    }
    func move(_ by: Int) { if let next = SettingsPane(rawValue: pane.rawValue + by) { choose(next) } }
}

struct SettingsView: View {
    @ObservedObject var place: SettingsPlace
    @Environment(\.colorScheme) private var scheme

    static let usual = NSSize(width: 760, height: 640), bar: CGFloat = 52
    /// Every row fits on its line in a pane this wide.
    static let narrowest: CGFloat = 516, lowest: CGFloat = 460
    static func sidebar(_ isCollapsed: Bool) -> CGFloat { isCollapsed ? 92 : 168 }
    static func smallest(_ isCollapsed: Bool) -> NSSize { NSSize(width: sidebar(isCollapsed) + narrowest, height: lowest) }
    /// Beyond this, a switch would stand too far from its words.
    private static let widest: CGFloat = 700
    static let turn = Animation.timingCurve(0.3, 0.7, 0.3, 1, duration: 0.24)
    /// The old one goes at once. Two panes of words fading through each other can't be read, and take longer.
    private static let arrival = AnyTransition.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.16)), removal: .identity)

    var body: some View {
        GeometryReader { g in
            let side = Self.sidebar(place.isCollapsed), spare = max(0, (g.size.width - side - Self.widest) / 2)
            ZStack(alignment: .topLeading) {
                HStack(spacing: 0) {
                    SettingsSidebar(place: place).frame(width: side, alignment: .leading).clipped()
                    VStack(alignment: .leading, spacing: 0) {
                        // About has its name in the middle, and needs no title.
                        if place.pane != .about {
                            // Clear of the button that opens the sidebar again.
                            Text(place.pane.title).font(.system(size: 19, weight: .semibold)).padding(.leading, place.isCollapsed ? max(22, 54 - spare) : 22).frame(height: Self.bar)
                                .accessibilityAddTraits(.isHeader)
                                .id(place.pane).transition(Self.arrival)
                        }
                        ZStack { pane.id(place.pane).transition(Self.arrival) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                            // Scrolled rows fade out below the title. Left alone, they would run up over it.
                            .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8); Color.black } }
                    }
                    .frame(maxWidth: Self.widest).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background { Rectangle().fill(scheme == .dark ? .black.opacity(0.18) : .white.opacity(0.32)) }
                    .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.10)).frame(width: 1) }
                }
                SidebarButton(isCollapsed: place.isCollapsed) { Windows.shared.collapseSettings(place) }
                    .offset(x: place.isCollapsed ? 104 : 128, y: GlassParts.isHere ? 12 : 14)
            }
        }
        .frame(minWidth: Self.smallest(place.isCollapsed).width, maxWidth: .infinity, minHeight: Self.lowest, maxHeight: .infinity)
        .background { Glass(ink: place.pane.ink, from: .topLeading, reach: 330, isWindow: true) }
        .ignoresSafeArea()
    }

    @ViewBuilder private var pane: some View {
        switch place.pane {
        case .general: GeneralPane()
        case .text: TextPane()
        case .cleanUp: CleanUpPane()
        case .history: HistoryPane()
        case .shortcuts: ShortcutsPane()
        case .about: AboutPane()
        }
    }
}

/// Hides the sidebar, or part of it, and brings it back. The same one in Settings and in History.
struct SidebarButton: View {
    var isCollapsed: Bool
    /// What it does, in either state.
    var hidden = "Expand Sidebar", shown = "Collapse Sidebar"
    var act: () -> Void
    @State private var isOver = false
    private var title: String { isCollapsed ? hidden : shown }

    var body: some View {
        Button(action: act) { IconView(.sidebar) }
            .buttonStyle(Style(isOver: isOver))
            .onHover { isOver = $0 }
            .keyboardShortcut("s", modifiers: [.control, .command])
            .help(title + " (⌃⌘S)").accessibilityLabel(title)
    }
    private struct Style: ButtonStyle {
        var isOver: Bool
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.foregroundStyle(isOver ? Color.primary : Ink.detail).frame(width: 28, height: GlassParts.isHere ? 28 : 24)
                .glassGround(Circle(), before: RoundedRectangle(cornerRadius: 6, style: .continuous).fill(.primary.opacity(configuration.isPressed ? 0.20 : isOver ? 0.12 : 0)))
                .contentShape(Rectangle())
        }
    }
}

private struct SettingsSidebar: View {
    @ObservedObject var place: SettingsPlace
    @FocusState private var hasKeys: Bool

    var body: some View {
        let isSmall = place.isCollapsed
        VStack(alignment: .leading, spacing: 0) {
            // The window's own buttons have the first line to themselves.
            HStack(spacing: 5.5) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 36, height: 36).scaleEffect(isSmall ? 1.28 : 1).offset(x: isSmall ? 10.5 : 0).accessibilityHidden(true)
                Text("Pluck").font(.system(size: 25, weight: .bold, design: .serif)).fixedSize().accessibilityAddTraits(.isHeader).opacity(isSmall ? 0 : 1)
            }
            .frame(height: 38).padding(.leading, 17.5).padding(.top, 48).padding(.bottom, 10)
            VStack(spacing: 6) {
                ForEach(SettingsPane.allCases) { pane in
                    Button { place.choose(pane) } label: { Text(pane.title) }
                        .buttonStyle(SidebarRow(title: pane.title, icon: pane.icon, ink: pane.ink, isChosen: pane == place.pane, isSmall: isSmall, hasKeys: hasKeys) { place.choose(pane) })
                        .keyboardShortcut(KeyEquivalent(Character("\(pane.rawValue + 1)")), modifiers: .command)
                        .help("\(pane.title) (⌘\(pane.rawValue + 1))")
                        .accessibilityLabel(pane.title)
                        .accessibilityAddTraits(pane == place.pane ? .isSelected : [])
                }
            }
            .padding(.horizontal, 10).padding(.top, 4)
            // The arrow keys go through the list, as in any sidebar.
            .focusable().focused($hasKeys).focusEffectDisabled()
            .onMoveCommand { if $0 == .up { place.move(-1) } else if $0 == .down { place.move(1) } }
            .accessibilityElement(children: .contain).accessibilityLabel("Settings")
            Spacer(minLength: 12)
            InternetPill(isSmall: isSmall).padding(.horizontal, isSmall ? 11 : 12).padding(.bottom, 8)
            ZStack(alignment: .trailing) {
                // "Version" would touch the pill.
                Text("v\(Updater.version)").font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.detail).lineLimit(1).opacity(isSmall ? 0 : 1)
                    .accessibilityLabel("Version \(Updater.version)").accessibilityHidden(isSmall)
                    .padding(.leading, 20).frame(maxWidth: .infinity, alignment: .leading)
                Button { NSApp.terminate(nil) } label: { HStack(spacing: 6) { Text("Quit").fontWeight(.medium); Text("⌘Q").opacity(0.75) } }
                    .buttonStyle(QuitPill()).accessibilityLabel("Quit Pluck").help("Quit Pluck. Shortcuts stop working until you open it again.").padding(.trailing, isSmall ? 11 : 12)
            }
            .padding(.bottom, 12)
        }
        // The list has the keys from the start. Later than the window, which would give them to the first button.
        .onAppear { DispatchQueue.main.async { hasKeys = true } }
    }
}

/// A slip of paper cut to size, between crop marks. Under the pointer the marks stand a little open. Chosen, they close in on
/// the slip, the way a camera finds its focus. Nothing travels from tab to tab: the marks are where the click is already.
private struct SidebarRow: ButtonStyle {
    var title: String, icon: Icon, ink: Color
    var isChosen: Bool, isSmall: Bool
    /// The arrow keys are here.
    var hasKeys: Bool
    /// Called as soon as the button goes down, as in macOS's own sidebars. Waiting for it to come up would make two movements of one.
    var choose: () -> Void
    @State private var isOver = false
    @Environment(\.accessibilityReduceMotion) private var isCalm

    static func trim(_ isSmall: Bool) -> CGSize { isSmall ? CGSize(width: 14, height: 5) : CGSize(width: 6, height: 5) }
    /// How far the marks stand off the slip: before they are there, and under the pointer. Chosen, not at all.
    /// Mostly to the sides: up and down, the marks of the next tab are close.
    private static let away = CGSize(width: 7, height: 2.5), open = CGSize(width: 3, height: 1)
    /// Leaving is quick and still. The eye is on the new tab already, and nothing should call it back.
    private static var leave: Animation { .easeOut(duration: 0.06 * SettingsPlace.pace) }
    /// Out of sight, the marks go back to where they come in from.
    private static var reset: Animation { .linear(duration: 0.001).delay(0.07 * SettingsPlace.pace) }

    func makeBody(configuration: Configuration) -> some View {
        let trim = Self.trim(isSmall), isMarked = isChosen || isOver, off = isChosen || isCalm ? .zero : isOver ? Self.open : Self.away
        HStack(spacing: 10) {
            IconView(icon).scaleEffect(isSmall ? 1.45 : 1).foregroundStyle(ink).frame(width: 20).offset(x: isSmall ? 15 : 0)
            // At once, with the click. Two weights fading over each other look out of focus.
            Text(title).fontWeight(isChosen ? .semibold : .regular).transaction(value: isChosen) { $0.animation = nil }
                .font(.system(size: 14)).lineLimit(1).fixedSize().opacity(isSmall ? 0 : 1)
        }
        .padding(.leading, 11).frame(minWidth: 0, maxWidth: .infinity, alignment: .leading).frame(height: isSmall ? 54 : 32)
        .background {
            RoundedRectangle(cornerRadius: 1.5).fill(ink.opacity(isChosen ? 0.10 : 0)).padding(.horizontal, trim.width).padding(.vertical, trim.height)
                .animation(isChosen ? SettingsPlace.settle : Self.leave, value: isChosen)
        }
        .overlay {
            CropMarks(.medium, inset: CGSize(width: trim.width - off.width, height: trim.height - off.height)).foregroundStyle(ink.opacity(isChosen && hasKeys && isByKeys ? 1 : 0.65))
                .animation(isMarked ? SettingsPlace.settle : Self.reset, value: off)
                .opacity(isMarked ? 1 : 0).animation(isMarked ? .easeOut(duration: 0.08 * SettingsPlace.pace) : Self.leave, value: isMarked)
        }
        .contentShape(Rectangle())
        .onHover { isOver = $0 }
        .onChange(of: configuration.isPressed) { _, isDown in if isDown { choose() } }
    }
    /// A click puts the keys here too, and then the marks need not shout.
    private var isByKeys: Bool { NSApp.currentEvent?.type == .keyDown }
}

/// Whether Pluck may go online at all. It says how things stand, and a click turns them round.
struct InternetPill: View {
    var isSmall: Bool
    @ObservedObject private var preferences = Preferences.shared
    @State private var isOver = false
    #if DEBUG
    static var words = ("Online", "Offline")
    #else
    private static let words = ("Online", "Offline")
    #endif

    var body: some View {
        let isBlocked = preferences.blocksInternet
        Button { preferences.blocksInternet.toggle() } label: {
            HStack(spacing: 6) {
                IconView(isBlocked ? .offline : .online).foregroundStyle(Color(nsColor: isBlocked ? Ink.grey : Ink.cyan)).frame(width: 17)
                if !isSmall { Text(isBlocked ? Self.words.1 : Self.words.0).fontWeight(.medium).fixedSize().transition(.opacity) }
            }
        }
        .buttonStyle(Style(isBlocked: isBlocked, isOver: isOver)).onHover { isOver = $0 }
        .help(isBlocked ? "Pluck makes no connections at all. Links still open in your browser. Click to go online again." : "Pluck connects only when you press Check for Updates or Download. Click to go offline and block that too.")
        .accessibilityLabel("Internet").accessibilityValue(isBlocked ? "Offline" : "Online").accessibilityAddTraits(.isToggle)
    }

    private struct Style: ButtonStyle {
        var isBlocked: Bool, isOver: Bool
        func makeBody(configuration: Configuration) -> some View {
            let tint = isBlocked ? Color.primary : Color(nsColor: Ink.cyan), k = isBlocked ? 0.5 : 1, isDown = configuration.isPressed
            configuration.label.font(.system(size: 12)).foregroundStyle(isBlocked ? Ink.detail : Color(nsColor: Ink.link))
                .frame(minWidth: 0, maxWidth: .infinity).frame(height: 22)
                .glassGround(Capsule(), tint: tint.opacity((isDown ? 0.45 : isOver ? 0.36 : 0.22) * k), before: Capsule().fill(tint.opacity((isDown ? 0.40 : isOver ? 0.30 : 0.15) * k)))
                .contentShape(Capsule())
        }
    }
}

/// The same red pill as at the foot of the menu.
struct QuitPill: ButtonStyle {
    @State private var isOver = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 12)).foregroundStyle(Color(nsColor: Ink.quit)).fixedSize()
            .padding(.horizontal, 10).frame(height: 22)
            .glassGround(Capsule(), tint: Color(nsColor: .systemRed).opacity(configuration.isPressed ? 0.45 : isOver ? 0.36 : 0.22),
                         before: Capsule().fill(Color(nsColor: .systemRed).opacity(configuration.isPressed ? 0.40 : isOver ? 0.30 : 0.15)))
            .contentShape(Capsule())
            .onHover { isOver = $0 }
    }
}
