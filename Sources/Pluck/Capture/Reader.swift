import AppKit
import CoreImage
import PluckCore

struct Result {
    var page: Page
    var codes: [(text: String, bounds: CGRect)] = []
    /// The apps whose windows were in the picture. Empty unless a rule asks for them.
    var owners: Set<String> = []

    /// The pattern of a QR code can be mistaken for letters. Whatever sits inside one is not text.
    private var outside: Page {
        Page(page.lines.filter { line in !codes.contains { $0.bounds.insetBy(dx: -4, dy: -4).contains(CGPoint(x: line.bounds.midX, y: line.bounds.midY)) } })
    }
    var isOnlyCode: Bool { !codes.isEmpty && outside.isEmpty }

    func text(_ options: TextOptions) -> String {
        guard !codes.isEmpty else { return page.text(options) }
        return ([outside.text(options)] + codes.map(\.text)).filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

/// Owns the models. They load in the time it takes to press the mouse button and leave memory when idle.
final class Reader: @unchecked Sendable {  // Everything mutable is touched only on `queue`.
    static let shared = Reader()
    private let queue = DispatchQueue(label: "pluck.reader", qos: .userInitiated)
    private var engine: Engine?
    private var loaded: Model?
    private var idle: DispatchWorkItem?
    private let idleTime: TimeInterval = {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["PLUCK_IDLE"], let t = TimeInterval(s) { return t }
        #endif
        return 90
    }()

    static func directory(_ model: Model) -> URL {
        Bundle.main.resourceURL!.appendingPathComponent("Models/\(model.rawValue)")
    }

    /// Called the moment a capture starts, so the wait happens while the area is being drawn.
    func prepare(_ model: Model) {
        queue.async { _ = try? self.load(model) }
    }

    func read(_ image: CGImage, model: Model, language: Language, codes: Bool) async throws -> Result {
        async let found = codes ? Self.codes(in: image) : []
        let ticket = Ticket()
        let page = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                queue.async { done.resume(with: Swift.Result {
                    // Waiting in line behind another one, it may not be wanted any more.
                    if ticket.isCancelled { throw CancellationError() }
                    return try self.load(model).read(image, language: language, isCancelled: { ticket.isCancelled })
                }) }
            }
        } onCancel: { ticket.cancel() }
        return Result(page: page, codes: await found)
    }

    private final class Ticket: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false
        var isCancelled: Bool { lock.withLock { cancelled } }
        func cancel() { lock.withLock { cancelled = true } }
    }

    private func load(_ model: Model) throws -> Engine {
        idle?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.engine = nil
            self?.loaded = nil
            malloc_zone_pressure_relief(nil, 0)
        }
        idle = work
        queue.asyncAfter(deadline: .now() + idleTime, execute: work)
        if let engine, loaded == model { return engine }
        engine = nil
        let fresh: Engine
        do { fresh = try Engine(directory: Self.directory(model)) } catch {
            NSLog("Pluck: %@", error.localizedDescription)
            throw EngineError("Pluck’s reading model is missing or damaged. Install Pluck again to repair it.")
        }
        engine = fresh
        loaded = model
        return fresh
    }

    private static func codes(in image: CGImage) async -> [(text: String, bounds: CGRect)] {
        guard min(image.width, image.height) >= 40 else { return [] }
        return await Task.detached(priority: .userInitiated) {
            let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
            let features = detector?.features(in: CIImage(cgImage: image)) ?? []
            return features.compactMap { feature in
                guard let code = feature as? CIQRCodeFeature, let text = code.messageString, !text.isEmpty else { return nil }
                let b = code.bounds
                return (text, CGRect(x: b.minX, y: CGFloat(image.height) - b.maxY, width: b.width, height: b.height))
            }
        }.value
    }
}

/// `Pluck --read image.png` prints the text and exits.
enum CommandLineReader {
    static func run(path: String) -> Int32 {
        guard let image = ImageFile.load(URL(fileURLWithPath: path)) else {
            FileHandle.standardError.write(Data("Could not open \(path)\n".utf8))
            return 1
        }
        do {
            print(try Engine(directory: Reader.directory(Preferences.shared.model)).read(image, language: Preferences.shared.language).text(Preferences.shared.textOptions))
            return 0
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            return 1
        }
    }
}

enum ImageFile {
    /// Upright, and no larger than needed: phone photos carry far more pixels than their text requires.
    static func load(_ url: URL) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap(load)
    }
    static func load(_ data: Data) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap(load)
    }
    /// A photo as one page, a scanned document as all of its pages. Each is drawn only when its turn comes.
    static func pages(on board: NSPasteboard) -> [() -> CGImage?] {
        if let data = board.data(forType: .pdf), let file = CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init), file.numberOfPages > 0 {
            return (1...file.numberOfPages).map { n in { file.page(at: n).flatMap(draw) } }
        }
        for type in board.types ?? [] where NSImage.imageTypes.contains(type.rawValue) {
            if let data = board.data(forType: type), let image = load(data) { return [{ image }] }
        }
        return []
    }
    private static func draw(_ page: CGPDFPage) -> CGImage? {
        let box = page.getBoxRect(.cropBox), isTurned = page.rotationAngle % 180 != 0
        let size = isTurned ? CGSize(width: box.height, height: box.width) : box.size
        guard size.width > 0, size.height > 0 else { return nil }
        // About 250 dots per inch for a sheet of paper.
        let scale = 2800 / max(size.width, size.height), width = Int(size.width * scale), height = Int(size.height * scale)
        guard width > 0, height > 0, let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        c.setFillColor(.white)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.scaleBy(x: scale, y: scale)
        c.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
        c.drawPDFPage(page)
        return c.makeImage()
    }
    private static func load(_ source: CGImageSource) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: 5000,
        ] as CFDictionary)
    }
}
