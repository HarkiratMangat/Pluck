import AppKit
import PluckCore

/// The extra reader for handwriting and for scripts that Pluck's own model doesn't know, for whoever has downloaded it.
/// It runs in a program of its own (Sources/Scribe) that ends with its answer, and the 2 GB it needs go with it.
enum ExtraReader {
    static var isOn: Bool { Preferences.shared.usesExtraReader && ReaderDownload.isHere }

    /// The small model is less sure of everything. Measured on 470 pictures: with these, no English, code or European text
    /// from a screen is taken for handwriting, by either model.
    static var limit: Float { Preferences.shared.model == .fast ? 0.88 : 0.95 }

    private static let lock = NSLock()
    /// The files as they were when they were last found to be the right ones.
    private static var checked: [[Int]]?
    #if DEBUG
    static var last: Double?
    #endif

    /// What it reads in the picture, or nothing when it can't.
    static func read(_ image: CGImage) async -> String? {
        guard min(image.width, image.height) >= 16, let picture = packed(image) else { return nil }
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/scribe")
        process.arguments = ReaderDownload.paths.map(\.path)
        // It needs nothing of what Pluck was started with.
        process.environment = ["TMPDIR": NSTemporaryDirectory(), "HOME": NSHomeDirectory()]
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, FileHandle.nullDevice)
        let start = CFAbsoluteTimeGetCurrent(), givenUp = Once()
        let text: String? = await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                DispatchQueue.global(qos: .userInitiated).async {
                    guard intact() else { return done.resume(returning: nil) }
                    _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                    // Nobody may be waiting for it any more.
                    guard givenUp.first(), (try? process.run()) != nil else { return done.resume(returning: nil) }
                    let end = DispatchWorkItem { if process.isRunning { process.terminate() } }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 60, execute: end)
                    try? input.fileHandleForWriting.write(contentsOf: picture)
                    try? input.fileHandleForWriting.close()
                    let answer = (try? output.fileHandleForReading.readToEnd()) ?? Data()
                    process.waitUntilExit()
                    end.cancel()
                    // Read from files that changed meanwhile, it could say anything.
                    guard answer.count > 4, intact() else { return done.resume(returning: nil) }
                    let length = answer.prefix(4).enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
                    done.resume(returning: length == answer.count - 4 ? String(decoding: answer.dropFirst(4), as: UTF8.self) : nil)
                }
            }
        } onCancel: { if !givenUp.first(), process.isRunning { process.terminate() } }
        #if DEBUG
        last = CFAbsoluteTimeGetCurrent() - start
        #endif
        return text
    }

    /// Looked at before the files are first used, and again whenever one of them has changed since.
    private static func intact() -> Bool {
        lock.withLock {
            let marks = ReaderDownload.marks
            if let marks, marks == checked { return true }
            // A change while they were being read counts as one too.
            guard marks != nil, ReaderDownload.areIntact(), ReaderDownload.marks == marks else {
                checked = nil
                Task { @MainActor in ReaderDownload.shared.spoiled() }
                return false
            }
            checked = marks
            return true
        }
    }
    /// Called when the files have just come and been checked. The first time ever, macOS prepares the program for this Mac's
    /// graphics chip, which takes some ten seconds. Better now than with the first capture.
    static func prepare() async {
        guard let c = CGContext(data: nil, width: 200, height: 60, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return }
        c.setFillColor(.white)
        c.fill(CGRect(x: 0, y: 0, width: 200, height: 60))
        if let blank = c.makeImage() { _ = await read(blank) }
    }

    /// Its width and height, then red, green and blue of each pixel. A large photo is made smaller, as the model would itself.
    private static func packed(_ image: CGImage) -> Data? {
        let scale = min(1, 3000 / CGFloat(max(image.width, image.height))), w = max(1, Int(CGFloat(image.width) * scale)), h = max(1, Int(CGFloat(image.height) * scale))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(.white)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.interpolationQuality = .high
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        var data = Data(count: 8 + w * h * 3)
        data.withUnsafeMutableBytes { (all: UnsafeMutableRawBufferPointer) in
            all.storeBytes(of: UInt32(w).littleEndian, as: UInt32.self)
            all.storeBytes(of: UInt32(h).littleEndian, toByteOffset: 4, as: UInt32.self)
            let out = all.baseAddress!.advanced(by: 8).assumingMemoryBound(to: UInt8.self)
            for i in 0..<w * h { out[i * 3] = p[i * 4]; out[i * 3 + 1] = p[i * 4 + 1]; out[i * 3 + 2] = p[i * 4 + 2] }
        }
        return data
    }
}

extension Result {
    /// Asks macOS, and the extra reader where it is the better one. `corner` is where the picture begins on the page.
    mutating func improve(with image: CGImage, seen: @autoclosure @escaping @Sendable () async -> [Sighting], from corner: CGPoint = .zero) async {
        let own = page, wants = ExtraReader.isOn && codes.isEmpty && own.wantsExtraReader(below: ExtraReader.limit)
        async let text = wants ? ExtraReader.read(image) : nil
        // Joined in any case. Should the extra reader fail, that is what counts.
        join(await seen(), from: corner)
        if let text = await text, let better = page.replaced(by: text) {
            earlier.append(page)
            page = better
        }
    }
}
