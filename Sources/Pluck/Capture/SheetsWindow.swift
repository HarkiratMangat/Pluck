import PluckCore
import SwiftUI
import UniformTypeIdentifiers

/// Choose what to read: the pages at the left, one of them large, the text beside it. Everything is chosen when it opens, so Return
/// reads it all. docs/design.md, "Choosing what to read".
struct SheetsView: View {
    @ObservedObject var desk: SheetDesk
    /// Done, or not wanted any more.
    var close: () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var typed = ""
    @State private var isWrong = false
    @FocusState private var hasPages: Bool
    @FocusState private var hasList: Bool
    static let usual = NSSize(width: 920, height: 640), smallest = NSSize(width: 760, height: 420)
    private static let bar: CGFloat = 52, foot: CGFloat = 58, side: CGFloat = 168, beside: CGFloat = 262

    var body: some View {
        let isDark = scheme == .dark, hasSide = desk.sheets.count > 1, line = Color.primary.opacity(0.10)
        HStack(spacing: 0) {
            if hasSide { list.frame(width: Self.side) }
            VStack(spacing: 0) {
                // In front, since macOS lets what scrolls go on behind a title bar: the text below would take the clicks meant for the field.
                head.padding(.leading, hasSide ? 20 : 96).padding(.trailing, 16).frame(height: Self.bar).zIndex(1)
                HStack(spacing: 0) {
                    Stage(desk: desk).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.black.opacity(isDark ? 0.22 : 0.05)).clipped()
                    line.frame(width: 1)
                    words.frame(width: Self.beside)
                }
                line.frame(height: 1)
                tail.padding(.leading, 20).padding(.trailing, 16).frame(height: Self.foot)
            }
            .background { Rectangle().fill(isDark ? .black.opacity(0.18) : .white.opacity(0.32)) }
            .overlay(alignment: .leading) { if hasSide { line.frame(width: 1) } }
        }
        .frame(minWidth: Self.smallest.width, maxWidth: .infinity, minHeight: Self.smallest.height, maxHeight: .infinity)
        .background { Glass(ink: Color(nsColor: Ink.yellow), from: .topLeading, reach: 330, isWindow: true) }
        .ignoresSafeArea()
        .onAppear { typed = desk.pages; DispatchQueue.main.async { hasList = true } }
        .onChange(of: desk.chosen) { _, _ in if !hasPages { typed = desk.pages; isWrong = false } }
    }

    // MARK: Above

    private var head: some View {
        HStack(spacing: 8) {
            Text(desk.title).font(.system(size: 15, weight: .semibold)).lineLimit(1).truncationMode(.middle).accessibilityAddTraits(.isHeader)
            if desk.isDocument { Text(counted(desk.sheets.count, "page")).font(.system(size: 12)).foregroundStyle(Ink.detail).fixedSize() }
            Spacer(minLength: 12)
            if desk.isDocument, desk.sheets.count > 1 {
                Text("Pages").font(.system(size: 12)).foregroundStyle(Ink.detail)
                TextField("", text: $typed).textFieldStyle(.roundedBorder).font(.system(size: 12, design: .monospaced)).frame(width: 110).focused($hasPages)
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color(nsColor: Ink.red), lineWidth: 1.5).opacity(isWrong ? 1 : 0))
                    .onSubmit(takePages).onChange(of: hasPages) { _, isIn in if !isIn { takePages() } }.onChange(of: typed) { _, _ in isWrong = false }
                    .hint("Such as 3, 2-5,9 or last.", .bottom).accessibilityLabel("Pages to read")
            }
            if desk.sheets.count > 1 {
                Button("All") { desk.chooseAll() }.hint("Everything, without boxes.", .bottom)
                Button("None") { desk.chooseNone() }
            }
        }
        .glassButtons()
    }
    private func takePages() { if desk.choose(typed) { typed = desk.pages; isWrong = false } else { isWrong = true } }

    // MARK: At the left

    private var list: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 0) { ForEach(desk.sheets, id: \.key) { s in Tile(desk: desk, sheet: s).id(s.key) } }.padding(.bottom, 12)
            }
            .padding(.top, Self.bar)
            .onChange(of: desk.now) { _, n in withAnimation(.easeOut(duration: 0.15)) { scroll.scrollTo(desk.sheets[n].key) } }
        }
        .focusable().focused($hasList).focusEffectDisabled()
        .onMoveCommand { if $0 == .up { desk.show(desk.now - 1) } else if $0 == .down { desk.show(desk.now + 1) } }
        .onKeyPress(.space) { desk.tick(desk.now); return .handled }
        .accessibilityElement(children: .contain).accessibilityLabel(desk.isDocument ? "Pages" : "Files")
    }

    // MARK: At the right

    private var words: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text("Text").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.heading)).accessibilityAddTraits(.isHeader)
                    if desk.isReading || desk.working != nil { ProgressView().controlSize(.mini) }
                }
                let text = desk.text
                if text.isEmpty { Text(desk.isReading ? "Reading…" : desk.chosen.isEmpty ? desk.summary.title + "." : "There is no text here.").foregroundStyle(Ink.detail) } else { Text(text).textSelection(.enabled) }
                if desk.later > 0 { Text("The other \(counted(desk.later, desk.unit)) will be read when you copy or save.").font(.system(size: 11)).foregroundStyle(Ink.detail) }
            }
            .font(.system(size: 12)).lineSpacing(2).padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    // MARK: Below

    private var tail: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                let said = desk.summary
                if let w = desk.working, w.all > 1 { Text("Reading \(w.done + 1) of \(w.all)").font(.system(size: 13, weight: .semibold)); Text("It can take a moment.").foregroundStyle(Ink.detail) } else {
                    Text(said.title).font(.system(size: 13, weight: .semibold))
                    let wrong = desk.problem ?? desk.gap
                    Text(wrong ?? said.detail).lineLimit(2).fixedSize(horizontal: false, vertical: true).foregroundStyle(wrong == nil ? AnyShapeStyle(Ink.detail) : AnyShapeStyle(Color(nsColor: Ink.redWords)))
                }
            }
            .font(.system(size: 11)).lineLimit(1)
            Spacer(minLength: 0)
            Toggle("Without line breaks", isOn: $desk.joinsLines).toggleStyle(.checkbox).font(.system(size: 12)).fixedSize()
            if desk.working != nil { Button("Stop") { desk.cancelFinish() }.keyboardShortcut(.cancelAction).glassButtons() } else { Button("Cancel", action: close).keyboardShortcut(.cancelAction).glassButtons() }
            // Copying is the button, and saving is behind its arrow. Two of them, since macOS would paint a button that has a menu grey.
            HStack(spacing: 2) {
                Button("Copy Text", action: copy).keyboardShortcut(.defaultAction).glassMain()
                SaveButton(forms: { desk.forms }, copy: { f in desk.copy(as: f) { if $0 { close() } } }, send: send) { save($0) }
            }
            .disabled(desk.chosen.isEmpty || desk.working != nil)
        }
    }
    private func copy() { desk.copy { if $0 { close() } } }
    /// To the app of this name. Sharing leaves the window open, since the list of the Mac hangs on it.
    private func send(_ title: String, _ spot: NSView) {
        desk.whole { all in
            var all = all
            all.share = { [text = all.text] in SendTo.share(text, at: spot.bounds, of: spot) }
            all.sendTo?.choices.first { $0.title == title }?.act()
            if title != "Share…" { close() }
        }
    }
    private func save(_ kind: Keep.Kind) {
        let panel = NSSavePanel(), name = (desk.files.first?.name as NSString?)?.deletingPathExtension ?? "Text"
        panel.allowedContentTypes = [UTType(filenameExtension: kind.ending) ?? .plainText]
        panel.nameFieldStringValue = name + (kind == .pdf ? " searchable" : "") + "." + kind.ending
        let go = { (answer: NSApplication.ModalResponse) in if answer == .OK, let url = panel.url { desk.save(kind, to: url) { if $0 { close() } } } }
        if let window = NSApp.keyWindow { panel.beginSheetModal(for: window, completionHandler: go) } else { go(panel.runModal()) }
    }
}

/// The arrow beside Copy Text, as blue as that. It opens one of the Mac's own menus above or below itself.
private struct SaveButton: View {
    var forms: () -> [PluckCore.Part], copy: (PluckCore.Form) -> Void, send: (String, NSView) -> Void, save: (Keep.Kind) -> Void
    @State private var spot = NSView()
    var body: some View {
        Button { Choices(forms(), copy, send, save).open(below: spot) } label: { Text(" ").frame(width: 9).overlay { ControlIcon(.opensList).fixedSize() } }.glassMain().background(Spot(view: spot)).hint("Copy or save it in another form", isSpoken: false).accessibilityLabel("Copy as or save as")
    }
    private struct Spot: NSViewRepresentable { var view: NSView; func makeNSView(context: Context) -> NSView { view }; func updateNSView(_ v: NSView, context: Context) {} }
    @MainActor private final class Choices: NSObject {
        private let parts: [PluckCore.Part], copyAs: (PluckCore.Form) -> Void, send: (String, NSView) -> Void, save: (Keep.Kind) -> Void, kinds: [(String, Keep.Kind, Icon)] = [("TXT", .text, .plainText), ("CSV", .csv, .csv), ("Word", .word, .word), ("Searchable PDF", .pdf, .pdf), ("Markdown", .markdown, .markdown)]
        init(_ parts: [PluckCore.Part], _ copy: @escaping (PluckCore.Form) -> Void, _ send: @escaping (String, NSView) -> Void, _ save: @escaping (Keep.Kind) -> Void) { (self.parts, self.copyAs, self.send, self.save) = (parts, copy, send, save) }
        func open(below v: NSView) {
            let menu = NSMenu()
            menu.autoenablesItems = false
            menu.addItem(.sectionHeader(title: "Copy as"))
            for form in PluckCore.Form.fitting(parts) { let n = CopyAs.name(form, in: parts.kind), copy = copyAs; menu.addItem(CopyAs.Row.make(n.title, n.icon) { DispatchQueue.main.async { copy(form) } }) }
            menu.addItem(.separator())
            menu.addItem(.sectionHeader(title: "Save as"))
            for k in kinds where k.1 != .csv || parts.kind == .table { let save = save; menu.addItem(CopyAs.Row.make(k.0 + "…", k.2) { DispatchQueue.main.async { save(k.1) } }) }
            if var to = CopyAs(parts: parts, text: "", share: {}).sendTo {
                for i in to.choices.indices { let title = to.choices[i].title, send = send; to.choices[i].act = { DispatchQueue.main.async { send(title, v) } } }
                CopyAs.add(to, to: menu)
            }
            // Until one is chosen or the menu is gone, this call doesn't come back, and keeps us here.
            CopyAs.open(menu, at: v)
        }
    }
}

/// One page in the list, with a tick where it is read, and how many boxes it has.
private struct Tile: View {
    @ObservedObject var desk: SheetDesk
    var sheet: FileSheet
    @State private var image: CGImage?
    @State private var isOver = false
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let isDark = scheme == .dark, isNow = desk.now == sheet.id, isOn = desk.chosen.contains(sheet.id), side: CGFloat = 78, size = CGSize(width: sheet.shape >= 1 ? side : max(30, min(side, 104 * sheet.shape)), height: sheet.shape >= 1 ? max(20, side / sheet.shape) : min(104, side / sheet.shape))
        Button { desk.show(sheet.id) } label: {
            VStack(spacing: 3) {
                ZStack {
                    Rectangle().fill(.white)
                    if let image { Image(decorative: image, scale: 2).resizable() }
                    if sheet.isLocked { IconView(.safe).scaleEffect(1.5).foregroundStyle(.black.opacity(0.5)) }
                }
                .frame(width: size.width, height: size.height).overlay(Rectangle().strokeBorder(.black.opacity(0.18), lineWidth: 0.5)).shadow(color: .black.opacity(0.18), radius: 2, y: 1).opacity(isOn || sheet.isLocked ? 1 : 0.45)
                Text(desk.isDocument ? "\(sheet.number)" : desk.files[sheet.file].isDocument && !sheet.isLocked ? "\(desk.files[sheet.file].name), \(sheet.number)" : desk.files[sheet.file].name).font(.system(size: 11)).foregroundStyle(Ink.detail).lineLimit(1).truncationMode(.middle)
            }
            .padding(.horizontal, 12).padding(.top, 8).padding(.bottom, 5).frame(maxWidth: .infinity)
            .background(Color(nsColor: Ink.yellow).opacity(isNow ? 0.14 : 0)).background((isDark ? Color.white : .black).opacity(isOver && !isNow ? (isDark ? 0.04 : 0.03) : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(Plain()).onHover { isOver = $0 }.hoverFade(isOver)
        .overlay(alignment: .topTrailing) { if !sheet.isLocked { Tick(isOn: isOn, name: name) { desk.tick(sheet.id) }.padding(.top, 10).padding(.trailing, 14) } }
        .overlay(alignment: .topLeading) {
            if let n = desk.boxes[sheet.id]?.count { Text("\(n)").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color(nsColor: Ink.paper)).padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Capsule().fill(Color(nsColor: Ink.cyan))).padding(.top, 10).padding(.leading, 14).accessibilityLabel(counted(n, "box", "boxes")) }
        }
        .accessibilityLabel(name).accessibilityAddTraits(isNow ? .isSelected : [])
        .task(id: sheet.key) { let s = sheet; image = await Task.detached(priority: .utility) { s.draw(208) }.value }
    }
    private var name: String { desk.isDocument ? "Page \(sheet.number)" : desk.files[sheet.file].name }
    private struct Plain: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.brightness(configuration.isPressed ? -0.04 : 0) } }
}

private struct Tick: View {
    var isOn: Bool, name: String, act: () -> Void
    @State private var isOver = false
    var body: some View {
        Button(action: act) { EmptyView() }.buttonStyle(Look(isOn: isOn, isOver: isOver)).onHover { isOver = $0 }.hoverFade(isOver)
            .hint(isOn ? "Leave it out" : "Read it", isSpoken: false).accessibilityLabel("Read \(name)").accessibilityAddTraits(isOn ? [.isToggle, .isSelected] : .isToggle)
    }
    private struct Look: ButtonStyle {
        var isOn: Bool, isOver: Bool
        func makeBody(configuration: Configuration) -> some View {
            ZStack {
                Circle().fill(isOn ? Color.accentColor : Color(nsColor: Ink.bubble))
                Circle().strokeBorder(isOn ? .white : .primary.opacity(isOver ? 0.6 : 0.3), lineWidth: 1.5)
                if isOn { Path { $0.move(to: CGPoint(x: 6, y: 10.3)); $0.addLine(to: CGPoint(x: 8.7, y: 13)); $0.addLine(to: CGPoint(x: 13.8, y: 7)) }.stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round)) }
            }
            .brightness(configuration.isPressed ? -0.12 : isOver && isOn ? 0.06 : 0).frame(width: 20, height: 20).contentShape(Circle().inset(by: -4))
        }
    }
}

/// The page that is looked at, as large as fits. Dragging draws a box.
private struct Stage: View {
    @ObservedObject var desk: SheetDesk
    /// Without a picture when it can't be shown.
    @State private var image: (key: String, picture: CGImage?)?
    @State private var drawn: CGRect?
    private static let room = CGSize(width: 40, height: 32)
    /// As many pixels as the page has on the screen, in steps, so that it isn't drawn anew all the time while the window grows.
    private static func sharp(_ size: CGSize) -> CGFloat { min(2800, (max(size.width, size.height) * (NSScreen.main?.backingScaleFactor ?? 2) / 400).rounded(.up) * 400) }

    var body: some View {
        GeometryReader { g in
            if desk.sheets.indices.contains(desk.now) {
                let sheet = desk.sheets[desk.now], most = CGSize(width: max(40, g.size.width - Self.room.width), height: max(40, g.size.height - Self.room.height))
                let size = most.width / most.height > sheet.shape ? CGSize(width: most.height * sheet.shape, height: most.height) : CGSize(width: most.width, height: most.width / sheet.shape)
                Group { if sheet.isLocked { Lock(name: desk.files[sheet.file].name, unlock: desk.unlock).id(sheet.key) } else { page(sheet, size) } }.frame(width: g.size.width, height: g.size.height)
                    .task(id: "\(sheet.key) \(Self.sharp(size))") { if image?.key != sheet.key { image = nil }; let s = sheet, most = Self.sharp(size); let p = await Task.detached(priority: .userInitiated, operation: { s.draw(most) }).value; if !Task.isCancelled { image = (s.key, p) } }
            }
        }
    }

    private func page(_ sheet: FileSheet, _ size: CGSize) -> some View {
        let boxes = desk.boxes[sheet.id] ?? [], isOn = desk.chosen.contains(sheet.id)
        func place(_ b: CGRect) -> CGRect { CGRect(x: b.minX * size.width, y: b.minY * size.height, width: b.width * size.width, height: b.height * size.height) }
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(.white).shadow(color: .black.opacity(0.22), radius: 9, y: 4)
            if let image, image.key == sheet.key {
                if let picture = image.picture { Image(decorative: picture, scale: 2).resizable().interpolation(.high) } else { Text("It can’t be shown.").font(.system(size: 12)).foregroundStyle(.black.opacity(0.6)).frame(maxWidth: .infinity, maxHeight: .infinity) }
            } else { ProgressView().controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity) }
            Color(nsColor: Ink.paper).opacity(isOn ? 0 : 0.5)
            ForEach(Array(boxes.enumerated()), id: \.offset) { i, b in Box(number: i + 1) { desk.remove(i, on: sheet.id) }.frame(width: place(b).width, height: place(b).height).offset(x: place(b).minX, y: place(b).minY) }
            if let drawn { Box(number: nil) {}.frame(width: drawn.width, height: drawn.height).offset(x: drawn.minX, y: drawn.minY).allowsHitTesting(false) }
        }
        .frame(width: size.width, height: size.height)
        .contentShape(Rectangle())
        .onContinuousHover { if case .active = $0 { NSCursor.crosshair.set() } else { NSCursor.arrow.set() } }
        .gesture(DragGesture(minimumDistance: 3).onChanged { drawn = Self.box($0, size) }.onEnded { d in
            let b = Self.box(d, size)
            drawn = nil
            // Smaller than a letter: a click that slipped.
            if b.width >= 8, b.height >= 6 { desk.add(CGRect(x: b.minX / size.width, y: b.minY / size.height, width: b.width / size.width, height: b.height / size.height), on: sheet.id) }
        })
        .accessibilityLabel("The page. Drag on it to read only a part.")
    }
    private static func box(_ d: DragGesture.Value, _ size: CGSize) -> CGRect {
        CGRect(x: min(d.startLocation.x, d.location.x), y: min(d.startLocation.y, d.location.y), width: abs(d.translation.width), height: abs(d.translation.height)).intersection(CGRect(origin: .zero, size: size))
    }

    /// Each locked document has its own, so that what was typed for one is gone with it.
    private struct Lock: View {
        var name: String, unlock: (String) -> Bool
        @State private var password = ""
        @State private var isWrong = false
        @FocusState private var hasKeys: Bool
        var body: some View {
            VStack(spacing: 10) {
                IconView(.safe).scaleEffect(2).foregroundStyle(Ink.detail).frame(height: 36)
                Text("\(name) has a password").font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                HStack(spacing: 8) {
                    SecureField("Password", text: $password).textFieldStyle(.roundedBorder).frame(width: 190).focused($hasKeys).onSubmit(open).onChange(of: password) { _, _ in isWrong = false }
                    Button("Unlock", action: open).glassButtons().disabled(password.isEmpty)
                }
                Text(isWrong ? "That isn’t the password." : "It stays on this Mac, and isn’t kept.").font(.system(size: 11)).foregroundStyle(isWrong ? AnyShapeStyle(Color(nsColor: Ink.redWords)) : AnyShapeStyle(Ink.detail))
            }
            .padding(20).onAppear { DispatchQueue.main.async { hasKeys = true } }
        }
        private func open() { if !password.isEmpty, !unlock(password) { isWrong = true } }
    }

    /// As a selection on the screen: its light, its crop marks.
    private struct Box: View {
        var number: Int?, remove: () -> Void
        @State private var isOver = false
        var body: some View {
            let cyan = Color(nsColor: Ink.pointer)
            Rectangle().fill(cyan.opacity(0.14)).overlay(CropMarks(.medium).foregroundStyle(cyan))
                .overlay(alignment: .topLeading) { if let number { Text("\(number)").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white).frame(minWidth: 18, minHeight: 18).background(Circle().fill(cyan)).offset(x: -9, y: -9) } }
                .overlay(alignment: .topTrailing) {
                    if number != nil {
                        Button(action: remove) { ControlIcon(.remove) }.buttonStyle(Away(isOver: isOver)).onHover { isOver = $0 }.hoverFade(isOver).offset(x: 11, y: -11)
                            .hint("Remove this box", isSpoken: false).accessibilityLabel("Remove box \(number ?? 0)")
                    }
                }
        }
        private struct Away: ButtonStyle {
            var isOver: Bool
            func makeBody(configuration: Configuration) -> some View {
                configuration.label.foregroundStyle(isOver ? Color(nsColor: Ink.remove) : Color.primary).frame(width: 22, height: 22)
                    .background(Circle().fill(Color(nsColor: Ink.bubble)).shadow(color: .black.opacity(0.25), radius: 2, y: 1)).brightness(configuration.isPressed ? -0.08 : 0).contentShape(Circle())
            }
        }
    }
}
