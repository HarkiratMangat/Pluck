import AppKit
import PluckCore
import UniformTypeIdentifiers

/// Reading pictures from Terminal: which ones, how, and where the text goes.
struct ReadJob {
    enum Origin { case files, clipboard, watch, lastArea }
    private let origin: Origin
    private var names: [String], pages: Pages?, entersFolders = false
    private var readsFormula = false, readsOnlyCodes = false, readsCodes: Bool, model: Model, language: Language
    private var options: TextOptions
    private let keep: Keep
    private var hasFailed = false

    // MARK: What was asked for

    /// The switches of Settings, Text and Clean Up, by the names they have here. Off means that something is left out.
    static let either: [(name: String, set: (inout TextOptions, Bool) -> Void)] = [
        ("line-breaks", { $0.keepLineBreaks = $1 }), ("indentation", { $0.keepIndentation = $1 }),
        ("emoji", { $0.polish.removesEmoji = !$1 }), ("symbols", { $0.polish.removesSymbols = !$1 }), ("bullets", { $0.polish.removesBullets = !$1 }),
        ("blank-lines", { $0.polish.removesBlankLines = !$1 }), ("plain-punctuation", { $0.polish.plainPunctuation = $1 }),
        ("sentence-capitals", { $0.polish.capitalisesSentences = $1 }), ("calm-capitals", { $0.polish.calmsCapitals = $1 }),
        ("line-numbers", { $0.polish.removesLineNumbers = !$1 }), ("prompts", { $0.polish.removesPrompts = !$1 }), ("link-tracking", { $0.polish.removesTracking = !$1 }), ("footnotes", { $0.polish.removesNotes = !$1 }),
        ("replacements", { if !$1 { $0.polish.replacements = [] } }),
    ]

    init(_ arguments: [String], from origin: Origin) async throws {
        let typed = try Typed(arguments, .read)
        self.origin = origin
        let asked = await MainActor.run { let p = Preferences.shared; return (p.model, p.language, p.readsCodes, p.textOptions, p.usesExtraReader) }
        (model, language, readsCodes, options) = (asked.0, asked.1, asked.2, asked.3)
        names = typed.names
        switch origin {
        case .files: if names.isEmpty { names = ["-"] }
        case .clipboard: if let odd = names.first { throw Complaint(typed: "pluck clipboard reads what you copied, so \(odd) is one too many. Try pluck help") }
        case .lastArea: if let odd = names.first { throw Complaint(typed: "pluck capture --last takes no \(odd)") }
        case .watch: guard names.count == 1 else { throw Complaint(typed: "pluck watch needs one folder, such as pluck watch ~/Desktop") }
        }
        pages = try typed["pages"].map(Pages.init)
        entersFolders = typed.has("subfolders")
        (readsFormula, readsOnlyCodes) = (typed.has("formula"), typed.has("codes"))
        if readsFormula, readsOnlyCodes { throw Complaint(typed: "--formula and --codes don’t go together") }
        if readsFormula, !FormulaReader.isHere { throw Complaint("formulas need a model that isn’t here yet. Get it: pluck models get formulas") }

        if typed.has("accurate"), typed.has("fast") { throw Complaint(typed: "--accurate and --fast don’t go together") }
        if typed.has("accurate") { model = .balanced }
        if typed.has("fast") { model = .fast }
        if let word = typed["language"], word.lowercased() != "automatic" {
            let tongue = try Self.tongue(word)
            if tongue.needsAccurate, typed.has("fast") { throw Complaint("\(tongue.name) can only be read with --accurate") }
            if tongue.needsAccurate { model = .balanced }
            language = tongue.language
        } else if typed["language"] != nil { language = .automatic }
        ExtraReader.forNow = (typed.isOn("handwriting") ?? asked.4, model)
        readsCodes = readsOnlyCodes || typed.isOn("read-codes") ?? readsCodes

        keep = try Keep(typed, isWatching: origin == .watch)
        if let word = typed["tables"] {
            guard let style = TableStyle(rawValue: word.lowercased()) else { throw Complaint(typed: "--tables can be text, tabs, csv, markdown, bullets or json") }
            options.tables = style
        } else if keep.kind == .markdown { options.tables = .markdown }
        options.fencesCode = keep.kind == .markdown
        for x in Self.either { if let on = typed.isOn(x.name) { x.set(&options, on) } }
    }

    static func tongue(_ word: String) throws -> Tongue {
        func same(_ a: String, _ b: String) -> Bool { a.compare(b, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        if let t = Tongue.all.first(where: { same($0.name, word) || same($0.own, word) || same($0.code, word) }) { return t }
        let near = Tongue.all.filter { $0.name.range(of: word, options: [.caseInsensitive, .diacriticInsensitive, .anchored]) != nil }
        if near.count == 1 { return near[0] }
        throw Complaint(typed: near.isEmpty ? "there is no language called \(word). pluck languages shows them all" : "\(word) could be \(near.map(\.name).joined(separator: " or "))")
    }

    // MARK: Doing it

    mutating func run() async throws -> Int32 {
        EmojiTable.folder = await MainActor.run { History.folder }
        EmojiTable.maker = Bundle.main.executableURL
        switch origin {
        case .clipboard: for input in try Self.copied() { await read(input) }
        case .files: for name in names { try await readAll(name) }
        case .watch: try await watch(names[0])
        case .lastArea: await read(Input(image: try await LastArea.picture(), name: "the last area", place: "Last area"))
        }
        return try keep.finish() && !hasFailed ? 0 : 1
    }

    private static func copied() throws -> [Input] {
        let board = Place.clipboard
        if let files = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !files.isEmpty {
            return files.map { Input(url: $0, name: $0.lastPathComponent, place: $0.lastPathComponent) }
        }
        let type = ([.pdf] + (board.types ?? []).filter { NSImage.imageTypes.contains($0.rawValue) }).first { board.types?.contains($0) == true }
        guard let type, let data = board.data(forType: type) else { throw Complaint("there is no picture on the clipboard") }
        return [Input(data: data, name: "the clipboard", place: "Clipboard")]
    }

    private mutating func readAll(_ name: String) async throws {
        if name == "-" {
            guard let data = try? FileHandle.standardInput.readToEnd(), !data.isEmpty else { return fail("the input is empty") }
            return await read(Input(data: data, name: "the input", place: "Text"))
        }
        let url = URL(fileURLWithPath: name)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isFolder) else { return fail("\(name) can’t be opened") }
        guard isFolder.boolValue else { return await read(Input(url: url, name: name, place: url.lastPathComponent)) }
        let found = Self.pictures(in: url, entersFolders)
        if found.isEmpty { return fail("there are no pictures in \(name)" + (entersFolders ? "" : ". --subfolders looks in the folders inside it too")) }
        for (i, file) in found.enumerated() {
            if found.count > 1, keep.isQuietWhileReading { Command.progress("\(i + 1) of \(found.count)  \(file.place)") }
            await read(file)
        }
    }

    /// In the order Finder shows them by name. What is hidden or inside a package is left alone.
    static func pictures(in folder: URL, _ deep: Bool) -> [Input] {
        let walk = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey], options: deep ? [.skipsHiddenFiles, .skipsPackageDescendants] : [.skipsHiddenFiles, .skipsSubdirectoryDescendants])
        let root = folder.standardizedFileURL.pathComponents.count
        return (walk?.allObjects as? [URL] ?? []).filter { isPicture($0) && (try? $0.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true }
            .map { Input(url: $0, name: $0.relativePath, place: $0.standardizedFileURL.pathComponents.dropFirst(root).joined(separator: "/")) }
            .sorted { $0.place.localizedStandardCompare($1.place) == .orderedAscending }
    }
    static func isPicture(_ url: URL) -> Bool { UTType(filenameExtension: url.pathExtension).map { $0.conforms(to: .image) || $0.conforms(to: .pdf) } ?? false }

    private mutating func fail(_ text: String) { Command.complain(text); hasFailed = true }

    private mutating func read(_ input: Input) async {
        guard let data = input.image != nil ? Data() : input.data ?? input.url.flatMap({ try? Data(contentsOf: $0) }) else { return fail("\(input.name) can’t be opened") }
        guard input.image != nil || !data.isEmpty else { return fail("\(input.name) is empty") }
        do {
            let sheets = if let image = input.image { (all: [Sheet(number: 1, page: nil) { image }], isDocument: false) } else { try self.sheets(in: data, input.name) }
            guard try keep.begin(input, isDocument: sheets.isDocument) else { return }
            var image: CGImage?
            for (i, sheet) in sheets.all.enumerated() {
                if sheets.all.count > 1, keep.isQuietWhileReading { Command.progress("\(input.place), page \(i + 1) of \(sheets.all.count)") }
                image = sheet.draw()
                guard let image else { fail("\(input.name), page \(sheet.number) can’t be drawn"); continue }
                let result = try await read(image)
                keep.take(Piece(number: sheet.number, result: result, text: text(of: result), options: options, size: CGSize(width: image.width, height: image.height), image: image, sheet: sheet.page, data: data, judged: keep.saves ? judged(result) : []))
            }
            try keep.end()
        } catch {
            keep.giveUp()
            let why = (error as? Complaint)?.text ?? error.localizedDescription
            fail(why.hasPrefix("it ") ? "\(input.name) \(why.dropFirst(3))" : "\(input.name): \(why)")
        }
    }

    private func read(_ image: CGImage) async throws -> Result {
        if readsFormula { return try await FormulaReader.result(image, model: model, language: language) }
        async let seen = readsOnlyCodes ? [] : MacReader.shared.look(at: image)
        var result = try await Reader.shared.read(image, model: model, language: language, codes: readsCodes)
        let found = await seen
        if !readsOnlyCodes { await result.improve(with: image, seen: found) }
        return result
    }

    private func text(of result: Result) -> String {
        Command.harmless(result.formula ?? (readsOnlyCodes ? result.codes.map(\.text).joined(separator: "\n") : result.text(options)))
    }

    private func judged(_ result: Result) -> [String] {
        var untouched = options
        (untouched.tables, untouched.polish, untouched.fencesCode) = (.text, Polish(), false)
        return [text(of: result), result.text(untouched)] + result.earlier.map { page in var r = result; r.page = page; return r.text(untouched) }
    }

    private struct Sheet { var number: Int, page: CGPDFPage?, draw: () -> CGImage? }
    private func sheets(in data: Data, _ name: String) throws -> (all: [Sheet], isDocument: Bool) {
        if let file = ImageFile.document(in: data) {
            if !file.isUnlocked { try unlock(file, name) }
            guard file.numberOfPages > 0 else { throw Complaint("it has no pages") }
            let wanted = try pages?.among(file.numberOfPages) ?? Array(1...file.numberOfPages)
            return (wanted.map { n in Sheet(number: n, page: file.page(at: n)) { file.page(at: n).flatMap { ImageFile.draw($0) } } }, true)
        }
        let several = ImageFile.pages(in: data)
        if several.count > 1 { return (try (pages?.among(several.count) ?? Array(1...several.count)).map { n in Sheet(number: n, page: nil) { ImageFile.load(data, at: several[n - 1]) } }, true) }
        guard let image = ImageFile.load(data) else { throw Complaint("it isn’t a picture Pluck can open") }
        _ = try pages?.among(1)
        return ([Sheet(number: 1, page: nil) { image }], false)
    }

    private func unlock(_ file: CGPDFDocument, _ name: String) throws {
        if file.unlockWithPassword("") { return }
        for _ in 0..<3 {
            guard let typed = Command.password("Password for \(name): ") else { throw Complaint("it is locked. Use Terminal, so that you can type its password") }
            if typed.isEmpty { break }
            if file.unlockWithPassword(typed) { return }
            Command.note("That isn’t the password.")
        }
        throw Complaint("it stays locked")
    }

    // MARK: Watching a folder

    private mutating func watch(_ name: String) async throws {
        let folder = URL(fileURLWithPath: name)
        var isFolder: ObjCBool = false
        guard FileManager.default.fileExists(atPath: folder.path, isDirectory: &isFolder), isFolder.boolValue else { throw Complaint("\(name) isn’t a folder") }
        guard let watch = FolderWatch(folder, entersFolders) else { throw Complaint("\(name) can’t be watched") }
        keep.say("Watching \(folder.lastPathComponent). Press ⌃C to stop.")
        for await url in watch.arrivals where !keep.wrote(url) {
            await read(Input(url: url, name: url.lastPathComponent, place: String(url.path.dropFirst(watch.root.count + 1))))
        }
        throw Complaint("\(name) is gone")
    }
}

/// One thing to read. `place` is where it lies below the folder that was asked for, and its text lies there too in a folder of texts.
struct Input {
    var url: URL?, data: Data?, image: CGImage?, name: String, place: String
    init(url: URL? = nil, data: Data? = nil, image: CGImage? = nil, name: String, place: String) { self.url = url; self.data = data; self.image = image; self.name = name; self.place = place }
}

/// The area that was captured last, as it is now. Nobody has to select it, so this is done with the permission of the program that asks:
/// Terminal needs Screen Recording for it, and Pluck's own is never lent to another program.
@MainActor
enum LastArea {
    static func picture() async throws -> CGImage {
        _ = CGMainDisplayID()
        // macOS counts the permission of whoever is answerable for this. Started on its own, that would be Pluck, and any program
        // could look at the screen with what Pluck was allowed.
        guard Kin.answersToAnother else { throw Complaint("this works only from a program such as Terminal. pluck capture works without it") }
        guard let last = Preferences.shared.lastArea else { throw Complaint("nothing was captured yet. Begin with pluck capture") }
        guard CGPreflightScreenCaptureAccess() else {
            CGRequestScreenCaptureAccess()
            throw Complaint("\(Kin.app(of: getppid()) ?? "the program you type this in") needs Screen Recording for this, in System Settings, Privacy & Security. pluck capture works without it")
        }
        guard let mode = CGDisplayCopyDisplayMode(last.display), CGRect(origin: .zero, size: CGDisplayBounds(last.display).size).contains(last.rect) else { throw Complaint("its display isn’t connected") }
        return try await ScreenGrabber.image(of: last.display, rect: last.rect, scale: CGFloat(mode.pixelWidth) / CGFloat(max(1, mode.width)), hiding: [], in: ScreenGrabber.content())
    }
}

/// "3", "2-5,9", "4-", "last"
struct Pages {
    private var spans: [(from: Int?, to: Int?)] = []  // nil is the last page
    init(_ typed: String) throws {
        func number(_ s: Substring) -> Int?? { s.lowercased() == "last" ? .some(nil) : Int(s).flatMap { $0 > 0 ? .some($0) : nil } }
        for part in typed.replacingOccurrences(of: " ", with: "").split(separator: ",", omittingEmptySubsequences: false) {
            let ends = part.split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false)
            guard let from = number(ends[0]), let to = ends.count == 1 ? from : ends[1].isEmpty ? .some(nil) : number(ends[1]) else {
                throw Complaint(typed: "pages look like 3, 2-5,9 or last, and not like \(typed)")
            }
            spans.append((from, to))
        }
    }
    func among(_ count: Int) throws -> [Int] {
        var found: [Int] = []
        for span in spans {
            let from = span.from ?? count, to = span.to ?? count
            guard max(from, to) <= count else { throw Complaint("it has \(counted(count, "page"))") }
            guard from <= to else { throw Complaint("pages go from the lower to the higher number, such as \(to)-\(from)") }
            found += (from...to).filter { !found.contains($0) }
        }
        return found
    }
}

/// Tells of each picture that comes into a folder, once it is there completely.
final class FolderWatch: @unchecked Sendable {  // `known` is touched only on `queue`.
    let arrivals: AsyncStream<URL>, root: String
    private let tell: AsyncStream<URL>.Continuation, isDeep: Bool, queue = DispatchQueue(label: "pluck.watch")
    private var stream: FSEventStreamRef?, known: [UInt64: Double] = [:]

    init?(_ folder: URL, _ deep: Bool) {
        let real = realpath(folder.path, nil), pair = AsyncStream<URL>.makeStream()
        root = real.map { String(cString: $0) } ?? ""
        isDeep = deep
        arrivals = pair.stream
        tell = pair.continuation
        free(real)
        if root.isEmpty { return nil }
        for file in ReadJob.pictures(in: URL(fileURLWithPath: root), deep) { if let url = file.url, let s = Self.state(url) { known[s.file] = s.changed } }
        var me = FSEventStreamContext(version: 0, info: Unmanaged.passUnretained(self).toOpaque(), retain: nil, release: nil, copyDescription: nil)
        stream = FSEventStreamCreate(nil, { _, info, count, paths, flags, _ in
            let watch = Unmanaged<FolderWatch>.fromOpaque(info!).takeUnretainedValue(), all = unsafeBitCast(paths, to: NSArray.self) as? [String] ?? []
            for i in 0..<count where i < all.count {
                if flags[i] & UInt32(kFSEventStreamEventFlagRootChanged) != 0 { if !FileManager.default.fileExists(atPath: watch.root) { watch.tell.finish() }; continue }
                watch.look(URL(fileURLWithPath: all[i]))
            }
        }, &me, [root] as CFArray, FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.2,
           UInt32(kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer | kFSEventStreamCreateFlagWatchRoot))
        guard let stream else { return nil }
        FSEventStreamSetDispatchQueue(stream, queue)
        guard FSEventStreamStart(stream) else { return nil }
    }
    deinit { if let stream { FSEventStreamStop(stream); FSEventStreamInvalidate(stream); FSEventStreamRelease(stream) } }

    private static func state(_ url: URL) -> (file: UInt64, changed: Double, size: Int64)? {
        var s = stat()
        guard lstat(url.path, &s) == 0, s.st_mode & S_IFMT == S_IFREG else { return nil }
        return (s.st_ino, Double(s.st_mtimespec.tv_sec) + Double(s.st_mtimespec.tv_nsec) / 1e9, s.st_size)
    }

    private func look(_ url: URL, _ before: Int64 = -1, _ times: Int = 0) {
        guard ReadJob.isPicture(url), url.path.hasPrefix(root + "/") else { return }
        let below = url.path.dropFirst(root.count + 1).split(separator: "/")
        guard !below.contains(where: { $0.hasPrefix(".") }), isDeep || below.count == 1, let now = Self.state(url), known[now.file] != now.changed else { return }
        // Still being written, it grows. Nobody waits longer than five minutes for it.
        guard now.size > 0, now.size == before else {
            if times < 1000 { queue.asyncAfter(deadline: .now() + 0.3) { self.look(url, now.size, times + 1) } }
            return
        }
        known[now.file] = now.changed
        tell.yield(url)
    }
}
