import SwiftUI

/// Five short steps on one sheet: two permissions, a first capture, two keys, and where everything is. It remembers how far it
/// came, since macOS has Pluck restart for the first permission.
struct WelcomeView: View {
    enum Step: Int, CaseIterable { case screen, exact, first, keys, places }

    var close: () -> Void, skip: () -> Void
    @ObservedObject private var preferences = Preferences.shared
    @StateObject private var permission = Permission(asksFirst: true)
    @State private var step: Step
    @State private var startsAtLogin = LoginItem.isOn
    @State private var hasCaptured = false
    @State private var canShare = SharedWords.isAllowed
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(from step: Step? = nil, close: @escaping () -> Void, skip: @escaping () -> Void = {}) {
        (self.close, self.skip) = (close, skip)
        _step = State(initialValue: step ?? Self.next)
    }

    /// Where to begin, or to go on.
    static var next: Step {
        guard ScreenGrabber.isAllowed else { return .screen }
        let p = Preferences.shared, asks = p.usesExactText && !SharedWords.isAllowed
        if !p.hasWelcomed, let left = Step(rawValue: p.welcomeStep), left.rawValue > Step.exact.rawValue { return left }
        return asks ? .exact : .first
    }

    private var shortcut: Shortcut? { preferences.shortcuts[.capture] }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RuledSheet(isDimmed: step == .exact || step == .keys || step == .first && hasCaptured) { picture.id(step).transition(.opacity) }.frame(height: 216)
                // In the corner across from the close button. On the last step Done says the same.
                .overlay(alignment: .topTrailing) { if step != .places { SkipButton(act: skip).padding(.top, 5).padding(.trailing, 8) } }
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title).font(.system(size: 20, weight: .semibold))
                    Text(detail).foregroundStyle(Ink.detail).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                }
                extra
                Spacer(minLength: 0)
                HStack(spacing: 10) {
                    HStack(spacing: 6) {
                        turn("chevron.left", "Back", .leftArrow, by: -1)
                        dots
                        turn("chevron.right", "Forward", .rightArrow, by: 1)
                    }
                    // The chevrons have room around them. They themselves line up with the words above.
                    .padding(.leading, -8)
                    Spacer()
                    buttons
                }
                .frame(minHeight: 28)
            }
            .padding(28)
            .frame(height: 226, alignment: .top)
        }
        .frame(width: 500)
        // The ground of the sidebar in Settings, with its ink soaking in from below the paper.
        .background { Glass(ink: Color(nsColor: Ink.cyan), from: UnitPoint(x: 0, y: 0.49), reach: 330, isWindow: true) }
        .onAppear { permission.watch() }
        .onDisappear { permission.stop() }
        .onChange(of: step) { _, now in preferences.welcomeStep = now.rawValue }
        .onChange(of: permission.isGranted) { _, on in if on, step == .screen { go(to: Self.next) } }
        .onReceive(tick) { _ in if step == .exact { canShare = SharedWords.isAllowed } }
        .onReceive(NotificationCenter.default.publisher(for: .textDelivered)) { _ in if step == .first { hasCaptured = true } }
    }

    private func go(to new: Step) { withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { step = new } }
    private func goOn() { if let new = Step(rawValue: step.rawValue + 1) { go(to: new) } }

    // MARK: Words

    private var title: String {
        switch step {
        case .screen: permission.isGranted ? "Pluck can see the screen" : permission.needsRestart ? "One quick restart" : "Let Pluck see the screen"
        case .exact: canShare ? "Exact text is on" : "Get every letter right"
        case .first: hasCaptured ? "It’s on your clipboard" : "Try it on the text above"
        case .keys: "Two keys worth knowing"
        case .places: "Pluck waits in the menu bar"
        }
    }

    private var detail: String {
        switch step {
        case .screen: permission.isGranted ? "Screen recording is allowed. Pluck looks only when you press its shortcut, and nothing leaves this Mac."
            : permission.needsRestart ? "Screen recording is allowed now. Pluck has to restart before macOS lets it through, and then goes on from here."
            : "macOS asks this of every app that reads the screen. Pluck looks only when you press its shortcut, and nothing leaves this Mac."
        case .exact: canShare ? "When an app shares its text, Pluck uses it to correct what it read. You can turn this off under Text in Settings."
            : "Many apps can tell Pluck the text they show, which settles mix-ups like O and 0. macOS calls this Accessibility. Pluck asks only while you capture, and skips password fields."
        case .first: hasCaptured ? "Paste it anywhere with ⌘V." : !permission.isGranted ? "This needs screen recording, which is the first step. The rest you can look at without it."
            : (shortcut == nil ? "Press Capture Text" : "Press the shortcut") + ", drag across the text and let go. It works on anything you can see: images, videos, menus, error messages."
        case .keys: "Hold one while you select. ⇧ adds the text to what you copied before. ⌥ copies \(preferences.keepLineBreaks ? "without" : "with the") line breaks."
        case .places: "Click its icon for your history, to read a picture, or to capture the same area again. Everything else is in Settings."
        }
    }

    @ViewBuilder private var extra: some View {
        if step == .first, !hasCaptured, permission.isGranted, let shortcut {
            HStack(spacing: 10) {
                HStack(spacing: 4) { ForEach(shortcut.symbols, id: \.self) { KeyCap($0) } }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(shortcut.symbols.joined(separator: " "))
                Button("Change…") { Windows.shared.showSettings(.shortcuts) }.buttonStyle(.link).hint("Choose other keys, in Settings.")
            }
        }
        if step == .places { Toggle("Start Pluck at login", isOn: $startsAtLogin).onChange(of: startsAtLogin) { _, on in try? LoginItem.set(on) } }
    }

    /// Only looks at another step. Nothing is decided by it, unlike with the buttons on the right.
    private func turn(_ icon: String, _ name: String, _ key: KeyEquivalent, by way: Int) -> some View {
        // Asked anew with each press, since a shortcut can hold on to the step it was made for.
        TurnButton(icon: icon, name: name) { if let new = Step(rawValue: step.rawValue + way) { go(to: new) } }
            .keyboardShortcut(key, modifiers: []).disabled(Step(rawValue: step.rawValue + way) == nil)
    }

    private var dots: some View {
        HStack(spacing: 6) {
            ForEach(Step.allCases, id: \.self) { s in Circle().fill(s == step ? Color(nsColor: Ink.cyan) : .primary.opacity(0.18)).frame(width: 6, height: 6) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(step.rawValue + 1) of \(Step.allCases.count)")
    }

    @ViewBuilder private var buttons: some View {
        switch step {
        case .screen:
            if permission.isGranted { main("Continue", goOn) } else if permission.needsRestart { main("Restart Pluck") { Permission.restart() } } else { main("Allow Screen Recording…") { Permission.ask() } }
        case .exact:
            if canShare { main("Continue", goOn) } else {
                Button("Not Now") { preferences.usesExactText = false; goOn() }.glassButtons().hint("Go on without it. You can turn it on later in Settings, Text.")
                main("Allow Accessibility…") { preferences.usesExactText = true; SharedWords.request() }
            }
        case .first:
            if hasCaptured { main("Continue", goOn) }
            else if permission.isGranted { main("Capture Text") { CaptureController.shared.begin() } }
            else { main("Go to the First Step") { go(to: .screen) } }
        case .keys: main("Continue", goOn)
        case .places: main("Done", close)
        }
    }
    private func main(_ title: String, _ action: @escaping () -> Void) -> some View { Button(title, action: action).keyboardShortcut(.defaultAction).glassMain() }

    // MARK: Pictures

    @ViewBuilder private var picture: some View {
        switch step {
        case .screen: Specimen(isRead: false)
        case .exact: ExactPicture(isOn: canShare)
        case .first: Specimen(isRead: hasCaptured)
        case .keys: KeysPicture(joins: preferences.keepLineBreaks)
        case .places: PlacesPicture()
        }
    }
}

/// One step back or on, beside the dots.
private struct TurnButton: View {
    var icon: String, name: String, act: () -> Void
    @State private var isOver = false
    @Environment(\.isEnabled) private var isEnabled
    var body: some View {
        Button(action: act) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary.opacity(isEnabled ? 0.72 : 0.22))
                .frame(width: 24, height: 24)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isOver && isEnabled ? HeaderLook.over : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isOver = $0 }.hoverFade(isOver).hint(name, isSpoken: false).accessibilityLabel(name)
    }
}

/// Leaves the welcome for good. Quiet, since most people are better off with its minute.
private struct SkipButton: View {
    var act: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: act) {
            Text("Skip Welcome").font(.system(size: 11, weight: .medium)).foregroundStyle(isOver ? Color.primary : Ink.detail)
                .padding(.horizontal, 8).frame(height: 22)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(isOver ? HeaderLook.over : .clear))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { isOver = $0 }.hoverFade(isOver).hint("Close it for good. You find it again under About.", .bottom)
    }
}

/// A paste-up sheet with a faint ruling: white, and dark in dark mode.
struct RuledSheet<Content: View>: View {
    /// As the screen is while something on it is selected.
    var isDimmed = false
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Color(nsColor: Ink.paper)
            PaperRules()
            Color.black.opacity(isDimmed ? Double(InkView.dimness) : 0).animation(.easeOut(duration: 0.24), value: isDimmed)
            content.padding(.top, 14)  // Room for the title bar.
        }
        .clipped()
        .overlay(alignment: .bottom) { Rectangle().fill(.separator).frame(height: 0.5) }
    }
}

/// The pale rules of the sheet, faint enough that the type stays the only thing to read.
struct PaperRules: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { context, size in
            var grid = Path()
            for x in stride(from: 10, to: size.width, by: 20) { grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: size.height)) }
            for y in stride(from: 15, to: size.height, by: 20) { grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y)) }
            context.stroke(grid, with: .color(Color(nsColor: Ink.pencil).opacity(scheme == .dark ? 0.045 : 0.22)), lineWidth: 1)
        }
    }
}

/// A line of type between crop marks: something real to capture.
private struct Specimen: View {
    var isRead: Bool
    var body: some View {
        ZStack {
            words.padding(.horizontal, 26).padding(.vertical, 14)
                .background(Color(nsColor: Ink.paper))
                .overlay { CropMarks(.large).foregroundStyle(Color(nsColor: Ink.cyan)) }
                .opacity(isRead ? 0 : 1)
            // As it was on the screen a moment ago.
            Selected(room: CGSize(width: 26, height: 14)) { words }.opacity(isRead ? 1 : 0)
        }
            .animation(.easeOut(duration: 0.2), value: isRead)
    }
    private var words: some View {
        Text("If you can see it,\nyou can copy it.").font(.system(size: 30, weight: .medium, design: .serif)).tracking(-0.4).multilineTextAlignment(.center)
    }
}

/// A slip of paper with what ends up on the clipboard.
private struct Slip<Content: View>: View {
    var isLit = false
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let isDark = scheme == .dark
        content.font(.system(size: 13)).lineSpacing(3)
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 2).fill(isDark ? .white.opacity(0.13) : .white).shadow(color: .black.opacity(isDark ? 0 : 0.22), radius: 2, y: 1))
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(isLit ? Color(nsColor: Ink.cyan) : isDark ? .white.opacity(0.12) : .black.opacity(0.12), lineWidth: isLit ? 1 : 0.5))
    }
}

/// The same small print, read from the picture alone and with the app's own text.
private struct ExactPicture: View {
    var isOn: Bool
    var body: some View {
        VStack(spacing: 20) {
            Selected(room: CGSize(width: 14, height: 7)) { Text("Key: 5O8B-l1I7").font(.system(size: 15)) }
            HStack(alignment: .top, spacing: 26) {
                result("From the picture alone", "508B-1117", wrong: [1, 5, 7], ink: Ink.red, isLit: false)
                result("With exact text", "5O8B-l1I7", wrong: [1, 5, 7], ink: Ink.green, isLit: isOn)
            }
        }
    }
    private func result(_ title: String, _ key: String, wrong: Set<Int>, ink: NSColor, isLit: Bool) -> some View {
        VStack(spacing: 7) {
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.detail)
            Slip(isLit: isLit) {
                Array(key).enumerated().reduce(Text("Key: ").font(.system(size: 13))) { all, c in
                    all + (wrong.contains(c.offset) ? Text(String(c.element)).foregroundColor(Color(nsColor: Ink.words(ink))).bold() : Text(String(c.element)))
                }
                // Letters that look alike elsewhere differ here.
                .font(.system(size: 13, design: .monospaced))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The whole way for each key: what was there, what is selected while it is held, and what can be pasted then.
private struct KeysPicture: View {
    var joins: Bool
    private static let columns: [CGFloat] = [118, 142, 118], gap: CGFloat = 26

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            line { word("You copied before") } _: { word("Now you select") } _: { word("On your clipboard") }
            line(isOn: true) { Slip { Text("Milk and eggs") } } _: { held("⇧", "Bread") } _: { Slip(isLit: true) { Text("Milk and eggs\n") + Text("Bread").foregroundColor(Color(nsColor: Ink.link)) } }
            // What was copied before plays no part here, and goes, as always.
            line(isOn: true, adds: false) { Color.clear } _: { held("⌥", "Open\ndaily") } _: { Slip(isLit: true) { Text(joins ? "Open daily" : "Open\ndaily") } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("You copied Milk and eggs. Holding Shift you select Bread, and both are on your clipboard. Holding Option you select two lines, and they are copied \(joins ? "as one" : "as they are").")
    }

    private func line(isOn: Bool = false, adds: Bool = true, @ViewBuilder _ a: () -> some View, @ViewBuilder _ b: () -> some View, @ViewBuilder _ c: () -> some View) -> some View {
        HStack(spacing: 0) {
            a().frame(width: Self.columns[0])
            mark("plus", isOn: isOn && adds)
            b().frame(width: Self.columns[1])
            mark("arrow.right", isOn: isOn)
            c().frame(width: Self.columns[2])
        }
        .frame(height: isOn ? 62 : nil)
    }
    private func mark(_ name: String, isOn: Bool) -> some View {
        Image(systemName: name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.primary.opacity(isOn ? 0.52 : 0)).frame(width: Self.gap)
    }
    private func word(_ s: String) -> some View { Text(s).font(.system(size: 11, weight: .medium)).foregroundStyle(Ink.detail).lineLimit(1).fixedSize() }
    /// The key, and beside it what lies on the screen, selected.
    private func held(_ key: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            KeyCap(key)
            Selected(room: CGSize(width: 8, height: 5)) { Text(text).font(.system(size: 13)).lineSpacing(2) }
        }
    }
}

/// The end of the menu bar, with Pluck between crop marks, and what its menu begins with.
private struct PlacesPicture: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let isDark = scheme == .dark
        VStack(alignment: .trailing, spacing: 9) {
            HStack(spacing: 15) {
                Image(nsImage: Ink.menuIcon).renderingMode(.template).padding(3).overlay { CropMarks(.large).foregroundStyle(Color(nsColor: Ink.cyan)) }.padding(.trailing, 5)
                Image(systemName: "wifi")
                Image(systemName: "switch.2")
                Text("Sun 9:41 AM")
            }
            .font(.system(size: 13)).padding(.horizontal, 16).frame(width: 330, height: 34, alignment: .trailing)
            .background(RoundedRectangle(cornerRadius: 3).fill(Color(white: isDark ? 0.20 : 0.93)))
            VStack(alignment: .leading, spacing: 0) {
                row(Icon.text.image(.condensed, Ink.cyan, marks: .small), "Capture Text", isBig: true)
                Divider().padding(.horizontal, 10)
                row(Icon.picture.image(.regular, Ink.yellow, canvas: NSSize(width: 26, height: 18)), "OCR an Image")
                row(Icon.history.image(.regular, Ink.violet, canvas: NSSize(width: 26, height: 18)), "History")
            }
            .padding(.vertical, 5).frame(width: 196)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(isDark ? Color(white: 0.20) : .white).shadow(color: .black.opacity(0.24), radius: 5, y: 2))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(isDark ? .white.opacity(0.16) : .black.opacity(0.12), lineWidth: 0.5))
            .padding(.trailing, 62)
        }
        .accessibilityHidden(true)
    }
    /// With the very pictures of the menu.
    private func row(_ icon: NSImage, _ title: String, isBig: Bool = false) -> some View {
        HStack(spacing: 7) { Image(nsImage: icon).frame(width: 26); Text(title).font(.system(size: 13, weight: isBig ? .semibold : .regular)) }
            .padding(.horizontal, 9).frame(height: isBig ? 34 : 25)
    }
}
