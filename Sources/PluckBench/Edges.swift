import AppKit
import PluckCore

/// Selections drawn by an unsteady hand, over text whose place is known: does Pluck read what was meant?
/// The same seed every time, so that two runs can be compared.
struct Hand: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return (state >> 22) ^ (state << 13) }
    mutating func slip(_ by: CGFloat) -> CGFloat {
        let u = CGFloat.random(in: 1e-6...1, using: &self), v = CGFloat.random(in: 0...1, using: &self)
        return max(-2.5, min(2.5, (-2 * log(u)).squareRoot() * cos(2 * .pi * v))) * by
    }
}

struct Attempt { var kind: String, picture: CGImage, area: CGRect, meant: String }

/// Three lines, one of them with the words to select. `slip` is in points, for text of 13 points.
func attempts(_ count: Int, slip: CGFloat, seed: UInt64) -> [Attempt] {
    var hand = Hand(state: seed)
    let inside: [(String, String)] = [
        ("website.com/user/username", "username"), ("website.com/user/username", "user"), ("https://example.com/help?id=42", "example.com"), ("support@example.com", "example.com"),
        ("~/Documents/report-final.pdf", "report-final"), ("(see page 12)", "page 12"), ("\"Harbour Market\"", "Harbour Market"), ("[draft] Minutes", "draft"), ("let total = price*quantity", "price"),
        ("user_name=dior;id=7", "dior"), ("192.168.0.14:8080", "192.168.0.14"), ("Total: $1,284.50 (HST)", "$1,284.50"), ("key:value,other:thing", "value"), ("tom/dick/harry", "dick"),
    ]
    let around = ["The ferry left the pier at nine, jolly as ever.", "Bring a bag, and small change for the bakers.", "Typically quiet by half past eight, they say."]
    let whole = prose + ["Every Saturday from nine to four", "Fountain pens, ink & paper", "x = (a + b) / 2;"]
    var result: [Attempt] = []
    for n in 0..<count {
        let kind = ["part", "word", "line", "exact", "short", "inner"][n % 6], scale: CGFloat = Int.random(in: 0..<4, using: &hand) == 0 ? 1 : 2, size = CGFloat([11, 12, 13, 13, 15, 18, 26].randomElement(using: &hand)!)
        let font: NSFont = [NSFont.systemFont(ofSize: size), .systemFont(ofSize: size, weight: .semibold), .monospacedSystemFont(ofSize: size, weight: .regular), NSFont(name: "Georgia", size: size)!, NSFont(name: "Helvetica Neue", size: size)!].randomElement(using: &hand)!
        let isDark = Bool.random(using: &hand), ink = NSColor(white: isDark ? 0.92 : 0.1, alpha: 1), paper = NSColor(white: isDark ? 0.17 : 1, alpha: 1)
        var line: String, meant: String
        switch kind {
        case "part", "short": (line, meant) = inside.randomElement(using: &hand)!
        case "inner": (line, meant) = [("getUserName()", "User"), ("harbourmaster", "harbour"), ("The sunflower field", "flower"), ("IMG_20261223", "2026"), ("backgroundColor", "Color"), ("lighthouses", "house")].randomElement(using: &hand)!
        case "word":
            line = around.randomElement(using: &hand)!
            meant = line.split(separator: " ").filter { $0.allSatisfy(\.isLetter) && $0.count > 3 }.map(String.init).randomElement(using: &hand)!
        case "line": line = whole.randomElement(using: &hand)!; meant = line
        default:  // Cut cleanly between two letters: whoever is that careful gets exactly that.
            line = around.randomElement(using: &hand)!
            let a = Int.random(in: 0..<line.count - 12, using: &hand), b = a + Int.random(in: 5...11, using: &hand)
            meant = String(Array(line)[a..<b])
        }
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink], step = ceil(size * 1.45), width: CGFloat = 60 + size * 34, height = step * 3 + 60
        let typeset = CTLineCreateWithAttributedString(NSAttributedString(string: line, attributes: attributes)), range = (line as NSString).range(of: meant)
        let left = CTLineGetOffsetForStringIndex(typeset, range.location, nil), right = CTLineGetOffsetForStringIndex(typeset, range.location + range.length, nil)
        let picture = draw(width, height, scale, paper) {
            for (i, text) in [around[n % 3], line, around[(n + 1) % 3]].enumerated() {
                (text as NSString).draw(at: NSPoint(x: 30, y: height - 30 - step * CGFloat(i + 1)), withAttributes: attributes)
            }
        }
        // From the top of the tall letters to the bottom of the tails, in points from the top left.
        let baseline = 30 + step * 2 + font.descender, top = baseline - font.ascender * 0.8, bottom = baseline - font.descender * 0.9
        let unit = slip * size / 13, exact = kind == "exact"
        var area = CGRect(x: 30 + left + (exact ? 0 : hand.slip(unit)), y: top - unit * 0.7 + hand.slip(unit * 0.5), width: 0, height: 0)
        area.size = CGSize(width: 30 + right + (exact ? 0 : hand.slip(unit)) - area.minX, height: bottom + unit * 0.7 + hand.slip(unit * 0.5) - area.minY)
        if kind == "short" { area.origin.y += size * 0.22; area.size.height -= size * 0.34 }  // Drawn too flat: tops and tails are cut.
        let pixels = CGRect(x: (area.minX * scale).rounded(), y: (area.minY * scale).rounded(), width: (area.width * scale).rounded(), height: (area.height * scale).rounded())
        result.append(Attempt(kind: kind, picture: picture, area: pixels, meant: meant.trimmingCharacters(in: .whitespaces)))
    }
    return result
}

/// Reads each one the plain way, cut off where the selection ends, and with its edges settled.
func edges(_ engine: Engine, _ count: Int, slip: CGFloat, seed: UInt64, verbose: Bool, quiet: Bool = false) throws -> [String: (plain: Int, settled: Int, of: Int)] {
    var score: [String: (plain: Int, settled: Int, of: Int)] = [:], times = (0.0, 0.0)
    for a in attempts(count, slip: slip, seed: seed) {
        try autoreleasepool {
            let t0 = CFAbsoluteTimeGetCurrent()
            let plain = try engine.read(a.picture.cropping(to: a.area)!).text()
            let t1 = CFAbsoluteTimeGetCurrent()
            let more = a.area.insetBy(dx: -64, dy: -64).intersection(CGRect(x: 0, y: 0, width: a.picture.width, height: a.picture.height))
            let settled = try engine.read(a.picture.cropping(to: more)!, area: a.area.offsetBy(dx: -more.minX, dy: -more.minY)).page.text()
            times.0 += t1 - t0; times.1 += CFAbsoluteTimeGetCurrent() - t1
            for k in [a.kind, "all"] {
                score[k, default: (0, 0, 0)].of += 1
                if plain == a.meant { score[k]!.plain += 1 }
                if settled == a.meant { score[k]!.settled += 1 }
            }
            if let folder = ProcessInfo.processInfo.environment["PLUCK_EDGE_PICS"], settled != a.meant, let look = Engine.settledPicture(a.picture.cropping(to: more)!, area: a.area.offsetBy(dx: -more.minX, dy: -more.minY)) {
                let name = "\(Int(slip * 10))-\(score["all"]!.of)-\(plain == a.meant ? "WORSE" : "still")-\(a.kind)-\(a.meant.prefix(12).filter { $0.isLetter || $0.isNumber })"
                for (end, picture) in [("a", a.picture.cropping(to: more)!), ("b", a.picture.cropping(to: a.area)!), ("c", look.picture)] {
                    try NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/\(name)-\(end).png"))
                }
                print("   \(name): \(look.cuts)")
            }
            if verbose, settled != a.meant { print("\(plain == a.meant ? "WORSE" : "still") \(a.kind)  meant \(a.meant)  plain \(plain.replacingOccurrences(of: "\n", with: "⏎"))  settled \(settled.replacingOccurrences(of: "\n", with: "⏎"))") }
        }
    }
    if quiet { return score }
    for (k, s) in score.sorted(by: { $0.key < $1.key }) { print("\(k.padding(toLength: 6, withPad: " ", startingAt: 0)) plain \(s.plain * 100 / s.of)%  settled \(s.settled * 100 / s.of)%  of \(s.of)") }
    print(String(format: "ms each: plain %.1f, settled %.1f", times.0 * 1000 / Double(count), times.1 * 1000 / Double(count)))
    return score
}

/// Selections over things that are not plain lines of text. Each names what was meant; `area` is in points from the top left.
func awkward() -> [Attempt] {
    typealias Look = [NSAttributedString.Key: Any]
    let black = NSColor(white: 0.1, alpha: 1), blue = NSColor(srgbRed: 0, green: 0.35, blue: 0.8, alpha: 1)
    func look(_ size: CGFloat = 13, _ ink: NSColor = NSColor(white: 0.1, alpha: 1), _ more: Look = [:], weight: NSFont.Weight = .regular) -> Look { [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: ink].merging(more) { $1 } }
    /// Draws, with y from the top. `mark` gives the x of a character in a text drawn at 40.
    func scene(_ name: String, _ meant: String, scale: CGFloat = 2, paper: NSColor = .white, size: CGSize = CGSize(width: 420, height: 160), area: CGRect, _ body: (CGFloat) -> Void) -> Attempt {
        let picture = draw(size.width, size.height, scale, paper) { body(size.height) }
        return Attempt(kind: name, picture: picture, area: CGRect(x: (area.minX * scale).rounded(), y: (area.minY * scale).rounded(), width: (area.width * scale).rounded(), height: (area.height * scale).rounded()), meant: meant)
    }
    func x(_ text: String, _ upTo: String, _ a: Look) -> CGFloat { 40 + (String(text[..<text.range(of: upTo)!.lowerBound]) as NSString).size(withAttributes: a).width }
    func end(_ text: String, _ upTo: String, _ a: Look) -> CGFloat { 40 + (String(text[..<text.range(of: upTo)!.upperBound]) as NSString).size(withAttributes: a).width }
    func put(_ text: String, _ y: CGFloat, _ a: Look, at left: CGFloat = 40, _ h: CGFloat) { let s = (text as NSString).size(withAttributes: a); (text as NSString).draw(at: NSPoint(x: left, y: h - y - s.height), withAttributes: a) }
    var all: [Attempt] = []
    /// One line at y 60, selected from `from` to `to`, off by so many points at either end.
    func line(_ name: String, _ text: String, _ from: String, _ to: String, _ a: Look, left: CGFloat = 0, right: CGFloat = 0, up: CGFloat = 0, down: CGFloat = 0, scale: CGFloat = 2, paper: NSColor = .white, meant: String? = nil, behind: ((CGFloat) -> Void)? = nil) {
        let l = x(text, from, a) + left, r = end(text, to, a) + right, height = (text as NSString).size(withAttributes: a).height
        let wanted = String(text[text.range(of: from)!.lowerBound..<text.range(of: to)!.upperBound])
        all.append(scene(name, meant ?? wanted, scale: scale, paper: paper, area: CGRect(x: l, y: 60 - up, width: r - l, height: height + up + down)) { h in behind?(h); put(text, 60, a, h) })
    }
    let url = "website.com/user/username"
    line("his exact colours and size", url, "username", "username", look(15, NSColor(white: 0.94, alpha: 1)), left: -2.9, paper: NSColor(white: 0.19, alpha: 1))
    line("his example", url, "username", "username", look(), left: -2.6)
    line("his example, small", url, "username", "username", look(11), left: -2, scale: 1)
    line("underlined link", url, "username", "username", look(13, blue, [.underlineStyle: NSUnderlineStyle.single.rawValue]), left: -2.6)
    line("struck through", url, "username", "username", look(13, black, [.strikethroughStyle: NSUnderlineStyle.single.rawValue]), left: -2.6)
    line("light grey", url, "username", "username", look(13, NSColor(white: 0.66, alpha: 1)), left: -2.6)
    line("the slash is wanted", url, "/username", "username", look(), left: -1.2)
    line("the slash is wanted, its edge just clipped", url, "/username", "username", look())
    line("first letter clipped", "Bring a bag", "Bring", "Bring", look(), left: 3)
    line("last letter clipped", "Bring a bag", "Bring", "Bring", look(), right: -4)
    line("next word showing", "Bring a bag", "Bring", "Bring", look(), right: 6)
    line("accent clipped", "Café Éclair", "Éclair", "Éclair", look(20), up: -5)
    line("i and j, tops clipped", "Fiji is mini", "Fiji", "mini", look(16), up: -5)
    line("tails clipped", "gypsy jumping", "gypsy", "jumping", look(16), down: -5)
    line("an amount", "Total $1,284.50 paid", "$1,284.50", "$1,284.50", look(), left: 2, right: 2)
    line("a sentence with its full stop", "It was late.", "It", "late.", look(), right: -1)
    line("bold, touching, small", "The ferry left at nine", "ferry", "left", look(11, black, weight: .bold), left: -1, right: 1, scale: 1)
    line("big heading", "Harbour Market", "Harbour", "Harbour", look(60), left: 2, right: -3)
    line("Chinese", "今天的会议改到下午三点", "会议", "下午", look(17), left: 2, right: -2)
    line("Japanese", "明日の天気は晴れです", "天気", "天気", look(17), left: -4, right: 3)
    line("Korean", "오늘 회의는 오후 세 시", "회의는", "오후", look(17), left: 2, right: -2)
    line("Arabic", "يرجى إغلاق الباب", "يرجى إغلاق الباب", "يرجى إغلاق الباب", look(18), left: 2, right: -2)
    line("Hindi", "कृपया दरवाज़ा बंद करें", "कृपया दरवाज़ा बंद करें", "कृपया दरवाज़ा बंद करें", look(18), left: 1.5, right: -1.5)
    line("Russian", "Встреча перенесена на четверг", "перенесена", "четверг", look(15), left: 3, right: -3)
    line("Thai, marks above", "กรุณาปิดประตู", "กรุณาปิดประตู", "กรุณาปิดประตู", look(18), left: 1, up: -4)
    line("emoji cut", "Great job 🎉 see you", "Great", "job", look(16), right: 9)
    line("emoji wanted", "Great job 🎉 see you", "Great", "🎉", look(16), right: -5)
    line("coloured code", "let total = price*quantity", "price", "price", look(13, NSColor(srgbRed: 0.98, green: 0.6, blue: 0.4, alpha: 1)), left: -2, right: 3, paper: NSColor(white: 0.12, alpha: 1))
    line("on a blue selection", url, "username", "username", look(13, .white), left: -2.6, behind: { h in NSColor(srgbRed: 0.1, green: 0.4, blue: 0.9, alpha: 1).setFill(); NSRect(x: 0, y: h - 80, width: 420, height: 24).fill() })
    line("on a gradient", url, "username", "username", look(), left: -2.6, behind: { h in NSGradient(starting: .init(srgbRed: 1, green: 0.8, blue: 0.7, alpha: 1), ending: .init(srgbRed: 0.6, green: 0.8, blue: 1, alpha: 1))!.draw(in: NSRect(x: 0, y: 0, width: 420, height: h), angle: 20) })
    line("on noise", url, "username", "username", look(15, .black), left: -2.6, behind: { h in var g = Hand(state: 3); for i in 0..<210 { for j in 0..<80 { NSColor(white: .random(in: 0.7...1, using: &g), alpha: 1).setFill(); NSRect(x: i * 2, y: j * 2, width: 2, height: 2).fill() } } })
    line("a text cursor at the edge", "Bring a bag", "Bring", "Bring", look(), left: -3, behind: { h in black.setFill(); NSRect(x: 36.5, y: h - 77, width: 1, height: 17).fill() })
    line("across the frame of a button", "Restore Default", "Restore", "Default", look(), left: -14, right: 14, up: 6, down: 6, behind: { h in NSColor(white: 0.6, alpha: 1).setStroke(); let p = NSBezierPath(roundedRect: NSRect(x: 30, y: h - 82, width: 114, height: 26), xRadius: 6, yRadius: 6); p.stroke() })
    line("half in a filled button", "Restore Default", "Restore", "Default", look(13, .white), left: -4, right: 30, behind: { h in blue.setFill(); NSBezierPath(roundedRect: NSRect(x: 30, y: h - 82, width: 114, height: 26), xRadius: 6, yRadius: 6).fill() })
    line("inside one letter", "MM", "M", "M", look(90), left: 20, right: -20, up: -30, down: -30, meant: "")
    // A paragraph cut down the middle, line after line.
    let text = ["The harbour froze early that year and the", "ferries stopped running before the end of", "November, which nobody had planned for."]
    for (name, off) in [("a column, letters clipped", 2.0), ("a column, letters showing", -2.0)] as [(String, CGFloat)] {
        all.append(scene(name, text.joined(separator: "\n"), area: CGRect(x: 40 + off, y: 36, width: 300, height: 62)) { h in for (i, t) in text.enumerated() { put("" + t, 40 + CGFloat(i) * 18, look(), h) } })
    }
    all.append(scene("line numbers cut", "let a = 1\nlet b = 2\nreturn a", area: CGRect(x: 26, y: 38, width: 150, height: 58)) { h in
        for (i, t) in ["let a = 1", "let b = 2", "return a"].enumerated() { put("\(i + 11)", 40 + CGFloat(i) * 18, look(13, NSColor(white: 0.5, alpha: 1)), at: 16, h); put(t, 40 + CGFloat(i) * 18, look(), h) }
    })
    all.append(scene("menu icon cut", "Capture text\nOpen history", area: CGRect(x: 29, y: 38, width: 150, height: 42)) { h in
        for (i, t) in ["Capture text", "Open history"].enumerated() { NSColor.systemTeal.setFill(); NSBezierPath(ovalIn: NSRect(x: 20, y: h - 54 - CGFloat(i) * 20, width: 12, height: 12)).fill(); put(t, 40 + CGFloat(i) * 20, look(), h) }
    })
    all.append(scene("table cell, across its lines", "09:00", area: CGRect(x: 116, y: 56, width: 78, height: 28)) { h in
        NSColor(white: 0.75, alpha: 1).setFill()
        for k in 0..<4 { NSRect(x: 40, y: h - 40 - CGFloat(k) * 20, width: 240, height: 1).fill(); NSRect(x: 40 + CGFloat(k) * 80, y: h - 100, width: 1, height: 60).fill() }
        for (r, row) in [["Skerry", "07:15", "14:30"], ["Hallan", "09:00", "11:40"], ["North", "10:20", "18:05"]].enumerated() { for (c, t) in row.enumerated() { put(t, 42 + CGFloat(r) * 20, look(), at: 48 + CGFloat(c) * 80, h) } }
    })
    // Tight lines: tails and tall letters nearly meet.
    all.append(scene("tight lines, the middle one", "jolly happy folk", area: CGRect(x: 36, y: 54, width: 130, height: 15)) { h in for (i, t) in ["quietly typing gypsy", "jolly happy folk", "the hills, all blue"].enumerated() { put(t, 40 + CGFloat(i) * 13, look(), h) } })
    all.append(scene("line above and below showing", "jolly happy folk", area: CGRect(x: 36, y: 52, width: 130, height: 27)) { h in for (i, t) in ["quietly typing gypsy", "jolly happy folk", "the hills, all blue"].enumerated() { put(t, 38 + CGFloat(i) * 19, look(), h) } })
    // Nothing beyond the edge of the display.
    let edge = scene("at the edge of the display", "username", area: CGRect(x: 0, y: 56, width: 100, height: 24)) { h in put("username", 60, look(), at: 2, h) }
    all.append(edge)
    let words = look(15), wide = (url as NSString).size(withAttributes: words), tail = wide.width - ("website.com/user/" as NSString).size(withAttributes: words).width
    all.append(scene("in the corner of the display", "username", area: CGRect(x: 420 - tail - 3, y: 160 - wide.height - 2, width: tail + 3, height: wide.height + 2)) { h in put(url, h - wide.height, words, at: 420 - wide.width, h) })
    return all
}

/// Every awkward one, read both ways.
func tryAwkward(_ engine: Engine, quiet: Bool = false) throws -> (right: Int, worse: Int) {
    var worse = 0, right = 0
    func bare(_ s: String) -> String { s.replacingOccurrences(of: "…", with: "...") }
    for a in awkward() {
        let more = a.area.insetBy(dx: -64, dy: -64).intersection(CGRect(x: 0, y: 0, width: a.picture.width, height: a.picture.height))
        let plain = try engine.read(a.picture.cropping(to: a.area)!).text(), settled = try engine.read(a.picture.cropping(to: more)!, area: a.area.offsetBy(dx: -more.minX, dy: -more.minY)).page.text()
        let before = distance(bare(plain), a.meant), after = distance(bare(settled), a.meant)
        if after > before { worse += 1 }
        if after == 0 { right += 1 }
        if !quiet { print("\(after == 0 ? "right" : after < before ? "nearer" : after == before ? "same  " : "WORSE ") \(a.kind): \(settled.debugDescription)\(plain == settled ? "" : "  was \(plain.debugDescription)")\(after == 0 ? "" : "  meant \(a.meant.debugDescription)")") }
        if let folder = ProcessInfo.processInfo.environment["PLUCK_EDGE_PICS"], after > 0, let look = Engine.settledPicture(a.picture.cropping(to: more)!, area: a.area.offsetBy(dx: -more.minX, dy: -more.minY)) {
            for (end, picture) in [("a", a.picture.cropping(to: more)!), ("b", a.picture.cropping(to: a.area)!), ("c", look.picture)] { try NSBitmapImageRep(cgImage: picture).representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "\(folder)/\(a.kind.filter(\.isLetter))-\(end).png")) }
        }
    }
    return (right, worse)
}

/// Any area of any picture has to come through: slivers, corners, photographs, letters larger than the area.
func anyArea(_ count: Int) -> (slowest: Double, name: String) {
    var hand = Hand(state: 11), slowest = 0.0, name = ""
    let blobs = draw(700, 500, 2, .white) {
        var g = Hand(state: 5)
        for _ in 0..<900 { NSColor(hue: .random(in: 0...1, using: &g), saturation: .random(in: 0...1, using: &g), brightness: .random(in: 0.2...1, using: &g), alpha: .random(in: 0.3...1, using: &g)).setFill(); NSBezierPath(ovalIn: NSRect(x: .random(in: 0...700, using: &g), y: .random(in: 0...500, using: &g), width: .random(in: 1...90, using: &g), height: .random(in: 1...60, using: &g))).fill() }
    }
    let checks = draw(700, 500, 1, .white) { NSColor.black.setFill(); for i in 0..<140 { for j in 0..<100 where (i + j) % 2 == 0 { NSRect(x: i * 5, y: j * 5, width: 5, height: 5).fill() } } }
    let pictures = [("text", pageImage(30)), ("a screen", fullScreen()), ("blobs", blobs), ("checks", checks), ("columns", columnsScene())] + awkward().prefix(24).map { ($0.kind, $0.picture) }
    for n in 0..<count {
        let (kind, picture) = pictures[n % pictures.count], w = CGFloat(picture.width), h = CGFloat(picture.height)
        let isSmall = Bool.random(using: &hand), x = CGFloat.random(in: -4...w - 1, using: &hand).rounded(), y = CGFloat.random(in: -4...h - 1, using: &hand).rounded()
        let area = CGRect(x: x, y: y, width: .random(in: 1...(isSmall ? 60 : w), using: &hand).rounded(), height: .random(in: 1...(isSmall ? 40 : h), using: &hand).rounded())
        let more = area.insetBy(dx: -64, dy: -64).intersection(CGRect(x: 0, y: 0, width: w, height: h))
        guard !more.isNull, more.width >= 1, more.height >= 1, let cut = picture.cropping(to: more) else { continue }
        let t = CFAbsoluteTimeGetCurrent()
        _ = Engine.settledPicture(cut, area: area.offsetBy(dx: -more.minX, dy: -more.minY))
        let took = (CFAbsoluteTimeGetCurrent() - t) * 1000
        if took > slowest { (slowest, name) = (took, "\(kind) \(area)") }
    }
    return (slowest, name)
}
