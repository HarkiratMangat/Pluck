import SwiftUI

/// Everything about versions in one place: how things stand and what to do about it on top, the way back at the foot, and between
/// them all that has changed, the only part that scrolls.
struct UpdatesPane: View {
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var preferences = Preferences.shared
    @State private var isGoingBack = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 0) {
            top
            changes
            Card { back }
        }
        .labeledContentStyle(RowStyle()).toggleStyle(RowSwitch()).glassButtons()
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
        .confirmationDialog("Go back to Pluck \(updater.previous?.version ?? "")?", isPresented: $isGoingBack) {
            if let old = updater.previous { Button("Go Back") { updater.install(old) } }
        } message: {
            Text(updater.isRiskyToGoBack ? "This version fixed a security problem, and going back brings it back. Your settings and history stay." : "For when an update broke something. Your settings and history stay, and you can update again at any time.")
        }
    }

    private var line: Color { (scheme == .dark ? Color.white : .black).opacity(contrast == .increased ? 0.36 : 0.12) }
    /// Nothing can be asked or downloaded. What has arrived is still put in place.
    private var isOff: Bool { if case .installing = updater.state { false } else { preferences.blocksInternet } }

    // MARK: On top

    private var top: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(title).font(.system(size: 14, weight: .semibold)).accessibilityLabel(String(title.characters))
                        if case .downloading(let r, let part) = updater.state {
                            ProgressView(value: part).controlSize(.small).frame(height: 5).accessibilityLabel("Downloading the update")
                            Text("\(Self.amount(Double(r.size) * part)) of \(Self.amount(Double(r.size))) MB").font(.system(size: 11).monospacedDigit()).foregroundStyle(Ink.detail)
                        } else { Text(detail).font(.system(size: 11)).foregroundStyle(Ink.detail).lineLimit(3).fixedSize(horizontal: false, vertical: true) }
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 9) { buttons }.fixedSize()
                }
                .padding(.horizontal, 12).frame(height: 60)
                // The row is a piece of the ruled sheet. The rules stay out from under the words.
                .background {
                    ZStack {
                        Color(nsColor: Ink.paper)
                        PaperRules().mask { LinearGradient(stops: [.init(color: .clear, location: 0.41), .init(color: .black, location: 0.71)], startPoint: .leading, endPoint: .trailing) }
                    }
                }
                line.frame(height: 1)
                Toggle(isOn: $preferences.checksWeekly) { Labelled("Check once a week", preferences.checksWeekly ? Updater.nextCheck() : "Pluck tells you when a new version is out.") }
                    .disabled(preferences.blocksInternet)
                    .accessibilityHint(preferences.blocksInternet ? ReaderDownload.whyNot : "")
                    // Only over the switch: a hint of the whole row stood in the middle of the tab, on the words above. The row says the rest itself.
                    .overlay(alignment: .trailing) { Color.clear.frame(width: 38, height: 22).hint(Hint(text: preferences.blocksInternet ? ReaderDownload.whyNot : "", edge: .leading), isSpoken: false).allowsHitTesting(false) }
                    .padding(.horizontal, 12).frame(height: 48)
            }
            .background(.white.opacity(scheme == .dark ? 0.05 : 0.5))
        }
        .clipShape(shape).overlay(shape.strokeBorder(line, lineWidth: 0.5).allowsHitTesting(false))
    }

    private static func amount(_ bytes: Double) -> String { String(format: "%.1f", bytes / 1_000_000) }

    /// The number is in teal, except of a version that was skipped.
    private var title: AttributedString {
        let mine = Updater.version
        if isOff { return Self.title("You have Pluck ", mine) }
        return switch updater.state {
        case .idle: if let new = updater.waiting { Self.title("Pluck ", new, " is ready") } else { Self.title("You have Pluck ", mine) }
        case .checking: Self.title("Asking GitHub…")
        case .current: Self.title("Pluck ", mine, " is up to date")
        case .available(let r): updater.isSkipped ? Self.title("You skipped \(r.version)") : Self.title("Pluck ", r.version, " is ready")
        case .downloading(let r, _): Self.title("Downloading ", r.version)
        case .installing(let r): Self.title("Installing ", r.version)
        case .failed: Self.title("That didn’t work")
        }
    }
    private static func title(_ words: String, _ version: String = "", _ rest: String = "") -> AttributedString {
        var number = AttributedString(version)
        number.foregroundColor = Color(nsColor: Ink.words(Ink.teal))
        return AttributedString(words) + number + AttributedString(rest)
    }
    private var detail: String {
        if isOff { return "Pluck is off the grid." }
        return switch updater.state {
        case .idle: updater.waiting == nil ? Updater.lastCheck() : "Check again to see what’s new."
        case .checking: "Nothing about you is sent."
        case .current: Updater.lastCheck()
        case .available(let r): updater.isSkipped ? "Pluck stays quiet until the next one." : "Current: v\(Updater.version) · Update: \(Self.amount(Double(r.size))) MB · Pluck restarts by itself"
        case .downloading: ""
        case .installing: "Pluck restarts in a moment."
        case .failed(let why): why
        }
    }

    @ViewBuilder private var buttons: some View {
        switch updater.state {
        case _ where isOff: Button("Check") {}.disabled(true).hint(ReaderDownload.whyNot)
        case .idle where updater.waiting != nil: check.glassMain()
        case .idle, .current: check
        case .checking: ProgressView().controlSize(.small).frame(width: 40)
        case .available(let r):
            if !updater.isSkipped { Button("Skip") { updater.skip() }.accessibilityLabel("Skip This Version").hint("Pluck won’t bring this version up again. You can still get it here.") }
            Button("Update") { updater.install(r) }.glassMain().hint("Download it, check that it’s genuine, and restart Pluck.")
        case .downloading: Button("Cancel") { updater.cancel() }.hint("Stop the download. Nothing is changed.")
        case .installing: EmptyView()
        case .failed:
            Button("Download Page") { NSWorkspace.shared.open(Updater.home.appendingPathComponent("releases")) }.hint("Get it yourself, in your browser.")
            Button("Try Again") { updater.retry() }.glassMain()
        }
    }
    private var check: some View { Button("Check") { updater.check() }.accessibilityLabel("Check for Updates").hint("Ask GitHub for the newest version. Nothing about you is sent.") }

    // MARK: What has changed

    /// What GitHub says about newer versions, and what came with this one and before.
    private var editions: [Edition] {
        let news = updater.news.map { Edition(version: $0.version, changes: Change.sorted($0.notes.map(Change.init)), day: $0.day) }.filter { !$0.changes.isEmpty }
        return news.isEmpty ? Edition.own : news + Edition.own.filter { $0.version.first?.isNumber == true && !Updater.isNewer($0.version, than: Updater.version) }
    }

    private var changes: some View {
        let all = editions
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(all) { edition in
                    if edition.id != all.first?.id { line.frame(height: 1) }
                    VStack(alignment: .leading, spacing: 17) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(edition.version).font(.system(size: 22, weight: .medium, design: .serif))
                                .foregroundStyle(edition.version == Updater.version ? .primary : Updater.isNewer(edition.version, than: Updater.version) ? Color(nsColor: Ink.words(Ink.teal)) : Ink.detail)
                                .accessibilityLabel("Version \(edition.version)").accessibilityAddTraits(.isHeader)
                            if let date = edition.date { Text(date).font(.system(size: 11)).foregroundStyle(Ink.detail) }
                        }
                        VStack(alignment: .leading, spacing: 13) {
                            ForEach(Change.grouped(edition.changes), id: \.kind) { KindOfChange(kind: $0.kind, changes: $0.changes) }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 20)
                }
            }
            .padding(.top, 2).padding(.bottom, 14).padding(.trailing, 12)
        }
        .frame(maxHeight: .infinity)
        .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14); Color.black; LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 28) } }
    }

    // MARK: At the foot

    /// Known without going online: the version before this one in the changelog, unless it never came out.
    private var before: String? { updater.previous?.version ?? Edition.own.first { Updater.isNewer(Updater.version, than: $0.version) && $0.isReleased }?.version }

    @ViewBuilder private var back: some View {
        let from = Updater.wentBackFrom
        LabeledContent {
            Button("Go Back…") { Task { if updater.previous == nil { await updater.lookUp() }; isGoingBack = updater.previous != nil } }
                .disabled(isOff || from != nil || before == nil || updater.isBusy)
                .hint(isOff ? ReaderDownload.whyNot : "Install the version before this one. Pluck asks you first.")
        } label: {
            if let from { Labelled("You went back from \(from)", "One version is as far as it goes. You can update again at any time.") }
            else if let before { Labelled("Go back to \(before)", "For when an update broke something. Your settings and history stay.") }
            else { Labelled("Go back a version", "This is the first one.") }
        }
        .frame(minHeight: 44)
    }
}

/// What kind of change it is, said once, and beside it the lines of that kind.
private struct KindOfChange: View {
    var kind: Change.Kind?, changes: [Change]
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if let kind {
                    IconView(kind.icon, .condensed).foregroundStyle(Color(nsColor: kind.ink)).frame(width: 10, height: 12).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    Text(kind.rawValue).font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.words(kind.ink))).lineLimit(1).fixedSize()
                } else { Text(" ").font(.system(size: 11)) }
            }
            .frame(width: 76, alignment: .leading).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                ForEach(Array(changes.enumerated()), id: \.offset) { _, change in
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Circle().fill(Ink.detail.opacity(0.6)).frame(width: 4, height: 4).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4.5 }
                        Text(change.styled).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel([kind?.rawValue, String(change.styled.characters)].compactMap { $0 }.joined(separator: ": "))
                }
            }
        }
    }
}
