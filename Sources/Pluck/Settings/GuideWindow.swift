import SwiftUI

@MainActor
final class GuidePlace: ObservableObject {
    @Published var topic = 0
    /// What is chosen in each of them, so that nobody loses a command by looking elsewhere.
    @Published var picks = Guide.topics.map(\.first)

    func choose(_ next: Int) {
        guard next != topic, Guide.topics.indices.contains(next) else { return }
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : SettingsPlace.settle) { topic = next }
    }
    func pick(_ id: String, _ list: GuideList) {
        var p = picks[topic]
        switch list {
        case .what: p.what = id
        case .to: p.to = id
        case .more: if p.more.remove(id) == nil { for r in Guide.rivals where r.contains(id) { p.more.subtract(r) }; p.more.insert(id) }
        }
        picks[topic] = Guide.topics[topic].tidied(p)
    }
}
enum GuideList { case what, to, more }

/// On the left what Pluck can do, on the right one command: as it is typed, its picture, what Terminal answers, and below everything that
/// can be chosen for it. The command and the answer have their room whatever they say, so nothing below ever moves.
struct GuideView: View {
    /// What a row has for its words and its command together, in the smallest window.
    static let room = (smallest.width - 168 - 2 * 20 - 14) / 2 - WayRow.taken
    @ObservedObject var place: GuidePlace
    @Environment(\.colorScheme) private var scheme
    @FocusState private var hasKeys: Bool
    static let usual = NSSize(width: 920, height: 661), smallest = NSSize(width: 890, height: 460)
    private static let arrival = AnyTransition.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.16)), removal: .identity)

    var body: some View {
        let topic = Guide.topics[place.topic]
        HStack(spacing: 0) {
            sidebar.frame(width: 168)
            VStack(alignment: .leading, spacing: 0) {
                Text(topic.title).font(.system(size: 19, weight: .semibold)).padding(.leading, 22).frame(height: SettingsView.bar).accessibilityAddTraits(.isHeader).id(topic.id).transition(Self.arrival)
                ZStack { page(topic, place.picks[place.topic]).id(topic.id).transition(Self.arrival) }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8); Color.black } }
            }
            .background { Rectangle().fill(scheme == .dark ? .black.opacity(0.18) : .white.opacity(0.32)) }
            .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.10)).frame(width: 1) }
        }
        .frame(minWidth: Self.smallest.width, maxWidth: .infinity, minHeight: Self.smallest.height, maxHeight: .infinity)
        .background { Glass(ink: Color(nsColor: topic.ink), from: .topLeading, reach: 330, isWindow: true) }
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(spacing: 6) {
            ForEach(Array(Guide.topics.enumerated()), id: \.element.id) { i, topic in
                Button { place.choose(i) } label: { Text(topic.title) }
                    .buttonStyle(SidebarRow(title: topic.title, icon: topic.icon, ink: Color(nsColor: topic.ink), isChosen: i == place.topic, hasNews: false, isSmall: false, hasKeys: hasKeys) { place.choose(i) })
                    .keyboardShortcut(KeyEquivalent(Character("\(i + 1)")), modifiers: .command)
                    .hint("⌘\(i + 1)", .trailing, isSpoken: false).accessibilityLabel(topic.title).accessibilityAddTraits(i == place.topic ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.top, 54)
        .focusable().focused($hasKeys).focusEffectDisabled()
        .onMoveCommand { if $0 == .up { place.choose(place.topic - 1) } else if $0 == .down { place.choose(place.topic + 1) } }
        .accessibilityElement(children: .contain).accessibilityLabel("Guide")
        .onAppear { DispatchQueue.main.async { hasKeys = true } }
    }

    private func page(_ topic: Guide.Topic, _ picks: Guide.Picks) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(topic.lead).font(.system(size: 13)).foregroundStyle(Ink.detail).padding(.leading, 2)
                    Shown(topic: topic, picks: picks)
                }
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) { list(topic.asks, topic.what, .what, picks); if !topic.to.isEmpty { list("Options", topic.more, .more, picks) } }
                    VStack(alignment: .leading, spacing: 14) {
                        if topic.to.isEmpty { list("Options", topic.more, .more, picks) } else {
                            list("Where the text goes", topic.to, .to, picks)
                            list("If something is there already", topic.had, .more, picks)
                            Text("There are more for the text itself, such as --no-emoji.\npluck help read shows them all.").font(.system(size: 11)).foregroundStyle(Ink.detail).padding(.horizontal, 12).padding(.top, -6)
                        }
                    }
                }
            }
            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 20).frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private func list(_ title: String, _ ways: [Guide.Way], _ kind: GuideList, _ picks: Guide.Picks) -> some View {
        if ways.isEmpty { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) } else {
            Card(title, isBare: true) {
                ForEach(ways) { way in
                    let missing = way.missing(picks), isOn = kind == .what ? picks.what == way.id : kind == .to ? picks.to == way.id : picks.has(way.id)
                    Button { place.pick(way.id, kind) } label: { Text(way.says) }
                        .buttonStyle(WayRow(way: way, isOne: kind != .more, isOn: isOn)).disabled(missing != nil)
                        .hint(missing ?? "", .top)
                        .accessibilityLabel(way.says).accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(title)
        }
    }
}

/// The picture, the command and the answer. As high as it is, whatever they say.
private struct Shown: View {
    var topic: Guide.Topic, picks: Guide.Picks
    @Environment(\.colorScheme) private var scheme
    private static func kept(_ command: String) -> String {
        command.replacingOccurrences(of: "(-o|--pages|--language) ", with: "$1\u{A0}", options: .regularExpression).replacingOccurrences(of: "-", with: "-\u{2060}")
    }
    var body: some View {
        let command = topic.command(picks), sheet = RoundedRectangle(cornerRadius: 10, style: .continuous), edge: Color = scheme == .dark ? .white.opacity(0.12) : .black.opacity(0.12)
        HStack(spacing: 12) {
            GuidePicture(parts: topic.art(picks)).frame(width: 196).frame(maxHeight: .infinity)
                .background { ZStack { Color(nsColor: Ink.paper); PaperRules() } }.clipShape(sheet).overlay(sheet.strokeBorder(edge, lineWidth: 0.5))
            VStack(spacing: 8) {
                HStack(alignment: .top, spacing: 4) {
                    // It may break between two options, but not inside one. That takes characters nobody wants to paste, so it can't be selected: the icon copies it.
                    Text(InTerminal.inked(Self.kept(command))).font(.system(size: 13, design: .monospaced)).lineSpacing(2).lineLimit(2).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 10).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading).recessed(7)
                    CopyIcon(text: command.filter { $0 != "[" && $0 != "]" }, name: "the command").padding(.top, 3.5)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Terminal answers").foregroundStyle(.white.opacity(0.66))
                    // It has only the room that is left, and ends with … if that isn't enough.
                    Text(topic.answer(picks)).foregroundStyle(.white.opacity(0.94)).textSelection(.enabled).lineLimit(Guide.lines)
                }
                .font(.system(size: 11, design: .monospaced)).lineSpacing(1.5)
                .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(nsColor: Ink.terminal)).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: 140)
    }
}

/// A round mark where one is chosen and a square one where any number is, then what it does, and at the end what it types.
struct WayRow: ButtonStyle {
    /// By the mark, and the room round it all.
    static let taken: CGFloat = 11 + 14 + 8 + 8 + 8 + 12
    var way: Guide.Way, isOne: Bool, isOn: Bool
    @State private var isOver = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        let isDark = scheme == .dark, strength = !isEnabled ? 0 : configuration.isPressed ? (isDark ? 0.10 : 0.08) : isOver ? (isDark ? 0.04 : 0.03) : 0
        HStack(spacing: 8) {
            mark
            configuration.label.font(.system(size: 12))
            Spacer(minLength: 8)
            Text(InTerminal.inked(way.typed)).font(.system(size: 11, design: .monospaced)).opacity(isOn ? 1 : 0.85)
        }
        .lineLimit(1).opacity(isEnabled ? 1 : 0.4)
        .padding(.leading, 11).padding(.trailing, 12).frame(height: 25)
        .background((isDark ? Color.white : .black).opacity(strength)).background(Color(nsColor: Ink.lime).opacity(isOn ? 0.13 : 0))
        .contentShape(Rectangle()).onHover { isOver = $0 }.hoverFade(isOver)
    }
    @ViewBuilder private var mark: some View {
        let shape = isOne ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 4, style: .continuous)), isDark = scheme == .dark
        ZStack {
            shape.fill(isOn ? Color.accentColor : .white.opacity(isDark ? 0.08 : 0.9))
            if !isOn { shape.stroke(.primary.opacity(0.35), lineWidth: 1).padding(0.5) } else if isOne { Circle().fill(.white).frame(width: 5, height: 5) } else {
                Path { $0.move(to: CGPoint(x: 3.8, y: 7.3)); $0.addLine(to: CGPoint(x: 6.1, y: 9.7)); $0.addLine(to: CGPoint(x: 10.3, y: 4.3)) }.stroke(.white, style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: 14, height: 14)
    }
}
