import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class GuidePlace: ObservableObject {
    @Published private(set) var topic = 0
    /// What is chosen in each of them, and the command as it stands there, so that nobody loses one by looking elsewhere.
    @Published private(set) var picks: [Guide.Picks]
    @Published private(set) var text: [String]
    /// Why what was typed isn't a command.
    @Published private(set) var problem: [String?]
    @Published private(set) var values: [NSRange] = []
    @Published private(set) var wish: (count: Int, range: NSRange)?

    init() {
        picks = Guide.topics.map(\.first)
        text = Guide.topics.map { $0.command($0.first) }
        problem = Guide.topics.map { _ in nil }
        look()
    }

    func choose(_ next: Int) {
        guard next != topic, Guide.topics.indices.contains(next) else { return }
        withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : SettingsPlace.settle) { topic = next }
        look()
    }
    /// Clicked. What is to be filled in is selected, so that typing goes over it.
    func pick(_ id: String, _ mine: [String]? = nil) {
        let t = Guide.topics[topic], before = picks[topic]
        var p = mine != nil && (before.what == id || before.to == id || before.has(id)) ? before : t.picking(id, before)
        if let mine {
            let old = p.values[id] ?? [], new = mine.map { Guide.Value(raw: $0, word: $0.trimmingCharacters(in: CharacterSet(charactersIn: "'"))) }
            p.values[id] = Array((new + old.dropFirst(new.count)).prefix(t.ways.first { $0.id == id }?.examples.count ?? 1))
            if id == "language", ["Japanese", "Vietnamese"].contains(where: { $0.lowercased() == mine[0] }) { p.more.remove("fast") }
        }
        put(p)
        let isOn = p.what == id || p.to == id || p.has(id), places = reading(text[topic])?.values.filter { $0.way == id } ?? []
        // Of several files all, of a setting and its value only the value.
        if mine == nil, isOn, let last = places.last { wish = ((wish?.count ?? 0) + 1, t.ways.first { $0.id == id }?.examples.count == 1 ? NSUnionRange(places[0].range, last.range) : last.range) }
    }
    func type(_ s: String) {
        text[topic] = s
        do {
            let r = try Guide.read(s, now: (topic, picks[topic]))
            problem[topic] = nil
            if r.topic != topic {
                // What was typed is a command of another kind. It goes along, and here everything is as before.
                let old = topic
                text[old] = Guide.topics[old].command(picks[old]); text[r.topic] = s; problem[r.topic] = nil
                withAnimation(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? nil : SettingsPlace.settle) { topic = r.topic }
            }
            // What isn't typed any more is still remembered, for when its row is chosen again.
            var p = r.picks
            p.values.merge(picks[topic].values) { new, _ in new }
            picks[topic] = p
            values = r.values.map(\.range)
        } catch let c as Complaint { problem[topic] = c.text; values = [] } catch { problem[topic] = error.localizedDescription; values = [] }
    }
    /// Dropped here, or chosen.
    func take(_ files: [URL]) -> Bool {
        let kinds = files.compactMap { url -> (URL, String)? in
            guard let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentTypeKey]) else { return nil }
            if v.isDirectory == true { return (url, "folder") }
            return v.contentType.map { $0.conforms(to: .pdf) ? "doc" : $0.conforms(to: .image) ? "pic" : "" }.flatMap { $0.isEmpty ? nil : (url, $0) }
        }
        guard !kinds.isEmpty else { return false }
        guard kinds.allSatisfy({ Guide.isHarmless($0.0.path) }) else { choose(0); problem[0] = "this name has signs in it that Terminal would obey. Give the file another name first"; values = []; return true }
        let all = kinds.map(\.1), id = all.allSatisfy { $0 == "doc" } ? "doc" : all.allSatisfy { $0 == "folder" } ? (topic == 0 && picks[0].what == "watch" && kinds.count == 1 ? "watch" : "folder") : "pic"
        choose(0)
        var p = picks[0]
        if p.what != id { p = Guide.topics[0].picking(id, p) }
        p.values[id] = kinds.map { let path = Guide.typed($0.0.path); return Guide.Value(raw: path, word: $0.0.path) }
        put(p)
        return true
    }

    private func put(_ p: Guide.Picks) { picks[topic] = p; text[topic] = Guide.topics[topic].command(p); look() }
    private func reading(_ s: String) -> Guide.Reading? { try? Guide.read(s, now: (topic, picks[topic])) }
    private func look() {
        do { values = try Guide.read(text[topic], now: (topic, picks[topic])).values.map(\.range); problem[topic] = nil } catch { values = []; problem[topic] = (error as? Complaint)?.text }
    }
}

/// On the left what Pluck can do, on the right one command: as it is typed, its picture, what Terminal answers, and below everything that
/// can be chosen for it. The command and the answer have their room whatever they say, so nothing below ever moves.
struct GuideView: View {
    /// What a row has for its words and its command together, in the smallest window.
    static let room = (smallest.width - 168 - 2 * 20 - 14) / 2 - WayRow.taken
    @ObservedObject var place: GuidePlace
    @Environment(\.colorScheme) private var scheme
    @FocusState private var hasKeys: Bool
    @State private var isTarget = false
    static let usual = NSSize(width: 920, height: 661), smallest = NSSize(width: 890, height: 460)
    private static let arrival = AnyTransition.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.16)), removal: .identity)

    var body: some View {
        let topic = Guide.topics[place.topic]
        HStack(spacing: 0) {
            sidebar.frame(width: 168)
            VStack(alignment: .leading, spacing: 0) {
                Text(topic.title).font(.system(size: 19, weight: .semibold)).padding(.leading, 22).frame(height: SettingsView.bar).accessibilityAddTraits(.isHeader).id(topic.id).transition(Self.arrival)
                page(topic, place.picks[place.topic]).frame(maxWidth: .infinity, maxHeight: .infinity)
                    .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8); Color.black } }
            }
            .background { Rectangle().fill(scheme == .dark ? .black.opacity(0.18) : .white.opacity(0.32)) }
            .overlay(alignment: .leading) { Rectangle().fill(.primary.opacity(0.10)).frame(width: 1) }
        }
        .frame(minWidth: Self.smallest.width, maxWidth: .infinity, minHeight: Self.smallest.height, maxHeight: .infinity)
        .background { Glass(ink: Color(nsColor: topic.ink), from: .topLeading, reach: 330, isWindow: true) }
        .ignoresSafeArea()
        .onDrop(of: [.fileURL], isTargeted: $isTarget) { things in
            Task { @MainActor in
                var files: [URL] = []
                for thing in things { if let url = await withCheckedContinuation({ done in _ = thing.loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) } }) { files.append(url) } }
                if !place.take(files) { NSSound.beep() }
            }
            return true
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        (panel.canChooseDirectories, panel.allowsMultipleSelection, panel.allowedContentTypes, panel.prompt) = (true, true, [.image, .pdf, .folder], "Choose")
        panel.message = "Its name goes into the command. Nothing is read yet."
        let take = { (answer: NSApplication.ModalResponse) in if answer == .OK { _ = place.take(panel.urls) } }
        if let window = NSApp.keyWindow { panel.beginSheetModal(for: window, completionHandler: take) } else { take(panel.runModal()) }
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
                // The same one for every topic, so that whoever types a command of another kind can go on typing.
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        Text("\(topic.lead) Choose below, or type in the command.").font(.system(size: 13)).foregroundStyle(Ink.detail).lineLimit(1)
                        Spacer(minLength: 0)
                        if place.topic == 0 { Button("Choose File…", action: chooseFile).glassButtons().controlSize(.small).hint("Or drop one anywhere in this window.") }
                    }
                    .frame(height: 20).padding(.leading, 2)
                    Shown(place: place, topic: topic, picks: picks, isTarget: isTarget)
                }
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 14) { list(topic.asks, topic.what, picks, isOne: true); if !topic.to.isEmpty { list("Options", topic.more, picks) } }
                    VStack(alignment: .leading, spacing: 14) {
                        if topic.to.isEmpty { list("Options", topic.more, picks) } else {
                            list("Where the text goes", topic.to, picks, isOne: true)
                            list("If something is there already", topic.had, picks)
                            Text("You can type others in the command, such as --no-emoji.\npluck help read shows them all.").font(.system(size: 11)).foregroundStyle(Ink.detail).padding(.horizontal, 12).padding(.top, -6)
                        }
                    }
                }
                .id(topic.id).transition(Self.arrival)
            }
            .padding(.horizontal, 20).padding(.top, 2).padding(.bottom, 20).frame(maxWidth: 860, alignment: .leading).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private func list(_ title: String, _ ways: [Guide.Way], _ picks: Guide.Picks, isOne: Bool = false) -> some View {
        if ways.isEmpty { Color.clear.frame(maxWidth: .infinity, maxHeight: 0) } else {
            Card(title, isBare: true) {
                ForEach(ways) { way in
                    let missing = way.missing(picks), isOn = picks.what == way.id && isOne || picks.to == way.id && isOne || !isOne && picks.has(way.id)
                    Button { place.pick(way.id) } label: { Text(way.says) }
                        .buttonStyle(WayRow(way: way, picks: picks, isOne: isOne, isOn: isOn)).disabled(missing != nil && way.brings == nil)
                        .accessibilityLabel(way.says).accessibilityValue(way.parts(picks).map(\.text).joined()).accessibilityAddTraits(isOn ? .isSelected : [])
                        .overlay(alignment: .trailing) { if let menu = way.menu { WayMenu(name: way.says, groups: menu) { place.pick(way.id, $0) }.padding(.trailing, 5) } }
                        .hint(missing == nil ? "" : way.brings?.says ?? missing!, .top)
                }
            }
            .accessibilityElement(children: .contain).accessibilityLabel(title)
        }
    }
}

/// The picture, the command and the answer. As high as it is, whatever they say.
private struct Shown: View {
    @ObservedObject var place: GuidePlace
    var topic: Guide.Topic, picks: Guide.Picks
    /// A file is over the window.
    var isTarget: Bool
    @State private var hasKeys = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let sheet = RoundedRectangle(cornerRadius: 10, style: .continuous), well = RoundedRectangle(cornerRadius: 7, style: .continuous), edge: Color = scheme == .dark ? .white.opacity(0.12) : .black.opacity(0.12)
        let text = place.text[place.topic], problem = place.problem[place.topic], lime = Color(nsColor: Ink.lime)
        HStack(spacing: 12) {
            GuidePicture(parts: topic.art(picks)).frame(width: 196).frame(maxHeight: .infinity)
                .background { ZStack { Color(nsColor: Ink.paper); PaperRules() } }.clipShape(sheet).overlay(sheet.strokeBorder(edge, lineWidth: 0.5))
            VStack(spacing: 8) {
                HStack(alignment: .top, spacing: 4) {
                    CommandField(text: text, values: place.values, wish: place.wish, typed: { place.type($0) }, focused: { hasKeys = $0 })
                        .recessed(7).overlay(well.strokeBorder(lime, lineWidth: 1.5).opacity(hasKeys || isTarget ? 1 : 0)).clipShape(well)
                        .hint("Type over what is in color. Tab goes to the next.", .bottom)
                    CopyIcon(text: text, name: "the command").padding(.top, 4)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if let problem {
                        Text("This isn’t a command yet").foregroundStyle(Color(nsColor: Ink.yellow))
                        Text(problem.prefix(1).uppercased() + problem.dropFirst() + (problem.hasSuffix("?") ? "" : ".")).foregroundStyle(.white.opacity(0.94)).lineLimit(Guide.lines)
                    } else {
                        Text("Example of what Terminal answers").foregroundStyle(.white.opacity(0.66))
                        // It has only the room that is left, and ends with … if that isn't enough.
                        Text(picks.what.isEmpty ? "There is no example for this one." : topic.answer(picks)).foregroundStyle(.white.opacity(0.94)).textSelection(.enabled).lineLimit(Guide.lines)
                    }
                }
                .font(.system(size: 11, design: .monospaced)).lineSpacing(1.5)
                .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(Color(nsColor: Ink.terminal)).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                // As dark as the window of Terminal it stands for, whatever the rest looks like.
                .environment(\.colorScheme, .dark)
                .accessibilityElement(children: .combine)
            }
        }
        .frame(height: 140)
    }
}

/// What there is to choose from, behind the same chevron as everywhere.
private struct WayMenu: View {
    var name: String, groups: @MainActor () -> [Guide.MenuGroup], choose: ([String]) -> Void
    @State private var isOver = false
    var body: some View {
        Menu {
            let all = groups()
            ForEach(Array(all.enumerated()), id: \.offset) { _, group in
                if group.title.isEmpty || all.count == 1 { rows(group) } else { Menu(group.title) { rows(group) } }
            }
        } label: { ControlIcon(.opensList).foregroundStyle(isOver ? Color.primary : Ink.detail).frame(width: 20, height: 20).contentShape(Rectangle()) }
            .menuStyle(.button).buttonStyle(ToolStyle()).menuIndicator(.hidden).fixedSize().onHover { isOver = $0 }.hoverFade(isOver)
            .accessibilityLabel("\(name): choose from a list")
    }
    private func rows(_ group: Guide.MenuGroup) -> some View { ForEach(Array(group.rows.enumerated()), id: \.offset) { _, row in Button(row.title) { choose(row.values) } } }
}

/// A round mark where one is chosen and a square one where any number is, then what it does, and at the end what it types.
struct WayRow: ButtonStyle {
    /// By the mark, and the room round it all.
    static let taken: CGFloat = 11 + 14 + 8 + 8 + 8 + 12, chevron: CGFloat = 16
    var way: Guide.Way, picks: Guide.Picks, isOne: Bool, isOn: Bool
    @State private var isOver = false
    @Environment(\.colorScheme) private var scheme
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        let isDark = scheme == .dark, strength = !isEnabled ? 0 : configuration.isPressed ? (isDark ? 0.10 : 0.08) : isOver ? (isDark ? 0.04 : 0.03) : 0
        HStack(spacing: 8) {
            mark
            configuration.label.font(.system(size: 12)).layoutPriority(1)
            Spacer(minLength: 8)
            Text(way.inked(picks)).font(.system(size: 11, design: .monospaced)).truncationMode(.middle).opacity(isOn ? 1 : 0.85)
        }
        .lineLimit(1).opacity(isEnabled ? 1 : 0.4)
        .padding(.leading, 11).padding(.trailing, way.menu == nil ? 12 : 12 + Self.chevron).frame(height: 25)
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
