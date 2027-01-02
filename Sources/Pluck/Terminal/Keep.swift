import AppKit
import CoreText
import PDFKit
import PluckCore
import UniformTypeIdentifiers

/// What was read on one page or in one picture.
struct Piece {
    var number: Int, result: Result, text: String, options: TextOptions, size: CGSize, image: CGImage
    /// The page of the document it came from, and the file, for writing it out again.
    var sheet: CGPDFPage?, data: Data
    /// Its text, and then as it was each time before something was changed on it, for the rules of History.
    var judged: [String]
}

/// Where the text goes: to the window, into a file, a file for each picture, or the clipboard.
final class Keep {
    enum Kind: String, CaseIterable {
        case text, markdown, csv, tsv, json, word, pdf
        var ending: String { [.text: "txt", .markdown: "md", .word: "docx"][self] ?? rawValue }
        var canGrow: Bool { self != .json && self != .pdf && self != .word }
    }
    private enum Goal { case window, file(URL), folder(URL) }
    let kind: Kind
    /// Into History as well.
    let saves: Bool
    private var toSave: [[String]] = []
    private let goal: Goal, copies: Bool, adds: Bool, replaces: Bool, isQuiet: Bool, isWatching: Bool
    private var paper: Paper, current: Paper?, currentFile: URL?, input: Input?
    private var written: Set<String> = [], copied: [String] = [], hasPrinted = false, count = 0, leftAlone = 0, hasFailed = false

    init(_ typed: Typed, isWatching: Bool) throws {
        (copies, adds, replaces, isQuiet) = (typed.has("copy"), typed.has("add"), typed.has("replace"), typed.has("quiet"))
        self.isWatching = isWatching
        saves = typed.has("save")
        let named = try typed["as"].map { word -> Kind in
            guard let k = Kind(rawValue: word.lowercased()) ?? Kind.allCases.first(where: { $0.ending == word.lowercased() }) else { throw Complaint(typed: "--as can be text, markdown, word, csv, tsv, json or pdf") }
            return k
        }
        if let path = typed["output"], path != "-" {
            let url = URL(fileURLWithPath: path)
            var isFolder: ObjCBool = false
            let isThere = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
            if path.hasSuffix("/") || isFolder.boolValue {
                if isThere, !isFolder.boolValue { throw Complaint("\(path) is a file, not a folder") }
                (goal, kind) = (.folder(url), named ?? .text)
            } else {
                kind = try named ?? Self.kind(of: url)
                goal = .file(url)
                guard FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) else { throw Complaint("there is no folder \(url.deletingLastPathComponent().relativePath)") }
                if isThere, !replaces, !adds, Self.isOrdinary(url) { throw Complaint("\(path) is there already. --replace writes over it" + (kind.canGrow ? ", --add goes on at its end" : "")) }
            }
            if isWatching, case .file = goal, !adds { throw Complaint(typed: "add --add, so that each new text goes on at the end of \(path)") }
        } else {
            (goal, kind) = (.window, named ?? .text)
            if replaces { throw Complaint(typed: "--replace needs -o and a file") }
            if adds, !copies { throw Complaint(typed: "--add needs -o and a file, or --copy") }
            if kind == .pdf || kind == .word, isatty(STDOUT_FILENO) == 1 || copies { throw Complaint(typed: kind == .pdf ? "a PDF needs a file: -o document.pdf" : "a Word document needs a file: -o document.docx") }
        }
        if adds, replaces { throw Complaint(typed: "--add and --replace don’t go together") }
        if adds, !kind.canGrow, !copies || typed["output"] != nil { throw Complaint("nothing can be added to a \(kind == .word ? "Word" : kind.rawValue.uppercased()) file. --replace writes a new one") }
        if copies, kind == .pdf || kind == .word { throw Complaint(typed: "--copy copies text, and not a \(kind == .pdf ? "PDF" : "Word document")") }
        paper = Paper(kind)
    }

    private static func kind(of url: URL) throws -> Kind {
        let ending = url.pathExtension.lowercased()
        if let k = Kind.allCases.first(where: { $0.ending == ending }) ?? (ending == "markdown" ? .markdown : nil) { return k }
        if let type = UTType(filenameExtension: ending), !type.isDynamic, !type.conforms(to: .text) { throw Complaint("Pluck can’t write .\(ending). It writes .txt, .md, .docx, .csv, .tsv, .json and .pdf") }
        return .text
    }
    /// Not a pipe or a device, which is always there already.
    private static func isOrdinary(_ url: URL) -> Bool {
        var s = stat()
        return stat(url.path, &s) != 0 || s.st_mode & S_IFMT == S_IFREG
    }

    /// Nothing is printed while it reads, so it can say how far it is.
    var isQuietWhileReading: Bool { if isQuiet { return false }; if case .window = goal { return copies || !streams }; return true }
    /// Each text is there as soon as it is read.
    private var streams: Bool { !copies && (kind == .text || kind == .markdown) }
    func say(_ text: String) { if !isQuiet { Command.note(text) } }
    func wrote(_ url: URL) -> Bool { written.contains(url.resolvingSymlinksInPath().path) }

    // MARK: One picture after the other

    /// False when there is nothing to do for this one.
    func begin(_ input: Input, isDocument: Bool) throws -> Bool {
        (self.input, current, currentFile) = (input, nil, nil)
        if case .file(let url) = goal, let from = input.url, url.resolvingSymlinksInPath() == from.resolvingSymlinksInPath() { throw Complaint("the text can’t go into the picture it comes from") }
        if case .folder(let folder) = goal {
            let place = URL(fileURLWithPath: input.place, relativeTo: folder.appendingPathComponent("", isDirectory: true)).absoluteURL
            // Two pictures with one name get a file each.
            var file = place.deletingPathExtension().appendingPathExtension(kind.ending)
            if written.contains(file.resolvingSymlinksInPath().path) { file = place.appendingPathExtension(kind.ending) }
            if FileManager.default.fileExists(atPath: file.path), !replaces, !adds { leftAlone += 1; return false }
            (current, currentFile) = (Paper(kind), file)
            current!.begin(input.place, isDocument)
        } else {
            paper.begin(input.place, isDocument)
            if streams, case .window = goal, isWatching { say("\(hasPrinted ? "\n" : "")\(input.place)") }
        }
        return true
    }

    func take(_ piece: Piece) {
        if saves { toSave.append(piece.judged) }
        (current ?? paper).add(piece)
        guard streams, case .window = goal, !piece.text.isEmpty else { return }
        let isNext = paper.piecesHere > 1
        Command.put(Data(((hasPrinted && (isNext || !isWatching) ? isNext && piece.options.keepLineBreaks && kind == .text ? "" : "\n" : "") + piece.text + "\n").utf8))
        hasPrinted = true
    }

    func end() throws {
        count += 1
        if saves { try saveInHistory() }
        if let current, let file = currentFile {
            guard let data = current.finish() else { Command.complain("\(input?.name ?? "") has \(current.lack)"); hasFailed = true; return }
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try write(data, to: file)
            if copies { copied.append(current.plain) }
            if isWatching { say("\(current.size) → \(file.relativePath(below: goalFolder))") }
        } else if isWatching {
            // Nothing waits for an end that only ⌃C brings.
            guard paper.finish() != nil else { say("\(input?.name ?? "") has \(paper.lack)"); paper = Paper(kind); return }
            if case .file(let url) = goal { try write(paper.finish()!, to: url); say("\(paper.size) added to \(url.lastPathComponent)") }
            if copies { copy(paper.plain) } else if case .window = goal, !streams { Command.put(paper.finish()!) }
            paper = Paper(kind)
        }
    }

    /// What was begun is left out of a folder. In one file the others stay.
    func giveUp() { (current, currentFile, toSave) = (nil, nil, []) }

    /// One picture, or one document, is one capture. The app decides whether it may be saved, by the same rules as for any other.
    private func saveInHistory() throws {
        let pages = toSave, most = pages.map(\.count).max() ?? 0
        toSave = []
        // Each page in all the ways it was read, and a page that has fewer of them by its last.
        let ways = (0..<most).map { k in pages.map { $0.indices.contains(k) ? $0[k] : $0.last ?? "" }.filter { !$0.isEmpty }.joined(separator: "\n") }
        guard let text = ways.first, !text.isEmpty else { return }
        if try Errand.run(["save"], save: ["text": text, "judged": Array(ways.dropFirst()), "quiet": isQuiet]) != 0 { hasFailed = true }
    }

    private var goalFolder: URL { if case .folder(let u) = goal { return u }; return URL(fileURLWithPath: ".") }

    // MARK: At the end

    /// Whether all went well.
    func finish() throws -> Bool {
        Command.progress(nil)
        switch goal {
        case .folder(let folder):
            if count > 0 { say("\(counted(count, "file")) → \(folder.relativePath)/") }
            if leftAlone > 0 { say("\(counted(leftAlone, "file is", "files are")) there already and stayed as \(leftAlone == 1 ? "it was" : "they were"). --replace writes over \(leftAlone == 1 ? "it" : "them").") }
            if copies, !copied.isEmpty { copy(copied.filter { !$0.isEmpty }.joined(separator: "\n\n")) }
            return leftAlone == 0 && !hasFailed
        case .file(let url):
            guard count > 0 else { return false }
            guard let data = paper.finish() else { throw Complaint("there is \(paper.lack), so \(url.lastPathComponent) wasn’t written") }
            try write(data, to: url)
            say(adds ? "\(paper.size) added to \(url.lastPathComponent)" : "\(paper.size) → \(url.lastPathComponent)")
            if copies { copy(paper.plain) }
        case .window:
            guard count > 0 else { return false }
            if copies {
                guard let data = paper.finish() else { throw Complaint("there is \(paper.lack), so nothing was copied") }
                copy(kind == .text ? paper.plain : String(decoding: data, as: UTF8.self).trimmingCharacters(in: .newlines))
            } else if !streams {
                guard let data = paper.finish() else { throw Complaint("there is \(paper.lack)") }
                Command.put(data)
            }
        }
        return !hasFailed
    }

    private func copy(_ text: String) {
        guard !text.isEmpty else { return }
        let before = adds ? Place.clipboard.string(forType: .string) ?? "" : ""
        Clipboard.copy(before.isEmpty ? text : before + Preferences.shared.joiner.string + text)
        say("Copied \(counted(text.split(separator: "\n").count, "line")).")
    }

    private func write(_ data: Data, to url: URL) throws {
        try Self.write(data, to: url, adds: adds, replaces: replaces, apart: kind != .csv && kind != .tsv)
        written.insert(url.resolvingSymlinksInPath().path)
    }

    /// `apart` puts an empty line before what is added.
    private static func write(_ data: Data, to url: URL, adds: Bool, replaces: Bool, apart: Bool) throws {
        let file = url.resolvingSymlinksInPath(), isThere = FileManager.default.fileExists(atPath: file.path)
        guard isThere, !isOrdinary(url) || adds else { return try data.write(to: file, options: replaces ? .atomic : .withoutOverwriting) }
        let handle = try isOrdinary(url) ? FileHandle(forUpdating: url) : FileHandle(forWritingTo: url)
        defer { try? handle.close() }
        if isOrdinary(url) {
            let size = try handle.seekToEnd()
            if size > 0 {
                try handle.seek(toOffset: size - 1)
                let isEnded = try handle.read(upToCount: 1) == Data("\n".utf8)
                try handle.write(contentsOf: Data(((isEnded ? "" : "\n") + (apart ? "\n" : "")).utf8))
            }
        }
        try handle.write(contentsOf: data)
    }

    /// For text that comes from the app. Looked at before anything is asked of it.
    static func check(_ path: String, adds: Bool, replaces: Bool) throws {
        var isFolder: ObjCBool = false
        let url = URL(fileURLWithPath: path), isThere = FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder)
        if adds, replaces { throw Complaint(typed: "--add and --replace don’t go together") }
        if isFolder.boolValue || path.hasSuffix("/") { throw Complaint("\(path) is a folder, and this goes into one file") }
        if isThere, !adds, !replaces, isOrdinary(url) { throw Complaint("\(path) is there already. --replace writes over it, --add goes on at its end") }
        guard FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) else { throw Complaint("there is no folder \(url.deletingLastPathComponent().relativePath)") }
    }
    static func store(_ data: Data, _ path: String, adds: Bool, replaces: Bool) throws { try write(data, to: URL(fileURLWithPath: path), adds: adds, replaces: replaces, apart: true) }
}

private extension URL {
    func relativePath(below folder: URL) -> String {
        let a = standardizedFileURL.path, b = folder.standardizedFileURL.path + "/"
        return a.hasPrefix(b) ? String(a.dropFirst(b.count)) : a
    }
}

/// Everything that goes into one file, in its own way of writing. For the command, and for the window to choose what to read.
final class Paper {
    private let kind: Keep.Kind
    private struct File { var name: String, isDocument: Bool, pieces: [(number: Int, text: String)] = [], keepsBreaks = true, lines: [[String: Any]] = [] }
    private var files: [File] = [], tables: [[[String]]] = [], document: PagePrinter?, parts: [Part] = []
    private(set) var piecesHere = 0
    init(_ kind: Keep.Kind) { self.kind = kind }

    func begin(_ name: String, _ isDocument: Bool) { files.append(File(name: name, isDocument: isDocument)); piecesHere = 0 }

    func add(_ piece: Piece) {
        if !piece.text.isEmpty { piecesHere += 1 }
        let i = files.count - 1
        files[i].pieces.append((piece.number, piece.text))
        files[i].keepsBreaks = piece.options.keepLineBreaks
        switch kind {
        case .text, .markdown: break
        case .word: parts += piece.result.parts(piece.options) ?? [.text(piece.text)]
        case .csv, .tsv: tables += piece.result.page.tables(piece.options.polish)
        case .json: files[i].lines.append(described(piece, files[i]))
        case .pdf: if document == nil { document = PagePrinter() }; document?.add(piece)
        }
    }

    /// The text of all of them, one after the other.
    var plain: String { files.map(text).filter { !$0.isEmpty }.joined(separator: "\n\n") }
    private func text(_ f: File) -> String { f.pieces.map(\.text).filter { !$0.isEmpty }.joined(separator: f.keepsBreaks && kind != .markdown ? "\n" : "\n\n") }

    /// What isn't there when `finish` has nothing to give.
    var lack: String { kind == .csv || kind == .tsv ? "no table" : "no text" }

    var size: String {
        if kind == .csv || kind == .tsv { return "\(counted(tables.count, "table")), \(counted(tables.reduce(0) { $0 + $1.count }, "row"))" }
        let pages = files.filter(\.isDocument).reduce(0) { $0 + $1.pieces.count }
        if pages > 0, files.allSatisfy(\.isDocument) { return counted(pages, "page") }
        return files.count > 1 ? counted(files.count, "picture") : counted(plain.split(separator: "\n").count, "line")
    }

    func finish() -> Data? {
        switch kind {
        case .text: return plain.isEmpty ? nil : Data((plain + "\n").utf8)
        case .markdown:
            // Several pictures in one file: each under its name.
            let all = files.map { (name: $0.name, text: text($0)) }.filter { !$0.text.isEmpty }
            return all.isEmpty ? nil : Data((all.map { files.count > 1 ? "## \($0.name)\n\n\($0.text)" : $0.text }.joined(separator: "\n\n") + "\n").utf8)
        case .csv, .tsv:
            let style = kind == .csv ? TableStyle.csv : .tabs
            return tables.isEmpty ? nil : Data((tables.map(style.written).joined(separator: "\n\n") + "\n").utf8)
        case .json:
            // One picture is one thing. The pages of a document, or several pictures, are a list.
            let all = files.flatMap(\.lines), whole: Any = files.count == 1 && !files[0].isDocument && all.count == 1 ? all[0] : all
            guard let data = try? JSONSerialization.data(withJSONObject: whole, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]) else { return nil }
            // Lists of numbers on one line. Inside a text there are no line breaks, only \n.
            return Data((String(decoding: data, as: UTF8.self).replacingOccurrences(of: #"(?<=[\[,0-9])\n\s*(?=-?[0-9]+,?\n|\](?<=[0-9]\n {1,40}\]))"#, with: " ", options: .regularExpression) + "\n").utf8)
        case .word: return plain.isEmpty ? nil : WordFile.data(parts.filter { $0 != .text("") })
        case .pdf: return document?.finish()
        }
    }

    private func described(_ piece: Piece, _ file: File) -> [String: Any] {
        let turned = piece.result.page.turnedIn
        func box(_ b: CGRect) -> [Int] {
            let b = turned.map { CGRect(x: $0.width - b.maxX, y: $0.height - b.maxY, width: b.width, height: b.height) } ?? b
            return [b.minX, b.minY, b.width, b.height].map { Int($0.rounded()) }
        }
        var all: [String: Any] = ["file": file.name, "size": [Int(piece.size.width), Int(piece.size.height)], "text": piece.text]
        all["lines"] = piece.result.placed.lines.map { ["text": $0.text, "box": box($0.bounds), "sure": NSDecimalNumber(string: String(format: "%.2f", min(1, max(0, $0.confidence))))] as [String: Any] }
        if !piece.result.codes.isEmpty { all["codes"] = piece.result.codes.map { ["text": $0.text, "box": box($0.bounds)] as [String: Any] } }
        if file.isDocument { all["page"] = piece.number }
        return all
    }
}

/// Writes pages as they look, with their text over them, unseen, to search and to select.
private final class PagePrinter {
    private let data = NSMutableData()
    private var context: CGContext?
    private var source: (data: Data, file: PDFDocument?)?

    func add(_ piece: Piece) {
        var size: CGSize
        if let page = piece.sheet {
            let box = page.getBoxRect(.cropBox)
            size = page.rotationAngle % 180 != 0 ? CGSize(width: box.height, height: box.width) : box.size
        } else {
            let facts = CGImageSourceCreateWithData(piece.data as CFData, nil).flatMap { CGImageSourceCopyPropertiesAtIndex($0, 0, nil) as? [CFString: Any] }
            let dots = (facts?[kCGImagePropertyDPIWidth] as? Double).flatMap { (72...1200).contains($0) ? $0 : nil } ?? 144
            size = CGSize(width: piece.size.width * 72 / dots, height: piece.size.height * 72 / dots)
        }
        let most = max(size.width, size.height) / 14_400  // No larger page is allowed.
        if most > 1 { size = CGSize(width: size.width / most, height: size.height / most) }
        var box = CGRect(origin: .zero, size: size)
        if context == nil { context = CGDataConsumer(data: data).flatMap { CGContext(consumer: $0, mediaBox: &box, nil) } }
        guard let c = context else { return }
        c.beginPDFPage([kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary)
        defer { c.endPDFPage() }
        c.saveGState()
        if let page = piece.sheet {
            c.concatenate(page.getDrawingTransform(.cropBox, rect: box, rotate: 0, preserveAspectRatio: true))
            c.drawPDFPage(page)
        } else { c.draw(Self.light(piece.image, piece.data), in: box) }
        c.restoreGState()
        // A page that has text of its own keeps that, or everything would be found twice.
        if let page = piece.sheet {
            if source?.data != piece.data { source = (piece.data, PDFDocument(data: piece.data)) }
            if !(source?.file?.page(at: page.pageNumber - 1)?.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return }
        }
        write(piece.result.placed, on: c, size, size.width / piece.size.width)
    }

    /// A photo stays a photo. Without this, its pages would be many times larger than the file they come from.
    private static func light(_ image: CGImage, _ data: Data) -> CGImage {
        guard let type = CGImageSourceCreateWithData(data as CFData, nil).flatMap(CGImageSourceGetType) as String?, [UTType.jpeg.identifier, UTType.heic.identifier, "public.heif"].contains(type),
              let packed = NSBitmapImageRep(cgImage: image).representation(using: .jpeg, properties: [.compressionFactor: 0.8]), let provider = CGDataProvider(data: packed as CFData) else { return image }
        return CGImage(jpegDataProviderSource: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) ?? image
    }

    private func write(_ page: Page, on c: CGContext, _ size: CGSize, _ scale: CGFloat) {
        c.saveGState()
        defer { c.restoreGState() }
        // Upside down, the lines lie as if the picture had been turned.
        if page.turnedIn != nil { c.translateBy(x: size.width, y: size.height); c.rotate(by: .pi) }
        c.setTextDrawingMode(.invisible)
        for line in page.lines where !line.text.isEmpty && line.bounds.width > 1 && line.bounds.height > 1 {
            let b = CGRect(x: line.bounds.minX * scale, y: size.height - line.bounds.maxY * scale, width: line.bounds.width * scale, height: line.bounds.height * scale)
            let font = CTFontCreateUIFontForLanguage(.system, b.height * 0.8, nil) as Any  // Never seen, only as large as the line.
            let text = CTLineCreateWithAttributedString(NSAttributedString(string: line.text, attributes: [.font: font]))
            let width = CTLineGetTypographicBounds(text, nil, nil, nil)
            guard width > 0 else { continue }
            c.saveGState()
            c.translateBy(x: b.minX, y: b.minY + b.height * 0.2)
            c.scaleBy(x: b.width / width, y: 1)
            c.textPosition = .zero
            CTLineDraw(text, c)
            c.restoreGState()
        }
    }

    func finish() -> Data? {
        guard let context else { return nil }
        context.closePDF()
        self.context = nil
        return data as Data
    }
}
