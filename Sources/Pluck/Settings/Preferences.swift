import AppKit
import PluckCore

enum Model: String, CaseIterable, Identifiable {
    case balanced, fast
    var id: String { rawValue }
}

extension Language {
    /// One model reads all of these.
    static let standardTitle = "English, Spanish, French… Chinese, Japanese"
    var title: String { switch self { case .automatic: "Automatic"; case .standard: Self.standardTitle; case .script(let s): s.title } }
    var stored: String {
        switch self { case .automatic: "automatic"; case .standard: "standard"; case .script(let s): s.rawValue }
    }
    init(stored: String) { self = stored == "standard" ? .standard : Script(rawValue: stored).map(Language.script) ?? .automatic }
}

extension Polish {
    static let switches: [(key: String, name: String, path: WritableKeyPath<Polish, Bool>)] = [
        ("removesEmoji", "Leave out emoji", \.removesEmoji), ("removesSymbols", "Leave out symbols", \.removesSymbols),
        ("removesBullets", "Leave out bullets and list numbers", \.removesBullets), ("removesBlankLines", "Leave out blank lines", \.removesBlankLines),
        ("plainPunctuation", "Use plain quotes and dashes", \.plainPunctuation), ("capitalisesSentences", "Start sentences with a capital letter", \.capitalisesSentences),
        ("calmsCapitals", "Turn ALL CAPS into normal sentences", \.calmsCapitals),
        ("removesLineNumbers", "Leave out line numbers in code", \.removesLineNumbers), ("removesPrompts", "Leave out the $ or % before commands", \.removesPrompts),
        ("removesTracking", "Take tracking out of links", \.removesTracking), ("removesNotes", "Leave out footnote numbers", \.removesNotes),
    ]
}

extension Script {
    var title: String {
        switch self {
        case .korean: "Korean"
        case .cyrillic: "Russian, Ukrainian and other Cyrillic"
        case .greek: "Greek"
        case .arabic: "Arabic, Persian and Urdu"
        case .devanagari: "Hindi, Marathi and Nepali"
        case .thai: "Thai"
        case .tamil: "Tamil"
        case .telugu: "Telugu"
        case .bengali: "Bengali and Assamese"
        case .gujarati: "Gujarati"
        case .gurmukhi: "Punjabi"
        case .kannada: "Kannada"
        case .malayalam: "Malayalam"
        case .odia: "Odia"
        case .hebrew: "Hebrew"
        case .georgian: "Georgian"
        }
    }
}

extension Polish.Replacement {
    static let most = 100
    /// Nothing that can't be seen in the list: no line breaks, control characters or marks that turn text around.
    static func isPlain(_ s: String) -> Bool {
        s.count < 500 && !s.unicodeScalars.contains {
            [.control, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) || (0x202A...0x202E).contains($0.value) || (0x2066...0x2069).contains($0.value)
        }
    }

    /// From pairs of text, leaving out whatever is not one. Each thing to find counts once.
    static func list(_ raw: [Any]?) -> [Polish.Replacement] {
        var seen = Set<String>()
        return (raw ?? []).compactMap { $0 as? [String] }.filter { (2...3).contains($0.count) && !$0[0].isEmpty && $0.allSatisfy(isPlain) && seen.insert($0[0]).inserted }
            .prefix(most).map { Polish.Replacement(find: $0[0], with: $0[1], wholeWords: $0.last!.contains("words") && $0.count == 3, anyCapitals: $0.last!.contains("capitals") && $0.count == 3) }
    }
    /// A third word only when there is something to say, so that older versions still read all the others.
    var stored: [String] { [find, with] + (wholeWords || anyCapitals ? [[wholeWords ? "words" : "", anyCapitals ? "capitals" : ""].filter { !$0.isEmpty }.joined(separator: " ")] : []) }
}

extension TableStyle {
    var title: String {
        switch self { case .text: "Plain text"; case .tabs: "Tabs, for spreadsheets"; case .csv: "CSV"; case .markdown: "Markdown"; case .bullets: "Bullets"; case .json: "JSON" }
    }
}

enum Joiner: String, CaseIterable, Identifiable {
    case newLine, blankLine, space
    var id: String { rawValue }
    var string: String { ["newLine": "\n", "blankLine": "\n\n", "space": " "][rawValue]! }
}

/// How long the notification stays, as moments rather than seconds: how long exactly depends on what it says.
enum Stay: String, CaseIterable, Identifiable {
    case quick, normal, relaxed, long
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var factor: Double { [.quick: 0.6, .normal: 1, .relaxed: 1.8, .long: 3.5][self]! }
}

final class Preferences: ObservableObject {
    static let shared = Preferences()
    private let store = Place.defaults

    @Published var keepLineBreaks: Bool { didSet { store.set(keepLineBreaks, forKey: "keepLineBreaks") } }
    @Published var keepIndentation: Bool { didSet { store.set(keepIndentation, forKey: "keepIndentation") } }
    /// Version 1.0 knew only tabs or none, and still finds its setting after a step back.
    @Published var tables: TableStyle { didSet { store.set(tables.rawValue, forKey: "tables"); store.set(tables == .tabs, forKey: "tabsBetweenColumns") } }
    /// Find and replace, as pairs.
    @Published var replacements: [Polish.Replacement] { didSet { store.set(replacements.map(\.stored), forKey: "replacements") } }
    /// Off until someone turns it on.
    @Published var checksWeekly: Bool { didSet { store.set(checksWeekly, forKey: "checksWeekly"); if checksWeekly { Task { @MainActor in Updater.shared.checkIfDue() } } } }
    /// Nothing in Pluck goes online while this is on, whatever is pressed or turned on.
    @Published var blocksInternet: Bool {
        didSet {
            store.set(blocksInternet, forKey: "blocksInternet")
            // What is on its way stops. Nothing new begins from here on: both ask this setting before every request.
            if blocksInternet { Task { @MainActor in Updater.shared.stopForBlock(); ReaderDownload.shared.stopForBlock(); ReaderDownload.formulas.stopForBlock() } }
        }
    }
    /// Counts only once it has been downloaded.
    @Published var usesExtraReader: Bool { didSet { store.set(usesExtraReader, forKey: "usesExtraReader") } }
    @Published var readsCodes: Bool { didSet { store.set(readsCodes, forKey: "readsCodes") } }
    /// Needs the Accessibility permission as well. Without it nothing is asked.
    @Published var usesExactText: Bool { didSet { store.set(usesExactText, forKey: "usesExactText"); if !usesExactText { DispatchQueue.global().async { Sharing.shared.stop() } } } }
    @Published var joiner: Joiner { didSet { store.set(joiner.rawValue, forKey: "joiner") } }
    @Published var model: Model { didSet { store.set(model.rawValue, forKey: "model") } }

    @Published var language: Language { didSet { store.set(language.stored, forKey: "language") } }
    /// The one that was picked. Several share a reader, and only its name tells them apart.
    @Published var tongue: String? { didSet { store.set(tongue, forKey: "languageName") } }

    @Published var showsResult: Bool { didSet { store.set(showsResult, forKey: "showsResult") } }
    @Published var stay: Stay { didSet { store.set(stay.rawValue, forKey: "stay") } }
    /// Up to 1.0.1 this was only on or off, and still is after a step back.
    @Published var sound: Sound { didSet { store.set(sound.rawValue, forKey: "sound"); store.set(sound != .none, forKey: "playsSound") } }
    @Published var backdrop: Backdrop { didSet { store.set(backdrop.rawValue, forKey: "backdrop") } }
    @Published var freezesScreen: Bool { didSet { store.set(freezesScreen, forKey: "freezesScreen") } }
    @Published var showsMenuIcon: Bool { didSet { store.set(showsMenuIcon, forKey: "showsMenuIcon") } }
    /// Off by default, or people would not find the menu.
    @Published var clicksToCapture: Bool { didSet { store.set(clicksToCapture, forKey: "clicksToCapture") } }
    /// Tidying of the copied text, kept as one setting per switch.
    @Published var polish: Polish { didSet { for x in Polish.switches { store.set(polish[keyPath: x.path], forKey: x.key) } } }
    @Published var historyDays: Int { didSet { store.set(historyDays, forKey: "historyDays") } }
    @Published var skipsSecrets: Bool { didSet { store.set(skipsSecrets, forKey: "skipsSecrets") } }
    @Published var skipsCards: Bool { didSet { store.set(skipsCards, forKey: "skipsCards") } }
    @Published var skipsCodes: Bool { didSet { store.set(skipsCodes, forKey: "skipsCodes") } }
    @Published var hidesUnsaved: Bool { didSet { store.set(hidesUnsaved, forKey: "hidesUnsaved") } }
    @Published var historyLimit: Int { didSet { store.set(historyLimit, forKey: "historyLimit") } }

    @Published var shortcuts: [Action: Shortcut] {
        didSet {
            let raw = Dictionary(uniqueKeysWithValues: Action.allCases.map { ($0.rawValue, shortcuts[$0]?.stored ?? "") })
            store.set(raw, forKey: "shortcuts")
        }
    }

    var hasWelcomed: Bool {
        get { store.bool(forKey: "hasWelcomed") }
        set { store.set(newValue, forKey: "hasWelcomed") }
    }

    /// How far the welcome came, so that it goes on there after macOS made Pluck restart.
    var welcomeStep: Int {
        get { store.integer(forKey: "welcomeStep") }
        set { store.set(newValue, forKey: "welcomeStep") }
    }

    /// The last captured area, in points from the top left of its display.
    var lastArea: (display: CGDirectDisplayID, rect: CGRect)? {
        get {
            guard let a = store.array(forKey: "lastArea") as? [Double], a.count == 5 else { return nil }
            return (CGDirectDisplayID(a[0]), CGRect(x: a[1], y: a[2], width: a[3], height: a[4]))
        }
        set {
            guard let v = newValue else { return store.removeObject(forKey: "lastArea") }
            store.set([Double(v.display), v.rect.minX, v.rect.minY, v.rect.width, v.rect.height], forKey: "lastArea")
        }
    }

    /// The switches and the replacements together.
    var tidying: Polish {
        var p = polish
        p.replacements = replacements
        return p
    }

    var textOptions: TextOptions {
        var o = TextOptions()
        o.keepLineBreaks = keepLineBreaks
        o.keepIndentation = keepIndentation
        o.tables = tables
        o.polish = tidying
        return o
    }

    private init() {
        store.register(defaults: [
            "keepLineBreaks": true, "keepIndentation": true, "tabsBetweenColumns": false, "readsCodes": true, "usesExtraReader": true,
            "showsResult": true, "playsSound": true, "freezesScreen": false, "showsMenuIcon": true, "historyLimit": 50,
            "historyDays": 0, "skipsSecrets": true, "skipsCards": true, "skipsCodes": true, "hidesUnsaved": true,
        ])
        keepLineBreaks = store.bool(forKey: "keepLineBreaks")
        keepIndentation = store.bool(forKey: "keepIndentation")
        tables = TableStyle(rawValue: store.string(forKey: "tables") ?? "") ?? (store.bool(forKey: "tabsBetweenColumns") ? .tabs : .text)
        replacements = Polish.Replacement.list(store.array(forKey: "replacements"))
        blocksInternet = store.bool(forKey: "blocksInternet")
        checksWeekly = store.bool(forKey: "checksWeekly")
        usesExtraReader = store.bool(forKey: "usesExtraReader")
        readsCodes = store.bool(forKey: "readsCodes")
        // On from the start, and the welcome asks for its permission. Whoever had Pluck before was never asked, so for them it stays off.
        if store.object(forKey: "usesExactText") == nil { store.set(!store.bool(forKey: "hasWelcomed"), forKey: "usesExactText") }
        usesExactText = store.bool(forKey: "usesExactText")
        joiner = Joiner(rawValue: store.string(forKey: "joiner") ?? "") ?? .newLine
        model = Model(rawValue: store.string(forKey: "model") ?? "") ?? .balanced
        language = Language(stored: store.string(forKey: "language") ?? "")
        tongue = store.string(forKey: "languageName")
        showsResult = store.bool(forKey: "showsResult")
        stay = Stay(rawValue: store.string(forKey: "stay") ?? "") ?? .normal
        sound = Sound(rawValue: store.string(forKey: "sound") ?? "") ?? (store.bool(forKey: "playsSound") ? .standard : .none)
        backdrop = Backdrop(rawValue: store.string(forKey: "backdrop") ?? "") ?? .wallpaper
        freezesScreen = store.bool(forKey: "freezesScreen")
        showsMenuIcon = store.bool(forKey: "showsMenuIcon")
        clicksToCapture = store.bool(forKey: "clicksToCapture")
        historyLimit = store.integer(forKey: "historyLimit")
        var tidy = Polish()
        for x in Polish.switches { tidy[keyPath: x.path] = store.bool(forKey: x.key) }
        polish = tidy
        historyDays = store.integer(forKey: "historyDays")
        skipsSecrets = store.bool(forKey: "skipsSecrets")
        skipsCards = store.bool(forKey: "skipsCards")
        skipsCodes = store.bool(forKey: "skipsCodes")
        hidesUnsaved = store.bool(forKey: "hidesUnsaved")
        if let raw = store.dictionary(forKey: "shortcuts") as? [String: String] {
            shortcuts = Dictionary(uniqueKeysWithValues: raw.compactMap { key, value in
                guard let action = Action(rawValue: key), let shortcut = Shortcut(stored: value) else { return nil }
                return (action, shortcut)
            })
        } else {
            shortcuts = [.capture: .standard]
        }
    }
}
