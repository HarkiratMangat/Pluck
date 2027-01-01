import AppKit
import PluckCore
import UniformTypeIdentifiers

/// A page of a document, or a picture.
struct FileSheet: Identifiable {
    /// What it is drawn from. A document whose password is missing is one sheet with a lock on it.
    enum Source { case page(CGPDFDocument, Int), picture(Data), locked(CGPDFDocument) }
    let id: Int, file: Int, number: Int, source: Source
    /// Width by height, upright.
    let shape: CGFloat
    /// The same one, also when a document before it was unlocked and its number has changed.
    var key: String { "\(file) \(number) \(isLocked)" }

    private static let press = NSLock()
    /// Runs in the background: a large photo takes a moment.
    func draw(_ most: CGFloat? = nil) -> CGImage? {
        switch source {
        // One after the other: macOS doesn't promise that a document can be drawn from two places at a time.
        case .page(let file, let n): Self.press.withLock { file.page(at: n).flatMap { ImageFile.draw($0, most: most ?? 2800) } }
        case .picture(let data): most.flatMap { ImageFile.small(data, $0) } ?? ImageFile.load(data)
        case .locked: nil
        }
    }
    var isLocked: Bool { if case .locked = source { true } else { false } }
}

/// What is read from some files: which pages, and which parts of them. Everything to begin with.
@MainActor
final class SheetDesk: ObservableObject {
    struct File { var name: String, data: Data, isDocument: Bool }
    /// A whole sheet, or a box on it, in parts of its width and height from the top left.
    struct Part: Hashable { var sheet: Int, box: CGRect? = nil }
    struct Read { var result: Result, size: CGSize }

    private(set) var files: [File] = []
    @Published private(set) var sheets: [FileSheet] = []
    @Published private(set) var now = 0
    @Published private(set) var chosen: Set<Int> = []
    @Published private(set) var boxes: [Int: [CGRect]] = [:]
    @Published var joinsLines = !Preferences.shared.keepLineBreaks
    @Published private(set) var read: [Part: Read] = [:]
    /// While everything that is chosen is read at once, to copy or save it: how far that is.
    @Published private(set) var working: (done: Int, all: Int)?
    @Published private(set) var problem: String?
    private var failed: Set<Part> = [], reading: Task<Void, Never>?, final: Task<Void, Never>?
    private let model = Preferences.shared.model, language = Preferences.shared.language, codes = Preferences.shared.readsCodes
    /// So many pages are read ahead, to show their text. The others only when they are wanted: a book would keep the Mac busy for minutes.
    static let ahead = 12

    init(_ urls: [URL]) { for url in urls { if let data = try? Data(contentsOf: url) { add(data, url.lastPathComponent) } }; begin() }
    init(_ data: Data, _ name: String) { add(data, name); begin() }

    private func add(_ data: Data, _ name: String) {
        let n = files.count
        if let file = ImageFile.document(in: data) {
            files.append(File(name: name, data: data, isDocument: true))
            if !file.isUnlocked, !file.unlockWithPassword("") { sheets.append(FileSheet(id: sheets.count, file: n, number: 1, source: .locked(file), shape: 0.75)) } else { add(file, n) }
        } else if let size = ImageFile.size(data) {
            files.append(File(name: name, data: data, isDocument: false))
            sheets.append(FileSheet(id: sheets.count, file: n, number: 1, source: .picture(data), shape: size.width / size.height))
        }
    }
    private func add(_ file: CGPDFDocument, _ n: Int) {
        for i in 0..<file.numberOfPages {
            guard let page = file.page(at: i + 1) else { continue }
            let box = page.getBoxRect(.cropBox), isTurned = page.rotationAngle % 180 != 0
            guard box.width > 0, box.height > 0 else { continue }
            sheets.append(FileSheet(id: sheets.count, file: n, number: i + 1, source: .page(file, i + 1), shape: isTurned ? box.height / box.width : box.width / box.height))
        }
    }
    private func begin() { chosen = Set(sheets.filter { !$0.isLocked }.map(\.id)); look() }

    /// False when that isn't it.
    func unlock(_ password: String) -> Bool {
        guard sheets.indices.contains(now), case .locked(let file) = sheets[now].source, file.unlockWithPassword(password) else { return false }
        // Its pages come in its place, and everything is numbered anew. Nothing else can have been read or chosen differently of it yet.
        let old = sheets, at = now, kept = chosen, keptBoxes = boxes, keptReads = read
        sheets = []; chosen = []; boxes = [:]; read = [:]
        var places: [Int: Int] = [:]
        for s in old {
            if s.id == at { let first = sheets.count; add(file, s.file); chosen.formUnion(first..<sheets.count); now = first } else {
                places[s.id] = sheets.count
                sheets.append(FileSheet(id: sheets.count, file: s.file, number: s.number, source: s.source, shape: s.shape))
            }
        }
        for (a, b) in places { if kept.contains(a) { chosen.insert(b) }; boxes[b] = keptBoxes[a]; for (part, r) in keptReads where part.sheet == a { read[Part(sheet: b, box: part.box)] = r } }
        failed = []
        look()
        return true
    }

    // MARK: Choosing

    var isDocument: Bool { files.count == 1 && files[0].isDocument && !(sheets.first?.isLocked ?? true) }
    var title: String { files.count == 1 ? files[0].name : "\(files.count) files" }
    private var unit: String { files.contains(where: \.isDocument) ? "page" : "picture" }
    private var all: [Int] { sheets.filter { !$0.isLocked }.map(\.id) }

    func show(_ n: Int) { if sheets.indices.contains(n) { now = n; look() } }
    func tick(_ n: Int) { if chosen.remove(n) == nil, !sheets[n].isLocked { chosen.insert(n) }; look() }
    func chooseAll() { chosen = Set(all); boxes = [:]; look() }
    func chooseNone() { chosen = []; look() }
    /// The first box while all pages are chosen means this page, and not the others as well.
    func add(_ box: CGRect, on n: Int) {
        if chosen.count == all.count, boxes.isEmpty { chosen = [n] } else { chosen.insert(n) }
        boxes[n, default: []].append(box)
        look()
    }
    func remove(_ i: Int, on n: Int) { boxes[n]?.remove(at: i); if boxes[n]?.isEmpty == true { boxes[n] = nil }; look() }

    /// The pages as they are typed: "2-5,9", or "all".
    var pages: String {
        if chosen.count == all.count { return "all" }
        return spans("-", ",")
    }
    private func spans(_ to: String, _ and: String) -> String {
        var runs: [ClosedRange<Int>] = []
        for n in chosen.sorted().map({ sheets[$0].number }) { if let last = runs.last, last.upperBound == n - 1 { runs[runs.count - 1] = last.lowerBound...n } else { runs.append(n...n) } }
        return runs.map { $0.count == 1 ? "\($0.lowerBound)" : "\($0.lowerBound)\(to)\($0.upperBound)" }.joined(separator: and)
    }
    /// False when those aren't pages of it.
    func choose(_ typed: String) -> Bool {
        let word = typed.trimmingCharacters(in: .whitespaces).lowercased()
        if word == "all" { chosen = Set(all); look(); return true }
        guard let found = try? Pages(word).among(sheets.count) else { return false }
        chosen = Set(found.map { $0 - 1 })
        if let first = chosen.min(), !chosen.contains(now) { now = first }
        look()
        return true
    }

    var summary: (title: String, detail: String) {
        guard !chosen.isEmpty else { return all.isEmpty ? ("Locked", "Type its password to read it.") : ("Nothing chosen", all.count > 1 ? "Tick a \(unit), or draw a box on one." : "Draw a box on it, or press All.") }
        let marked = chosen.filter { boxes[$0] != nil }, count = marked.reduce(0) { $0 + boxes[$1]!.count }
        if count > 0 {
            let whole = chosen.count - marked.count
            return (counted(count, "box", "boxes") + (whole > 0 ? " and \(counted(whole, "whole \(unit)"))" : ""), "Of a \(unit) with boxes, only the boxes are read, in their order.")
        }
        let locked = sheets.first(where: \.isLocked).map { files[$0.file].name }
        let hint = locked.map { "\($0) still needs its password." } ?? "Drag on the \(unit) to read only a part."
        if chosen.count == all.count, locked == nil { return (all.count == 1 ? "All of it" : "Everything, \(counted(all.count, unit))", hint) }
        return (isDocument ? (chosen.count == 1 ? "Page " : "Pages ") + spans("–", ", ") : counted(chosen.count, unit), hint)
    }

    // MARK: Reading

    private func parts(of n: Int) -> [Part] { boxes[n].map { $0.map { Part(sheet: n, box: $0) } } ?? [Part(sheet: n)] }
    private var wanted: [Part] { chosen.sorted().flatMap(parts) }
    /// How many of them aren't read ahead.
    var later: Int { max(0, wanted.count - Self.ahead) }
    var isReading: Bool { wanted.prefix(Self.ahead).contains { read[$0] == nil && !failed.contains($0) } }

    /// What is looked at comes first, then the rest in their order.
    private func look() {
        problem = nil
        guard reading == nil, final == nil else { return }
        reading = Task { [weak self] in
            while let self, !Task.isCancelled, let next = self.next() { await self.read(next) }
            self?.reading = nil
        }
    }
    private func next() -> Part? {
        func isOpen(_ p: Part) -> Bool { read[p] == nil && !failed.contains(p) }
        if chosen.contains(now), let here = parts(of: now).first(where: isOpen) { return here }
        return wanted.prefix(Self.ahead).first(where: isOpen)
    }
    private func read(_ part: Part) async {
        let sheet = sheets[part.sheet], model = model, language = language, codes = codes
        do {
            let found: Read? = try await Task.detached(priority: .userInitiated) {
                guard let image = sheet.draw() else { return nil }
                let whole = CGRect(x: 0, y: 0, width: image.width, height: image.height)
                let area = part.box.map { CGRect(x: $0.minX * whole.width, y: $0.minY * whole.height, width: $0.width * whole.width, height: $0.height * whole.height).integral.intersection(whole) }
                if let area, area.width < 4 || area.height < 4 { return nil }
                let seen = area.flatMap(image.cropping) ?? image
                async let others = MacReader.shared.look(at: seen)
                var result = try await Reader.shared.read(image, area: area, model: model, language: language, codes: codes)
                let more = await others
                await result.improve(with: seen, seen: more, from: result.shift)
                return Read(result: result, size: CGSize(width: seen.width, height: seen.height))
            }.value
            // A document may have been unlocked in the meantime, and then this number is another page.
            guard !Task.isCancelled, sheets.indices.contains(part.sheet), sheets[part.sheet].key == sheet.key else { return }
            if let found { read[part] = found } else { failed.insert(part) }
        } catch { if !(error is CancellationError) { failed.insert(part); problem = error.localizedDescription } }
    }
    func stop() { reading?.cancel(); final?.cancel(); (reading, final, working) = (nil, nil, nil) }

    // MARK: The text

    private var options: TextOptions { var o = Preferences.shared.textOptions; o.keepLineBreaks = !joinsLines; return o }
    /// Of what is read already, as it will be copied.
    var text: String { text { $0.text(self.options) } }
    private func text(_ written: (Result) -> String) -> String {
        let isBroken = options.keepLineBreaks
        return files.indices.map { f in
            sheets.filter { $0.file == f && chosen.contains($0.id) }.map { s in
                parts(of: s.id).compactMap { read[$0].map { written($0.result) } }.filter { !$0.isEmpty }.joined(separator: "\n\n")
            }.filter { !$0.isEmpty }.joined(separator: isBroken && boxes.isEmpty ? "\n" : "\n\n")
        }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    /// And as it stood each time before something was changed on it, for the rules of History.
    private var judged: [String] {
        var untouched = options
        (untouched.tables, untouched.polish, untouched.fencesCode) = (.text, Polish(), false)
        let steps = read.values.map(\.result.earlier.count).max() ?? 0
        return [text { $0.text(untouched) }] + (0..<steps).map { k in text { r in var r = r; if r.earlier.indices.contains(k) { r.page = r.earlier[k] }; return r.text(untouched) } }
    }

    /// Reads what is missing, and then does it.
    private func finish(_ more: [Part] = [], then act: @escaping () -> Void) {
        guard final == nil, !chosen.isEmpty else { return }
        let parts = wanted + more
        final = Task { [weak self] in
            guard let self else { return }
            // What is being read already is not read twice.
            self.reading?.cancel()
            await self.reading?.value
            for (i, part) in parts.enumerated() where !Task.isCancelled && self.read[part] == nil && !self.failed.contains(part) {
                self.working = (i, parts.count)
                await self.read(part)
            }
            guard !Task.isCancelled else { return }
            (self.working, self.final) = (nil, nil)
            act()
        }
    }
    func cancelFinish() { final?.cancel(); (final, working) = (nil, nil); look() }

    /// On the clipboard and in History, as any other capture. `done` gets false when there was nothing.
    func copy(_ done: @escaping (Bool) -> Void) {
        finish { [self] in
            let results = wanted.compactMap { read[$0]?.result }
            guard let first = results.first, !text.isEmpty else { problem = "There is no text in what you chose."; return done(false) }
            let one = results.count == 1 ? first : CaptureController.joined(results)
            done(Delivery.deliver(one, intent: Intent(source: .image), near: nil, owners: nil, as: (text, judged)) != nil)
        }
    }

    /// A searchable PDF is made of whole pages, boxes or not.
    func save(_ kind: Keep.Kind, to url: URL, _ done: @escaping (Bool) -> Void) {
        finish(kind == .pdf ? chosen.sorted().map { Part(sheet: $0) } : []) { [self] in
            let paper = Paper(kind), options = options
            for (f, file) in files.enumerated() {
                let mine = sheets.filter { $0.file == f && chosen.contains($0.id) }
                guard !mine.isEmpty else { continue }
                paper.begin(file.name, file.isDocument)
                for s in mine {
                    for part in kind == .pdf ? [Part(sheet: s.id)] : parts(of: s.id) {
                        guard let r = read[part] else { continue }
                        // Only a PDF shows the picture again, and only then it is worth its memory.
                        guard let image = kind == .pdf ? s.draw() : Self.dot else { continue }
                        var page: CGPDFPage?
                        if case .page(let d, let n) = s.source { page = d.page(at: n) }
                        paper.add(Piece(number: s.number, result: r.result, text: r.result.text(options), options: options, size: r.size, image: image, sheet: page, data: file.data, judged: []))
                    }
                }
            }
            guard let data = paper.finish() else { problem = "There is \(paper.lack) in what you chose, so nothing was saved."; return done(false) }
            do { try data.write(to: url, options: .atomic) } catch { problem = error.localizedDescription; return done(false) }
            Chime.play(Preferences.shared.sound)
            ResultCard.shared.show(.note("\(url.lastPathComponent) saved", paper.size, .done, Ink.green), near: nil)
            done(true)
        }
    }
    private static let dot = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
}
