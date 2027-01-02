import Foundation

/// Writing systems with a reading model of their own. Latin, Chinese and Japanese share the main one.
public enum Script: String, CaseIterable, Sendable {
    case korean, cyrillic, greek, arabic, devanagari, thai, tamil, telugu, bengali, gujarati, gurmukhi, kannada, malayalam, odia, hebrew, georgian

    /// The folder of its model. The scripts of India share one, and so do Hebrew and Georgian.
    var model: String {
        switch self {
        case .korean, .cyrillic, .greek, .arabic, .thai: rawValue
        case .devanagari, .tamil, .telugu, .bengali, .gujarati, .gurmukhi, .kannada, .malayalam, .odia: Self.indic
        case .hebrew, .georgian: Self.myna
        }
    }
    static let indic = "indic", myna = "myna"
    /// Whether a text has letters that this model is for.
    static func appears(_ model: String, in text: String) -> Bool { allCases.contains { $0.model == model && $0.appears(in: text) } }

    func contains(_ c: Unicode.Scalar) -> Bool {
        switch self {
        case .korean: (0xAC00...0xD7A3).contains(c.value) || (0x1100...0x11FF).contains(c.value) || (0x3130...0x318F).contains(c.value)
        case .cyrillic: (0x0400...0x052F).contains(c.value)
        case .greek: (0x0370...0x03FF).contains(c.value) || (0x1F00...0x1FFF).contains(c.value)
        case .arabic: Bidi.isArabic(c)
        case .hebrew: Bidi.isHebrew(c)
        case .georgian: (0x10A0...0x10FF).contains(c.value) || (0x1C90...0x1CBF).contains(c.value)
        case .devanagari: (0x0900...0x097F).contains(c.value)
        case .thai: (0x0E00...0x0E7F).contains(c.value)
        case .tamil: (0x0B80...0x0BFF).contains(c.value)
        case .telugu: (0x0C00...0x0C7F).contains(c.value)
        case .bengali: (0x0980...0x09FF).contains(c.value)
        case .gujarati: (0x0A80...0x0AFF).contains(c.value)
        case .gurmukhi: (0x0A00...0x0A7F).contains(c.value)
        case .kannada: (0x0C80...0x0CFF).contains(c.value)
        case .malayalam: (0x0D00...0x0D7F).contains(c.value)
        case .odia: (0x0B00...0x0B7F).contains(c.value)
        }
    }

    func appears(in text: String) -> Bool { text.unicodeScalars.contains(where: contains) }
}

/// Which model reads a line. Automatic looks at each line and decides.
public enum Language: Hashable, Sendable {
    case automatic, standard, script(Script)
}

/// Models read a line from left to right as it is drawn. Arabic and Hebrew are stored in the order they are spoken.
enum Bidi {
    static func isHebrew(_ c: Unicode.Scalar) -> Bool { (0x0590...0x05FF).contains(c.value) || (0xFB1D...0xFB4F).contains(c.value) }
    static func appears(in text: String) -> Bool { text.unicodeScalars.contains { isArabic($0) || isHebrew($0) } }
    static func isArabic(_ c: Unicode.Scalar) -> Bool {
        (0x0600...0x06FF).contains(c.value) || (0x0750...0x077F).contains(c.value) || (0x08A0...0x08FF).contains(c.value)
            || (0xFB50...0xFDFF).contains(c.value) || (0xFE70...0xFEFF).contains(c.value)
    }
    private static let mirrored: [String: String] = ["(": ")", ")": "(", "[": "]", "]": "[", "{": "}", "}": "{", "«": "»", "»": "«", "<": ">", ">": "<"]

    /// Reverses the line, then turns numbers and words in other scripts the right way round again.
    static func spokenOrder(_ drawn: [String]) -> [String] {
        func isLetter(_ s: String) -> Bool { s.unicodeScalars.contains { (isArabic($0) || isHebrew($0)) && !($0.properties.numericType != nil) && !"،؛؟٪٫٬".unicodeScalars.contains($0) } }
        func isNumber(_ s: String) -> Bool { s.unicodeScalars.contains { $0.properties.numericType != nil } }
        func runsForward(_ s: String) -> Bool { !isLetter(s) && s.unicodeScalars.contains { $0.properties.isAlphabetic || $0.properties.numericType != nil } }
        guard drawn.contains(where: isLetter) else { return drawn }
        // In Hebrew, signs such as $ and % stay on the side of their number where they were drawn.
        let keepsSigns = !drawn.contains { $0.unicodeScalars.contains(where: isArabic) }
        func isSign(_ s: String) -> Bool { keepsSigns && "$€£₪%‰°#".contains(s) }
        let reversed = Array(drawn.reversed())
        var result: [String] = [], i = 0
        while i < reversed.count {
            guard runsForward(reversed[i]) || isSign(reversed[i]) && i + 1 < reversed.count && isNumber(reversed[i + 1]) else { result.append(mirrored[reversed[i]] ?? reversed[i]); i += 1; continue }
            // A run may hold spaces and points between its words, "macOS 27.0", but does not end with them.
            var end = i, j = i
            while j < reversed.count, !isLetter(reversed[j]) { if runsForward(reversed[j]) || j > i && isSign(reversed[j]) && isNumber(reversed[j - 1]) { end = j }; j += 1 }
            // A number to the left of the last word comes after it, or it would have been drawn on the other side.
            if let word = (i...end).last(where: { reversed[$0].unicodeScalars.contains { $0.properties.isAlphabetic } }),
               let space = (word...end).first(where: { reversed[$0] == " " }) { end = space - 1; while end > word, !runsForward(reversed[end]), !isSign(reversed[end]) { end -= 1 } }
            result += reversed[i...end].reversed()
            i = end + 1
        }
        // Some fonts are read with their brackets the wrong way round. The space beside a bracket says which one it is.
        for i in result.indices {
            guard ["(", ")", "[", "]"].contains(result[i]), let other = mirrored[result[i]] else { continue }
            let opens = ["(", "["].contains(result[i]), isLoose = (i == 0 || result[i - 1] == " ", i == result.count - 1 || [" ", ".", ",", ":", ";"].contains(result[i + 1]))
            if isLoose.0 != isLoose.1, opens == isLoose.1 { result[i] = other }
        }
        return result
    }
}
