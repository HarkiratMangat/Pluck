import Foundation

/// What a capture is called as a file, and how it looks in one that holds nothing but letters.
extension [Part] {
    /// By what is in it. Nothing when that makes no name.
    public var fileName: String? {
        switch kind {
        case .formula: return "Equation"
        case .code:
            let all = compactMap { if case .code(let t, _) = $0 { t } else { nil } }.joined(separator: "\n")
            guard let at = all.range(of: #"(?m)^\s*(?:(?:export|default|public|private|static|final|async|abstract|pub|open)\s+)*(?:def|func|function|fn|fun|class|struct|enum|interface|trait|module)\s+[A-Za-z_]\w*"#, options: .regularExpression) else { return nil }
            return all[at].split(whereSeparator: \.isWhitespace).last.map(String.init)
        case .table, .text:
            // A table goes by what stands above it, or else by its heading.
            for p in self {
                switch p {
                case .text(let t), .code(let t, _): for line in t.split(whereSeparator: \.isNewline) { if let n = Self.named(String(line)) { return n } }
                case .table(let rows): if let n = Self.named((rows.first ?? []).filter { !$0.isEmpty }.joined(separator: ", ")) { return n }
                case .formula: break
                }
            }
            return nil
        }
    }

    private static func named(_ line: String) -> String? {
        var s = line.replacingOccurrences(of: #"^\s*([•◦▪‣●○–—*·☐☑✓#>-]+|\d{1,3}[.)])\s+"#, with: "", options: .regularExpression)
        // The Finder writes a slash for a colon and the other way round, so neither gets in. Nor does what nobody can see.
        s = s.replacingOccurrences(of: #"[/:\\]+"#, with: " ", options: .regularExpression)
        s = String(String.UnicodeScalarView(s.unicodeScalars.filter { ![.control, .format, .privateUse].contains($0.properties.generalCategory) })).split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if s.count > 40 {
            let cut = s.prefix(41)
            s = String(cut.lastIndex(of: " ").map { cut[..<$0] } ?? cut.prefix(40))
        }
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " .,;-–—|"))
        return s.contains { $0.isLetter || $0.isNumber } ? s : nil
    }

    /// Its tables with their columns under each other, which only holds where all letters are as wide.
    public var linedUp: String {
        map { p in
            switch p {
            case .text(let t), .code(let t, _), .formula(let t): return t
            case .table(let rows):
                let n = rows.map(\.count).max() ?? 0, widths = (0..<n).map { k in rows.map { k < $0.count ? Self.wide($0[k]) : 0 }.max() ?? 0 }
                return rows.map { r in
                    var line = ""
                    for (k, cell) in r.enumerated() { line += cell; if k < r.count - 1 { line += String(repeating: " ", count: widths[k] - Self.wide(cell) + 2) } }
                    return String(line.reversed().drop { $0 == " " }.reversed())
                }.joined(separator: "\n")
            }
        }.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    /// Chinese, Japanese, Korean and emoji take two places.
    private static func wide(_ s: String) -> Int {
        s.reduce(0) { n, c in
            guard let u = c.unicodeScalars.first else { return n }
            let v = u.value
            return n + (u.properties.isEmojiPresentation || [0x1100...0x115F, 0x2E80...0xA4CF, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x20000...0x3FFFD].contains { $0.contains(v) } ? 2 : 1)
        }
    }
}
