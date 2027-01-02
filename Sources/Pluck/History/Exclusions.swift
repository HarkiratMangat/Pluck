import AppKit
import CryptoKit

/// What never goes into history. It is still copied: only the saving is skipped.
@MainActor
final class Exclusions: ObservableObject {
    static let shared = Exclusions()

    enum Rule: String, CaseIterable, Identifiable {
        case except, only
        var id: String { rawValue }
    }
    enum Reason: Equatable { case asked, app, phrase, secret, card, code, notReady }

    private let store = Place.defaults
    @Published var appRule: Rule { didSet { store.set(appRule.rawValue, forKey: "appRule") } }
    /// Bundle identifiers, one list per rule, so switching back and forth loses nothing.
    @Published var apps: [Rule: [String]] { didSet { for r in Rule.allCases { store.set(apps[r] ?? [], forKey: "apps.\(r.rawValue)") } } }
    @Published var phraseRule: Rule { didSet { store.set(phraseRule.rawValue, forKey: "phraseRule") } }
    /// As private as the captures themselves, so they are locked with the same key.
    @Published private(set) var phrases: [Rule: [String]] = [:]
    private var key: SymmetricKey?
    /// The saved phrases could not be opened and have to be entered again.
    @Published private(set) var lostPhrases = false

    private init() {
        appRule = Rule(rawValue: store.string(forKey: "appRule") ?? "") ?? .except
        phraseRule = Rule(rawValue: store.string(forKey: "phraseRule") ?? "") ?? .except
        apps = Dictionary(uniqueKeysWithValues: Rule.allCases.map { ($0, Place.defaults.stringArray(forKey: "apps.\($0.rawValue)") ?? []) })
    }

    func unlock(_ key: SymmetricKey) {
        self.key = key
        guard let locked = store.data(forKey: "phrases") else { return }
        guard let data = try? Vault.open(locked, key), let saved = try? JSONDecoder().decode([String: [String]].self, from: data) else {
            // Locked with a key that is gone. Nothing is saved until they are entered again or given up on.
            lostPhrases = true
            return
        }
        phrases = Dictionary(uniqueKeysWithValues: saved.compactMap { k, v in Rule(rawValue: k).map { ($0, v) } })
    }

    var canEditPhrases: Bool { key != nil }

    func setPhrases(_ list: [String], for rule: Rule) {
        guard let key else { return }
        lostPhrases = false
        var seen = Set<String>()
        phrases[rule] = list.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
        let plain = Dictionary(uniqueKeysWithValues: phrases.map { ($0.key.rawValue, $0.value) })
        if let data = try? JSONEncoder().encode(plain), let locked = try? Vault.seal(data, key) { store.set(locked, forKey: "phrases") }
    }

    /// Whether finding out which apps lie under a selection is worth the trouble.
    var needsApps: Bool { appRule == .only || !(apps[.except] ?? []).isEmpty }

    /// Under a selection, but nobody knows whose window it was.
    nonisolated static let unknown = "?"

    /// Nil when the text may be saved. `owners` are the apps under the selection, nil if it did not come from the screen.
    func reason(for text: String, owners: Set<String>?) -> Reason? {
        // There are phrases, and they can't be read yet.
        if lostPhrases { return .notReady }
        if key == nil, store.data(forKey: "phrases") != nil || phraseRule == .only { return .notReady }
        // Better one capture too few in history than one too many.
        if needsApps, owners?.contains(Self.unknown) == true { return .app }
        let listed = Set(apps[appRule] ?? [])
        switch appRule {
        // One listed app under a corner of the selection is enough to leave it out.
        case .except: if let owners, !owners.isDisjoint(with: listed) { return .app }
        case .only: guard let owners, !owners.isEmpty, owners.isSubset(of: listed) else { return .app }
        }
        let list = phrases[phraseRule] ?? [], hit = list.contains { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
        if hit == (phraseRule == .except) { return .phrase }
        let p = Preferences.shared
        if p.skipsSecrets, Sensitive.isSecret(text) { return .secret }
        if p.skipsCards, Sensitive.hasCard(text) || Sensitive.hasAccount(text) { return .card }
        if p.skipsCodes, Sensitive.isCode(text) { return .code }
        return nil
    }

    nonisolated static func windowList() -> [[CFString: Any]]? { CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] }

    /// The apps whose windows can be seen inside an area, in points from the top left of its display.
    nonisolated static func owners(of area: CGRect, on display: CGDirectDisplayID, in windows: [[CFString: Any]]? = windowList()) -> Set<String> {
        guard let windows else { return [unknown] }
        return Set(self.windows(under: area, on: display, in: windows).keys.map { NSRunningApplication(processIdentifier: $0)?.bundleIdentifier ?? unknown })
    }

    /// The windows that show there, by app.
    nonisolated static func windows(under area: CGRect, on display: CGDirectDisplayID, in list: [[CFString: Any]]) -> [pid_t: [CGRect]] {
        let origin = CGDisplayBounds(display).origin, place = area.offsetBy(dx: origin.x, dy: origin.y), me = getpid()
        let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first?.processIdentifier
        let whole = CGDisplayBounds(display).width * CGDisplayBounds(display).height * 0.95
        let shown = list.compactMap { w -> (pid: pid_t, frame: CGRect, isOrdinary: Bool)? in
            guard let pid = w[kCGWindowOwnerPID] as? pid_t, pid != me, (w[kCGWindowAlpha] as? Double ?? 1) > 0.05,
                  let bounds = w[kCGWindowBounds] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds), frame.intersects(place) else { return nil }
            let isOrdinary = w[kCGWindowLayer] as? Int ?? 0 <= 0
            // The Dock lays a clear window over the whole screen. Only the Dock is known to: from any other app it counts,
            // since what it shows may be what was selected.
            if pid == dock, !isOrdinary, frame.width * frame.height > whole { return nil }
            return (pid, frame, isOrdinary)
        }
        // The list runs from front to back. The first ordinary window at a point is the one that shows there. Whatever
        // floats above it counts as well, but may be see-through, so the search goes on below.
        var seen: [pid_t: [CGRect]] = [:]
        let n = 12
        for i in 0..<n { for j in 0..<n {
            let point = CGPoint(x: place.minX + place.width * (CGFloat(i) + 0.5) / CGFloat(n), y: place.minY + place.height * (CGFloat(j) + 0.5) / CGFloat(n))
            for w in shown where w.frame.contains(point) {
                if seen[w.pid]?.contains(w.frame) != true { seen[w.pid, default: []].append(w.frame) }
                if w.isOrdinary { break }
            }
        } }
        return seen
    }
}

/// Text that is better forgotten. Careful guesses: each one can be turned off.
enum Sensitive {
    static func isSecret(_ text: String) -> Bool {
        if matches(text, #"-----BEGIN [A-Z ]*PRIVATE KEY"#) { return true }
        if matches(text, #"\b(sk-[A-Za-z0-9_-]{16,}|gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[0-9A-Z]{16}|xox[abprs]-[A-Za-z0-9-]{10,}|AIza[0-9A-Za-z_-]{30,}|glpat-[A-Za-z0-9_-]{16,}|eyJ[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{10,}\.[A-Za-z0-9_-]{5,})"#) { return true }
        if matches(text, #"(?i)\b(password|passwd|passcode|passphrase|passwort|contrase[nñ]a|mot de passe|secret|api[ _-]?key|access[ _-]?token|auth[ _-]?token|client[ _-]?secret)\b["']?\s*[:=]\s*["']?(?![A-Za-z_.]+\()\S{4,}"#) { return true }
        // A single word that mixes everything, the way generated passwords do. Links, paths and file names are not that.
        let word = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (12...128).contains(word.count), !word.contains(where: \.isWhitespace), word.allSatisfy(\.isASCII),
              !matches(word, #"(?i)^(https?:|mailto:|www\.|~?/|[a-z]:\\)|@[a-z0-9-]+\.[a-z]|\.[a-z]{2,5}$"#) else { return false }
        let kinds = [word.contains(where: \.isLowercase), word.contains(where: \.isUppercase), word.contains(where: \.isNumber), word.contains { !$0.isLetter && !$0.isNumber }].filter { $0 }.count
        let digitsInside = matches(word, #"[A-Za-z][0-9]+[A-Za-z]|[0-9][A-Za-z]+[0-9]"#)
        return kinds >= 3 && digitsInside && Set(word).count * 2 >= min(word.count, 24)
    }

    static func hasCard(_ text: String) -> Bool {
        groups(text, #"(?<![0-9])[3-6][0-9](?:[ -]?[0-9]){11,17}(?![0-9])"#).contains { found in
            let digits = found.compactMap(\.wholeNumberValue)
            guard (13...19).contains(digits.count), Set(digits).count > 1 else { return false }
            let sum = digits.reversed().enumerated().reduce(0) { $0 + ($1.offset % 2 == 0 ? $1.element : ($1.element * 2 > 9 ? $1.element * 2 - 9 : $1.element * 2)) }
            return sum % 10 == 0
        }
    }

    /// A bank account number as most countries write it (IBAN). Each country has its length, and two digits check all the others.
    static func hasAccount(_ text: String) -> Bool {
        // Looked for from every place where one could begin: a reference number right before it would swallow it otherwise.
        groups(text, #"(?<![A-Za-z0-9])(?=([A-Z]{2}[0-9]{2}(?:\s?[A-Z0-9]){11,30}))"#).contains { found in
            let all = found.filter { !$0.isWhitespace }
            guard let length = accounts[String(all.prefix(2))], all.count >= length else { return false }
            let one = all.prefix(length)
            return (one.dropFirst(4) + one.prefix(4)).reduce(0) { sum, c in let v = c.wholeNumberValue ?? Int(c.asciiValue ?? 65) - 55; return (sum * (v > 9 ? 100 : 10) + v) % 97 } == 1
        }
    }
    private static let accounts: [String: Int] = ["AD": 24, "AE": 23, "AL": 28, "AT": 20, "AZ": 28, "BA": 20, "BE": 16, "BG": 22, "BH": 22, "BR": 29, "BY": 28, "CH": 21, "CR": 22, "CY": 28, "CZ": 24, "DE": 22, "DK": 18, "DO": 28, "EE": 20, "EG": 29, "ES": 24, "FI": 18, "FO": 18, "FR": 27, "GB": 22, "GE": 22, "GI": 23, "GL": 18, "GR": 27, "GT": 28, "HR": 21, "HU": 28, "IE": 22, "IL": 23, "IQ": 23, "IS": 26, "IT": 27, "JO": 30, "KW": 30, "KZ": 20, "LB": 28, "LI": 21, "LT": 20, "LU": 20, "LV": 21, "MC": 27, "MD": 24, "ME": 22, "MK": 19, "MR": 27, "MT": 31, "MU": 30, "NL": 18, "NO": 15, "PK": 24, "PL": 28, "PS": 29, "PT": 25, "QA": 29, "RO": 24, "RS": 22, "SA": 24, "SE": 24, "SI": 19, "SK": 24, "SM": 27, "TN": 24, "TR": 26, "UA": 29, "VA": 22, "XK": 20]

    static func isCode(_ text: String) -> Bool {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if matches(t, #"^([0-9]{6}|[0-9]{3}[ -][0-9]{3}|G-[0-9]{6})$"#) { return true }
        guard t.count < 400 else { return false }
        return matches(t, #"(?i)(verification|security|one[- ]time|login|sign[- ]in|authentication|confirmation|access|2fa|otp)\W+(\w+\W+){0,3}?(code|pin|password|passcode)|\botp\b|your code"#)
            && matches(t, #"(?<![0-9.,$€£#])([0-9]{4,8}|[0-9]{3}[ -][0-9]{3})(?![0-9]|[.,][0-9])"#)
    }

    private static func matches(_ text: String, _ pattern: String) -> Bool { text.range(of: pattern, options: .regularExpression) != nil }
    private static func groups(_ text: String, _ pattern: String) -> [String] {
        let all = try! NSRegularExpression(pattern: pattern).matches(in: text, range: NSRange(text.startIndex..., in: text))
        return all.compactMap { Range($0.range(at: $0.numberOfRanges - 1), in: text).map { String(text[$0]) } }
    }
}
