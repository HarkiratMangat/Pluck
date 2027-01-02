import AppKit
import PluckCore
import UniformTypeIdentifiers

/// The same capture in another form, on the clipboard or in a file. One menu for the notification, the window of a file and History.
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
    /// Told what is on the clipboard now, or saved, and with which icon.
    var said: (String, Icon) -> Void = { _, _ in }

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

    nonisolated static func name(_ form: PluckCore.Form, in kind: PluckCore.Kind) -> (title: String, said: String, icon: Icon) {
        switch form {
        case .text: kind == .code ? ("Code", "Copied as it is", .plainText) : ("Plain Text", "Copied as plain text", .plainText)
        case .table: ("Table", "Copied as a table", .table)
        case .csv: ("CSV", "Copied as CSV", .csv)
        case .markdown: ("Markdown", "Copied as Markdown", .markdown)
        case .bullets: ("Bullets", "Copied as bullets", .bullets)
        case .json: ("JSON", "Copied as JSON", .json)
        case .latex: ("LaTeX", "Copied as LaTeX", .formula)
        case .equation: ("Word Equation", "Copied for Word", .word)
        case .plainFormula: ("Plain Text", "Copied as plain text", .plainText)
        case .picture: ("Picture", "Copied as a picture", .picture)
        case .paragraph: ("One Paragraph", "Copied as one paragraph", .paragraph)
        case .checklist: ("Checklist", "Copied as a checklist", .done)
        }
    }

    func menu() -> NSMenu {
        let m = NSMenu()
        m.autoenablesItems = false
        add(to: m)
        return m
    }

    /// A heading, the forms that fit, and the files that fit.
    func add(to m: NSMenu) {
        let kind = parts.kind
        m.addItem(.sectionHeader(title: "Copy as"))
        for form in Form.fitting(parts) { let n = Self.name(form, in: kind); m.addItem(Row.make(n.title, n.icon) { copy(form) }) }
        m.addItem(.separator())
        m.addItem(.sectionHeader(title: "Save as"))
        for file in files { m.addItem(Row.make(file.title + "…", file.icon) { save(file) }) }
        if kind == .code, let corrected {
            m.addItem(.separator())
            let list = NSMenu(), item = Row.make(parts.language.map { "Language: \($0)" } ?? "Language", .upkeep) {}
            for l in CodeLanguage.all {
                let row = Row.make(l.name, .upkeep) { corrected(parts.speaking(l.name)) }
                row.image = nil
                row.state = parts.language == l.name ? .on : .off
                list.addItem(row)
            }
            list.autoenablesItems = false
            item.submenu = list
            m.addItem(item)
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
        said(n.said, n.icon)
    }

    private var picture: Data? { parts.compactMap { if case .formula(let f) = $0 { Equation(f)?.png() } else { nil } }.first }

    // MARK: Saving

    struct File { var title: String, name: String, ending: String, icon: Icon, data: () -> Data? }
    var files: [File] {
        func written(_ form: Form) -> () -> Data? { { Data(((parts.written(as: form)?.text ?? text) + "\n").utf8) } }
        let plain = File(title: "Text", name: "Text", ending: "txt", icon: .plainText, data: written(.text))
        let what = parts.kind == .table ? "Table" : "Text"
        let markdown = File(title: "Markdown", name: what, ending: "md", icon: .markdown) { Data(((markdown ?? parts.written(as: .markdown)?.text ?? text) + "\n").utf8) }
        let word = File(title: "Word", name: what, ending: "docx", icon: .word) { WordFile.data(parts) }
        switch parts.kind {
        case .table: return [File(title: "CSV", name: "Table", ending: "csv", icon: .csv, data: written(.csv)), markdown, word]
        case .code: return parts.language.flatMap(CodeLanguage.named).map { l in [File(title: "\(l.name) File", name: "Code", ending: l.ending, icon: .upkeep, data: written(.text)), plain] } ?? [plain]
        case .formula: return [File(title: "Picture", name: "Equation", ending: "png", icon: .picture) { picture }, plain]
        case .text: return [plain, markdown, word]
        }
    }

    private func save(_ file: File) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: file.ending) ?? .plainText]
        panel.nameFieldStringValue = "\(name ?? file.name).\(file.ending)"
        let go = { (answer: NSApplication.ModalResponse) in
            guard answer == .OK, let url = panel.url else { return }
            guard let data = file.data() else { return NSSound.beep() }
            do { try data.write(to: url, options: .atomic); said("\(url.lastPathComponent) saved", .done) } catch { NSAlert(error: error).runModal() }
        }
        if let window = NSApp.keyWindow, window.isVisible, window.styleMask.contains(.titled) { return panel.beginSheetModal(for: window, completionHandler: go) }
        // From the notification another app is in front, and gets its place back.
        Focus.remember()
        NSApp.activate(ignoringOtherApps: true)
        go(panel.runModal())
        Focus.giveBack()
    }
}
