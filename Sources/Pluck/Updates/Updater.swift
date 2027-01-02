import AppKit
import CryptoKit
import SwiftUI

/// With ReaderDownload, the only code in Pluck that goes online. It runs when someone presses Check, and once a week for whoever has
/// turned that on.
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
        /// It closed a security hole: a line of its notes begins with "Security fix:". Other lines about security begin with "Security:".
        var isSecurityFix = false
        /// The points of its notes, as they are written on GitHub.
        var notes: [String] = []
        /// When it came out, in UTC: "2026-12-30".
        var day = ""
    }
    enum State: Equatable {
        case idle, checking, current, available(Release), downloading(Release, Double), installing(Release), failed(String)
    }
    @Published private(set) var state = State.idle
    /// Every version newer than this one, newest first. Known only after a check.
    @Published private(set) var news: [Release] = []
    /// The version just before this one, for when an update broke something. Known only after a check.
    @Published private(set) var previous: Release?
    /// Going back would reopen a hole this version closed.
    @Published private(set) var isRiskyToGoBack = false
    /// The newest version, kept so that it is still known after a restart, and the one that isn't wanted.
    @Published private(set) var found = Place.defaults.string(forKey: "foundVersion")
    private var workshop: URL?
    @Published private(set) var skipped = Place.defaults.string(forKey: "skippedVersion")
    /// What was to be installed when it failed.
    private var tried: Release?
    private var work: Task<Void, Never>?

    /// A new version nobody has skipped. The menu and the sidebar show it.
    var waiting: String? { found.flatMap { Self.isNewer($0, than: Self.version) && $0 != skipped ? $0 : nil } }
    var isSkipped: Bool { if case .available(let r) = state { r.version == skipped } else { false } }
    var isBusy: Bool { switch state { case .checking, .downloading, .installing: true; default: false } }
    /// Having gone back once, the only way is forward.
    static var wentBackFrom: String? { Place.defaults.string(forKey: "wentBackFrom").flatMap { isNewer($0, than: version) ? $0 : nil } }

    static var version: String { number }
    nonisolated static var number: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0" }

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

    /// By itself it says nothing unless there is something new, that nobody has skipped.
    func check(byItself: Bool = false) {
        guard !Preferences.shared.blocksInternet else { return }
        switch state { case .checking, .downloading, .installing: return; default: break }
        quiet?.cancel()
        if !byItself { state = .checking; tried = nil }
        let task = Task {
            do {
                let releases = try await Self.releases()
                guard !Task.isCancelled, !Preferences.shared.blocksInternet, !byItself || Preferences.shared.checksWeekly else { return }
                previous = Self.stepBack(in: releases)
                isRiskyToGoBack = releases.first { $0.version == Self.version }?.isSecurityFix ?? false
                Place.defaults.set(Date(), forKey: "lastUpdateCheck")
                found = releases.first.flatMap { Self.isNewer($0.version, than: Self.version) ? $0.version : nil }
                Place.defaults.set(found, forKey: "foundVersion")
                // Whoever asks wants to know about that one after all.
                if !byItself, skipped != nil { skipped = nil; Place.defaults.removeObject(forKey: "skippedVersion") }
                news = releases.filter { Self.isNewer($0.version, than: Self.version) }
                guard let newest = news.first else {
                    if byItself, case .idle = state { return }
                    state = .current
                    return
                }
                state = .available(newest)
                if byItself { await tell(newest.version) }
            } catch { if !byItself { fail(error) } }
        }
        if byItself { quiet = task } else { work = task }
    }
    /// The check that nobody asked for. Nothing shows that it runs, so whatever is pressed meanwhile, or going off the grid, has to stop it.
    private var quiet: Task<Void, Never>?

    /// Says so once for each version, and never while an area is being drawn.
    private func tell(_ version: String) async {
        guard version == waiting, Place.defaults.string(forKey: "toldVersion") != version else { return }
        while CaptureController.shared.isSelecting { try? await Task.sleep(for: .seconds(1)) }
        guard !Task.isCancelled else { return }
        Place.defaults.set(version, forKey: "toldVersion")
        if Preferences.shared.showsResult { ResultCard.shared.show(.update(version), near: nil) } else { ResultCard.shared.happened(.update(version)) }
    }

    /// Not brought up by itself again. The next version is.
    func skip() {
        if case .available(let r) = state { skipped = r.version; Place.defaults.set(r.version, forKey: "skippedVersion") }
    }

    /// Checks, and waits for the answer.
    func lookUp() async { check(); await work?.value }

    private static let english = Locale(identifier: "en_US")
    /// When it will look by itself. A date, so nobody has to guess what a week is counted from.
    static func nextCheck(now: Date = Date()) -> String {
        guard let next = (Place.defaults.object(forKey: "lastUpdateCheck") as? Date)?.addingTimeInterval(7 * 86400), next > now, !Calendar.current.isDate(next, inSameDayAs: now) else { return "Next check: today." }
        return "Next check: \(next.formatted(.dateTime.weekday(.wide).month(.wide).day().locale(english)))."
    }
    static func lastCheck(now: Date = Date()) -> String {
        guard let last = Place.defaults.object(forKey: "lastUpdateCheck") as? Date else { return "Not checked yet." }
        let days = Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: last), to: Calendar.current.startOfDay(for: now)).day ?? 0
        return "Last checked \(days <= 0 ? "today" : days == 1 ? "yesterday" : days < 31 ? "\(days) days ago" : "on \(last.formatted(.dateTime.month(.wide).day().year().locale(english)))")."
    }

    private var clock: Timer?
    /// Looks every hour whether a week has gone by, which costs nothing, and asks GitHub only then.
    func start() {
        let timer = Timer(timeInterval: 3600, repeats: true) { _ in MainActor.assumeIsolated { Updater.shared.checkIfDue() } }
        timer.tolerance = 600
        RunLoop.main.add(timer, forMode: .common)
        clock = timer
        // Not while the Mac is busy starting everything.
        DispatchQueue.main.asyncAfter(deadline: .now() + 60) { self.checkIfDue() }
    }
    func checkIfDue() {
        guard Preferences.shared.checksWeekly, Preferences.shared.hasWelcomed, !CaptureController.shared.isSelecting else { return }
        let last = Place.defaults.object(forKey: "lastUpdateCheck") as? Date ?? .distantPast
        // A clock that was set back would otherwise put it off for good.
        guard abs(last.timeIntervalSinceNow) > 7 * 86400 else { return }
        check(byItself: true)
    }

    func stopForBlock() { quiet?.cancel(); switch state { case .checking, .downloading: cancel(); default: break } }

    func cancel() {
        work?.cancel()
        state = news.first.map { .available($0) } ?? .idle
    }

    /// One version back and no further: having gone back once, the next step is forward again.
    static func stepBack(in releases: [Release]) -> Release? {
        wentBackFrom != nil ? nil : releases.first { isNewer(version, than: $0.version) }
    }

    #if DEBUG
    /// An answer that takes its time, so a test can do something meanwhile.
    static var isSlow = false
    #endif

    /// Finished releases, newest first.
    private static func releases() async throws -> [Release] {
        struct Reply: Decodable {
            struct Asset: Decodable { var name: String, size: Int, digest: String?, browser_download_url: URL }
            var tag_name: String, html_url: URL, assets: [Asset], body: String?, draft: Bool?, prerelease: Bool?, published_at: String?
        }
        let (data, response) = try await session().data(from: feed)
        #if DEBUG
        if isSlow { try? await Task.sleep(for: .milliseconds(200)) }
        #endif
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
                           isSecurityFix: reply.body?.range(of: #"(?m)^\W*Security fix\b"#, options: .regularExpression) != nil,
                           notes: (reply.body ?? "").split(whereSeparator: \.isNewline).filter { $0.hasPrefix("- ") }.map { String($0.dropFirst(2)) }, day: String((reply.published_at ?? "").prefix(10)))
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

    /// Whatever failed: installing a version, or asking for one.
    func retry() { if let tried { install(tried) } else { check() } }

    func install(_ release: Release) {
        let goesBack = release == previous
        guard !isBusy else { return }
        guard goesBack || Self.isNewer(release.version, than: Self.version) else { return }
        quiet?.cancel()
        tried = release
        state = .downloading(release, 0)
        work = Task {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Pluck-\(UUID().uuidString)")
            workshop = folder
            defer { sweep() }
            do {
                let home = try Self.replaceableHome()
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                var fresh: URL?
                if let light = release.light {
                    // Whatever is wrong with it, the whole app is still there to be had.
                    do { fresh = try await fetch(light, of: release, into: folder.appendingPathComponent("light"), modelsFrom: home) } catch {
                        if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
                        var whole = release
                        whole.light = nil
                        state = .downloading(whole, 0)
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

    /// The download and what was unpacked from it. Also called when Pluck quits: `terminate` never comes back
    /// to the `defer` above, so until 2026-12-31 every update left up to 160 MB behind.
    func sweep() {
        if let workshop { try? FileManager.default.removeItem(at: workshop) }
        workshop = nil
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
        // For a moment after Pluck has closed, macOS takes it for still running and won't open it again. It says so, or only seems to do it. So it is
        // asked again until Pluck is there. Paths go in as arguments, never as part of the script.
        wait.arguments = ["-c", """
        while kill -0 "$1" 2>/dev/null; do sleep 0.1; done
        for i in 1 2 3 4 5 6 7 8 9 10; do
          if open "$2" --args --updated; then
            for k in 1 2 3 4 5 6 7 8; do ps -Axo comm= | grep -qF -- "$2/Contents/MacOS/Pluck" && exit; sleep 0.25; done
          fi
          sleep 0.3
        done
        """, "sh", String(getpid()), home.path]
        // It outlives Pluck, and nobody who started Pluck from Terminal should wait for it.
        (wait.standardOutput, wait.standardError) = (FileHandle.nullDevice, FileHandle.nullDevice)
        try? wait.run()
        NSApp.terminate(nil)
    }

    private struct Problem: LocalizedError {
        var errorDescription: String?
        init(_ text: String) { errorDescription = text }
    }

    #if DEBUG
    func settle() async { await work?.value }
    /// For pictures of what is over too soon.
    func pretend(_ what: String) {
        if what == "idle" { state = .idle; news = []; found = nil; return }
        if news.isEmpty {
            let file = Release.File(url: Self.home, size: 8_600_000, sha256: nil)
            news = [Release(version: "1.6.0", page: Self.home, whole: file, notes: Edition.own.first { $0.version == "Next" }?.changes.map { ($0.kind.map { $0.rawValue + ": " } ?? "") + $0.text } ?? [], day: "2026-12-30")]
            previous = Release(version: "1.4.3", page: Self.home, whole: file)
        }
        let r = news[0]
        found = r.version
        if what == "current" { state = .current; news = []; found = nil; return }
        if what == "checking" { state = .checking; return }
        if what == "new" { state = .available(r); return }
        if what == "told" { ResultCard.shared.show(.update(r.version), near: nil); return }
        state = what == "installing" ? .installing(r) : what == "failed" ? .failed("GitHub can’t be reached. Check your connection.") : .downloading(r, 0.42)
    }
    #endif

    private func fail(_ error: Error) {
        if error is CancellationError || (error as? URLError)?.code == .cancelled { state = news.first.map { .available($0) } ?? .idle; return }
        let offline: [URLError.Code] = [.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed, .timedOut]
        if let e = error as? URLError { state = .failed(offline.contains(e.code) ? "GitHub can’t be reached. Check your connection." : "The update check failed. Try again later.") }
        else if error is DecodingError { state = .failed("GitHub did not answer as expected. Try again later.") }
        else { state = .failed(error.localizedDescription) }
    }
}
