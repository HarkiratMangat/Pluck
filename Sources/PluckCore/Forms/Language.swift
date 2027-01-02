import Foundation

/// Which language a piece of code is written in, by the signs and words in it. Right about nine times out of ten from ten lines on, in projects it never saw.
/// Of three lines nobody can always tell, so it says nothing when two are close.
public struct CodeLanguage: Sendable {
    /// The ending of its files, and its name in Markdown.
    public let name: String, ending: String, mark: String

    public static let all: [CodeLanguage] = [
        ("C", "c", "c"), ("C#", "cs", "csharp"), ("C++", "cpp", "cpp"), ("CSS", "css", "css"), ("Go", "go", "go"), ("HTML", "html", "html"), ("Java", "java", "java"), ("JavaScript", "js", "javascript"),
        ("JSON", "json", "json"), ("Kotlin", "kt", "kotlin"), ("PHP", "php", "php"), ("Python", "py", "python"), ("Ruby", "rb", "ruby"), ("Rust", "rs", "rust"), ("Shell", "sh", "sh"), ("SQL", "sql", "sql"),
        ("Swift", "swift", "swift"), ("TypeScript", "ts", "typescript"), ("YAML", "yaml", "yaml"),
    ].map { CodeLanguage(name: $0, ending: $1, mark: $2) }
    public static func named(_ name: String) -> CodeLanguage? { all.first { $0.name == name } }

    /// Nil when it isn't sure.
    public static func guess(_ code: String) -> String? {
        let (name, margin) = judged(code)
        return margin >= 2.5 && name != "Text" ? name : nil
    }
    /// Words set in a fixed-width font, as in Terminal, are no code.
    static func isProse(_ text: String) -> Bool { let (name, margin) = judged(text); return name == "Text" && margin >= 2.5 }

    /// The likeliest, and how far the next one is behind. Two that are nearly the same are told apart by what only one of them has.
    static func judged(_ code: String) -> (name: String, margin: Float) {
        let sums = scores(code), order = sums.indices.sorted { sums[$0] > sums[$1] }, names = LanguageTable.names, best = names[order[0]], bare = emptied(code)
        func margin(_ family: Set<String>) -> Float { sums[order[0]] - sums[order.first { !family.contains(names[$0]) }!] }
        func has(_ pattern: String) -> Bool { bare.range(of: pattern, options: .regularExpression) != nil }
        switch best {
        case "JavaScript", "TypeScript": return (has(onlyTypeScript) ? "TypeScript" : "JavaScript", margin(["JavaScript", "TypeScript"]))
        case "C", "C++": return (has(onlyCPlusPlus) ? "C++" : "C", margin(["C", "C++"]))
        default: return (best, margin([best]))
        }
    }
    private static let type = #"(?:string|number|boolean|any|void|unknown|never|null|undefined|object|[A-Z]\w*)\b"#
    private static let onlyTypeScript = #"(?m)^\s*(?:export\s+|declare\s+)*(?:interface|type|enum|namespace|abstract class)\s+\w+\s*[<={]|^\s*(?:export\s+)?(?:declare|import type|export type)\b|[\w)\]]\??:\s*"# + type
        + #"(?:<[^>]*>)?(?:\[\])*\s*(?:=[^=>]|=>|\)|\||;|\{|$)|\bas\s+(?:const\b|"# + type + #")|\b(?:private|public|protected|readonly)\s+\w+|\w<"# + type + #"(?:\[\]|,|>|\s)|\w!\."#
    private static let onlyCPlusPlus = #"::|\b(?:class|template|typename|namespace|nullptr|constexpr|noexcept|auto|using|public|private|virtual|override|decltype|static_cast|explicit|operator)\b|\bstd\b|\w&\s+\w|\w&&|#include\s*<\w+>|\b(?:new|delete|try|catch|throw)\b"#

    // MARK: Counting

    private static let table: [String: [Float]] = Dictionary(uniqueKeysWithValues: LanguageTable.signs.split(separator: "\n").map { line in
        let marks = line.utf8.prefix(LanguageTable.names.count).map { Float(($0 == 35 ? 92 : $0) - 36) * LanguageTable.step }
        return (String(line.dropFirst(LanguageTable.names.count)), marks)
    })
    private static func scores(_ code: String) -> [Float] {
        var sums = LanguageTable.start
        for sign in signs(code) { if let marks = table[sign] { for i in sums.indices { sums[i] += marks[i] } } }
        return sums
    }

    private static let string = try! NSRegularExpression(pattern: #""(?:[^"\\\n]|\\.)*"|'(?:[^'\\\n]|\\.)*'|`[^`\n]*`"#)
    private static let comment = try! NSRegularExpression(pattern: #"^(//|/\*|\*|#(?!\w|!|\[)|--|<!--)"#)
    private static let sign = try! NSRegularExpression(pattern: #"[A-Za-z_][A-Za-z_0-9]*|//|/\*|<!--|</|/>|=>|->|::|:=|===|!==|==|!=|&&|\|\||\?\.|\?\?|\.\.\.|\.\.|<-|\+=|-=|--|\+\+|[^\sA-Za-z_0-9]"#)

    /// What stands between quotes says nothing about the language.
    private static func emptied(_ line: String) -> String {
        let s = line as NSString, out = NSMutableString(string: line)
        for m in string.matches(in: line, range: NSRange(location: 0, length: s.length)).reversed() { let q = s.substring(with: NSRange(location: m.range.location, length: 1)); out.replaceCharacters(in: m.range, with: q + q) }
        return out as String
    }
    /// The same signs as in scripts/languages.py: each one, each with the next, and how a line begins and ends.
    private static func signs(_ code: String) -> Set<String> {
        func isWord(_ s: String) -> Bool { s.first!.isLetter || s.first!.isNumber }
        var all = Set<String>()
        for line in code.split(whereSeparator: \.isNewline) {
            let bare = emptied(line.trimmingCharacters(in: .whitespaces)), s = bare as NSString, whole = NSRange(location: 0, length: s.length)
            // A comment is prose: only how it begins counts.
            if let m = comment.firstMatch(in: bare, range: whole) { all.insert("^" + s.substring(with: m.range)); continue }
            let found = sign.matches(in: bare, range: whole).map { s.substring(with: $0.range) }
            guard let first = found.first, let last = found.last else { continue }
            all.insert("^" + first); all.insert("$" + last); all.formUnion(found)
            for (a, b) in zip(found, found.dropFirst()) where found.count < 12 || !(isWord(a) && isWord(b)) { all.insert(a + " " + b) }
        }
        return all
    }
}
