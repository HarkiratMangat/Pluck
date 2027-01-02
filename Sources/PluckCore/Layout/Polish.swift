import Foundation

/// Optional tidying of the finished text. Everything is off unless chosen, and code and pictures made of characters are
/// left alone wherever changing them would break them.
public struct Polish: Equatable, Sendable {
    public var removesEmoji = false
    public var removesSymbols = false
    public var removesBullets = false
    public var removesBlankLines = false
    public var plainPunctuation = false
    public var capitalisesSentences = false
    public var calmsCapitals = false
    /// Of code. A capture loses them in `Layout`, where it can still be seen how far each line was set in.
    public var removesLineNumbers = false
    public var removesPrompts = false
    public var removesTracking = false
    public var removesNotes = false
    /// Done last, from the first to the last.
    public var replacements: [Replacement] = []
    public init() {}
    var isIdle: Bool { self == Polish() }

    /// These characters, wherever they are, become those. Exactly as typed, unless it says otherwise.
    public struct Replacement: Equatable, Hashable, Sendable {
        public var find: String, with: String
        /// Not inside a longer word. And whether capitals make a difference.
        public var wholeWords = false, anyCapitals = false
        public init(find: String, with: String, wholeWords: Bool = false, anyCapitals: Bool = false) { (self.find, self.with, self.wholeWords, self.anyCapitals) = (find, with, wholeWords, anyCapitals) }

        /// Where it is in a text, from the first to the last.
        func places(in text: String) -> [Range<String.Index>] {
            var all: [Range<String.Index>] = [], from = text.startIndex
            func isPart(_ c: Character) -> Bool { c.isLetter || c.isNumber || c == "_" }
            while let r = text.range(of: find, options: anyCapitals ? .caseInsensitive : .literal, range: from..<text.endIndex) {
                from = r.isEmpty ? text.index(after: r.lowerBound) : r.upperBound
                // A sign at the edge of what is looked for needs no gap beside it.
                if wholeWords, r.lowerBound > text.startIndex, isPart(text[r.lowerBound]), isPart(text[text.index(before: r.lowerBound)]) { continue }
                if wholeWords, r.upperBound < text.endIndex, isPart(text[text.index(before: r.upperBound)]), isPart(text[r.upperBound]) { continue }
                all.append(r)
            }
            return all
        }
    }

    public func apply(to text: String, isCode: Bool = false) -> String {
        guard !isIdle, !text.isEmpty else { return text }
        return replaced(tidied(text, isCode), upTo: 1_000_000)
    }

    /// Rules can feed each other and double the text every time. One that would take it past `limit` is left out.
    private func replaced(_ text: String, upTo limit: Int) -> String {
        replacements.reduce(text) { text, rule in
            guard !rule.find.isEmpty else { return text }
            let places = rule.places(in: text)
            guard !places.isEmpty, text.utf16.count + places.count * (rule.with.utf16.count - rule.find.utf16.count) <= max(limit, text.utf16.count) else { return text }
            var out = "", at = text.startIndex
            for r in places { out += text[at..<r.lowerBound]; out += rule.with; at = r.upperBound }
            return out + text[at...]
        }
    }

    /// A cell is neither a sentence nor an item of a list.
    func apply(toCell text: String) -> String {
        var p = self
        (p.capitalisesSentences, p.removesBullets, p.replacements) = (false, false, [])
        return replaced(p.apply(to: text), upTo: 10_000)
    }

    private func tidied(_ text: String, _ isCode: Bool) -> String {
        var lines = text.components(separatedBy: "\n")
        if removesLineNumbers { lines = Self.withoutNumbers(lines, isCode) }
        if removesPrompts { lines = lines.map(Self.withoutPrompt) }
        if !isCode, removesNotes { lines = lines.map(Self.withoutNotes) }
        if !isCode, removesTracking { lines = lines.map(Self.withoutTracking) }
        if removesEmoji || removesSymbols { lines = lines.compactMap { strip($0, isCode: isCode) } }
        if removesBullets, !isCode { lines = lines.map(Self.withoutBullet) }
        if removesBlankLines { lines = lines.filter { !$0.allSatisfy(\.isWhitespace) } }
        if plainPunctuation { lines = lines.map(Self.plain) }
        guard !isCode else { return lines.joined(separator: "\n") }
        let loud = lines.map(Self.shouts)
        if calmsCapitals { lines = Self.calmed(lines, loud) }
        if capitalisesSentences { lines = Self.capitalised(lines, loud) }
        return lines.joined(separator: "\n")
    }

    // MARK: Leaving things out

    static func isEmoji(_ c: Character) -> Bool {
        guard let first = c.unicodeScalars.first else { return false }
        return first.properties.isEmojiPresentation || first.properties.isEmoji && c.unicodeScalars.contains { $0.value == 0xFE0F || $0.value == 0x20E3 } || (0x1F1E6...0x1F1FF).contains(first.value)
    }

    /// Arrows, stars, keys, shapes and the like. Money, maths and everything on a keyboard stays, since it carries meaning.
    static func isSymbol(_ c: Character) -> Bool {
        guard let u = c.unicodeScalars.first, !u.isASCII, !isEmoji(c), !"°©®™№℃℉".unicodeScalars.contains(u) else { return false }
        if (0x2800...0x28FF).contains(u.value) || (0x2500...0x25FF).contains(u.value) || (0x2190...0x21FF).contains(u.value) || "•‣◦⁃∙".unicodeScalars.contains(u) { return true }
        return u.properties.generalCategory == .otherSymbol
    }

    /// A dot or square that starts an item, with the room around it. Several in a row are a score or a drawing.
    private static let bullet = #"^\s*(?:[•‣◦⁃∙▪▫]\s*|[●○■□]\s+)(?=[^\s•‣◦⁃∙▪▫●○■□])"#

    /// Nil when nothing but decoration was on the line. A bullet is no decoration: it has its own switch.
    private func strip(_ line: String, isCode: Bool) -> String? {
        if let mark = line.range(of: Self.bullet, options: .regularExpression) {
            return strip(String(line[mark.upperBound...]), isCode: isCode).map { line[mark] + $0 }
        }
        let kept = line.filter { !(removesEmoji && Self.isEmoji($0) || removesSymbols && Self.isSymbol($0)) }
        guard kept.count != line.count else { return line }
        let indent = kept.prefix { $0 == " " || $0 == "\t" }
        // What was removed leaves a doubled space, or one before a full stop.
        let body = kept.dropFirst(indent.count).replacingOccurrences(of: #" {2,}"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #" +([,.!?;:])"#, with: "$1", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        return body.isEmpty ? nil : (line.first == " " && isCode ? String(indent) : "") + body
    }

    /// "J. Smith" is a name, so a capital counts only with a bracket.
    private static func withoutBullet(_ line: String) -> String {
        if let mark = line.range(of: bullet, options: .regularExpression) { return String(line[mark.upperBound...]) }
        return line.replacingOccurrences(of: #"^\s*([–—*·☐☑✓✔➤➜→-]|\(?\d{1,3}[.)]|\(?[a-zA-Z]\)|[a-z]\.)\s+(?=\S)"#, with: "", options: .regularExpression)
    }

    /// Numbers that count the lines of code: one more each time, on nearly every line. Nil when they are something else.
    static func counts(_ texts: [String]) -> [Int?]? {
        let found = texts.map { t -> Int? in let d = t.prefix(while: \.isASCIIDigit); return d.isEmpty || d.count > 6 || !(d.count == t.count || t.dropFirst(d.count).first == " ") ? nil : Int(d) }
        let there = found.enumerated().compactMap { i, n in n.map { (i, $0) } }
        guard there.count >= 3, there.count * 10 >= texts.count * 7 else { return nil }
        let steps = zip(there, there.dropFirst()).filter { $1.1 - $0.1 == $1.0 - $0.0 }.count
        return steps * 10 >= (there.count - 1) * 8 ? found : nil
    }
    private static func withoutNumbers(_ lines: [String], _ isCode: Bool) -> [String] {
        let full = lines.indices.filter { !lines[$0].allSatisfy(\.isWhitespace) }, bare = full.map { String(lines[$0].drop { $0 == " " }) }
        guard let found = counts(bare) else { return lines }
        let rest = zip(bare, found).map { t, n in n == nil ? t : String(t.drop(while: \.isASCIIDigit)) }
        // The gap after the numbers goes, and what is left of it is how far the line was set in.
        let gap = zip(rest, found).filter { $1 != nil && !$0.isEmpty }.map { t, _ in t.prefix { $0 == " " }.count }.min() ?? 0
        let code = zip(rest, found).map { t, n in n == nil ? t : String(t.dropFirst(gap)) }
        guard isCode || CodeLanguage.guess(code.joined(separator: "\n")) != nil else { return lines }
        var out = lines
        for (i, t) in zip(full, code) { out[i] = t }
        return out
    }

    /// What Terminal writes before a command: $, %, or the name of the Mac as well. "$ 50" is money.
    private static func withoutPrompt(_ line: String) -> String {
        line.replacingOccurrences(of: #"^(\s*\d+\s+)?\s*(?:\([\w.-]+\) )?(?:[\w.-]+@[\w.-]+[: ]\S* ?)?[$%❯]\s+(?=[A-Za-z./~_])"#, with: "$1", options: .regularExpression)
    }

    /// "nine.[12]" is a note about the sentence. "see [12]" says something, and stays.
    private static func withoutNotes(_ line: String) -> String {
        line.replacingOccurrences(of: #"(?<=[\p{L}\p{N}.,;:!?)”"’'%\]])(?:\[(?:\d{1,3}|[a-z]|note \d{1,2}|citation needed)\])+(?![\w(\[=])"#, with: "", options: .regularExpression)
    }

    /// What is added to a link to follow who clicks it. Everything a page needs to be found stays.
    private static let followers = try! NSRegularExpression(pattern: #"^(utm_\w+|fbclid|gclid|gclsrc|dclid|gbraid|wbraid|msclkid|yclid|ttclid|twclid|li_fat_id|igsh|igshid|mc_cid|mc_eid|mkt_tok|_hsenc|_hsmi|vero_id|oly_enc_id|oly_anon_id|ref_src|ref_url|spm|scid|s_cid|cmpid)$"#, options: .caseInsensitive)
    static func withoutTracking(_ line: String) -> String {
        guard line.contains("?"), line.contains("=") else { return line }
        var out = line
        for m in line.matches(of: #/\?([^\s#"'<>()\[\]]+)/#).reversed() {
            var query = String(m.output.1), end = ""
            while let last = query.last, ".,;:!".contains(last) { end = String(last) + end; query.removeLast() }
            let all = query.components(separatedBy: "&"), kept = all.filter { p in let name = p.prefix { $0 != "=" }; return followers.firstMatch(in: String(name), range: NSRange(location: 0, length: name.utf16.count)) == nil }
            guard kept.count < all.count else { continue }
            out.replaceSubrange(m.range, with: (kept.isEmpty ? "" : "?" + kept.joined(separator: "&")) + end)
        }
        return out
    }

    private static func plain(_ line: String) -> String {
        var out = ""
        for c in line {
            switch c {
            case "“", "”", "„", "‟", "«", "»": out += "\""
            case "‘", "’", "‚", "‛": out += "'"
            case "–", "—", "‒", "−": out += "-"
            case "…": out += "..."
            case "\u{00A0}", "\u{202F}", "\u{2009}": out += " "
            default: out.append(c)
            }
        }
        return out
    }

    // MARK: Capital letters

    private static let initials: Set<String> = ["AI", "API", "ATM", "BBC", "CEO", "CFO", "CNN", "CPU", "CSS", "CTO", "DIY", "DNA", "DVD", "EDT", "EST", "EU", "FAQ", "FBI", "GIF", "GMT", "GPS", "GPU", "HD", "HR", "HTML", "HTTP", "HTTPS", "ID", "IP", "JPEG", "JSON", "LED", "NASA", "NATO", "NBA", "NFL", "OCR", "OK", "PC", "PDF", "PIN", "PM", "PNG", "PST", "QR", "RAM", "RSVP", "SMS", "SQL", "SSD", "TV", "UK", "UN", "URL", "USA", "USB", "USD", "UTC", "VAT", "VIP", "VPN", "WWW", "XML", "ZIP"]
    private static let names: [String: String] = {
        let days = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday", "january", "february", "april", "june", "july", "august", "september", "october", "november", "december", "english", "french", "german", "spanish"]
        return Dictionary(uniqueKeysWithValues: days.map { ($0, $0.prefix(1).uppercased() + $0.dropFirst()) })
    }()

    private static func shouts(_ s: String) -> Bool {
        let letters = s.filter(\.isLetter)
        return letters.count >= 5 && letters.filter { $0.isUppercase }.count * 10 >= letters.filter { $0.isUppercase || $0.isLowercase }.count * 9 && letters.contains(where: \.isUppercase)
    }

    /// TURNS THIS into this. Lines with ordinary writing in them are not touched, nor is a lone word, which may be a name.
    private static func calmed(_ lines: [String], _ loud: [Bool]) -> [String] {
        guard loud.contains(true), lines.enumerated().contains(where: { loud[$0.offset] && $0.element.split(separator: " ").count >= 2 }) else { return lines }
        var result = lines
        for i in lines.indices where loud[i] {
            // An address or a path keeps its letters, and so does a word with a number in it.
            var last = ""
            result[i] = lines[i].split(separator: " ", omittingEmptySubsequences: false).map { word -> String in
                defer { last = String(word) }
                if word.hasPrefix("AM"), last.last?.isNumber == true { return String(word) }
                let core = word.filter { $0.isLetter || $0.isNumber }, lower = word.lowercased()
                if initials.contains(core) || core.contains(where: \.isNumber) || word.contains("/") || word.contains("@") || word.contains("_") { return String(word) }
                if core == "I" || lower.hasPrefix("i'") || lower.hasPrefix("i’") { return "I" + lower.dropFirst() }
                if let name = names[core.lowercased()] { return lower.replacingOccurrences(of: core.lowercased(), with: name) }
                return lower
            }.joined(separator: " ")
        }
        return capitalised(result, loud, only: loud)
    }

    private static let shortened: Set<String> = ["e.g.", "i.e.", "etc.", "vs.", "mr.", "mrs.", "ms.", "dr.", "prof.", "st.", "no.", "approx.", "a.m.", "p.m.", "inc.", "ltd.", "jr.", "sr.", "cf.", "fig."]

    private static func capitalised(_ lines: [String], _ loud: [Bool], only: [Bool]? = nil) -> [String] {
        let longest = lines.map(\.count).max() ?? 0
        var starts = true, result: [String] = []
        for (i, line) in lines.enumerated() {
            if line.allSatisfy(\.isWhitespace) { starts = true; result.append(line); continue }
            // A short or loud line before this one was a heading or an item of its own, not half a sentence.
            if i > 0, lines[i - 1].count * 10 < longest * 6 || longest < 24 || loud[i - 1] && !loud[i] { starts = true }
            var words: [String] = []
            for word in line.split(separator: " ", omittingEmptySubsequences: false).map(String.init) {
                var w = word
                if starts, let k = w.firstIndex(where: { $0.isLetter || $0.isNumber }) {
                    if only?[i] ?? true, isOrdinary(w) { w.replaceSubrange(k...k, with: w[k].uppercased()) }
                    starts = false
                }
                let end = w.trimmingCharacters(in: CharacterSet(charactersIn: "\"'”’)]»"))
                if let last = end.last, ".!?。！？".contains(last), !shortened.contains(end.lowercased()) { starts = true }
                words.append(w)
            }
            result.append(words.joined(separator: " "))
        }
        return result
    }

    /// Not a name like iPhone, an address, a file or a command.
    private static func isOrdinary(_ word: String) -> Bool {
        let core = word.trimmingCharacters(in: .punctuationCharacters)
        return core.first?.isLowercase == true && !core.dropFirst().contains { $0.isUppercase || $0.isNumber || "./@_\\:=".contains($0) } && !word.hasPrefix("-") && !word.hasPrefix("/") && !word.hasPrefix(".") && !word.hasPrefix("@") && !word.hasPrefix("#")
    }
}

extension Character { var isASCIIDigit: Bool { isASCII && isNumber } }

/// Words that a page has split at the end of a line.
public enum Split {
    /// Asks the Mac's dictionary. Without one, a hyphen at the end of a line is taken for a split.
    nonisolated(unsafe) public static var isWord: (String) -> Bool = { _ in false }

    /// "exam-" and "ple" are one word, "well-" and "known" two that keep their hyphen. Nil when `a` doesn't end in one.
    public static func mended(_ a: String, _ b: String) -> String? {
        guard a.hasSuffix("-"), a.dropLast().last?.isLetter == true, b.first?.isLowercase == true else { return nil }
        let first = String(a.dropLast().reversed().prefix(while: \.isLetter).reversed()), second = String(b.prefix(while: \.isLetter))
        let isTwo = !isWord(first + second) && isWord(first) && isWord(second)
        return (isTwo ? a : String(a.dropLast())) + b
    }
}
