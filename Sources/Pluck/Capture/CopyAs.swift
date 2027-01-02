import AppKit
import PluckCore
import UniformTypeIdentifiers

/// The same capture in another form: on the clipboard, in a file or in another app. The same for the notification's tile, the window of a file and History.
@MainActor
struct CopyAs {
    var parts: [Part], text: String
    /// Kept out of History. It stays marked as private, whatever form it takes.
    var isPrivate = false
    /// Instead of what the parts would give, when someone has formatted the words.
    var markdown: String?
    /// Of a file, when it isn't called by what is in it.
    var name: String?
    /// Told when someone has put the language right, which holds from then on.
    var corrected: (([Part]) -> Void)?
    /// Shows the Mac's own list of where to share it.
    var share: (() -> Void)?
    /// Told what is on the clipboard now, or saved and where, and with which icon.
    var said: (String, Icon, URL?) -> Void = { _, _, _ in }

    /// One thing to choose, and what it is good for.
    struct Choice { var title: String, says: String, icon: Icon? = nil, image: NSImage? = nil, act: () -> Void }
    struct Shelf { var title: String, choices: [Choice] }
    /// One more row, for something only the notification offers.
    var more: Shelf?

    final class Row: NSMenuItem {
        var act: () -> Void = {}
        @objc func go() { act() }
        /// Its icon as in every menu of Pluck.
        static func make(_ title: String, _ icon: Icon, _ act: @escaping () -> Void) -> Row {
            let item = Row(title: title, action: #selector(go), keyEquivalent: ""), image = icon.image(.regular, NSColor.black.withAlphaComponent(0.85), canvas: NSSize(width: 26, height: 18))
            image.isTemplate = true
            (item.act, item.target, item.image) = (act, item, image)
            return item
        }
    }

    nonisolated static func name(_ form: PluckCore.Form, in kind: PluckCore.Kind) -> (title: String, said: String, says: String, icon: Icon) {
        switch form {
        case .text: kind == .code ? ("Code", "Copied as it is", "As it was copied", .plainText) : ("Text", "Copied as plain text", "As it was copied", .plainText)
        case .table: ("Table", "Copied as a table", "A real table in Notes, Word and Numbers", .table)
        case .csv: ("CSV", "Copied as CSV", "For Excel, Numbers and other programs", .csv)
        case .markdown: ("Markdown", "Copied as Markdown", "For Notion, Obsidian and GitHub", .markdown)
        case .bullets: ("Bullets", "Copied as bullets", "A list, for notes and mail", .bullets)
        case .json: ("JSON", "Copied as JSON", "For programs", .json)
        case .latex: ("LaTeX", "Copied as LaTeX", "For papers, as it was copied", .formula)
        case .equation: ("Word", "Copied for Word", "An equation you can edit in Word", .word)
        case .plainFormula: ("Text", "Copied as plain text", "Readable anywhere", .plainText)
        case .picture: ("Picture", "Copied as a picture", "Sharp, for slides and chats", .picture)
        case .paragraph: ("Paragraph", "Copied as one paragraph", "Without the line breaks", .paragraph)
        case .checklist: ("Checklist", "Copied as a checklist", "Boxes to tick in Notion, Obsidian and GitHub", .done)
        }
    }

    /// What fits, in rows. Something private is only copied: a file or another app would keep it after all.
    var shelves: [Shelf] {
        let kind = parts.kind
        var all = [Shelf(title: "Copy as", choices: Form.fitting(parts).map { form in let n = Self.name(form, in: kind); return Choice(title: n.title, says: n.says, icon: n.icon) { copy(form) } })]
        guard !isPrivate else { return all + (more.map { [$0] } ?? []) }
        all.append(Shelf(title: "Save as…", choices: files.map { file in Choice(title: file.title, says: file.says, icon: file.icon) { save(file) } }))
        if let to = sendTo { all.append(to) }
        return all
    }

    var sendTo: Shelf? {
        let kind = parts.kind, called = name ?? parts.fileName ?? "Text"
        guard kind != .formula else { return nil }
        var all: [Choice] = []
        if kind != .code, let notes = SendTo.notes {
            all.append(Choice(title: notes.name, says: kind == .table ? "Notes asks to import it, as a table" : "Notes asks which note", image: notes.icon) { SendTo.toNotes(text, html: kind == .table ? parts.written(as: .table)?.html : nil, name: called) { said("Sent to \(notes.name)", .done, nil) } })
        }
        // On a Mac without Numbers or Excel, macOS opens a CSV as plain text, where columns that stand under each other are worth more.
        let isSheet = kind == .table && SendTo.fitting(.table)?.url != SendTo.fitting(.text)?.url
        if let app = SendTo.fitting(isSheet ? .table : .text), app.url != SendTo.notes?.url, let file = files.first(where: { $0.ending == (isSheet ? "csv" : "txt") }) {
            all.append(Choice(title: app.name, says: isSheet ? "Opens it as a spreadsheet" : "Opens it in your text editor", image: app.icon) { if let data = file.data(), SendTo.open(SendTo.file("\(called).\(file.ending)", data), with: app) { said("Opened in \(app.name)", .done, nil) } })
        }
        if let share { all.append(Choice(title: "Share…", says: "Messages, AirDrop and more", icon: .share, act: share)) }
        return all.isEmpty ? nil : Shelf(title: "Send to", choices: all)
    }

    /// Every language it could be, for when Pluck was wrong. Only for code.
    var languages: NSMenu? {
        guard parts.kind == .code, let corrected else { return nil }
        let list = NSMenu()
        for l in CodeLanguage.all {
            let row = Row.make(l.name, .upkeep) { corrected(parts.speaking(l.name)) }
            row.image = nil
            row.state = parts.language == l.name ? .on : .off
            list.addItem(row)
        }
        list.autoenablesItems = false
        return list
    }

    func menu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        add(to: m)
        return m
    }

    /// The same rows, each below its heading.
    func add(to m: NSMenu) {
        for shelf in shelves { Self.add(shelf, to: m) }
        if let languages {
            m.addItem(.separator())
            let item = Row.make(parts.language.map { "Language: \($0)" } ?? "Language", .upkeep) {}
            item.submenu = languages
            m.addItem(item)
        }
    }
    static func add(_ shelf: Shelf, to m: NSMenu) {
            if m.numberOfItems > 0 { m.addItem(.separator()) }
            let saves = shelf.title.hasSuffix("…")
            m.addItem(.sectionHeader(title: saves ? String(shelf.title.dropLast()) : shelf.title))
            for c in shelf.choices {
                let row = Row.make(c.title + (saves ? "…" : ""), c.icon ?? .open, c.act)
                if let image = c.image { image.size = NSSize(width: 16, height: 16); row.image = image }
                row.toolTip = c.says
                m.addItem(row)
            }
    }

    /// Below what opened it, or above it where there is no room below. macOS would only show the first few rows.
    static func open(_ menu: NSMenu, at v: NSView) {
        let edge = v.window.map { $0.convertToScreen(v.convert(v.bounds, to: nil)).minY } ?? .infinity, floor = v.window?.screen?.visibleFrame.minY ?? 0, high = menu.size.height
        let isAbove = edge - 6 - high < floor, down = v.isFlipped ? 1.0 : -1
        let y = isAbove ? (v.isFlipped ? v.bounds.minY : v.bounds.maxY) - down * (high + 6) : (v.isFlipped ? v.bounds.maxY : v.bounds.minY) + down * 6
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: y), in: v)
    }

    // MARK: Copying

    func copy(_ form: Form) {
        let item = NSPasteboardItem()
        if form == .picture {
            guard let png = picture else { return NSSound.beep() }
            item.setData(png, forType: .png)
        } else if form == .markdown, let markdown {
            item.setString(markdown, forType: .string)
        } else if let made = parts.written(as: form), !made.text.isEmpty {
            item.setString(made.text, forType: .string)
            if let html = made.html { item.setString(html, forType: .html) }
        } else { item.setString(text, forType: .string) }
        if isPrivate, Preferences.shared.hidesUnsaved { item.setData(Data(), forType: .init("org.nspasteboard.ConcealedType")) }
        Place.clipboard.clearContents()
        Place.clipboard.writeObjects([item])
        let n = Self.name(form, in: parts.kind)
        said(n.said, n.icon, nil)
    }

    private var picture: Data? { parts.compactMap { if case .formula(let f) = $0 { Equation(f)?.png() } else { nil } }.first }

    // MARK: Saving

    struct File { var title: String, ending: String, says: String, icon: Icon, data: () -> Data? }
    var files: [File] {
        let kind = parts.kind
        func written(_ make: @escaping () -> String?) -> () -> Data? { { Data(((make() ?? text) + "\n").utf8) } }
        // Its columns stand under each other, since a file of text has nothing else to show them with.
        let txt = File(title: "TXT", ending: "txt", says: "Opens anywhere", icon: .plainText, data: written { kind == .table ? parts.linedUp : kind == .formula ? parts.written(as: .plainFormula)?.text : nil })
        let word = File(title: "Word", ending: "docx", says: "Opens in Word and Pages", icon: .word) { WordFile.data(parts) }
        let pdf = File(title: "PDF", ending: "pdf", says: "Looks the same everywhere", icon: .pdf) { PDFFile.data(parts) }
        let md = File(title: "Markdown", ending: "md", says: "For Notion, Obsidian and GitHub", icon: .markdown, data: written { markdown ?? parts.written(as: .markdown)?.text })
        switch kind {
        case .table: return [txt, File(title: "CSV", ending: "csv", says: "Opens in Excel and Numbers", icon: .csv) { Self.csv(parts.written(as: .csv)?.text ?? text) }, word, pdf, md]
        case .code: return [txt] + (parts.language.flatMap(CodeLanguage.named).map { l in [File(title: l.name, ending: l.ending, says: "A file your editor knows", icon: .upkeep, data: written { nil })] } ?? [])
        case .formula: return [txt, File(title: "Picture", ending: "png", says: "Sharp, for slides and chats", icon: .picture) { picture }, pdf]
        case .text: return [txt, word, pdf, md]
        }
    }
    /// Excel takes a file for old Western letters unless it begins with this mark. Everything else skips it, so it is only there when it matters.
    private static func csv(_ text: String) -> Data { Data((text.utf8.allSatisfy { $0 < 128 } ? [] : [0xEF, 0xBB, 0xBF]) + Array((text + "\n").utf8)) }

    private func save(_ file: File) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: file.ending) ?? .plainText]
        panel.nameFieldStringValue = "\(name ?? parts.fileName ?? "Text").\(file.ending)"
        let go = { (answer: NSApplication.ModalResponse) in
            guard answer == .OK, let url = panel.url else { return }
            guard let data = file.data() else { return NSSound.beep() }
            do { try data.write(to: url, options: .atomic); said("\(url.lastPathComponent) saved", .done, url) } catch { NSAlert(error: error).runModal() }
        }
        if let window = NSApp.keyWindow, window.isVisible, window.styleMask.contains(.titled) { return panel.beginSheetModal(for: window, completionHandler: go) }
        // From the notification another app is in front, and gets its place back.
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        go(panel.runModal())
        Focus.giveBack()
    }
}
