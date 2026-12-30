import SwiftUI

/// The news of a new version: what it brings, and what to do about it. It opens only when there is one, whoever found it, and
/// stays until the new version is in. Checking, and going back, are on the About page.
struct UpdateWindow: View {
    var close: () -> Void
    @ObservedObject private var updater = Updater.shared
    /// How it really is, whatever the buttons below are told.
    @Environment(\.controlActiveState) private var isAway
    /// Kept, since a download that is stopped is still news.
    @State private var release: Updater.Release?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            RuledSheet {
                Text(release?.version ?? "").font(.system(size: 46, weight: .medium, design: .serif)).tracking(-0.6)
                    .padding(.horizontal, 24).padding(.vertical, 8)
                    .background(Color(nsColor: Ink.paper)).overlay { CropMarks(.large).foregroundStyle(Color(nsColor: Ink.cyan)) }
            }
            .frame(height: 148)
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("A new Pluck is ready").font(.system(size: 20, weight: .semibold))
                    Text("You have \(Updater.version). It’s \(size), and Pluck reopens by itself.").foregroundStyle(Ink.detail)
                }
                notes
                foot.frame(height: 28)
            }
            .padding(28)
        }
        .frame(width: 500)
        .background { Glass(ink: Color(nsColor: Ink.cyan), from: UnitPoint(x: 0, y: 0.35), reach: 330, isWindow: true) }
        // Found by itself, it is behind the app in use as far as macOS is concerned. Its buttons work, so they don't look as if they were off.
        .environment(\.controlActiveState, .key)
        .onAppear { release = updater.news.first }
        .onChange(of: updater.news) { _, now in if let first = now.first { release = first } }
    }

    private var size: String { ByteCountFormatter.string(fromByteCount: Int64(release?.size ?? 0), countStyle: .file) }

    /// Every version since this one, newest first. A long list scrolls.
    private var notes: some View {
        ViewThatFits(in: .vertical) {
            list
            ScrollView { list.padding(.trailing, 10) }.frame(height: 280)
        }
        .frame(maxHeight: 280)
        .fixedSize(horizontal: false, vertical: true)
    }
    private var list: some View {
        VStack(alignment: .leading, spacing: 14) {
            ForEach(updater.news.filter { !$0.notes.isEmpty }, id: \.version) { r in
                VStack(alignment: .leading, spacing: 7) {
                    Text("New in \(r.version)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.heading)).accessibilityAddTraits(.isHeader)
                    ForEach(Array(r.notes.enumerated()), id: \.offset) { _, line in
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Circle().fill(Color(nsColor: Ink.cyan)).frame(width: 4, height: 4).offset(y: -3)
                            Text(Self.styled(line)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    /// Bold and code as they are written on GitHub. A link in it would lead who knows where, so it is only words.
    static func styled(_ line: String) -> AttributedString {
        var s = (try? AttributedString(markdown: line, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(line)
        s.link = nil
        return s
    }

    @ViewBuilder private var foot: some View {
        HStack(spacing: 10) {
            switch updater.state {
            case .downloading(_, let part):
                ProgressView(value: part).accessibilityLabel("Downloading the update")
                Button("Cancel") { updater.cancel() }.hint("Stop the download. Nothing is changed.")
            case .installing:
                Text("Installing. Pluck reopens in a moment.").foregroundStyle(Ink.detail)
                Spacer()
            case .failed(let why):
                Text(why).font(.system(size: 11)).foregroundStyle(Ink.detail).lineLimit(2)
                Spacer()
                Button("Download Page") { NSWorkspace.shared.open(Updater.home.appendingPathComponent("releases")) }.hint("Get it yourself, in your browser.")
                Button("Try Again") { if let release { updater.retry(release) } }.keyboardShortcut(.defaultAction).glassMain()
            default:
                Button("Skip This Version") { updater.skip(); close() }.hint("Pluck won’t bring this one up by itself again. You can still get it on the About page.")
                Spacer()
                Button("Later") { close() }.keyboardShortcut(.cancelAction).hint("Close this. The update stays on the About page.")
                Group {
                    // macOS takes the colour from the main button of a window that is not in front, and it would look as if it were off.
                    if isAway == .inactive { Button("Update") { if let release { updater.retry(release) } }.buttonStyle(StillBlue()) }
                    else { Button("Update") { if let release { updater.retry(release) } }.keyboardShortcut(.defaultAction).glassMain() }
                }
                .hint("Download it, check that it’s genuine, and reopen Pluck.")
            }
        }
        .glassButtons()
    }
}

private struct StillBlue: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.white).padding(.horizontal, 12).frame(height: 24)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.accentColor.opacity(configuration.isPressed ? 0.8 : 1)))
    }
}

/// The card on the About page: how things stand, and the next step. Always the same size, so that nothing moves.
struct UpdateRow: View {
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var preferences = Preferences.shared
    @State private var isGoingBack = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous), isDark = scheme == .dark, more = contrast == .increased ? 3.0 : 1
        VStack(spacing: 0) {
            HStack(spacing: 11) {
                sign.frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if case .downloading(_, let part) = updater.state { ProgressView(value: part).frame(height: 14).accessibilityLabel("Downloading the update") } else {
                        HStack(spacing: 5) { Text(detail).font(.system(size: 11)).foregroundStyle(Ink.detail); link }
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                act.glassButtons()
            }
            .padding(.leading, 12).padding(.trailing, 10).frame(height: 52)
            Rectangle().fill(isDark ? .white.opacity(0.10 * more) : .black.opacity(0.10 * more)).frame(height: 0.5).padding(.leading, 12)
            Toggle(isOn: $preferences.checksWeekly) { Text("Check once a week").frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch).controlSize(.mini).disabled(preferences.blocksInternet)
                .hint(preferences.blocksInternet ? "Pluck is off the grid, so this can’t be used. Allow connections below." : "Pluck asks GitHub once a week, and tells you when there’s a new version. Nothing about you is sent.")
                .padding(.horizontal, 12).frame(height: 36)
        }
        .frame(width: 350)
        .background(shape.fill(.white.opacity(isDark ? 0.05 : 0.5)))
        .overlay(shape.strokeBorder(isDark ? .white.opacity(0.12 * more) : .black.opacity(0.12 * more), lineWidth: 0.5).allowsHitTesting(false))
        .confirmationDialog("Go back to Pluck \(updater.previous?.version ?? "")?", isPresented: $isGoingBack) {
            if let old = updater.previous { Button("Go Back") { updater.install(old) } }
        } message: {
            Text(updater.isRiskyToGoBack ? "This version fixed a security problem, and going back brings it back. Your settings and history stay." : "For when the update broke something. Your settings and history stay, and you can update again at any time.")
        }
    }

    private var isOff: Bool { if case .installing = updater.state { false } else { preferences.blocksInternet } }

    @ViewBuilder private var sign: some View {
        switch updater.state {
        case .current where !isOff: IconView(.done).foregroundStyle(Color(nsColor: Ink.green))
        case .failed where !isOff: IconView(.failure).foregroundStyle(Color(nsColor: Ink.yellow))
        case .available where !isOff: IconView(.update).foregroundStyle(Color(nsColor: Ink.cyan))
        default: IconView(.update).foregroundStyle(Color(nsColor: Ink.grey))
        }
    }
    private var title: String {
        if isOff { return "Updates" }
        return switch updater.state {
        case .idle: "Updates"
        case .checking: "Asking GitHub…"
        case .current: "Pluck is up to date"
        case .available(let r): "Pluck \(r.version) is ready"
        case .downloading(let r, _): "Downloading \(r.version)"
        case .installing(let r): "Installing \(r.version)"
        case .failed: "That didn’t work"
        }
    }
    private var detail: String {
        if isOff { return "Pluck is off the grid." }
        return switch updater.state {
        case .idle: preferences.checksWeekly ? "Pluck looks once a week." : "Pluck looks only when you ask."
        case .checking: "Nothing about you is sent."
        case .current: "Checked just now."
        case .available(let r): "\(ByteCountFormatter.string(fromByteCount: Int64(r.size), countStyle: .file)), then it reopens."
        case .downloading: ""
        case .installing: "Pluck reopens in a moment."
        // The window has room for the rest.
        case .failed(let why): why.components(separatedBy: ". ").first.map { $0.hasSuffix(".") ? $0 : $0 + "." } ?? why
        }
    }
    @ViewBuilder private var link: some View {
        if case .current = updater.state, !isOff, let old = updater.previous {
            Button("Go back to \(old.version)…") { isGoingBack = true }.buttonStyle(.link).font(.system(size: 11)).hint("Install the version before this one. Your settings and history stay.")
        }
    }
    @ViewBuilder private var act: some View {
        switch updater.state {
        case _ where isOff: Button("Check") {}.disabled(true).hint("Pluck is off the grid, so this can’t be used. Allow connections below.")
        case .idle, .current: Button("Check") { updater.check() }.accessibilityLabel("Check for Updates").hint("Ask GitHub for the newest version. Nothing about you is sent.")
        case .checking: ProgressView().controlSize(.small).frame(width: 40)
        case .available: Button("Show") { Windows.shared.showUpdate() }.glassMain().hint("See what’s new, and update.")
        case .downloading: Button("Cancel") { updater.cancel() }.hint("Stop the download. Nothing is changed.")
        case .installing: EmptyView()
        case .failed: Button("Try Again") { updater.check() }.hint("Ask GitHub for the newest version. Nothing about you is sent.")
        }
    }
}
