import Foundation

/// Writing systems with a reading model of their own. Latin, Chinese and Japanese share the main one.
public enum Script: String, CaseIterable, Sendable {
    case korean, cyrillic, greek, arabic, devanagari, thai, tamil, telugu

    func contains(_ c: Unicode.Scalar) -> Bool {
        switch self {
        case .korean: (0xAC00...0xD7A3).contains(c.value) || (0x1100...0x11FF).contains(c.value) || (0x3130...0x318F).contains(c.value)
        case .cyrillic: (0x0400...0x052F).contains(c.value)
        case .greek: (0x0370...0x03FF).contains(c.value) || (0x1F00...0x1FFF).contains(c.value)
        case .arabic: Bidi.isArabic(c)
        case .devanagari: (0x0900...0x097F).contains(c.value)
        case .thai: (0x0E00...0x0E7F).contains(c.value)
        case .tamil: (0x0B80...0x0BFF).contains(c.value)
        case .telugu: (0x0C00...0x0C7F).contains(c.value)
        }
    }

    func appears(in text: String) -> Bool { text.unicodeScalars.contains(where: contains) }
}

/// Which model reads a line. Automatic looks at each line and decides.
public enum Language: Hashable, Sendable {
    case automatic, standard, script(Script)
}

/// Models read a line from left to right as it is drawn. Arabic is stored in the order it is spoken.
enum Bidi {
    static func isArabic(_ c: Unicode.Scalar) -> Bool {
        (0x0600...0x06FF).contains(c.value) || (0x0750...0x077F).contains(c.value) || (0x08A0...0x08FF).contains(c.value)
            || (0xFB50...0xFDFF).contains(c.value) || (0xFE70...0xFEFF).contains(c.value)
    }
    private static let mirrored: [String: String] = ["(": ")", ")": "(", "[": "]", "]": "[", "{": "}", "}": "{", "«": "»", "»": "«", "<": ">", ">": "<"]

    /// Reverses the line, then turns numbers and words in other scripts the right way round again.
    static func spokenOrder(_ drawn: [String]) -> [String] {
        func isArabicLetter(_ s: String) -> Bool { s.unicodeScalars.contains { isArabic($0) && !($0.properties.numericType != nil) && !"،؛؟٪٫٬".unicodeScalars.contains($0) } }
        func runsForward(_ s: String) -> Bool { !isArabicLetter(s) && s.unicodeScalars.contains { $0.properties.isAlphabetic || $0.properties.numericType != nil } }
        guard drawn.contains(where: isArabicLetter) else { return drawn }
        let reversed = Array(drawn.reversed())
        var result: [String] = [], i = 0
        while i < reversed.count {
            guard runsForward(reversed[i]) else { result.append(mirrored[reversed[i]] ?? reversed[i]); i += 1; continue }
            // A run may hold spaces and points between its words, "macOS 27.0", but does not end with them.
            var end = i, j = i
            while j < reversed.count, !isArabicLetter(reversed[j]) { if runsForward(reversed[j]) { end = j }; j += 1 }
            result += reversed[i...end].reversed()
            i = end + 1
        }
        return result
    }
}
