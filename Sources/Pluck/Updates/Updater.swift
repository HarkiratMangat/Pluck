import AppKit
import CryptoKit
import SwiftUI

/// With ReaderDownload, the only code in Pluck that goes online. It runs only when someone presses Check for Updates.
/// It asks GitHub for the newest release, and sends nothing about the person, the Mac or how Pluck is used.
@MainActor
final class Updater: ObservableObject {
    static let shared = Updater()
    static let home = URL(string: "https://github.com/HarkiratMangat/Pluck")!

    struct Release: Equatable {
        struct File: Equatable { var url: URL, size: Int, sha256: String? }
        var version: String, page: URL, whole: File
        /// Without the reading models, when those are the same as here. See scripts/light-update.sh.
        var light: File?
        var size: Int { (light ?? whole).size }
        /// Its notes say it closed a security hole.
        var isSecurityFix = false
    }
    enum State: Equatable {
        case idle, checking, current, available(Release), downloading(Release, Double), installing(Release), failed(String)
    }
    @Published private(set) var state = State.idle
    /// The version just before this one, for when an update broke something. Known only after a check.
    @Published private(set) var previous: Release?
    /// Going back would reopen a hole this version closed.
    @Published private(set) var isRiskyToGoBack = false
    private var work: Task<Void, Never>?

    static var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

    private static var feed: URL {
        #if DEBUG
        if let test = ProcessInfo.processInfo.environment["PLUCK_FEED"], let url = URL(string: test) { return url }
        #endif
        return URL(string: "https://api.github.com/repos/HarkiratMangat/Pluck/releases?per_page=30")!
    }

    /// Nothing is kept between requests: no cookies, no cache, no identifiers.
    private static func session(_ delegate: URLSessionDelegate? = nil) throws -> URLSession {
        guard !Preferences.shared.blocksInternet else { throw Problem("Pluck is off the grid.") }
        let c = URLSessionConfiguration.ephemeral
        c.httpAdditionalHeaders = ["User-Agent": "Pluck", "Accept": "application/vnd.github+json", "Accept-Language": "en"]
        c.httpCookieAcceptPolicy = .never
        c.timeoutIntervalForRequest = 20
        return URLSession(configuration: c, delegate: delegate, delegateQueue: nil)
    }

    // MARK: Check

    func check() {
        guard !Preferences.shared.blocksInternet else { return }
        switch state { case .checking, .downloading, .installing: return; default: break }
        state = .checking
        work = Task {
            do {
                let releases = try await Self.releases()
                guard !Task.isCancelled else { return }
                previous = Self.stepBack(in: releases)
                isRiskyToGoBack = releases.first { $0.version == Self.version }?.isSecurityFix ?? false
                if let newest = releases.first, Self.isNewer(newest.version, than: Self.version) { state = .available(newest) } else { state = .current }
            } catch { fail(error) }
        }
    }

    func stopForBlock() { switch state { case .checking, .downloading: cancel(); default: break } }

    func cancel() {
        work?.cancel()
        state = .idle
    }

    /// One version back and no further: having gone back once, the next step is forward again.
    static func stepBack(in releases: [Release]) -> Release? {
        if let from = Place.defaults.string(forKey: "wentBackFrom"), isNewer(from, than: version) { return nil }
        return releases.first { isNewer(version, than: $0.version) }
    }

    /// Finished releases, newest first.
    private static func releases() async throws -> [Release] {
        struct Reply: Decodable {
            struct Asset: Decodable { var name: String, size: Int, digest: String?, browser_download_url: URL }
            var tag_name: String, html_url: URL, assets: [Asset], body: String?, draft: Bool?, prerelease: Bool?
        }
        let (data, response) = try await session().data(from: feed)
        switch (response as? HTTPURLResponse)?.statusCode ?? 200 {
        case 200: break
        case 404: return []  // Nothing published yet.
        case 403, 429: throw Problem("GitHub is busy. Try again in a few minutes.")
        default: throw Problem("GitHub did not answer as expected. Try again later.")
        }
        func file(_ asset: Reply.Asset) -> Release.File {
            Release.File(url: asset.browser_download_url, size: asset.size, sha256: asset.digest.flatMap { $0.hasPrefix("sha256:") ? String($0.dropFirst(7)) : nil })
        }
        let mark = markOfModels
        return try JSONDecoder().decode([Reply].self, from: data).compactMap { reply in
            guard reply.draft != true, reply.prerelease != true, let whole = reply.assets.first(where: { $0.name.hasPrefix("Pluck") && $0.name.hasSuffix(".zip") }) else { return nil }
            let light = mark.flatMap { mark in reply.assets.first { $0.name.hasPrefix("in-app-update-") && $0.name.hasSuffix("-\(mark).zip") } }
            return Release(version: reply.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "v")), page: reply.html_url, whole: file(whole), light: light.map(file),
                           isSecurityFix: reply.body?.range(of: #"(?m)^\W*Security\b"#, options: .regularExpression) != nil)
        }
        .sorted { isNewer($0.version, than: $1.version) }
    }

    /// Which reading models this app has, from the list its own signature keeps. The same as in scripts/light-update.sh.
    private static var markOfModels: String? {
        guard let list = NSDictionary(contentsOf: Bundle.main.bundleURL.appendingPathComponent("Contents/_CodeSignature/CodeResources"))?["files2"] as? [String: Any] else { return nil }
        let lines = list.compactMap { name, about in
            name.hasPrefix("Resources/Models/") ? ((about as? [String: Any])?["hash2"] as? Data).map { "\(name) \($0.base64EncodedString())" } : nil
        }
        guard !lines.isEmpty else { return nil }
        return String(SHA256.hash(data: Data(lines.sorted().joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined().prefix(16))
    }

    nonisolated static func isNewer(_ a: String, than b: String) -> Bool {
        a.compare(b, options: .numeric) == .orderedDescending
    }

    // MARK: Install

    func install(_ release: Release) {
        let goesBack = release == previous
        switch state { case .available, .current: break; default: return }
        guard goesBack || Self.isNewer(release.version, than: Self.version) else { return }
        state = .downloading(release, 0)
        work = Task {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Pluck-\(UUID().uuidString)")
            defer { try? FileManager.default.removeItem(at: folder) }
            do {
                let home = try Self.replaceableHome()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                var fresh: URL?
                if let light = release.light {
                    // Whatever is wrong with it, the whole app is still there to be had.
                    do { fresh = try await fetch(light, of: release, into: folder.appendingPathComponent("light"), modelsFrom: home) } catch {
                        if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                        state = .downloading(release, 0)
                    }
                }
                if fresh == nil { fresh = try await fetch(release.whole, of: release, into: folder.appendingPathComponent("whole")) }
                guard let fresh else { return }
                try Self.swap(home, for: fresh)
                if goesBack { Place.defaults.set(Self.version, forKey: "wentBackFrom") } else { Place.defaults.removeObject(forKey: "wentBackFrom") }
                Self.relaunch(home)
            } catch { fail(error) }
        }
    }

    /// Downloads one of the two files and leaves a checked app, ready to take this one's place.
    private func fetch(_ file: Release.File, of release: Release, into folder: URL, modelsFrom home: URL? = nil) async throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let archive = folder.appendingPathComponent("Pluck.zip")
        try await download(file, to: archive)
        try Task.checkCancellation()
        state = .installing(release)
        return try await Task.detached(priority: .userInitiated) { try Self.unpack(archive, file, version: release.version, modelsFrom: home) }.value
    }

    private func download(_ source: Release.File, to file: URL) async throws {
        let progress = Progress { [weak self] fraction in
            Task { @MainActor in
                guard let self, case .downloading(let r, _) = self.state else { return }
                self.state = .downloading(r, fraction)
            }
        }
        progress.expected = Int64(source.size)
        let session = try Self.session(progress)
        defer { session.finishTasksAndInvalidate() }
        let temporary: URL = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                progress.done = done
                progress.keep = file
                session.downloadTask(with: source.url).resume()
            }
        } onCancel: { session.invalidateAndCancel() }
        guard temporary == file else { throw Problem("The download could not be saved.") }
    }

    private final class Progress: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
        var done: CheckedContinuation<URL, Error>?
        var keep: URL!
        var expected: Int64 = 0
        private var status = 0
        private let report: @Sendable (Double) -> Void
        init(_ report: @escaping @Sendable (Double) -> Void) { self.report = report }

        func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didWriteData: Int64, totalBytesWritten n: Int64, totalBytesExpectedToWrite all: Int64) {
            report(min(1, Double(n) / Double(max(all > 0 ? all : expected, 1))))
        }
        func urlSession(_ s: URLSession, downloadTask t: URLSessionDownloadTask, didFinishDownloadingTo url: URL) {
            status = (t.response as? HTTPURLResponse)?.statusCode ?? 200
            if status < 400 { try? FileManager.default.moveItem(at: url, to: keep) }
        }
        func urlSession(_ s: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
            if let error { done?.resume(throwing: error) }
            else if status >= 400 { done?.resume(throwing: Problem("The download is not available right now. Try again later.")) }
            else { done?.resume(returning: keep) }
            done = nil
        }
    }

    /// Where Pluck lives, if it can be replaced there.
    private static func replaceableHome() throws -> URL {
        let home = Bundle.main.bundleURL
        if home.path.contains("/AppTranslocation/") { throw Problem("Move Pluck to the Applications folder first, then open it from there.") }
        guard FileManager.default.isWritableFile(atPath: home.deletingLastPathComponent().path) else {
            throw Problem("You don’t have permission to replace Pluck here. Download the update from its page instead.")
        }
        return home
    }

    nonisolated private static func unpack(_ archive: URL, _ file: Release.File, version: String, modelsFrom home: URL?) throws -> URL {
        if let expected = file.sha256 {
            let actual = SHA256.hash(data: try Data(contentsOf: archive, options: .mappedIfSafe)).map { String(format: "%02x", $0) }.joined()
            guard actual == expected.lowercased() else { throw Problem("The download was damaged. Try again.") }
        }
        let folder = archive.deletingLastPathComponent().appendingPathComponent("new")
        let unpack = Process()
        unpack.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        unpack.arguments = ["-x", "-k", archive.path, folder.path]
        try unpack.run()
        unpack.waitUntilExit()
        let fresh = folder.appendingPathComponent("Pluck.app")
        guard unpack.terminationStatus == 0, let info = NSDictionary(contentsOf: fresh.appendingPathComponent("Contents/Info.plist")) else {
            throw Problem("The download could not be opened. Try again.")
        }
        if let home {
            let models = "Contents/Resources/Models"
            try FileManager.default.copyItem(at: home.appendingPathComponent(models), to: fresh.appendingPathComponent(models))
        }
        // It covers every file, the models from here too.
        try checkSignature(fresh)
        // The file has to be the version that was chosen, so an old one can't be passed off as an update.
        guard info["CFBundleShortVersionString"] as? String == version else { throw Problem("The download is a different version of Pluck, so it was not installed.") }
        return fresh
    }

    nonisolated private static func swap(_ home: URL, for fresh: URL) throws {
        do { _ = try FileManager.default.replaceItemAt(home, withItemAt: fresh, backupItemName: "Pluck (old).app") } catch {
            throw Problem("macOS did not allow Pluck to replace itself. Download the update from its page instead.")
        }
    }

    /// The new app has to be signed with the same certificate as this one, whoever served it.
    nonisolated private static func checkSignature(_ app: URL) throws {
        let refused = Problem("The update is not signed by Pluck’s maker, so it was not installed.")
        var me: SecCode?, mine: SecStaticCode?, requirement: SecRequirement?, theirs: SecStaticCode?
        guard SecCodeCopySelf([], &me) == errSecSuccess, let me,
              SecCodeCopyStaticCode(me, [], &mine) == errSecSuccess, let mine,
              SecCodeCopyDesignatedRequirement(mine, [], &requirement) == errSecSuccess, let requirement,
              SecStaticCodeCreateWithPath(app as CFURL, [], &theirs) == errSecSuccess, let theirs else { throw refused }
        let flags = SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate | kSecCSCheckNestedCode)
        guard SecStaticCodeCheckValidity(theirs, flags, requirement) == errSecSuccess else { throw refused }
    }

    private static func relaunch(_ home: URL) {
        let wait = Process()
        wait.executableURL = URL(fileURLWithPath: "/bin/sh")
        // Paths go in as arguments, never as part of the script.
        wait.arguments = ["-c", "while kill -0 \"$1\" 2>/dev/null; do sleep 0.1; done; open \"$2\" --args --updated", "sh", String(getpid()), home.path]
        try? wait.run()
        NSApp.terminate(nil)
    }

    private struct Problem: LocalizedError {
        var errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    private func fail(_ error: Error) {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { state = .idle; return }
        let offline: [URLError.Code] = [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .timedOut]
        if let e = error as? URLError { state = .failed(offline.contains(e.code) ? "GitHub can’t be reached. Check your connection." : "The update check failed. Try again later.") }
        else if error is DecodingError { state = .failed("GitHub did not answer as expected. Try again later.") }
        else { state = .failed(error.localizedDescription) }
    }
}

/// One row that says where things stand and offers the next step.
struct UpdateRow: View {
    @ObservedObject private var updater = Updater.shared
    @ObservedObject private var preferences = Preferences.shared
    @State private var isGoingBack = false

    var body: some View {
        VStack(spacing: 8) {
            switch updater.state {
            case _ where preferences.blocksInternet && !isInstalling:
                Button("Check for Updates") {}.disabled(true).hint("Pluck is off the grid, so this can’t be used. Allow connections below.")
                note("Pluck is off the grid.")
            case .idle:
                Button("Check for Updates") { updater.check() }.hint(asks)
            case .checking:
                Button("Checking…") {}.disabled(true)
            case .current:
                Button("Check Again") { updater.check() }.hint(asks)
                HStack(spacing: 4) {
                    note("Pluck is up to date.")
                    if let old = updater.previous { Button("Go back to \(old.version)…") { isGoingBack = true }.buttonStyle(.link).font(.system(size: 11)).hint("Install the version before this one. Your settings and history stay.") }
                }
            case .available(let release):
                Button("Update to \(release.version)") { updater.install(release) }.glassMain().hint("Download it, check that it’s genuine, and reopen Pluck.")
                HStack(spacing: 4) {
                    note("\(ByteCountFormatter.string(fromByteCount: Int64(release.size), countStyle: .file)), then Pluck reopens.")
                    Link("What’s new", destination: release.page).font(.system(size: 11)).hint("Read about this version in your browser.")
                }
            case .downloading(_, let fraction):
                Button("Cancel") { updater.cancel() }.hint("Stop the download. Nothing is changed.")
                ProgressView(value: fraction).frame(width: 180).accessibilityLabel("Downloading the update")
            case .installing:
                Button("Installing…") {}.disabled(true)
            case .failed(let reason):
                Button("Try Again") { updater.check() }.hint(asks)
                note(reason)
                Link("Open the download page", destination: Updater.home.appendingPathComponent("releases")).font(.system(size: 11)).hint("Get the newest version yourself, in your browser.")
            }
        }
        .frame(minHeight: 52, alignment: .top)
        .confirmationDialog("Go back to Pluck \(updater.previous?.version ?? "")?", isPresented: $isGoingBack) {
            if let old = updater.previous { Button("Go Back") { updater.install(old) } }
        } message: {
            Text(updater.isRiskyToGoBack ? "This version fixed a security problem, and going back brings it back. Your settings and history stay." : "For when the update broke something. Your settings and history stay, and you can update again at any time.")
        }
    }

    private var asks: String { "Ask GitHub for the newest version. Nothing about you is sent." }
    private var isInstalling: Bool { if case .installing = updater.state { true } else { false } }

    private func note(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(Ink.detail).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
    }
}
