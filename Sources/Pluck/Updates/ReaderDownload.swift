import CryptoKit
import Foundation

/// Fetches the extra reader for handwriting, PaddleOCR-VL, and only when someone presses Download. With the updater, this is
/// all of Pluck that goes online. The two files come from their makers' page on Hugging Face, always the same version, and
/// are used only if they are, byte for byte, the ones Pluck was tested with.
@MainActor
final class ReaderDownload: ObservableObject {
    static let shared = ReaderDownload()

    struct File: Decodable { var name: String, size: Int, sha256: String }
    enum State: Equatable {
        case absent, loading(Int), checking, ready
        /// So many bytes are here, and why there aren't more.
        case stopped(Int, String)
    }
    @Published private(set) var state: State
    private var work: Task<Void, Never>?

    private struct Source: Decodable { var base: URL, files: [File] }
    nonisolated private static let source: Source = {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["PLUCK_READER"]?.data(using: .utf8), let s = try? JSONDecoder().decode(Source.self, from: test) { return s }
        #endif
        // A version by its number and not by "main", which can change.
        return Source(base: URL(string: "https://huggingface.co/PaddlePaddle/PaddleOCR-VL-1.8-GGUF/resolve/160d75aebaf1c56c6bd3b8b195e14d2a2b9b52a2/")!, files: [
            File(name: "PaddleOCR-VL-1.8-GGUF.gguf", size: 935_768_736, sha256: "01583c92c074f87c87b6b79f40097848fdc79c752eb312dd77dfed4af61414ac"),
            File(name: "PaddleOCR-VL-1.8-GGUF-mmproj.gguf", size: 881_770_560, sha256: "7562bdda11508e21e988791409a01b2e65a7e7dd97d8ecd5baec475ec76ab567"),
        ])
    }()
    nonisolated static var size: Int { source.files.reduce(0) { $0 + $1.size } }
    /// "612 MB", "1.8 GB"
    nonisolated static func said(_ bytes: Int) -> String {
        let isLarge = bytes >= 1_000_000_000
        return (Double(bytes) / (isLarge ? 1e9 : 1e6)).formatted(.number.precision(.fractionLength(isLarge ? 1 : 0))) + (isLarge ? " GB" : " MB")
    }

    // MARK: On this Mac

    nonisolated static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Place.folder).appendingPathComponent("Extra reader")
    /// The language half and the seeing half.
    nonisolated static var paths: [URL] { source.files.map { folder.appendingPathComponent($0.name) } }
    nonisolated private static func part(_ f: File) -> URL { folder.appendingPathComponent(f.name + ".part") }
    nonisolated private static func length(_ url: URL) -> Int { (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int) ?? 0 }
    nonisolated static var isHere: Bool { zip(source.files, paths).allSatisfy { length($1) == $0.size } }
    nonisolated private static var soFar: Int { zip(source.files, paths).reduce(0) { $0 + (length($1.1) == $1.0.size ? $1.0.size : length(part($1.0))) } }

    /// Whether the files are still the ones that were downloaded. Anyone's app could have changed them since.
    nonisolated static func areIntact() -> Bool { zip(source.files, paths).allSatisfy { digest($1) == $0.sha256 } }
    /// Changes whenever one of the files does. Nobody can set the time of the last change back, unlike the date in the Finder.
    /// Nil unless they are files and not links to something elsewhere, in a folder that is no link either.
    nonisolated static var marks: [[Int]]? {
        func look(_ url: URL, _ kind: mode_t) -> stat? { var s = stat(); return lstat(url.path, &s) == 0 && s.st_mode & S_IFMT == kind ? s : nil }
        guard look(folder, S_IFDIR) != nil else { return nil }
        let all = paths.compactMap { path -> [Int]? in
            guard let s = look(path, S_IFREG) else { return nil }
            return [Int(s.st_dev), Int(s.st_ino), Int(s.st_size), s.st_mtimespec.tv_sec, s.st_mtimespec.tv_nsec, s.st_ctimespec.tv_sec, s.st_ctimespec.tv_nsec]
        }
        return all.count == paths.count ? all : nil
    }
    nonisolated private static func digest(_ url: URL) -> String? {
        guard let file = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? file.close() }
        var hash = SHA256()
        while let piece = autoreleasepool(invoking: { try? file.read(upToCount: 8 << 20) }), !piece.isEmpty { hash.update(data: piece) }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private init() { state = Self.isHere ? .ready : Self.soFar > 0 ? .stopped(Self.soFar, "") : .absent }

    // MARK: Getting it

    /// On a button that needs the internet, while it can't be pressed.
    static let whyNot = "Pluck is offline, so this can’t be used. Click Offline at the bottom left to go online again."

    func start() {
        guard !Preferences.shared.blocksInternet else { return }
        switch state { case .loading, .checking, .ready: return; default: break }
        state = .loading(Self.soFar)
        work = Task {
            do {
                try Self.makeRoom()
                for (file, path) in zip(Self.source.files, Self.paths) {
                    if Self.length(path) == file.size {
                        // Here already, but the right size alone proves nothing.
                        state = .checking
                        if await Task.detached(priority: .userInitiated, operation: { Self.digest(path) == file.sha256 }).value { continue }
                        try Task.checkCancellation()
                        try FileManager.default.removeItem(at: path)
                    }
                    state = .loading(Self.soFar)
                    try await fetch(file)
                    try Task.checkCancellation()
                    state = .checking
                    let part = Self.part(file)
                    guard await Task.detached(priority: .userInitiated, operation: { Self.digest(part) == file.sha256 }).value else {
                        try? FileManager.default.removeItem(at: part)
                        throw Problem("It was damaged on the way.")
                    }
                    try Task.checkCancellation()
                    try? FileManager.default.removeItem(at: path)
                    try FileManager.default.moveItem(at: part, to: path)
                    state = .loading(Self.soFar)
                }
                state = .checking
                await ExtraReader.prepare()
                try Task.checkCancellation()
                state = .ready
            } catch {
                // Stopped by hand, there is nothing to report.
                guard !Task.isCancelled else { return }
                state = .stopped(Self.soFar, (error as? Problem)?.text ?? (error is URLError ? "Check your connection." : "It could not be saved."))
            }
        }
    }

    /// What is here already stays, and it goes on from there.
    func stopForBlock() {
        guard case .loading = state else { return }  // Checking what is here needs no internet. Going on to the next file does, and is refused.
        work?.cancel()
        work = nil
        state = .stopped(Self.soFar, "Pluck is offline.")
    }

    /// Stops it, or takes everything away again.
    func remove() {
        work?.cancel()
        work = nil
        try? FileManager.default.removeItem(at: Self.folder)
        state = .absent
    }

    /// The files aren't what was downloaded any more. They are of no use to anyone, and the row offers the download again.
    func spoiled() { if state == .ready { remove() } }

    private static func makeRoom() throws {
        var home = folder
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        // It can always be downloaded again, so it needn't fill up a backup.
        var facts = URLResourceValues()
        facts.isExcludedFromBackup = true
        try? home.setResourceValues(facts)
        let free = (try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage) ?? .max
        guard free > Int64(size - soFar) + 500_000_000 else { throw Problem("This Mac needs more free space.") }
    }

    private func fetch(_ file: File) async throws {
        let part = Self.part(file), others = Self.soFar - Self.length(part)
        if Self.length(part) >= file.size { return }
        guard !Preferences.shared.blocksInternet else { throw Problem("Pluck is offline.") }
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
            try await withCheckedThrowingContinuation { done in loader.begin(session, Self.source.base.appendingPathComponent(file.name), done) }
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
