import CoreGraphics
import Foundation

/// Reads one formula and writes it as LaTeX, with PP-FormulaNet_plus-S by PaddlePaddle. One half looks at the picture, the
/// other says three signs at a time until it is through. Loaded for one formula and let go again.
public final class FormulaModel {
    public static let files = ["seeing.onnx", "saying.onnx", "words.json"]
    private static let side = 384, end = 2, most = 341
    private let seeing: Session, saying: Session, words: [String]

    public init(folder: URL) throws {
        let paths = Self.files.map { folder.appendingPathComponent($0) }, threads = min(4, max(1, ProcessInfo.processInfo.activeProcessorCount / 2))
        words = try JSONDecoder().decode([String].self, from: Data(contentsOf: paths[2]))
        seeing = try Session(path: paths[0].path, threads: threads)
        saying = try Session(path: paths[1].path, threads: threads)
    }

    /// Empty when there is nothing in the picture.
    public func read(_ image: CGImage) throws -> String {
        guard let picture = Self.prepared(image) else { return "" }
        let side = Int64(Self.side)
        let seen = try picture.withUnsafeBufferPointer { try seeing.run([("image", .init(data: UnsafeRawPointer($0.baseAddress!), shape: [1, 1, side, side]))], ["cross_k", "cross_v"]) }
        var said: [Int] = [], last: [Int64] = [0, 0, 0], keys: Session.Tensor?, values: Session.Tensor?
        // An empty memory to begin with.
        var none: [Float] = [0]
        for _ in 0..<Self.most {
            let out = try none.withUnsafeMutableBufferPointer { nothing in
                try last.withUnsafeBufferPointer { ids in
                    let empty = Session.Value(data: UnsafeRawPointer(nothing.baseAddress!), shape: [2, 1, 16, 0, 24])
                    return try saying.run([("input_ids", .init(data: UnsafeRawPointer(ids.baseAddress!), shape: [1, 3], isWhole: true)), ("past_self_k", keys?.value ?? empty), ("past_self_v", values?.value ?? empty),
                                           ("cross_k", seen[0].value), ("cross_v", seen[1].value)], ["logits", "present_self_k", "present_self_v"])
                }
            }
            let count = Int(out[0].shape[2]), signs = (0..<3).map { row -> Int in
                let p = out[0].data + row * count
                var best = 0
                for i in 1..<count where p[i] > p[best] { best = i }
                return best
            }
            (keys, values) = (out[1], out[2])
            said += signs
            last = signs.map(Int64.init)
            if signs.contains(Self.end) { break }
        }
        return Self.tidied(said.prefix { $0 != Self.end }.map { words.indices.contains($0) ? words[$0] : "" }.joined())
    }

    // MARK: The picture

    /// Dark on light, without its margins, as large as it goes in a square of 384, in the numbers the model was taught with.
    private static func prepared(_ image: CGImage) -> [Float]? {
        let w = image.width, h = image.height, gray = CGColorSpaceCreateDeviceGray(), plain = CGImageAlphaInfo.none.rawValue
        guard w > 1, h > 1, let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: gray, bitmapInfo: plain) else { return nil }
        c.setFillColor(gray: 1, alpha: 1)
        c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let p = c.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        // The ground is what there is most of. Light on dark is turned round.
        var tally = [Int](repeating: 0, count: 256)
        for i in 0..<w * h { tally[Int(p[i])] += 1 }
        let ground = tally.indices.max { tally[$0] < tally[$1] }!
        if ground < 128 { for i in 0..<w * h { p[i] = 255 - p[i] } }
        var low = 255, high = 0
        for i in 0..<w * h { low = min(low, Int(p[i])); high = max(high, Int(p[i])) }
        guard high - low > 24 else { return nil }
        var box = (x0: w, y0: h, x1: 0, y1: 0)
        for y in 0..<h { for x in 0..<w where (Int(p[y * w + x]) - low) * 255 < 200 * (high - low) { box = (min(box.x0, x), min(box.y0, y), max(box.x1, x + 1), max(box.y1, y + 1)) } }
        guard box.x1 > box.x0, box.y1 > box.y0, let whole = c.makeImage(),
              let part = whole.cropping(to: CGRect(x: box.x0, y: box.y0, width: box.x1 - box.x0, height: box.y1 - box.y0)),
              // Its ground has to be white, whatever it was on.
              let page = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side, space: gray, bitmapInfo: plain) else { return nil }
        let scale = min(Double(side) / Double(part.width), Double(side) / Double(part.height))
        let size = CGSize(width: max(1, (Double(part.width) * scale).rounded(.down)), height: max(1, (Double(part.height) * scale).rounded(.down)))
        page.interpolationQuality = .high
        // Black round it, as it was taught.
        // First so that its short side is 384, then down to fit: the model was taught with pictures made this way, and is less sure of others.
        let up = Double(side) / Double(min(part.width, part.height)), large = (w: Int(Double(part.width) * up), h: Int(Double(part.height) * up))
        var fine = part
        if max(large.w, large.h) < 12000, let c = CGContext(data: nil, width: large.w, height: large.h, bitsPerComponent: 8, bytesPerRow: large.w, space: gray, bitmapInfo: plain) {
            c.interpolationQuality = .low
            c.draw(part, in: CGRect(x: 0, y: 0, width: large.w, height: large.h))
            fine = c.makeImage() ?? part
        }
        page.draw(fine, in: CGRect(origin: CGPoint(x: ((Double(side) - size.width) / 2).rounded(.down), y: ((Double(side) - size.height) / 2).rounded(.up)), size: size))
        guard let q = page.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (0..<side * side).map { (Float(q[$0]) / 255 - 0.7931) / 0.1738 }
    }

    // MARK: The words

    /// The model puts a space round every sign, and has a few ways of its own.
    private static let comparing: Set<String> = ["=", "<", ">", #"\le"#, #"\leq"#, #"\ge"#, #"\geq"#, #"\ne"#, #"\neq"#, #"\approx"#, #"\equiv"#, #"\sim"#, #"\in"#, #"\to"#, #"\rightarrow"#]
    static func tidied(_ raw: String) -> String {
        var s = raw.replacingOccurrences(of: #"\\backslash\s*\\math(?:rm|bb)\s*\{\s*([A-Z])\s*\}"#, with: #"\\mathbb{$1}"#, options: .regularExpression)
        // An arrow with a letter above it comes out as one word that no program knows.
        s = s.replacingOccurrences(of: #"\\stackrel((?:long)?(?:left|right)+arrow)\s*\{((?:[^{}]|\{[^{}]*\})*)\}"#, with: #"\\stackrel{$2}{\\$1}"#, options: .regularExpression)
        s = s.replacingOccurrences(of: #"\{\s*((?:\\prime\s*)+)\}"#, with: "{$1}", options: .regularExpression)
        // Signs, and whole commands such as \frac.
        let signs = s.matches(of: #/\\[a-zA-Z]+|\\.|[^\s]/#).map { String(s[$0.range]) }
        var out = ""
        for (i, sign) in signs.enumerated() {
            // A command and a letter after it would run together.
            if let last = i > 0 ? signs[i - 1] : nil, last.count > 1, last.last!.isLetter, sign.first!.isLetter { out += " " }
            out += sign
        }
        // f^{\prime} is f', and x^{2} needs no braces.
        for (long, short) in [("''", #"\^\{\\prime\\prime\}"#), ("'", #"\^\{\\prime\}"#)] { out = out.replacingOccurrences(of: short, with: long, options: .regularExpression) }
        out = out.replacingOccurrences(of: #"([\^_])\{([0-9a-zA-Z])\}"#, with: "$1$2", options: .regularExpression)
        // Room to read round what compares, but not in what stands small above or below.
        var spaced = "", depth = 0
        for m in out.matches(of: #/\\[a-zA-Z]+|\\.|./#) {
            let sign = String(out[m.range])
            if sign == "{" { depth += 1 } else if sign == "}" { depth -= 1 }
            spaced += depth == 0 && comparing.contains(sign) ? " \(sign) " : sign
        }
        out = spaced
        return out.replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
    }
}
