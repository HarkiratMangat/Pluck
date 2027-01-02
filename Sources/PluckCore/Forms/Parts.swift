import Foundation

/// What a page is made of, in reading order. From this it is written down in every other form. Kept with a capture, since its text alone no longer tells.
public enum Part: Codable, Equatable, Hashable, Sendable {
    case text(String)
    /// Without a language when Pluck isn't sure of it.
    case code(String, language: String?)
    /// Row by row, cell by cell. The first row is the heading.
    case table([[String]])
    /// As LaTeX.
    case formula(String)
}

extension Page {
    /// The same as `text`, before it is known how tables are written.
    public func parts(_ options: TextOptions) -> [Part] {
        var all: [Part] = drawing.map { [.code($0, language: nil)] } ?? []
        for block in blocks { all += Self.parts(of: block, options) }
        return all
    }

    private static func parts(of rows: [[TextLine]], _ options: TextOptions) -> [Part] {
        guard !rows.isEmpty else { return [] }
        var plainly = options
        (plainly.tables, plainly.fencesCode) = (.text, false)
        func text(_ rows: [[TextLine]]) -> [Part] { let t = written(rows, plainly); return t.isEmpty ? [] : [.text(t)] }
        // The numbers beside it would make every language look strange.
        if let (code, _) = counted(rows) { return [.code(written(rows, plainly), language: CodeLanguage.guess(written(code.filter { !$0.isEmpty }, plainly)))] }
        if rows.count > 1, monospacedAdvance(rows) != nil {
            let t = written(rows, plainly)
            if t.isEmpty { return [] }
            // Some menus are set as evenly as code. Without a language and without a single sign that code has, it is words.
            let language = CodeLanguage.guess(t), lines = t.split(separator: "\n"), signed = lines.filter { $0.contains { "{}()[];=<>$#/\\|_\"`".contains($0) } }.count
            return CodeLanguage.isProse(t) || language == nil && signed * 5 < lines.count ? [.text(t)] : [.code(t, language: language)]
        }
        guard let table = Table(in: rows) else { return text(rows) }
        return text(Array(rows[..<table.range.lowerBound])) + [.table(table.rows(isLeftwards: readsLeftwards(rows)) { options.polish.apply(toCell: $0) })] + parts(of: Array(rows[table.range.upperBound...]), options)
    }
}

/// What a capture mostly is, which decides what it can be copied as.
public enum Kind: String, Sendable { case text, table, code, formula }

extension [Part] {
    public var kind: Kind {
        func has(_ f: (Part) -> Bool) -> Bool { contains(where: f) }
        if has({ if case .formula = $0 { true } else { false } }) { return .formula }
        if has({ if case .table = $0 { true } else { false } }) { return .table }
        // A few lines of code in a page of words are not what the page is about.
        let all = reduce(into: (code: 0, text: 0)) { n, p in switch p { case .code(let t, _): n.code += t.count; case .text(let t): n.text += t.count; default: break } }
        return all.code > all.text ? .code : .text
    }
    public var tables: [[[String]]] { compactMap { if case .table(let t) = $0 { t } else { nil } } }
    /// Of the longest piece of code.
    public var language: String? { compactMap { p -> (String, String?)? in if case .code(let t, let l) = p { (t, l) } else { nil } }.max { $0.0.count < $1.0.count }?.1 }
    public func speaking(_ language: String) -> [Part] { map { if case .code(let t, _) = $0 { .code(t, language: language) } else { $0 } } }
}

/// Every way a capture can be written down. What goes along for apps that know tables and lists is HTML.
public enum Form: String, CaseIterable, Sendable {
    /// As it was copied first.
    case text
    case table, csv, markdown, bullets, json
    case latex, equation, plainFormula, picture
    case paragraph, checklist

    /// Those that fit, the most useful first. What is on the clipboard already comes last.
    public static func fitting(_ parts: [Part]) -> [Form] {
        switch parts.kind {
        case .table: [.table, .bullets, .markdown, .csv, .json, .text]
        case .code: [.markdown, .text]
        case .formula: (parts.isReadable ? [.equation] : []) + [.picture] + (parts.isReadable ? [.plainFormula] : []) + [.markdown, .latex]
        case .text: [.paragraph, .bullets, .checklist, .markdown, .text]
        }
    }
}

extension [Part] {
    /// Whether the equation was understood, and not only copied.
    var isReadable: Bool { allSatisfy { if case .formula(let f) = $0 { Equation(f) != nil } else { true } } }

    /// Nothing for `text` and `picture`, which aren't written from the parts.
    public func written(as form: Form) -> (text: String, html: String?)? {
        func joined(_ f: (Part) -> String?) -> String { compactMap(f).filter { !$0.isEmpty }.joined(separator: "\n\n") }
        func plain(_ p: Part) -> String { switch p { case .text(let t), .code(let t, _), .formula(let t): t; case .table(let t): TableStyle.text.written(t) } }
        switch form {
        case .text, .picture: return nil
        case .table:
            return (joined { if case .table(let t) = $0 { TableStyle.tabs.written(t) } else { plain($0) } }, html)
        case .csv:
            return (tables.map(TableStyle.csv.written).joined(separator: "\n\n"), nil)
        case .markdown:
            return (joined { p in
                switch p {
                case .text(let t): t
                case .code(let t, let l): Page.fenced(t, l.flatMap { CodeLanguage.named($0)?.mark } ?? "")
                case .table(let t): TableStyle.markdown.written(t)
                case .formula(let f): "$$\n\(f)\n$$"
                }
            }, nil)
        case .bullets, .checklist:
            let isCheck = form == .checklist
            let lists = map { p -> [Bullet] in if case .table(let t) = p { Bullet.rows(t) } else { Bullet.lines(plain(p)) } }
            let text = lists.filter { !$0.isEmpty }.map { $0.map { $0.written(isCheck ? "- [ ] " : "- ") }.joined(separator: "\n") }.joined(separator: "\n\n")
            return (text, isCheck ? nil : lists.filter { !$0.isEmpty }.map(Bullet.html).joined())
        case .json:
            return (Self.json(tables), nil)
        case .latex: return (joined { if case .formula(let f) = $0 { f } else { nil } }, nil)
        // As text only: Word makes an equation of it, and as HTML it falls apart in Notes.
        case .equation: return (joined { if case .formula(let f) = $0 { Equation(f)?.mathML } else { nil } }, nil)
        case .plainFormula: return (joined { if case .formula(let f) = $0 { Equation(f)?.plain } else { nil } }, nil)
        case .paragraph: return (joined { plain($0).split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.reduce("") { Split.mended($0, $1) ?? $0 + Page.joiner($0, $1) + $1 } }, nil)
        }
    }

    var html: String {
        map { p in
            switch p {
            case .text(let t): t.components(separatedBy: "\n\n").map { "<p>\($0.forHTML)</p>" }.joined()
            case .code(let t, _), .formula(let t): "<pre>\(t.forHTML(keepsLines: true))</pre>"
            case .table(let rows):
                "<table>" + rows.enumerated().map { i, r in "<tr>" + r.map { i == 0 ? "<th>\($0.forHTML)</th>" : "<td>\($0.forHTML)</td>" }.joined() + "</tr>" }.joined() + "</table>"
            }
        }.joined()
    }

    /// A list of rows, each with the headings as names. Numbers stay as they were read, since 007 is no number.
    private static func json(_ tables: [[[String]]]) -> String {
        func quoted(_ s: String) -> String { (try? JSONEncoder.plain.encode(s)).map { String(decoding: $0, as: UTF8.self) } ?? "\"\"" }
        func list(_ rows: [[String]]) -> String {
            var names: [String] = []
            for (i, n) in rows[0].enumerated() { let n = n.isEmpty ? "column \(i + 1)" : n; names.append(names.contains(n) ? "\(n) \(i + 1)" : n) }
            return "[\n" + rows.dropFirst().map { r in "  {" + zip(names, r).map { "\(quoted($0)): \(quoted($1))" }.joined(separator: ", ") + "}" }.joined(separator: ",\n") + "\n]"
        }
        return tables.count == 1 ? list(tables[0]) : "[\n" + tables.map(list).joined(separator: ",\n") + "\n]"
    }
}

/// A line of a list, and what stands below it.
struct Bullet {
    var text: String, below: [String] = []

    /// Two columns are a name and its value, on one line. With more, each value has its heading in front.
    static func rows(_ table: [[String]]) -> [Bullet] {
        guard let names = table.first else { return [] }
        return table.dropFirst().compactMap { row in
            guard let first = row.firstIndex(where: { !$0.isEmpty }) else { return nil }
            if names.count == 2 { return Bullet(text: row.filter { !$0.isEmpty }.joined(separator: ": ")) }
            return Bullet(text: row[first], below: zip(names, row).enumerated().compactMap { i, c in i == first || c.1.isEmpty ? nil : c.0.isEmpty ? c.1 : "\(c.0): \(c.1)" })
        }
    }
    /// One for each line. The bullets it had are not written twice.
    static func lines(_ text: String) -> [Bullet] {
        text.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: #"^([•◦▪‣●○–—*·☐☑✓-]|\d{1,3}[.)])\s+"#, with: "", options: .regularExpression) }.filter { !$0.isEmpty }.map { Bullet(text: $0) }
    }
    func written(_ mark: String) -> String { ([mark + text] + below.map { "  " + mark + $0 }).joined(separator: "\n") }
    static func html(_ list: [Bullet]) -> String { "<ul>" + list.map { b in "<li>\(b.text.forHTML)" + (b.below.isEmpty ? "" : "<ul>" + b.below.map { "<li>\($0.forHTML)</li>" }.joined() + "</ul>") + "</li>" }.joined() + "</ul>" }
}

private extension JSONEncoder { static let plain: JSONEncoder = { let e = JSONEncoder(); e.outputFormatting = .withoutEscapingSlashes; return e }() }

extension String {
    var forHTML: String { forHTML(keepsLines: false) }
    func forHTML(keepsLines: Bool) -> String {
        let s = replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;").replacingOccurrences(of: "\"", with: "&quot;")
        return keepsLines ? s : s.replacingOccurrences(of: "\n", with: "<br>")
    }
}
