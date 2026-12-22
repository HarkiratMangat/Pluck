import Foundation

enum Cleanup {
    /// The models were trained on a lot of Chinese, so Latin text sometimes comes back with fullwidth punctuation
    /// or a one-piece "℃". Lines that contain no Chinese or Japanese get their ordinary characters back.
    static func normalise(_ line: String) -> String {
        let text = keyboardSymbols(line.trimmingCharacters(in: .whitespaces))
        let isEastAsian = text.unicodeScalars.contains { (0x3040...0x30FF).contains($0.value) || (0x3400...0x9FFF).contains($0.value) }
        guard !isEastAsian else { return text }
        var out = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            switch s.value {
            case 0xFF01...0xFF5E: out.append(Unicode.Scalar(s.value - 0xFEE0)!)
            case 0x3000: out.append(" ")
            case 0x3001: out.append(",")
            case 0x3002: out.append(".")
            case 0x2103, 0x2109:
                if out.last != "°" { out.append("°") }
                out.append(s.value == 0x2103 ? "C" : "F")
            default: out.append(s)
            }
        }
        return String(out)
    }

    /// ⌃ and ^ are the same shape. It is the Control key when a key or another modifier follows, and a caret otherwise.
    private static func keyboardSymbols(_ text: String) -> String {
        guard text.contains(where: { $0 == "⌃" || $0 == "^" }) else { return text }
        let c = Array(text)
        return String(c.indices.map { i in
            guard c[i] == "⌃" || c[i] == "^" else { return c[i] }
            let next = i + 1 < c.count ? c[i + 1] : " ", previous = i > 0 ? c[i - 1] : " "
            if "⌥⇧⌘".contains(next) || "⌥⇧⌘".contains(previous) { return "⌃" }
            let ends = i + 2 >= c.count || !(c[i + 2].isLetter || c[i + 2].isNumber)
            return c[i] == "⌃" && previous == " " && ends && (next.isUppercase || next.isNumber || "←→↑↓⏎⎋⇥⌫".contains(next)) ? "⌃" : "^"
        })
    }
}
