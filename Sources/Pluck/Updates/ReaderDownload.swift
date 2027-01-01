import CryptoKit
import Foundation

/// Files that Pluck can do without and that someone may ask for: where they come from, and how they are here. Always the same
/// version, and used only if they are, byte for byte, the ones Pluck was tested with.
final class Parcel: @unchecked Sendable {  // `checked` is touched only under `lock`.
    struct File: Decodable { var name: String, size: Int, sha256: String }
    fileprivate struct Source: Decodable { var base: URL, files: [File] }

    /// The extra reader for handwriting, PaddleOCR-VL, from its makers' page on Hugging Face.
    static let handwriting = Parcel("Extra reader", "PLUCK_READER", Source(
        // A version by its number and not by "main", which can change.
        base: URL(string: "https://huggingface.co/PaddlePaddle/PaddleOCR-VL-1.8-GGUF/resolve/160d75aebaf1c56c6bd3b8b195e14d2a2b9b52a2/")!, files: [
            File(name: "PaddleOCR-VL-1.8-GGUF.gguf", size: 935_768_736, sha256: "01583c92c074f87c87b6b79f40097848fdc79c752eb312dd77dfed4af61414ac"),
            File(name: "PaddleOCR-VL-1.8-GGUF-mmproj.gguf", size: 881_770_560, sha256: "7562bdda11508e21e988791409a01b2e65a7e7dd97d8ecd5baec475ec76ab567"),
        ]))
    /// The reader for formulas, PP-FormulaNet_plus-S, made four times smaller for Pluck, from Pluck's own page on GitHub.
    static let formulas = Parcel("Formulas", "PLUCK_FORMULAS", Source(
        base: URL(string: "https://github.com/HarkiratMangat/Pluck/releases/download/formulas-1/")!, files: [
            File(name: "seeing.onnx", size: 15_168_892, sha256: "ffc533feb0d96c61c3079fea29d766c9ba1fe548cbba091637e1b78743a40cc8"),
            File(name: "saying.onnx", size: 43_553_877, sha256: "8ca033e72d5beca440cc97b6098e31b6ca7b001676addb2cefd8e90bf6d97ea7"),
            File(name: "words.json", size: 488_746, sha256: "7f9914af4441bfd909cc410765f20d42078e43fa952aaf1d88592cfaa3bc1857"),
        ]))

    fileprivate let source: Source
    let folder: URL
    private let lock = NSLock()
    /// The files as they were when they were last found to be the right ones.
    private var checked: [[Int]]?

    private init(_ name: String, _ test: String, _ source: Source) {
        folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Place.folder).appendingPathComponent(name)
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment[test]?.data(using: .utf8), let s = try? JSONDecoder().decode(Source.self, from: test) { self.source = s; return }
        #endif
        self.source = source
    }

    var size: Int { source.files.reduce(0) { $0 + $1.size } }
    /// "612 MB", "1.8 GB"
    static func said(_ bytes: Int) -> String {
        let isLarge = bytes >= 1_000_000_000
        return (Double(bytes) / (isLarge ? 1e9 : 1e6)).formatted(.number.precision(.fractionLength(isLarge ? 1 : 0))) + (isLarge ? " GB" : " MB")
    }
    var paths: [URL] { source.files.map { folder.appendingPathComponent($0.name) } }
    fileprivate func part(_ f: File) -> URL { folder.appendingPathComponent(f.name + ".part") }
    fileprivate static func length(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }
    var isHere: Bool { zip(source.files, paths).allSatisfy { Self.length($1) == $0.size } }
    fileprivate var soFar: Int { zip(source.files, paths).reduce(0) { $0 + (Self.length($1.1) == $1.0.size ? $1.0.size : Self.length(part($1.0))) } }

    /// Whether the files are still the ones that were downloaded. Anyone's app could have changed them since.
    func areIntact() -> Bool { zip(source.files, paths).allSatisfy { Self.digest($1) == $0.sha256 } }
    /// The same, looked at before the files are first used, and again whenever one of them has changed since.
    func canBeTrusted() -> Bool {
        lock.withLock {
            let marks = marks
            if let marks, marks == checked { return true }
            // A change while they were being read counts as one too.
            guard marks != nil, areIntact(), self.marks == marks else { checked = nil; return false }
            checked = marks
            return true
        }
    }
    /// Changes whenever one of the files does. Nobody can set the time of the last change back, unlike the date in the Finder.
    /// Nil unless they are files and not links to something elsewhere, in a folder that is no link either.
    private var marks: [[Int]]? {
        func look(_ url: URL, _ kind: mode_t) -> stat? { var s = stat(); return lstat(url.path, &s) == 0 && s.st_mode & S_IFMT == kind ? s : nil }
        guard look(folder, S_IFDIR) != nil else { return nil }
        let all = paths.compactMap { path -> [Int]? in
            guard let s = look(path, S_IFREG) else { return nil }
            return [Int(s.st_dev), Int(s.st_ino), Int(s.st_size), s.st_mtimespec.tv_sec, s.st_mtimespec.tv_nsec, s.st_ctimespec.tv_sec, s.st_ctimespec.tv_nsec]
        }
        return all.count == paths.count ? all : nil
    }
    fileprivate static func digest(_ url: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        var hash = SHA256()
        while let piece = autoreleasepool(invoking: { try? file.read(upToCount: 8 << 20) }), !piece.isEmpty { hash.update(data: piece) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

/// Fetches a parcel, and only when someone presses Download. With the updater, this is all of Pluck that goes online.
@MainActor
final class ReaderDownload: ObservableObject {
    static let shared = ReaderDownload(.handwriting) { await ExtraReader.prepare() }
    static let formulas = ReaderDownload(.formulas) {}

    enum State: Equatable {
        case absent, loading(Int), checking, ready
        /// So many bytes are here, and why there aren't more.
        case stopped(Int, String)
    }
    @Published private(set) var state: State
    let parcel: Parcel
    private let prepare: () async -> Void
    private var work: Task<Void, Never>?

    private init(_ parcel: Parcel, prepare: @escaping () async -> Void) {
        (self.parcel, self.prepare) = (parcel, prepare)
        state = parcel.isHere ? .ready : parcel.soFar > 0 ? .stopped(parcel.soFar, "") : .absent
    }

    // MARK: Getting it

    /// On a button that needs the internet, while it can't be pressed.
    static let whyNot = "Pluck is off the grid, so this can’t be used. Allow connections under About."

    func start() {
        guard !Preferences.shared.blocksInternet else { return }
        switch state { case .loading, .checking, .ready: return; default: break }
        state = .loading(parcel.soFar)
        work = Task {
            do {
                try makeRoom()
                for (file, path) in zip(parcel.source.files, parcel.paths) {
                    if Parcel.length(path) == file.size {
                        // Here already, but the right size alone proves nothing.
                        state = .checking
                        if await Task.detached(priority: .userInitiated, operation: { Parcel.digest(path) == file.sha256 }).value { continue }
                        try Task.checkCancellation()
                        try FileManager.default.removeItem(at: path)
                    }
                    state = .loading(parcel.soFar)
                    try await fetch(file)
                    try Task.checkCancellation()
                    state = .checking
                    let part = parcel.part(file)
                    guard await Task.detached(priority: .userInitiated, operation: { Parcel.digest(part) == file.sha256 }).value else {
                        try? FileManager.default.removeItem(at: part)
                        throw Problem("It was damaged on the way.")
                    }
                    try Task.checkCancellation()
                    try? FileManager.default.removeItem(at: path)
                    try FileManager.default.moveItem(at: part, to: path)
                    state = .loading(parcel.soFar)
                }
                state = .checking
                await prepare()
                try Task.checkCancellation()
                state = .ready
            } catch {
                // Stopped by hand, there is nothing to report.
                guard !Task.isCancelled else { return }
                state = .stopped(parcel.soFar, (error as? Problem)?.text ?? (error is URLError ? "Check your connection." : "It could not be saved."))
            }
        }
    }

    /// What is here already stays, and it goes on from there.
    func stopForBlock() {
        guard case .loading = state else { return }  // Checking what is here needs no internet. Going on to the next file does, and is refused.
        work?.cancel()
        work = nil
        state = .stopped(parcel.soFar, "Pluck is off the grid.")
    }

    /// The command for Terminal was stopped.
    func pause() {
        guard case .loading = state else { return }
        work?.cancel()
        work = nil
        state = .stopped(parcel.soFar, "")
    }

    /// Stops it, or takes everything away again.
    func remove() {
        work?.cancel()
        work = nil
        try? FileManager.default.removeItem(at: parcel.folder)
        state = .absent
    }

    /// The files aren't what was downloaded any more. They are of no use to anyone, and the row offers the download again.
    func spoiled() { if state == .ready { remove() } }

    private func makeRoom() throws {
        var home = parcel.folder
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        // It can always be downloaded again, so it needn't fill up a backup.
        var facts = URLResourceValues()
        facts.isExcludedFromBackup = true
        try? home.setResourceValues(facts)
        let free = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? .max
        guard free > Int64(parcel.size - parcel.soFar) + 500_000_000 else { throw Problem("This Mac needs more free space.") }
    }

    private func fetch(_ file: Parcel.File) async throws {
        let part = parcel.part(file), others = parcel.soFar - Parcel.length(part)
        if Parcel.length(part) >= file.size { return }
        guard !Preferences.shared.blocksInternet else { throw Problem("Pluck is off the grid.") }
        let loader = Loader(part, file.size) { [weak self] n in
            Task { @MainActor in if let self, case .loading = self.state { self.state = .loading(others + n) } }
        }
        // Nothing is kept between requests, and nothing is said about the person or the Mac.
        let c = URLSessionConfiguration.ephemeral
        c.httpAdditionalHeaders = ["User-Agent": "Pluck", "Accept-Language": "en"]
        c.httpCookieAcceptPolicy = .never
        c.urlCache = nil
        c.timeoutIntervalForRequest = 30
        let session = URLSession(configuration: c, delegate: loader, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in loader.begin(session, parcel.source.base.appendingPathComponent(file.name), done) }
        } onCancel: { session.invalidateAndCancel() }
    }

    fileprivate struct Problem: Error { var text: String; init(_ text: String) { self.text = text } }

    /// Writes what arrives behind what is already there, so that a download goes on where it stopped, even after a restart.
    private final class Loader: NSObject, URLSessionDataDelegate, @unchecked Sendable {  // Everything mutable is touched by one queue only.
        private let part: URL, size: Int, report: @Sendable (Int) -> Void
        private var file: FileHandle?, count = 0, told = Date.distantPast, problem: Error?, done: CheckedContinuation<Void, Error>?
        init(_ part: URL, _ size: Int, _ report: @escaping @Sendable (Int) -> Void) { (self.part, self.size, self.report) = (part, size, report) }

        func begin(_ session: URLSession, _ url: URL, _ done: CheckedContinuation<Void, Error>) {
            self.done = done
            if !FileManager.default.fileExists(atPath: part.path) { FileManager.default.createFile(atPath: part.path, contents: nil) }
            do {
                let file = try FileHandle(forWritingTo: part)
                count = Int(try file.seekToEnd())
                self.file = file
            } catch { self.done = nil; return done.resume(throwing: error) }
            session.dataTask(with: asking(URLRequest(url: url))).resume()
        }
        private func asking(_ request: URLRequest) -> URLRequest {
            var r = request
            if count > 0 { r.setValue("bytes=\(count)-", forHTTPHeaderField: "Range") }
            return r
        }

        func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            // The page hands out the files from another server. It has to be as safe as the page itself.
            guard newRequest.url?.scheme == task.originalRequest?.url?.scheme else { problem = Problem("Try again later."); return completionHandler(nil) }
            completionHandler(asking(newRequest))
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse, completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
            switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
            case 206: break
            case 200: // All of it, whatever was asked for.
                do { try file?.truncate(atOffset: 0); count = 0 } catch { problem = error; return completionHandler(.cancel) }
            default: problem = problem ?? Problem("Try again later."); return completionHandler(.cancel)
            }
            completionHandler(.allow)
        }
        func urlSession(_ s: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
            guard count + data.count <= size else { problem = Problem("It was damaged on the way."); try? file?.truncate(atOffset: 0); return dataTask.cancel() }
            do { try file?.write(contentsOf: data) } catch { problem = error; return dataTask.cancel() }
            count += data.count
            if told.timeIntervalSinceNow < -0.1 { told = Date(); report(count) }
        }
        func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            try? file?.close()
            if let failure = problem ?? error ?? (count < size ? URLError(.networkConnectionLost) : nil) { done?.resume(throwing: failure) } else { done?.resume() }
            done = nil
        }
    }
}
