import AppKit
import CoreImage
import PluckCore
import UniformTypeIdentifiers

struct Result {
    var page: Page
    var codes: [(text: String, bounds: CGRect)] = []
    /// The apps whose windows were in the picture. Empty unless a rule asks for them.
    var owners: Set<String> = []
    /// The page as it stood before each time that something better was used on it: the apps' own text, macOS, the extra reader.
    var earlier: [Page] = []
    /// The extra reader tells only the text. Where each line lies is known from the page before.
    var isRetold = false
    var placed: Page { isRetold ? earlier.last ?? page : page }
    /// Instead of a page, the LaTeX of one formula.
    var formula: String?
    /// How far the page lies from the area that was asked for, in pixels.
    var shift = CGPoint.zero

    /// The pattern of a QR code can be mistaken for letters. Whatever sits inside one is not text.
    private var outside: Page {
        Page(page.lines.filter { line in !codes.contains { $0.bounds.insetBy(dx: -4, dy: -4).contains(CGPoint(x: line.bounds.midX, y: line.bounds.midY)) } })
    }
    var isOnlyCode: Bool { !codes.isEmpty && outside.isEmpty }

    func text(_ options: TextOptions) -> String {
        guard !codes.isEmpty else { return page.text(options) }
        return ([outside.text(options)] + codes.map(\.text)).filter { !$0.isEmpty }.joined(separator: "\n")
    }

    /// Nil when it is only words, which need nothing kept beside them.
    func parts(_ options: TextOptions) -> [Part]? {
        if let formula { return [.formula(formula)] }
        let all = (codes.isEmpty ? page : outside).parts(options) + codes.map { .text($0.text) }
        return all.kind == .text ? nil : all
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

    /// `area` is the part of the picture to read, in pixels, when the picture shows a little more than that. Nil for all of it.
    func read(_ image: CGImage, area: CGRect? = nil, model: Model, language: Language, codes: Bool) async throws -> Result {
        async let found = codes ? Self.codes(in: area.flatMap(image.cropping) ?? image) : []
        let ticket = Ticket()
        let (page, shift) = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { done in
                queue.async { done.resume(with: Swift.Result {
                    // Waiting in line behind another one, it may not be wanted any more.
                    if ticket.isCancelled { throw CancellationError() }
                    let engine = try self.load(model)
                    if let area { return try engine.read(image, area: area, language: language, isCancelled: { ticket.isCancelled }) }
                    return (try engine.read(image, language: language, isCancelled: { ticket.isCancelled }), .zero)
                }) }
            }
        } onCancel: { ticket.cancel() }
        return Result(page: page, codes: await found.map { code in
            let b = code.bounds.offsetBy(dx: shift.x, dy: shift.y)
            guard let size = page.turnedIn else { return (code.text, b) }
            return (code.text, CGRect(x: size.width - b.maxX, y: size.height - b.maxY, width: b.width, height: b.height))
        }, shift: shift)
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

enum ImageFile {
    /// Upright, and no larger than needed: phone photos carry far more pixels than their text requires.
    static func load(_ url: URL) -> CGImage? {
        CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { load($0) } ?? NSImage(contentsOf: url).flatMap(drawing)
    }
    static func load(_ data: Data, at i: Int = 0) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { load($0, at: i) } ?? NSImage(data: data).flatMap(drawing)
    }
    /// Where its pages are. Only a TIFF has several, as scanners and faxes write them. A smaller one of the same shape is the first once more, to show quickly.
    static func pages(in data: Data) -> [Int] {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil), CGImageSourceGetType(source) as String? == UTType.tiff.identifier, CGImageSourceGetCount(source) > 1, let first = size(data) else { return [0] }
        return (0..<CGImageSourceGetCount(source)).filter { i in
            guard i > 0, let other = size(data, at: i) else { return i == 0 }
            return other.width > first.width * 0.6 || abs(other.width / other.height / (first.width / first.height) - 1) > 0.03
        }
    }
    /// A document, or a picture of several pages: more than what is read at once.
    static func holdsPages(_ url: URL) -> Bool {
        guard let type = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType else { return false }
        return type.conforms(to: .pdf) || type.conforms(to: .tiff) && (try? Data(contentsOf: url)).map { pages(in: $0).count > 1 } == true
    }
    /// An SVG has no pixels of its own, and only AppKit draws it. Large enough for its small print.
    private static func drawing(_ image: NSImage) -> CGImage? {
        let size = image.size
        guard image.isValid, size.width > 0, size.height > 0 else { return nil }
        let scale = min(4, 2800 / max(size.width, size.height)), width = Int((size.width * scale).rounded(.up)), height = Int((size.height * scale).rounded(.up))
        guard let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: false)
        image.draw(in: NSRect(x: 0, y: 0, width: width, height: height))
        return c.makeImage().map(onPaper)
    }
    /// A photo or a scanned document, as a phone sends it.
    static func data(on board: NSPasteboard) -> Data? {
        ([.pdf] + (board.types ?? []).filter { NSImage.imageTypes.contains($0.rawValue) }).lazy.compactMap { board.data(forType: $0) }.first { !$0.isEmpty }
    }
    static func document(in data: Data) -> CGPDFDocument? {
        data.starts(with: Data("%PDF".utf8)) ? CGDataProvider(data: data as CFData).flatMap(CGPDFDocument.init) : nil
    }
    /// As large as it is, upright, without reading all of it.
    static func size(_ data: Data, at i: Int = 0) -> CGSize? {
        if let source = CGImageSourceCreateWithData(data as CFData, nil), let facts = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any], let w = facts[kCGImagePropertyPixelWidth] as? CGFloat, let h = facts[kCGImagePropertyPixelHeight] as? CGFloat, w > 0, h > 0 {
            return (facts[kCGImagePropertyOrientation] as? Int ?? 1) > 4 ? CGSize(width: h, height: w) : CGSize(width: w, height: h)
        }
        return NSImage(data: data).flatMap { $0.isValid && $0.size.width > 0 && $0.size.height > 0 ? $0.size : nil }
    }
    /// To look at, no larger than `most`.
    static func small(_ data: Data, _ most: CGFloat, at i: Int = 0) -> CGImage? {
        CGImageSourceCreateWithData(data as CFData, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, i, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: most] as CFDictionary) }.map(onPaper)
    }
    static func draw(_ page: CGPDFPage, most: CGFloat = 2800) -> CGImage? {
        let box = page.getBoxRect(.cropBox), isTurned = page.rotationAngle % 180 != 0
        let size = isTurned ? CGSize(width: box.height, height: box.width) : box.size
        guard size.width > 0, size.height > 0 else { return nil }
        // About 250 dots per inch for a sheet of paper.
        let scale = most / max(size.width, size.height), width = Int(size.width * scale), height = Int(size.height * scale)
        // In the order in which the reader takes them, or macOS would keep a second copy of the page to turn them round.
        guard width > 0, height > 0, let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
        c.setFillColor(.white)
        c.fill(CGRect(x: 0, y: 0, width: width, height: height))
        c.scaleBy(x: scale, y: scale)
        c.concatenate(page.getDrawingTransform(.cropBox, rect: CGRect(origin: .zero, size: size), rotate: 0, preserveAspectRatio: true))
        c.drawPDFPage(page)
        return c.makeImage()
    }
    private static let most = 5000
    private static func load(_ source: CGImageSource, at i: Int = 0) -> CGImage? {
        let facts = CGImageSourceCopyPropertiesAtIndex(source, i, nil) as? [CFString: Any]
        let side = max(facts?[kCGImagePropertyPixelWidth] as? Int ?? .max, facts?[kCGImagePropertyPixelHeight] as? Int ?? .max)
        // Small and upright, it is taken as it is: macOS makes some grey pictures with transparency blank when it scales them.
        if side <= most, facts?[kCGImagePropertyOrientation] as? Int ?? 1 == 1, let image = CGImageSourceCreateImageAtIndex(source, i, nil) { return onPaper(image) }
        return CGImageSourceCreateThumbnailAtIndex(source, i, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true, kCGImageSourceThumbnailMaxPixelSize: most,
        ] as CFDictionary).map(onPaper)
    }

    /// Light text on nothing would be lost on the white page the reader puts under it, so it gets a black one.
    private static func onPaper(_ image: CGImage) -> CGImage {
        guard ![.none, .noneSkipFirst, .noneSkipLast].contains(image.alphaInfo) else { return image }
        let space = CGColorSpace(name: CGColorSpace.sRGB)!, layout = CGImageAlphaInfo.premultipliedLast.rawValue
        // A small copy is enough to judge by.
        let w = min(200, image.width), h = min(200, image.height)
        guard let small = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: layout) else { return image }
        small.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let p = small.data?.assumingMemoryBound(to: UInt8.self) else { return image }
        var light = 0, solid = 0
        for i in 0..<w * h { light += Int(p[i * 4]) + 2 * Int(p[i * 4 + 1]) + Int(p[i * 4 + 2]); solid += Int(p[i * 4 + 3]) }
        guard solid < w * h * 250, light > solid * 4 * 6 / 10,
              let page = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: layout) else { return image }
        let all = CGRect(x: 0, y: 0, width: image.width, height: image.height)
        page.setFillColor(.black)
        page.fill(all)
        page.draw(image, in: all)
        return page.makeImage() ?? image
    }
}
