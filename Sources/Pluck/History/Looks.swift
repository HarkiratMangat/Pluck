import AppKit
import PluckCore

/// What someone made of the text of a capture: bold, a link and so on. Kept beside the text, which stays plain.
struct Look: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable { case bold = "b", italic = "i", underline = "u", strike = "s", highlight = "h", link = "a" }
    var kind: Kind
    /// Counted as macOS counts text, in UTF-16.
    var at: Int, count: Int
    /// Where a link leads.
    var to: String?
    var range: NSRange { NSRange(location: at, length: count) }
}

extension NSAttributedString.Key {
    /// Not macOS's own link, which would open at every click while someone is writing.
    static let address = NSAttributedString.Key("PluckAddress")
}

/// Turns a capture into text with looks, and back.
@MainActor
enum Setting {
    /// Indented lines only line up in a fixed-width font. A list that is set in is not code.
    static func isCode(_ text: String) -> Bool {
        text.split(separator: "\n").dropFirst().contains { $0.hasPrefix("  ") && !Tidy.isListed($0.trimmingCharacters(in: .whitespaces)) }
    }

    static func font(isCode: Bool, bold: Bool = false, italic: Bool = false) -> NSFont {
        let plain = isCode ? NSFont.monospacedSystemFont(ofSize: 13, weight: .regular) : .systemFont(ofSize: 14)
        var traits = NSFontDescriptor.SymbolicTraits()
        if bold { traits.insert(.bold) }
        if italic { traits.insert(.italic) }
        return traits.isEmpty ? plain : NSFont(descriptor: plain.fontDescriptor.withSymbolicTraits(traits), size: plain.pointSize) ?? plain
    }

    static func plain(isCode: Bool) -> [NSAttributedString.Key: Any] {
        let lines = NSMutableParagraphStyle()
        lines.lineSpacing = 3
        // Tables stand in columns.
        lines.defaultTabInterval = 110
        lines.tabStops = []
        return [.font: font(isCode: isCode), .foregroundColor: NSColor.labelColor, .paragraphStyle: lines]
    }

    static func attributed(_ text: String, _ looks: [Look], isCode: Bool? = nil) -> NSMutableAttributedString {
        let isCode = isCode ?? Self.isCode(text), out = NSMutableAttributedString(string: text, attributes: plain(isCode: isCode)), all = NSRange(location: 0, length: out.length)
        for look in looks where look.count > 0 && NSIntersectionRange(look.range, all).length == look.count { apply(look.kind, to: look.to, on: true, in: look.range, of: out, isCode: isCode) }
        return out
    }

    static func apply(_ kind: Look.Kind, to address: String? = nil, on: Bool, in range: NSRange, of text: NSMutableAttributedString, isCode: Bool) {
        switch kind {
        case .bold, .italic:
            text.enumerateAttribute(.font, in: range) { value, part, _ in
                let now = (value as? NSFont)?.fontDescriptor.symbolicTraits ?? []
                text.addAttribute(.font, value: font(isCode: isCode, bold: kind == .bold ? on : now.contains(.bold), italic: kind == .italic ? on : now.contains(.italic)), range: part)
            }
        case .underline: on ? text.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: range) : text.removeAttribute(.underlineStyle, range: range)
        case .strike: on ? text.addAttribute(.strikethroughStyle, value: NSUnderlineStyle.single.rawValue, range: range) : text.removeAttribute(.strikethroughStyle, range: range)
        case .highlight: on ? text.addAttribute(.backgroundColor, value: Ink.marker, range: range) : text.removeAttribute(.backgroundColor, range: range)
        case .link:
            if on, let address { text.addAttributes([.address: address, .foregroundColor: Ink.link, .underlineStyle: NSUnderlineStyle.single.rawValue, .toolTip: address.replacingOccurrences(of: "mailto:", with: "") + "  (⌘-click to open)"], range: range) } else {
                for key in [NSAttributedString.Key.address, .underlineStyle, .toolTip] { text.removeAttribute(key, range: range) }
                text.addAttribute(.foregroundColor, value: NSColor.labelColor, range: range)
            }
        }
    }

    static func has(_ kind: Look.Kind, _ a: [NSAttributedString.Key: Any]) -> Bool {
        switch kind {
        case .bold: (a[.font] as? NSFont)?.fontDescriptor.symbolicTraits.contains(.bold) == true
        case .italic: (a[.font] as? NSFont)?.fontDescriptor.symbolicTraits.contains(.italic) == true
        // A link has a line of its own.
        case .underline: (a[.underlineStyle] as? Int ?? 0) != 0 && a[.address] == nil
        case .strike: (a[.strikethroughStyle] as? Int ?? 0) != 0
        case .highlight: a[.backgroundColor] != nil
        case .link: a[.address] != nil
        }
    }

    static func looks(of text: NSAttributedString, in range: NSRange? = nil) -> [Look] {
        let whole = range ?? NSRange(location: 0, length: text.length)
        var found: [Look] = []
        text.enumerateAttributes(in: whole) { a, part, _ in
            for kind in Look.Kind.allCases where has(kind, a) {
                let to = kind == .link ? a[.address] as? String : nil, at = part.location - whole.location
                if let i = found.lastIndex(where: { $0.kind == kind }), found[i].at + found[i].count == at, found[i].to == to { found[i].count += part.length }
                else { found.append(Look(kind: kind, at: at, count: part.length, to: to)) }
            }
        }
        return found
    }

    /// The same looks on changed text: every character that stayed keeps its own, and a new one takes those of its place.
    static func carry(_ old: NSAttributedString, to new: String) -> NSAttributedString {
        let out = NSMutableAttributedString(string: new), a = Array(old.string.utf16), b = Array(new.utf16)
        guard !a.isEmpty, !b.isEmpty else { return out }
        var from = [Int](repeating: 0, count: b.count)
        if a.count == b.count { for i in b.indices { from[i] = i } } else {
            var head = 0, tail = 0
            while head < min(a.count, b.count), a[head] == b[head] { from[head] = head; head += 1 }
            while tail < min(a.count, b.count) - head, a[a.count - 1 - tail] == b[b.count - 1 - tail] { from[b.count - 1 - tail] = a.count - 1 - tail; tail += 1 }
            /// Between two places that are sure, one after the other.
            func fill(_ x: Range<Int>, _ y: Range<Int>) { for (n, i) in y.enumerated() { from[i] = x.isEmpty ? max(0, x.lowerBound - 1) : min(x.lowerBound + n, x.upperBound - 1) } }
            let x = head..<(a.count - tail), y = head..<(b.count - tail)
            if x.count < 4000, y.count < 4000 {
                let gone = Array(b[y]).difference(from: Array(a[x])), removed = Set(gone.removals.map { if case .remove(let i, _, _) = $0 { i } else { 0 } }), added = Set(gone.insertions.map { if case .insert(let i, _, _) = $0 { i } else { 0 } })
                var i = x.lowerBound, j = y.lowerBound
                while i < x.upperBound || j < y.upperBound {
                    let i0 = i, j0 = j
                    while i < x.upperBound, removed.contains(i - x.lowerBound) { i += 1 }
                    while j < y.upperBound, added.contains(j - y.lowerBound) { j += 1 }
                    if i > i0 || j > j0 { fill(i0..<i, j0..<j) }
                    if i < x.upperBound, j < y.upperBound { from[j] = i; i += 1; j += 1 }
                }
            } else { fill(x, y) }
        }
        var start = 0
        while start < b.count {
            var run = NSRange(), end = start + 1
            let look = old.attributes(at: from[start], effectiveRange: &run)
            while end < b.count, NSLocationInRange(from[end], run) { end += 1 }
            out.addAttributes(look, range: NSRange(location: start, length: end - start))
            start = end
        }
        return out
    }

    // MARK: On the clipboard

    /// For apps that take formatted text. Two kinds, since browsers and the apps built on them read only the second.
    static func formatted(_ text: String, _ looks: [Look]) -> (rtf: Data?, html: String) {
        let rich = NSMutableAttributedString(string: text), manager = NSFontManager.shared, base = NSFont(name: "Helvetica", size: 13) ?? .systemFont(ofSize: 13)
        let set = attributed(text, looks)
        var html = ""
        set.enumerateAttributes(in: NSRange(location: 0, length: set.length)) { a, r, _ in
            var font = base
            if has(.bold, a) { font = manager.convert(font, toHaveTrait: .boldFontMask) }
            if has(.italic, a) { font = manager.convert(font, toHaveTrait: .italicFontMask) }
            rich.addAttribute(.font, value: font, range: r)
            if has(.underline, a) { rich.addAttribute(.underlineStyle, value: 1, range: r) }
            if has(.strike, a) { rich.addAttribute(.strikethroughStyle, value: 1, range: r) }
            if has(.highlight, a) { rich.addAttribute(.backgroundColor, value: NSColor(srgbRed: 1, green: 0.92, blue: 0.6, alpha: 1), range: r) }
            if let to = a[.address] as? String, let url = URL(string: to) { rich.addAttribute(.link, value: url, range: r) }
            var part = (text as NSString).substring(with: r).replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\n", with: "<br>")
            for (kind, tag) in [(Look.Kind.bold, "b"), (.italic, "i"), (.underline, "u"), (.strike, "s"), (.highlight, "mark")] where has(kind, a) { part = "<\(tag)>\(part)</\(tag)>" }
            if let to = a[.address] as? String { part = "<a href=\"\(to.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "\"", with: "&quot;"))\">\(part)</a>" }
            html += part
        }
        return (rich.rtf(from: NSRange(location: 0, length: rich.length)), "<span style=\"white-space:pre-wrap\">\(html)</span>")
    }

    static func markdown(_ text: String, _ looks: [Look]) -> String {
        if Tidy.isTable(text) {
            let rows = text.split(separator: "\n").map { $0.split(separator: "\t", omittingEmptySubsequences: false).map { $0.replacingOccurrences(of: "|", with: "\\|") } }, across = rows.map(\.count).max() ?? 1
            let lines = rows.map { "| " + ($0 + Array(repeating: "", count: across - $0.count)).joined(separator: " | ") + " |" }
            return ([lines[0], "|" + String(repeating: " --- |", count: across)] + lines.dropFirst()).joined(separator: "\n")
        }
        let set = attributed(text, looks)
        var out = ""
        set.enumerateAttributes(in: NSRange(location: 0, length: set.length)) { a, r, _ in
            // The signs have to touch the words, on every line.
            out += (text as NSString).substring(with: r).components(separatedBy: "\n").map { line in
                let words = line.trimmingCharacters(in: .whitespaces)
                guard !words.isEmpty else { return line }
                var part = words
                if has(.strike, a) { part = "~~\(part)~~" }
                if has(.italic, a) { part = "*\(part)*" }
                if has(.bold, a) { part = "**\(part)**" }
                if let to = a[.address] as? String { part = "[\(part)](\(to))" }
                return line.replacingOccurrences(of: words, with: part)
            }.joined(separator: "\n")
        }
        return out.components(separatedBy: "\n").map { line in
            let words = line.drop { $0 == " " || $0 == "\t" }
            return words.first.map { "•◦▪‣·".contains($0) } == true && words.dropFirst().first == " " ? line.prefix(line.count - words.count) + "-" + words.dropFirst() : line
        }.joined(separator: "\n")
    }
}

/// What text off a screen usually needs. Tables and code keep their lines.
enum Tidy {
    static func isTable(_ text: String) -> Bool { let l = text.split(separator: "\n"); return l.count > 1 && l.filter { $0.contains("\t") }.count * 2 > l.count }
    /// Begins with a bullet or a number, as an item of a list does.
    static func isListed(_ line: String) -> Bool { mark(of: line) != nil }
    /// The bullet or number at the start of a line, with the space after it.
    static func mark(of line: String) -> String? {
        line.range(of: #"^([•◦▪‣*–-]|\d{1,3}[.)])\s+"#, options: .regularExpression).map { String(line[$0]) }
    }

    /// Lines that were only broken by the width of a window become one again. A blank line, an item of a list, a row of a table
    /// and an indented line all begin anew.
    static func joined(_ text: String) -> String {
        guard !isTable(text) else { return text }
        var out: [String] = [], isOpen = false
        for line in text.components(separatedBy: "\n") {
            let words = line.trimmingCharacters(in: .whitespaces), isOwn = words.isEmpty || line.contains("\t") || line.hasPrefix("  ")
            if isOpen, !isOwn, !isListed(words) { let last = out.last!.trimmingCharacters(in: .whitespaces); out[out.count - 1] = Split.mended(last, words) ?? last + " " + words } else { out.append(line) }
            isOpen = !isOwn
        }
        return out.joined(separator: "\n")
    }
    static func withoutBlankLines(_ text: String) -> String { text.components(separatedBy: "\n").filter { !$0.allSatisfy(\.isWhitespace) }.joined(separator: "\n") }
    /// Not the ones that code begins with, nor those between columns.
    static func withoutExtraSpaces(_ text: String) -> String {
        text.components(separatedBy: "\n").map { line in
            let start = line.prefix { $0 == " " }, rest = line.dropFirst(start.count)
            return (start.count > 1 ? String(start) : "") + rest.replacingOccurrences(of: " {2,}", with: " ", options: .regularExpression).replacingOccurrences(of: " +$", with: "", options: .regularExpression)
        }.joined(separator: "\n")
    }
    static func plainQuotes(_ text: String) -> String { var p = Polish(); p.plainPunctuation = true; return p.apply(to: text) }
    static func oneParagraph(_ text: String) -> String {
        text.split(whereSeparator: \.isNewline).map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }.filter { !$0.isEmpty }.reduce("") { $0.isEmpty ? $1 : Split.mended($0, $1) ?? $0 + " " + $1 }
    }

    static func sentences(_ text: String) -> String {
        var isStart = true, sawStop = false
        return String(text.lowercased().map { c -> Character in
            if c.isLetter { defer { isStart = false; sawStop = false }; return isStart ? Character(c.uppercased().count == 1 ? c.uppercased() : String(c)) : c }
            if ".!?".contains(c) { sawStop = true } else if c.isWhitespace { if sawStop || c.isNewline { isStart = true }; if c.isNewline { sawStop = false } } else if !"\"'“”‘’)(".contains(c) { sawStop = false; if c.isNumber { isStart = false } }
            return c
        })
    }
    static func titles(_ text: String) -> String {
        var isStart = true
        return String(text.lowercased().map { c -> Character in
            defer { isStart = c.isWhitespace || "(“\"[/-".contains(c) }
            return isStart && c.isLetter && c.uppercased().count == 1 ? Character(c.uppercased()) : c
        })
    }

    /// Bullets or numbers in front of every line, or off again when all have them.
    static func listed(_ text: String, numbers: Bool) -> String {
        let lines = text.components(separatedBy: "\n"), full = lines.filter { !$0.allSatisfy(\.isWhitespace) }
        func isKind(_ l: String) -> Bool { mark(of: l.trimmingCharacters(in: .whitespaces)).map { $0.first!.isNumber == numbers } ?? false }
        let isOff = !full.isEmpty && full.allSatisfy(isKind)
        var n = 0
        return lines.map { line in
            if line.allSatisfy(\.isWhitespace), lines.count > 1 { return line }
            let start = line.prefix { $0 == " " || $0 == "\t" }, rest = String(line.dropFirst(start.count)), bare = mark(of: rest).map { String(rest.dropFirst($0.count)) } ?? rest
            n += 1
            return start + (isOff ? bare : (numbers ? "\(n). " : "• ") + bare)
        }.joined(separator: "\n")
    }
    static func indented(_ text: String, out: Bool) -> String {
        text.components(separatedBy: "\n").map { line in
            if line.isEmpty { return line }
            if !out { return "    " + line }
            return line.hasPrefix("\t") ? String(line.dropFirst()) : String(line.dropFirst(min(4, line.prefix { $0 == " " }.count)))
        }.joined(separator: "\n")
    }

    /// An address as it is typed, made whole. Nil when it isn't one.
    static func address(_ typed: String) -> String? {
        var t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !t.contains(where: \.isWhitespace) else { return nil }
        if t.range(of: #"^[^@/:]+@[^@/]+\.[^@/]+$"#, options: .regularExpression) != nil { t = "mailto:" + t }
        if t.range(of: #"^[A-Za-z][A-Za-z0-9+.-]*:"#, options: .regularExpression) == nil { t = "https://" + t }
        guard let url = URL(string: t), ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") else { return nil }
        return t.count > (url.scheme ?? "").count + 3 ? t : nil
    }
}
