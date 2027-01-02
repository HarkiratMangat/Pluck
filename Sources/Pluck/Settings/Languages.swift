import PluckCore
import SwiftUI

/// A language by name. Checked against the letters that the models know.
struct Tongue: Identifiable, Equatable {
    var name: String, own: String, code: String, language: Language
    var id: String { name }
    /// The fast model has no kana, and lacks ơ and ư.
    var needsAccurate: Bool { ["Japanese", "Vietnamese"].contains(name) }

    /// Name, its own name, code, and the reader it needs if the main one can't read it.
    static let all: [Tongue] = """
        Afrikaans|Afrikaans|af
        Albanian|Shqip|sq
        Arabic|العربية|ar|arabic
        Assamese|অসমীয়া|as|bengali
        Basque|Euskara|eu
        Belarusian|Беларуская|be|cyrillic
        Bengali|বাংলা|bn|bengali
        Bosnian|Bosanski|bs
        Bulgarian|Български|bg|cyrillic
        Catalan|Català|ca
        Chinese, Simplified|简体中文|zh-Hans
        Chinese, Traditional|繁體中文|zh-Hant
        Croatian|Hrvatski|hr
        Czech|Čeština|cs
        Danish|Dansk|da
        Dutch|Nederlands|nl
        English|English|en
        Estonian|Eesti|et
        Finnish|Suomi|fi
        French|Français|fr
        Galician|Galego|gl
        Georgian|ქართული|ka|georgian
        German|Deutsch|de
        Greek|Ελληνικά|el|greek
        Gujarati|ગુજરાતી|gu|gujarati
        Hebrew|עברית|he|hebrew
        Hindi|हिन्दी|hi|devanagari
        Hungarian|Magyar|hu
        Icelandic|Íslenska|is
        Indonesian|Bahasa Indonesia|id
        Irish|Gaeilge|ga
        Italian|Italiano|it
        Japanese|日本語|ja
        Kannada|ಕನ್ನಡ|kn|kannada
        Korean|한국어|ko|korean
        Latvian|Latviešu|lv
        Lithuanian|Lietuvių|lt
        Malay|Bahasa Melayu|ms
        Malayalam|മലയാളം|ml|malayalam
        Marathi|मराठी|mr|devanagari
        Nepali|नेपाली|ne|devanagari
        Norwegian|Norsk|nb
        Odia|ଓଡ଼ିଆ|or|odia
        Persian|فارسی|fa|arabic
        Polish|Polski|pl
        Portuguese|Português|pt
        Punjabi|ਪੰਜਾਬੀ|pa|gurmukhi
        Romanian|Română|ro
        Russian|Русский|ru|cyrillic
        Serbian|Српски|sr|cyrillic
        Slovak|Slovenčina|sk
        Slovenian|Slovenščina|sl
        Spanish|Español|es
        Swahili|Kiswahili|sw
        Swedish|Svenska|sv
        Tamil|தமிழ்|ta|tamil
        Telugu|తెలుగు|te|telugu
        Thai|ไทย|th|thai
        Turkish|Türkçe|tr
        Ukrainian|Українська|uk|cyrillic
        Urdu|اردو|ur|arabic
        Vietnamese|Tiếng Việt|vi
        Welsh|Cymraeg|cy
        """.split(separator: "\n").map { line in
        let part = line.split(separator: "|").map(String.init)
        return Tongue(name: part[0], own: part[1], code: part[2], language: part.count > 3 ? Language(stored: part[3]) : .standard)
    }

    /// Those this Mac is set to, in its order.
    static let onThisMac: [Tongue] = Locale.preferredLanguages.reduce(into: []) { found, code in
        let l = Locale.Language(identifier: code), base = l.languageCode?.identifier ?? "", key = base == "zh" ? "zh-\(l.script?.identifier ?? "Hans")" : base == "no" || base == "nn" ? "nb" : base
        if let t = all.first(where: { $0.code == key }), !found.contains(t) { found.append(t) }
    }

    func matches(_ typed: String) -> Bool { [name, own].contains { $0.range(of: typed, options: [.caseInsensitive, .diacriticInsensitive]) != nil } }
}

struct LanguageRow: View {
    @ObservedObject private var preferences = Preferences.shared
    @State private var isOpen = false

    var body: some View {
        LabeledContent {
            Button { isOpen = true } label: { ListWords(preferences.language == .automatic ? "Automatic" : preferences.tongue ?? preferences.language.title) }.hint("Choose the language Pluck expects.")
                .buttonStyle(ListStyle(isOpen: isOpen))
                .popover(isPresented: $isOpen, arrowEdge: .bottom) { LanguageList(isOpen: $isOpen) }
        } label: {
            Labelled("Language", preferences.language == .automatic ? "Recommended. Works just as well as picking one." : "Automatic works just as well.")
        }
    }
}

/// A field to search in, Automatic, the languages of this Mac, and then all of them.
struct LanguageList: View {
    @Binding var isOpen: Bool
    @ObservedObject private var preferences = Preferences.shared
    @State private var typed = ""
    @State private var chosen: String?
    @FocusState private var isTyping: Bool

    private var found: [Tongue] { Tongue.all.filter { $0.matches(typed.trimmingCharacters(in: .whitespaces)) } }
    private var isSearching: Bool { !typed.trimmingCharacters(in: .whitespaces).isEmpty }
    private func isOff(_ t: Tongue) -> Bool { t.needsAccurate && preferences.model == .fast }
    /// Everything that can be picked, in the order it is shown.
    private var stops: [String] { isSearching ? found.filter { !isOff($0) }.map(\.name) : ["Automatic"] + (Tongue.onThisMac + rest).filter { !isOff($0) }.map(\.name) }
    private var rest: [Tongue] { Tongue.all.filter { !Tongue.onThisMac.contains($0) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ControlIcon(.nothing).foregroundStyle(Ink.detail)
                TextField("Search languages", text: $typed).textFieldStyle(.plain).focused($isTyping).onSubmit { take(chosen ?? (isSearching ? stops.first : nil)) }
            }
            .padding(.horizontal, 12).frame(height: 38)
            Rectangle().fill(.primary.opacity(0.10)).frame(height: 1)
            ScrollViewReader { scroll in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        if isSearching {
                            ForEach(found) { row($0) }
                            if found.isEmpty { Text("No language by that name.").foregroundStyle(Ink.detail).padding(.horizontal, 24).padding(.vertical, 14) }
                        } else {
                            automatic
                            if !Tongue.onThisMac.isEmpty { heading("On this Mac"); ForEach(Tongue.onThisMac) { row($0) } }
                            heading("All languages")
                            ForEach(rest) { row($0) }
                        }
                    }
                    .padding(5)
                }
                .onAppear { if let now = preferences.tongue { scroll.scrollTo(now, anchor: .center) } }
                .onChange(of: chosen) { _, new in if let new { scroll.scrollTo(new) } }
            }
        }
        .font(.system(size: 13))
        .frame(width: 290, height: 372)
        .defaultFocus($isTyping, true)
        // Once more when the window of the list has the keyboard, or its first row would take it.
        .onAppear { DispatchQueue.main.async { isTyping = true } }
        .onChange(of: typed) { _, _ in chosen = nil }
        .onKeyPress(.downArrow) { step(1) }
        .onKeyPress(.upArrow) { step(-1) }
    }

    private func step(_ by: Int) -> KeyPress.Result {
        let all = stops, at = chosen.flatMap(all.firstIndex) ?? (by > 0 ? -1 : 0)
        if all.indices.contains(at + by) { chosen = all[at + by] } else if by < 0 { chosen = nil }
        return .handled
    }
    private func take(_ name: String?) {
        guard let name else { return }
        if let t = Tongue.all.first(where: { $0.name == name }) { (preferences.tongue, preferences.language) = (t.name, t.language) } else { (preferences.tongue, preferences.language) = (nil, .automatic) }
        isOpen = false
    }

    private func heading(_ title: String) -> some View {
        Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(Ink.detail).padding(.leading, 21).padding(.top, 9).padding(.bottom, 3).accessibilityAddTraits(.isHeader)
    }

    private var automatic: some View {
        let isOn = preferences.language == .automatic
        return Button { take("Automatic") } label: {
            HStack(spacing: 3) {
                ControlIcon(.done).foregroundStyle(Color.accentColor).opacity(isOn ? 1 : 0)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 7) {
                        Text("Automatic").fontWeight(isOn ? .semibold : .regular)
                        StatePill("Recommended", Ink.green)
                    }
                    Text("Choose another only if it guesses wrong").font(.system(size: 11)).foregroundStyle(Ink.detail)
                }
                Spacer(minLength: 0)
            }
        }
        .buttonStyle(ListRow(height: 42, isLit: chosen == "Automatic")).focusable(false).id("Automatic")
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func row(_ t: Tongue) -> some View {
        let isOn = preferences.language != .automatic && preferences.tongue == t.name
        return Button { take(t.name) } label: {
            HStack(spacing: 3) {
                ControlIcon(.done).foregroundStyle(Color.accentColor).opacity(isOn ? 1 : 0)
                Text(t.name).fontWeight(isOn ? .semibold : .regular)
                Spacer(minLength: 14)
                Text(isOff(t) ? "Needs Accurate" : t.own == t.name ? "" : t.own).foregroundStyle(Ink.detail)
            }
            .lineLimit(1)
        }
        .buttonStyle(ListRow(height: 26, isLit: chosen == t.name)).focusable(false).id(t.name)
        .disabled(isOff(t)).opacity(isOff(t) ? 0.5 : 1)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private struct ListRow: ButtonStyle {
        var height: CGFloat, isLit: Bool
        @State private var isOver = false
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.padding(.leading, 2).padding(.trailing, 9).frame(maxWidth: .infinity, alignment: .leading).frame(height: height)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(HeaderLook.ground(isPressed: configuration.isPressed, isOver: isOver || isLit)))
                .contentShape(Rectangle()).onHover { isOver = $0 }
        }
    }
}
