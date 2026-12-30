import AppKit
import PluckCore
import Vision
import VisionKit

/// What macOS reads in a picture, as a second opinion where Pluck's own model is in doubt. Nothing leaves the Mac.
///
/// macOS offers one reader by two doors. Vision tells where each line lies, but macOS first prepares it for every app
/// anew, which takes one to two minutes and is forgotten again after a while. Live Text is ready at once, and tells only
/// the text. So both are asked: Live Text answers for as long as Vision is being prepared, and nobody waits for that.
///
/// Each runs in a copy of Pluck that ends with its answer. That way the 80 MB they need are gone again right after.
final class MacReader: @unchecked Sendable {  // `state` is touched only under `lock`.
    static let shared = MacReader()
    enum Door: String { case places, text }
    private enum State { case unknown, busy, ready }
    private let lock = NSLock()
    private var state = State.unknown
    /// Vision answers in 0.3 s once it is prepared. Whatever takes longer than this is still being prepared.
    private static let patience = 1.2
    /// Live Text answers in half a second. After an update macOS may prepare it too, and then it takes many times that long. Pluck goes on
    /// with what it has read itself, and leaves macOS alone for a while, so that only one capture has to wait.
    private static let last = 1.3, rest = 60.0
    private var isAwayUntil = 0.0
    #if DEBUG
    var last: Door?
    #endif

    func look(at image: CGImage) async -> [Sighting] {
        guard min(image.width, image.height) >= 16, let data = Self.packed(image) else { return [] }
        if lock.withLock({ CFAbsoluteTimeGetCurrent() < isAwayUntil }) { return [] }
        let before = lock.withLock { () -> State in
            // Preparing it is a lot of work, so not on a battery that is being saved.
            if ProcessInfo.processInfo.isLowPowerModeEnabled, state == .unknown { return .busy }
            defer { if state != .busy { state = .busy } }
            return state
        }
        let size = CGSize(width: image.width, height: image.height)
        let text = Task { () -> [Sighting]? in
            // Usually Vision has answered by then, and this is never asked.
            if before == .ready { guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return nil } }
            return await Self.ask(.text, data, size)
        }
        if before != .busy {
            let places = Task { () -> [Sighting]? in
                let start = CFAbsoluteTimeGetCurrent(), found = await Self.ask(.places, data, size)
                let wasQuick = found != nil && CFAbsoluteTimeGetCurrent() - start < Self.patience
                self.lock.withLock { self.state = wasQuick ? .ready : .unknown }
                return found
            }
            if let found = await Self.answer(of: places, within: Self.patience) { text.cancel(); note(.places); return found }
        }
        note(.text)
        let start = CFAbsoluteTimeGetCurrent()
        // Asked from the start on, when Vision was known to be busy.
        let found = await Self.answer(of: text, within: before == .busy ? Self.patience + Self.last : Self.last)
        if found == nil, CFAbsoluteTimeGetCurrent() - start > Self.last - 0.1 { lock.withLock { isAwayUntil = CFAbsoluteTimeGetCurrent() + Self.rest } }
        return found ?? []
    }

    private func note(_ door: Door) {
        #if DEBUG
        lock.withLock { last = door }
        #endif
    }

    private static func answer(of task: Task<[Sighting]?, Never>, within seconds: Double) async -> [Sighting]? {
        let once = Once()
        return await withCheckedContinuation { done in
            Task { let a = await task.value; if once.first() { done.resume(returning: a) } }
            // The question goes on, since the next one is quick only once this one is through.
            DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + seconds) { if once.first() { done.resume(returning: nil) } }
        }
    }

    // MARK: The copy of Pluck

    private struct Line: Codable { var t: String; var c: Float; var b: [Double]? }

    private static func ask(_ door: Door, _ picture: Data, _ size: CGSize) async -> [Sighting]? {
        #if DEBUG
        // As if macOS were still preparing both.
        if ProcessInfo.processInfo.environment["PLUCK_SLOW_MACOS"] != nil { try? await Task.sleep(for: .seconds(20)); return nil }
        #endif
        guard let program = Bundle.main.executableURL else { return nil }
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = program
        process.arguments = ["--look", door.rawValue]
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, FileHandle.nullDevice)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                DispatchQueue.global(qos: .userInitiated).async {
                    // Should the copy end early, writing to it must not end this one.
                    _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                    guard (try? process.run()) != nil else { return done.resume(returning: nil) }
                    try? input.fileHandleForWriting.write(contentsOf: picture)
                    try? input.fileHandleForWriting.close()
                    // Live Text has no reason to take long. Vision may, the first time.
                    let end = DispatchWorkItem { if process.isRunning { process.terminate() } }
                    DispatchQueue.global().asyncAfter(deadline: .now() + (door == .text ? 5 : 600), execute: end)
                    let answer = (try? output.fileHandleForReading.readToEnd()) ?? nil
                    process.waitUntilExit()
                    end.cancel()
                    guard process.terminationStatus == 0, let answer, let lines = try? JSONDecoder().decode([Line].self, from: answer) else { return done.resume(returning: nil) }
                    done.resume(returning: lines.map { line in
                        Sighting(line.t, confidence: line.c, bounds: line.b.flatMap { b in
                            b.count == 4 ? CGRect(x: b[0] * size.width, y: b[1] * size.height, width: b[2] * size.width, height: b[3] * size.height) : nil
                        })
                    })
                }
            }
        } onCancel: { if process.isRunning { process.terminate() } }
    }

    @MainActor private static var parent: DispatchSourceProcess?
    /// Nobody waits for an answer once Pluck has quit, and macOS may take minutes, or never answer. A copy left alone would stay for good.
    @MainActor private static func endWithPluck() {
        let pluck = getppid(), watch = DispatchSource.makeProcessSource(identifier: pluck, eventMask: .exit, queue: .global())
        // At once: an ordinary end would wait for what macOS is doing.
        watch.setEventHandler { _exit(1) }
        watch.resume()
        parent = watch
        if pluck == 1 || getppid() != pluck { _exit(1) }
    }

    /// `Pluck --look places` or `--look text`: a picture comes in, the lines go out, and it ends.
    @MainActor static func run(_ door: Door) {
        endWithPluck()
        guard let data = try? FileHandle.standardInput.readToEnd(), let image = CGImageSourceCreateWithData(data as CFData, nil).flatMap({ CGImageSourceCreateImageAtIndex($0, 0, nil) }) else { exit(1) }
        func finish(_ lines: [Line]) -> Never {
            try? FileHandle.standardOutput.write(contentsOf: (try? JSONEncoder().encode(lines)) ?? Data())
            exit(0)
        }
        switch door {
        case .places:
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.automaticallyDetectsLanguage = true
            guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { exit(1) }
            finish((request.results ?? []).compactMap { found in
                found.topCandidates(1).first.map { best in
                    let b = found.boundingBox
                    return Line(t: best.string, c: best.confidence, b: [b.minX, 1 - b.maxY, b.width, b.height].map(Double.init))
                }
            })
        case .text:
            guard ImageAnalyzer.isSupported else { exit(1) }
            Task {
                guard let found = try? await ImageAnalyzer().analyze(image, orientation: .up, configuration: .init([.text])) else { exit(1) }
                finish(found.transcript.split(separator: "\n").map { Line(t: String($0), c: 1) })
            }
            RunLoop.main.run()
        }
    }

    /// As it is, or a little smaller to hand over when it is a large photo.
    private static func packed(_ image: CGImage) -> Data? {
        let data = NSMutableData(), isLarge = image.width * image.height > 8_000_000
        guard let file = CGImageDestinationCreateWithData(data, (isLarge ? "public.jpeg" : "public.tiff") as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(file, image, isLarge ? [kCGImageDestinationLossyCompressionQuality: 0.95] as CFDictionary : nil)
        return CGImageDestinationFinalize(file) ? data as Data : nil
    }
}

extension Result {
    /// `corner` is where the picture that macOS saw begins on the page.
    mutating func join(_ seen: [Sighting], from corner: CGPoint = .zero) {
        // Lines without a place can't be kept apart from the pattern of a code.
        guard codes.isEmpty || seen.allSatisfy({ $0.bounds != nil }) else { return }
        // History judges the first reading too: macOS's words could hide a phrase that is to be kept out.
        let before = page
        page = page.joined(with: seen.map { Sighting($0.text, confidence: $0.confidence, bounds: $0.bounds?.offsetBy(dx: corner.x, dy: corner.y)) })
        earlier.append(before)
    }
}
