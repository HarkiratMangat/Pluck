import AppKit
import PluckCore

func distance(_ a: String, _ b: String) -> Int {
    let (a, b) = (Array(a), Array(b))
    var row = Array(0...b.count)
    for i in 1...max(a.count, 1) where !a.isEmpty {
        var diagonal = row[0]; row[0] = i
        for j in 1...max(b.count, 1) where !b.isEmpty {
            let next = min(row[j] + 1, row[j - 1] + 1, diagonal + (a[i - 1] == b[j - 1] ? 0 : 1))
            diagonal = row[j]; row[j] = next
        }
    }
    return row[b.count]
}
/// Pass or fail, for running after a change.
final class Tally {
    var failures = 0
    func expect(_ name: String, _ ok: Bool, _ got: @autoclosure () -> String = "") {
        print(ok ? "pass  \(name)" : "FAIL  \(name)\n\(got())")
        if !ok { failures += 1 }
    }
}

/// What a model reads. Once for each model. `doubt` is where the app starts to doubt it.
func checkReading(_ engine: Engine, doubt: Float, _ tally: Tally) throws {
    func expect(_ name: String, _ ok: Bool, _ got: @autoclosure () -> String = "") { tally.expect(name, ok, got()) }
    func text(_ image: CGImage, _ change: (inout TextOptions) -> Void = { _ in }) throws -> String { text(try engine.read(image), change) }
    func text(_ page: Page, _ change: (inout TextOptions) -> Void = { _ in }) -> String { var o = TextOptions(); change(&o); return page.text(o) }
    // Each picture is read once, however many things are asked about it.
    let all = specimens(), pages = try all.map { try engine.read($0.render()) }
    var errors = 0, total = 0
    for (s, page) in zip(all, pages) {
        let truth = s.lines.joined(separator: "\n")
        errors += distance(text(page).replacingOccurrences(of: "…", with: "..."), truth.replacingOccurrences(of: "…", with: "..."))
        total += truth.count
    }
    let rate = Double(errors) / Double(total) * 100
    expect(String(format: "specimens, %.2f%% wrong", rate), rate < 0.8)
    let columns = try text(columnsScene()) { $0.keepLineBreaks = false }
    expect("columns are read one after the other", columns.contains("the ferries stopped running before the end of November") && columns.contains("a man with a sledge went over twice a day"), columns)
    let priced = try engine.read(tableScene()), table = text(priced) { $0.tables = .tabs }
    expect("table cells are split by tabs", table.contains("Fountain pen\t1\t$48.50"), table)
    let csv = text(priced) { $0.tables = .csv }
    expect("a table as CSV", csv.contains("Fountain pen,1,$48.50") && csv.contains("\"Ink, blue\",2,$17.25"), csv)
    let ferries = try engine.read(gappyTableScene()), gaps = text(ferries) { $0.tables = .markdown }
    expect("a table as Markdown, with its empty cells and the text around it", gaps == "Ferries this week\n\n| Island | Monday | Friday |\n| --- | --- | --- |\n| Skerry | 09:00 | 14:30 |\n| Hallan |  | 11:40 |\n| Northport | 07:15 |  |\n\nTickets are sold on board.", gaps)
    let gapped = text(ferries) { $0.tables = .tabs }
    expect("empty cells keep their place between tabs", gapped.contains("Hallan\t\t11:40"), gapped)
    let wrapped = try text(wrappedTableScene()) { $0.tables = .csv }
    expect("wrapped cells stay in their row", wrapped == "Day,Plan,Who\nMonday,Fix the harbour gate and paint the benches,Ana\nTuesday,Rest,Everyone\nFriday,Market in the morning then fish by the boats,Ben", wrapped)
    let sure = pages.filter { $0.isDoubtful || $0.wantsExtraReader(below: doubt) }.count
    expect("ordinary text never asks macOS or the extra reader", sure == 0, "\(sure) specimens do")
    let notTable = text(pages[0]) { $0.tables = .markdown }
    expect("prose is no table", !notTable.contains("|"), notTable)
    let codeTable = text(pages[8]) { $0.tables = .csv }
    expect("nor is code", codeTable == text(pages[8]), codeTable)
    let tilted = try text(scene(420, 120, [("Slide text at a slight tilt", 30, 80, 20, 8)]))
    expect("tilted text", tilted == "Slide text at a slight tilt", tilted)
    let sideways = try text(scene(120, 300, [("Vertical axis label", 70, 280, 16, 90)]))
    expect("sideways text", sideways == "Vertical axis label", sideways)
    let turned = try engine.read(scene(420, 120, [("Handle with care", 390, 40, 18, 180), ("This side up, please", 390, 80, 18, 180)]))
    expect("upside-down text, from its own top", text(turned) == "This side up, please\nHandle with care" && turned.turnedIn != nil, text(turned))
    let chinese = try text(scene(420, 60, [("你好，世界", 20, 40, 18, 0)]))
    expect("a short line of Chinese is kept", chinese.contains("你好") && chinese.contains("世界"), chinese)
    let one = try text(scene(420, 60, [("7", 20, 40, 14, 0)]))
    expect("a single character", one == "7", one)
    let blank = try text(scene(300, 200, []))
    expect("nothing on an empty area", blank.isEmpty, blank)
    _ = try text(scene(12, 8, []))
    expect("a tiny area does no harm", true)
    for (name, line) in [("keyboard symbols", "Force Quit ⌥⌘⎋"), ("a caret is not Control", "x^2 + y^2"), ("Vietnamese", "Hôm nay trời đẹp quá"), ("Korean, found by itself", "오늘 회의는 오후 세 시"),
                         ("Russian, found by itself", "Встреча перенесена на четверг"), ("Greek, found by itself", "Παρακαλώ κλείστε την πόρτα"), ("Arabic, in spoken order", "يرجى إغلاق الباب"),
                         ("Hindi, found by itself", "कृपया दरवाज़ा बंद करें"), ("Thai, found by itself", "กรุณาปิดประตู"),
                         ("Bengali, found by itself", "দয়া করে দরজা বন্ধ করুন"), ("Gujarati, found by itself", "કૃપા કરીને દરવાજો બંધ કરો"), ("Punjabi, found by itself", "ਕਿਰਪਾ ਕਰਕੇ ਦਰਵਾਜ਼ਾ ਬੰਦ ਕਰੋ"),
                         ("Tamil, found by itself", "தயவுசெய்து கதவை மூடவும்"), ("Telugu, found by itself", "దయచేసి తలుపు మూసివేయండి"), ("Kannada, found by itself", "ದಯವಿಟ್ಟು ಬಾಗಿಲು ಮುಚ್ಚಿ"),
                         ("Malayalam, found by itself", "ദയവായി വാതിൽ അടയ്ക്കുക"), ("Odia, found by itself", "ଦୟାକରି କବାଟ ବନ୍ଦ କରନ୍ତୁ"), ("Georgian, found by itself", "გთხოვთ დახუროთ კარი"), ("Hebrew, in spoken order", "נא לסגור את הדלת"), ("emoji in a sentence", "Great job 🎉 see you at 5")] {
        let got = try text(scene(520, 60, [(line, 20, 40, 17, 0)]))
        expect(name, distance(got.replacingOccurrences(of: " ", with: ""), line.replacingOccurrences(of: " ", with: "")) <= line.count / 10, got)  // One slip in a sentence is not a broken language.
    }
    for (name, lines) in [("grey emoji", ["Meet at the 🐼 house", "Pack the 🎩 and go"]), ("rows of nothing but emoji", ["😀 😃 😄 😁 😆", "🙂 🙃 😉 😊 😇", "😭 😢 😡 🤔 🤯"]), ("an emoji in an Arabic line", ["🚀 تم نشر التحديث"])] {
        let got = try text(scene(520, 20 + 40 * CGFloat(lines.count), lines.enumerated().map { ($1, 20, 40 + 32 * CGFloat($0), 17, 0) })), truth = lines.joined(separator: "\n")
        expect(name, distance(got.filter { $0 != " " }, truth.filter { $0 != " " }) <= 1, got)
    }
    let odd = try tryAwkward(engine, quiet: true)
    expect("awkward selections, \(odd.right) of \(awkward().count) right", odd.right >= 36 && odd.worse <= 1, "\(odd.worse) worse than cut off")
    let hand = try edges(engine, 240, slip: 1.6, seed: 7, verbose: false, quiet: true), every = hand["all"]!, exact = hand["exact"]!
    expect("selections by an unsteady hand, \(every.settled) of \(every.of) right, \(every.plain) when cut off", every.settled * 100 >= every.of * 82 && every.settled > every.plain)
    expect("careful selections stay as they were", exact.settled >= exact.plain - 1, "\(exact)")
    let art = ["⡠⠒⠤⡀⠀⠀⡠⠒⠤⡀⠀⠀⡠⠒⠤⡀", "⠁⠀⠀⠈⠒⠊⠀⠀⠀⠈⠒⠊⠀⠀⠀⠈", "⠀⠀⢀⠔⠉⠢⡀⠀⠀⢀⠔⠉⠢⡀", "⠤⠔⠁⠀⠀⠀⠈⠢⠤⠊⠀⠀⠀⠈⠢"].joined(separator: "\n")
    let dots = try text(draw(360, 130, 2, .white) { (art as NSString).draw(at: NSPoint(x: 12, y: 12), withAttributes: [.font: NSFont.systemFont(ofSize: 18)]) })
    expect("a picture made of dots", dots == art, dots)
}

/// What happens to the text and the pictures around a model. The same whichever one reads, so once is enough.
func checkRest(_ tally: Tally) {
    func expect(_ name: String, _ ok: Bool, _ got: @autoclosure () -> String = "") { tally.expect(name, ok, got()) }
    func line(_ text: String, _ sure: Float, _ y: CGFloat) -> TextLine { TextLine(text: text, confidence: sure, bounds: CGRect(x: 10, y: y, width: 300, height: 20)) }
    func seen(_ text: String, _ y: CGFloat? = nil, _ sure: Float = 1) -> Sighting { Sighting(text, confidence: sure, bounds: y.map { CGRect(x: 12, y: $0, width: 290, height: 18) }) }
    let mixed = Page([line("Ferry to Hallan", 0.99, 10), line("bat t h hey arerer", 0.6, 50), line("⌘ Paste", 0.7, 90), line("|| .:", 0.3, 130)])
    let placed = mixed.joined(with: [seen("Ferrv to Hallan", 11), seen("but to a child they are", 51), seen("# Paste", 91), seen("Gate four", 171), seen("%x", 211, 0.3)]).text().replacingOccurrences(of: "\n\n", with: "\n")
    expect("macOS counts only for lines in doubt, and for ones nobody saw", placed == "Ferry to Hallan\nbut to a child they are\n⌘ Paste\nGate four", placed)
    let unplaced = Page([line("Ferry to Hallan at nine", 0.99, 10)]).joined(with: [seen("Ferrv to Hallan at nine"), seen("Harbour market")]).text()
    expect("without places, only what is missing is added", unplaced.hasPrefix("Ferry to Hallan at nine") && unplaced.contains("Harbour market") && !unplaced.contains("Ferrv"), unplaced)
    let greek = Page([line("Καλημέρα σε όλους", 0.6, 10)]).joined(with: [seen("KaAnuepa oe oAouc", 10)]).text()
    expect("another script stays as Pluck read it", greek == "Καλημέρα σε όλους", greek)
    let arabic = Page([line("تم نقل الاجتماع إلى الساعة", 0.95, 10)]).joined(with: [seen("تم نقل الاجتماع إلى الساعة 3", 10)]).text()
    expect("Arabic is macOS's", arabic.contains("3"), arabic)
    let letter = Page([line("hid did our forbears home from", 0.8, 10), line("the chase we giv him the", 0.85, 40)]), sign = Page([line("GEOX", 0.6, 10), line("NGEE ANN", 0.6, 40)])
    expect("handwriting goes to the extra reader, a sign doesn't", letter.wantsExtraReader(below: 0.95) && !sign.wantsExtraReader(below: 0.95) && !Page([]).wantsExtraReader(below: 0.95) && !Page([line("تم نقل الاجتماع إلى الساعة", 0.9, 10)]).wantsExtraReader(below: 0.95))
    let better = letter.replaced(by: "# A letter\n\nhide, did our forebears\nhome from the chase")?.text() ?? "nothing"
    expect("its lines and paragraphs stay, its Markdown goes", better == "A letter\n\nhide, did our forebears\nhome from the chase", better)
    expect("nothing, or far too much, isn't believed", letter.replaced(by: " \n") == nil && letter.replaced(by: String(repeating: "and so on ", count: 40)) == nil)
    let slowest = anyArea(2000)
    expect("any area of any picture comes through", slowest.slowest < 150, "\(slowest)")
    func tidy(_ name: String, _ text: String, _ wanted: String, _ set: (inout Polish) -> Void) {
        var p = Polish()
        set(&p)
        let got = p.apply(to: text)
        expect(name, got == wanted, got)
    }
    tidy("emoji left out", "Great job 🎉 see you, 👩‍💻!\n🇨🇦\n5 #1 ©", "Great job see you,!\n5 #1 ©") { $0.removesEmoji = true }
    tidy("symbols left out, money and maths kept", "★ Total → €12 × 3 ≥ 30 ⌘", "Total €12 × 3 ≥ 30") { $0.removesSymbols = true }
    tidy("bullets stay when only symbols go", "• Bring a “warm” coat ★\n• Tickets — €12\n  ◦ window → seat\n•Snacks ★\n■ Map ⌘", "• Bring a “warm” coat\n• Tickets — €12\n  ◦ window seat\n•Snacks\n■ Map") { $0.removesSymbols = true }
    tidy("dashes and asterisks are no symbols", "- one ★\n* two\n– three\n— four\n· five", "- one\n* two\n– three\n— four\n· five") { $0.removesSymbols = true }
    tidy("dashes and asterisks are bullets", "- one\n* two\n– three\n— four\n· five\n*six*", "one\ntwo\nthree\nfour\nfive\n*six*") { $0.removesBullets = true }
    tidy("a dot that is no bullet goes with the symbols", "●●●○○ Good\n•\n• ★\n● ● ●\n★ Home • News", "Good\nHome News") { $0.removesSymbols = true }
    tidy("bullets and symbols both left out", "• one ★\n•two\n■ three\n⁃ four\n→ five", "one\ntwo\nthree\nfour\nfive") { ($0.removesSymbols, $0.removesBullets) = (true, true) }
    tidy("a row of dots is no list", "●●●○○ Good\n■ one", "●●●○○ Good\none") { $0.removesBullets = true }
    tidy("bullets left out", "• one\n2. two\n- three\n-5 degrees\n3.14 pi", "one\ntwo\nthree\n-5 degrees\n3.14 pi") { $0.removesBullets = true }
    tidy("sentences start with a capital", "the ferry left. it was late, e.g. by an hour. iPhone users knew. see example.com. ok?", "The ferry left. It was late, e.g. by an hour. iPhone users knew. See example.com. Ok?") { $0.capitalisesSentences = true }
    tidy("a wrapped sentence stays one sentence", "the ferry leaves at nine so be at\nthe pier by half past eight. bring\na coat.", "The ferry leaves at nine so be at\nthe pier by half past eight. Bring\na coat.") { $0.capitalisesSentences = true }
    tidy("ALL CAPS calmed", "SEND THE PDF BY FRIDAY. I'LL CHECK IT IN Q3.\nThis line was fine, NASA.", "Send the PDF by Friday. I'll check it in Q3.\nThis line was fine, NASA.") { $0.calmsCapitals = true }
    tidy("a sentence after a loud heading", "HARBOUR NEWS FOR TODAY\nthe ferry is back. it leaves at nine.", "Harbour news for today\nThe ferry is back. It leaves at nine.") { $0.calmsCapitals = true; $0.capitalisesSentences = true }
    tidy("initials are not list marks", "J. Smith\na) one\nb. two\nI. Newton", "J. Smith\none\ntwo\nI. Newton") { $0.removesBullets = true }
    tidy("find and replace, in order and exact", "teh Teh colour (c)", "the Teh color ©") { $0.replacements = [.init(find: "teh", with: "the"), .init(find: "colour", with: "color"), .init(find: "(c)", with: "©")] }
    let doubling = (0..<40).map { _ in Polish.Replacement(find: "a", with: "aa") }
    var hungry = Polish()
    hungry.replacements = doubling
    expect("rules that feed each other stop growing", hungry.apply(to: "a").utf16.count <= 1_000_000)
    tidy("whole words only", "cat concat cat's Cat", "dog concat dog's Cat") { $0.replacements = [.init(find: "cat", with: "dog", wholeWords: true)] }
    tidy("any capitals", "Teh teh TEH other", "the the the othe") { $0.replacements = [.init(find: "teh", with: "the", anyCapitals: true), .init(find: "other", with: "othe", wholeWords: true, anyCapitals: true)] }
    tidy("signs need no gap to be whole", "a(c)b (c)", "a©b ©") { $0.replacements = [.init(find: "(c)", with: "©", wholeWords: true)] }
    tidy("nothing to find finds nothing", "abc", "abc") { $0.replacements = [.init(find: "", with: "x", wholeWords: true, anyCapitals: true)] }
    tidy("tracking goes, the link stays", "https://harbor.example/news?id=7&utm_source=mail&utm_medium=x#top and https://harbor.example/?fbclid=Iw3.", "https://harbor.example/news?id=7#top and https://harbor.example/.") { $0.removesTracking = true }
    tidy("a link without tracking stays as it is", "https://harbor.example/?q=utm_source&page=2, ok?a=b", "https://harbor.example/?q=utm_source&page=2, ok?a=b") { $0.removesTracking = true }
    tidy("footnote numbers go, a reference stays", "The ferry sank.[12][3] It rose again[a] in 1921,[4] see [12] and x[1](y) [5]", "The ferry sank. It rose again in 1921, see [12] and x[1](y) [5]") { $0.removesNotes = true }
    tidy("prompts go, money stays", "$ brew install pluck\nharkirat@mac ~ % ls -la\n(base) me@box:~/src$ git status\n$ 50 for two\n% of all", "brew install pluck\nls -la\ngit status\n$ 50 for two\nof all") { $0.removesPrompts = true }
    let counted = "1 def greet(name):\n2     if not name:\n3         return \"Hello\"\n4\n5     return f\"Hello, {name}\""
    tidy("line numbers go, and each line stays set in", counted, "def greet(name):\n    if not name:\n        return \"Hello\"\n\n    return f\"Hello, {name}\"") { $0.removesLineNumbers = true }
    tidy("a shopping list keeps its numbers", "1 apple pie\n2 pears\n3 plums", "1 apple pie\n2 pears\n3 plums") { $0.removesLineNumbers = true }
    // As the reader finds it: the numbers stand in a column of their own.
    func coded(_ n: Int, _ text: String, _ at: CGFloat) -> [TextLine] {
        [TextLine(text: "\(n)", confidence: 1, bounds: CGRect(x: 0, y: CGFloat(n) * 22, width: 8, height: 18))] + (text.isEmpty ? [] : [TextLine(text: text, confidence: 1, bounds: CGRect(x: 40 + at * 10, y: CGFloat(n) * 22, width: CGFloat(text.count) * 10, height: 18), pitch: 10)])
    }
    let gutter = Page(coded(1, "def greet(name):", 0) + coded(2, "if not name:", 4) + coded(3, "return \"Hello\"", 8) + coded(4, "", 0) + coded(5, "return f\"Hello, {name}\"", 4)), bare = "def greet(name):\n    if not name:\n        return \"Hello\"\n\n    return f\"Hello, {name}\""
    var numberless = TextOptions()
    numberless.polish.removesLineNumbers = true
    expect("numbers beside code go", gutter.text(numberless) == bare, gutter.text(numberless))
    let withNumbers = "1  def greet(name):\n2      if not name:\n3          return \"Hello\"\n4\n5      return f\"Hello, {name}\""
    expect("numbered code is still set in", gutter.text() == withNumbers && gutter.parts(TextOptions()) == [.code(withNumbers, language: "Python")], gutter.text())
    expect("and its language is known", gutter.parts(numberless) == [.code(bare, language: "Python")], "\(gutter.parts(numberless))")
    let known: Set<String> = ["well", "known", "example", "up", "to"]
    Split.isWord = { known.contains($0) }
    var joining = TextOptions()
    joining.keepLineBreaks = false
    func wrapped(_ a: String, _ b: String) -> String { Page([a, b].enumerated().map { TextLine(text: $1, confidence: 1, bounds: CGRect(x: 0, y: CGFloat($0) * 22, width: 300, height: 18)) }).text(joining) }
    expect("a word split at the end of a line is one again", wrapped("here is an exam-", "ple of it") == "here is an example of it", wrapped("here is an exam-", "ple of it"))
    expect("two words keep their hyphen", wrapped("this is a well-", "known one") == "this is a well-known one" && wrapped("bring it up-", "to-date") == "bring it up-to-date", wrapped("this is a well-", "known one"))
    Split.isWord = { _ in false }
    expect("without a dictionary it is a split", wrapped("here is an exam-", "ple of it") == "here is an example of it")
    tidy("one loud word may be a name", "IKEA", "IKEA") { $0.calmsCapitals = true }
    tidy("plain quotes", "“It’s” 9–5…", "\"It's\" 9-5...") { $0.plainPunctuation = true }
    func agree(_ name: String, _ read: String, _ app: [String], _ want: String) {
        let place = CGRect(x: 0, y: 0, width: 400, height: 20)
        let got = Page([TextLine(text: read, confidence: 1, bounds: place)]).settled(by: app.enumerated().map { SharedText($1, app.count == 1 ? place : CGRect(x: CGFloat($0) * 210, y: 0, width: 190, height: 20)) }).text()
        expect("exact: " + name, got == want, got)
    }
    agree("letters that look alike", "sk-lIO0OOlI1x9", ["sk-lIO0O0lI1x9"], "sk-lIO0O0lI1x9")
    agree("a line out of a longer text", "harb0ur market opens at nlne", ["Every Saturday the harbour\u{00A0}market opens\nat nine, rain or shine"], "harbour market opens at nine")
    agree("a figure that has moved on", "Downloading 41 of 96", ["Downloading 42 of 96"], "Downloading 41 of 96")
    agree("a title cut short", "A very long tit…", ["A very long title that goes on"], "A very long tit…")
    agree("shown in capitals", "SEND MESSAGE", ["Send message"], "SEND MESSAGE")
    agree("a small letter taken for a capital", "Colour of the Sky", ["Colour of the sky"], "Colour of the sky")
    agree("something else altogether", "Save as template", ["Delete everything now"], "Save as template")
    agree("a short word that only resembles it", "Son", ["Sun"], "Son")
    agree("labels side by side", "S1ze Kind", ["Size", "Kind"], "Size Kind")
    agree("an emoji the app leaves out", "Done 🎉", ["Done"], "Done 🎉")
    func beside(_ name: String, _ read: String, _ pieces: [(String, CGFloat)], _ want: String) {
        var x: CGFloat = 0
        let shared = pieces.map { text, width in defer { x += width }; return SharedText(text, CGRect(x: x, y: 0, width: width, height: 20)) }
        let got = Page([TextLine(text: read, confidence: 1, bounds: CGRect(x: 0, y: 0, width: x, height: 20))]).settled(by: shared).text()
        expect("exact: " + name, got == want, got)
    }
    beside("the space beside a link", "Auto Save is set to on", [("Auto Save", 90), ("is set to on", 120)], "Auto Save is set to on")
    beside("a link with a full stop", "Read more about the harb0ur .", [("Read more about ", 150), ("the harbour", 100), (".", 5)], "Read more about the harbour.")
    // A screen full of text against apps that say a lot, with a slip in every line.
    let long = (0..<60).map { "line \($0) of the timetable: the ferry number \($0 * 37) leaves the harbour at nine and is back by noon" }
    let lines = long.enumerated().map { TextLine(text: $1.replacingOccurrences(of: "harbour", with: "harb0ur"), confidence: 1, bounds: CGRect(x: 0, y: CGFloat($0) * 20, width: 800, height: 18)) }
    let whole = SharedText(long.joined(separator: "\n"), CGRect(x: 0, y: 0, width: 800, height: 1200)), t0 = CFAbsoluteTimeGetCurrent()
    let settled = Page(lines).settled(by: Array(repeating: whole, count: 5)), took = (CFAbsoluteTimeGetCurrent() - t0) * 1000
    expect("exact: a full screen, in \(Int(took)) ms", took < 60 && !settled.text().contains("harb0ur"), settled.text())
    agree("a price that is not what is shown", "Total 1,284.50 due", ["Total 9,284.50 due"], "Total 1,284.50 due")
    agree("a figure the app adds", "Pay 100 now", ["Pay 1000 now"], "Pay 100 now")
    agree("another word in the same place", "Never send the file", ["Never lend the file"], "Never send the file")
    agree("a Russian letter in a Latin word", "Log in to paypal", ["Log in to p\u{0430}ypal"], "Log in to paypal")
    agree("words hidden in marks nobody sees", "Copy this line", ["Co\u{E0061}\u{E0062}py\u{200B} th\u{034F}is\u{FE01} li\u{2063}ne"], "Copy this line")
    agree("emoji keep what holds them together", "Hello 👩‍👩‍👧 all!", ["Hello 👩‍👩‍👧 all!"], "Hello 👩‍👩‍👧 all!")
    agree("accents", "Zurich cafe naive", ["Zürich café naïve"], "Zürich café naïve")
    agree("quotes and dashes", "\"It's\" 5-7 km", ["“It’s” 5–7 km"], "“It’s” 5–7 km")
    agree("a dash that never breaks", "Wi-Fi network", ["Wi\u{2011}Fi network"], "Wi-Fi network")
    agree("a number the list draws", "1. Bring a coat", ["Bring a coat"], "1. Bring a coat")
    agree("a short number inside a word", "10", ["Notification Center"], "10")
    agree("a number that could be a word", "1", ["Yes, I am"], "1")
    agree("a code in a cell of its own", "111-00", ["lI1-O0"], "lI1-O0")
    agree("a short code among others", "0O0", ["use O0O or 0OO", "O0O"], "O0O")
    agree("a single letter inside a word", "X", ["Extensions"], "X")
    agree("a short word with a slip", "naive", ["a naïve plan"], "naïve")
    agree("nothing to compare with", "Hello", [""], "Hello")
}
/// What is left once the models are let go, which is what a menu bar app costs all day.
/// How often the language of code is told right. The file is a list of {lines, lang, text}, as scripts/languages.py makes it.
private func languages(_ file: URL) throws {
    struct Sample: Decodable { var lines: Int, lang: String, text: String }
    let all = try JSONDecoder().decode([Sample].self, from: Data(contentsOf: file)), began = Date()
    for (n, some) in Dictionary(grouping: all, by: \.lines).sorted(by: { $0.key < $1.key }) {
        let told = some.map { ($0.lang == "Text" ? nil : $0.lang, CodeLanguage.guess($0.text)) }, sure = told.filter { $0.1 != nil }
        print("\(n) lines: \(some.count) tried, \(100 * sure.count / some.count)% told, \(String(format: "%.1f", 100 * Double(sure.filter { $0.0 == $0.1 }.count) / Double(max(1, sure.count))))% of them right; prose taken for code \(told.filter { $0.0 == nil && $0.1 != nil }.count) of \(told.filter { $0.0 == nil }.count)")
    }
    print("\(String(format: "%.2f", Date().timeIntervalSince(began) * 1000 / Double(all.count))) ms each")
}

func memory(_ directory: URL) throws {
    func footprint() -> Int {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) } }
        return Int(info.phys_footprint / 1_048_576)
    }
    print("before \(footprint()) MB")
    for round in 1...3 {
        try autoreleasepool {
            let engine = try Engine(directory: directory)
            print("round \(round): loaded \(footprint()) MB")
            _ = try engine.read(specimens()[0].render())
            print("  after reading \(footprint()) MB")
        }
        print("  let go \(footprint()) MB")
        malloc_zone_pressure_relief(nil, 0)
        print("  swept \(footprint()) MB")
    }
}
/// Draws lines of text the way macOS does, in many fonts, sizes and colours, finds them again and writes the cut-out
/// lines for training. Input: [["kind", "text"], ...]. Output: out.bin with the pixels and out.json with what they say.
func makeCrops(_ directory: URL, _ input: URL, _ out: String) throws {
    var random = SystemRandomNumberGenerator()
    let list = try JSONSerialization.jsonObject(with: Data(contentsOf: input)) as! [[String]]
    let engine = try Engine(directory: directory)
    let families = ["Helvetica Neue", "Helvetica", "Arial", "Georgia", "Times New Roman", "Menlo", "Monaco", "Courier New", "Verdana", "Lucida Grande", "Avenir Next", "Tahoma", "Trebuchet MS", "Palatino"]
    func grey(_ a: CGFloat, _ b: CGFloat) -> NSColor { NSColor(white: .random(in: a...b, using: &random), alpha: 1) }
    func colour(_ a: CGFloat, _ b: CGFloat) -> NSColor { NSColor(srgbRed: .random(in: a...b), green: .random(in: a...b), blue: .random(in: a...b), alpha: 1) }
    FileManager.default.createFile(atPath: out + ".bin", contents: nil)
    let file = FileHandle(forWritingAtPath: out + ".bin")!
    var index: [[Any]] = [], offset = 0, i = 0
    while i < list.count {
        try autoreleasepool {
            let lines = Array(list[i..<min(i + 5, list.count)])
            i += 5
            let scale: CGFloat = Int.random(in: 0..<5) == 0 ? 1 : 2, size = CGFloat.random(in: scale == 1 ? 12...22 : 9...24)
            let font: NSFont = switch Int.random(in: 0..<10) {
            case 0..<5: .systemFont(ofSize: size, weight: [.regular, .regular, .medium, .semibold, .bold].randomElement()!)
            case 5: .monospacedSystemFont(ofSize: size, weight: .regular)
            default: NSFont(name: families.randomElement()!, size: size) ?? .systemFont(ofSize: size)
            }
            let (ink, paper): (NSColor, NSColor) = switch Int.random(in: 0..<8) {
            case 0..<3: (grey(0, 0.35), grey(0.94, 1))
            case 3..<5: (grey(0.75, 1), grey(0.08, 0.2))
            case 5: (grey(0.5, 0.62), .white)
            case 6: (colour(0, 0.45), colour(0.88, 1))
            default: (colour(0.88, 1), colour(0, 0.4))
            }
            let a: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink]
            let step = ceil(size * .random(in: 1.7...2.2)), widths = lines.map { ($0[1] as NSString).size(withAttributes: a).width }
            let w = widths.max()! + 40, h = step * CGFloat(lines.count) + 24
            let picture = draw(w, h, scale, paper) {
                for (k, l) in lines.enumerated() { (l[1] as NSString).draw(at: NSPoint(x: 20, y: h - 12 - step * CGFloat(k + 1) + (step - size * 1.2) / 2), withAttributes: a) }
            }
            let found = try engine.crops(picture)
            for (k, l) in lines.enumerated() {
                let band = (12 + step * CGFloat(k)) * scale...(12 + step * CGFloat(k + 1)) * scale
                let mine = found.filter { band.contains($0.bounds.midY) }
                guard mine.count == 1, mine[0].bounds.width > widths[k] * scale * 0.93, mine[0].bounds.width < widths[k] * scale * 1.12 + 40 else { continue }
                try file.write(contentsOf: Data(mine[0].bytes))
                index.append([l[0], l[1], offset, mine[0].width])
                offset += mine[0].bytes.count
            }
        }
    }
    try file.close()
    try JSONSerialization.data(withJSONObject: index).write(to: URL(fileURLWithPath: out + ".json"))
    print("\(index.count) of \(list.count) lines")
}

/// Reads every picture named in a truth file and writes what was read, with times, for comparing models.
/// Reads the pictures and joins each page with what macOS saw on them: --join files.json seen.json out.json. A line without "b" has no place.
func joinSet(_ models: URL, _ files: [URL]) throws {
    let engine = try Engine(directory: models)
    let set = try JSONSerialization.jsonObject(with: Data(contentsOf: files[0])) as! [[String: Any]]
    let seen = Dictionary(uniqueKeysWithValues: ((try JSONSerialization.jsonObject(with: Data(contentsOf: files[1])) as! [String: Any])["results"] as! [[String: Any]]).map { ($0["file"] as! String, $0) })
    var results: [[String: Any]] = []
    for item in set {
        let name = item["file"] as! String, image = NSBitmapImageRep(data: try Data(contentsOf: files[0].deletingLastPathComponent().appendingPathComponent("set/" + name)))!.cgImage!
        let page = try engine.read(image), size = (CGFloat(image.width), CGFloat(image.height)), facts = seen[name]!
        let sightings = (facts["lines"] as? [[String: Any]])?.map { line -> Sighting in
            let b = (line["b"] as! [Double]).map { CGFloat($0) }
            return Sighting(line["t"] as! String, confidence: Float(line["c"] as! Double), bounds: CGRect(x: b[0] * size.0, y: b[1] * size.1, width: (b[2] - b[0]) * size.0, height: (b[3] - b[1]) * size.1))
        } ?? (facts["text"] as! String).split(separator: "\n").map { Sighting(String($0)) }
        let start = CFAbsoluteTimeGetCurrent(), joined = page.joined(with: sightings)
        results.append(["file": name, "text": joined.text(), "asked": page.isDoubtful, "ms": (CFAbsoluteTimeGetCurrent() - start) * 1000])
    }
    try JSONSerialization.data(withJSONObject: ["results": results]).write(to: files[2])
}

func readSet(_ directory: URL, _ truth: URL, _ out: URL) throws {
    func cpu() -> Double {
        var u = rusage(); getrusage(RUSAGE_SELF, &u)
        return Double(u.ru_utime.tv_sec + u.ru_stime.tv_sec) + Double(u.ru_utime.tv_usec + u.ru_stime.tv_usec) / 1e6
    }
    func image(_ name: String) -> CGImage {
        NSBitmapImageRep(data: try! Data(contentsOf: truth.deletingLastPathComponent().appendingPathComponent("set/" + name)))!.cgImage!
    }
    let t0 = CFAbsoluteTimeGetCurrent()
    let engine = try Engine(directory: directory)
    let load = CFAbsoluteTimeGetCurrent() - t0
    let list = try JSONSerialization.jsonObject(with: Data(contentsOf: truth)) as! [[String: String]]
    _ = try engine.read(image(list[0]["file"]!))
    var results: [[String: Any]] = []
    let c0 = cpu()
    for item in list {
        try autoreleasepool {
            let picture = image(item["file"]!), t = CFAbsoluteTimeGetCurrent()
            let page = try engine.read(picture)
            results.append(["file": item["file"]!, "ms": (CFAbsoluteTimeGetCurrent() - t) * 1000, "text": page.text(), "conf": page.lines.map { Double($0.confidence) }, "lines": page.lines.map { ["t": $0.text, "c": Double($0.confidence), "b": [$0.bounds.minX, $0.bounds.minY, $0.bounds.maxX, $0.bounds.maxY].map(Double.init)] as [String: Any] }])
        }
    }
    let report: [String: Any] = ["load_ms": load * 1000, "cpu_ms": (cpu() - c0) * 1000 / Double(list.count), "results": results]
    try JSONSerialization.data(withJSONObject: report).write(to: out)
}
func run() throws {
    setbuf(stdout, nil)
    let args = CommandLine.arguments
    if let i = args.firstIndex(of: "--crops") { return try makeCrops(URL(fileURLWithPath: args[1]), URL(fileURLWithPath: args[i + 1]), args[i + 2]) }
    if let i = args.firstIndex(of: "--set") { return try readSet(URL(fileURLWithPath: args[1]), URL(fileURLWithPath: args[i + 1]), URL(fileURLWithPath: args[i + 2])) }
    if let i = args.firstIndex(of: "--join") { return try joinSet(URL(fileURLWithPath: args[1]), args[(i + 1)...].map { URL(fileURLWithPath: $0) }) }
    if let i = args.firstIndex(of: "--languages") { return try languages(URL(fileURLWithPath: args[i + 1])) }
    if let i = args.firstIndex(of: "--forms") {
        // Every way to write a page with words, a table, code and a mark or two that XML and HTML would trip over.
        let all: [Part] = [.text("Prices & sizes <today>\nfrom \"Harbor\"\n\nSecond paragraph"), .table([["Item", "Size", "Price"], ["Coffee | tea", "Small", "4.50"], ["Bagel", "", "3,20"]]), .code("def f(x):\n    return \"<\" if x else None", language: "Python"), .text("שלום עולם")]
        try WordFile.data(all).write(to: URL(fileURLWithPath: args[i + 1]))
        for p in [[all[1]], all] { for f in Form.allCases { if let w = p.written(as: f), !w.text.isEmpty { print("== \(f.rawValue)\n\(w.text)\(w.html.map { "\n-- html: \($0)" } ?? "")") } } }
        return
    }
    if let i = args.firstIndex(of: "--kinds") {
        // PluckBench Models/balanced --kinds folder: what each picture in it is taken for, and the size of its first table.
        let engine = try Engine(directory: URL(fileURLWithPath: args[1])), folder = URL(fileURLWithPath: args[i + 1])
        for f in try FileManager.default.contentsOfDirectory(atPath: folder.path).filter({ $0.hasSuffix(".png") }).sorted() {
            try autoreleasepool {
                guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(f) as CFURL, nil), let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return }
                // Reading is kept beside the picture, so that another rule for tables is tried in a second.
                let kept = folder.appendingPathComponent(f + ".json"), lines: [TextLine]
                if let d = try? Data(contentsOf: kept), let all = try JSONSerialization.jsonObject(with: d) as? [[Any]] {
                    func n(_ x: Any) -> CGFloat { CGFloat((x as! NSNumber).doubleValue) }
                    lines = all.map { l in
                        var t = TextLine(text: l[0] as! String, confidence: Float(n(l[1])), bounds: CGRect(x: n(l[2]), y: n(l[3]), width: n(l[4]), height: n(l[5])), pitch: n(l[6]) > 0 ? n(l[6]) : nil)
                        t.parts = (l[7] as! [[Any]]).map { ($0[0] as! String, n($0[1]), n($0[2])) }
                        return t
                    }
                } else {
                    lines = try engine.read(image).lines
                    try JSONSerialization.data(withJSONObject: lines.map { l in [l.text, l.confidence, l.bounds.minX, l.bounds.minY, l.bounds.width, l.bounds.height, l.pitch ?? 0, l.parts.map { [$0.text, $0.from, $0.to] as [Any] }] as [Any] }).write(to: kept)
                }
                let page = Page(lines), parts = page.parts(TextOptions()), t = parts.tables.first
                print(f, parts.kind.rawValue, t.map { "\($0.count)x\($0[0].count)" } ?? "-", parts.language ?? "-", separator: "\t")
            }
        }
        return
    }
    if let i = args.firstIndex(of: "--pictures") {
        for (n, line) in try String(contentsOfFile: args[i + 1], encoding: .utf8).split(separator: "\n").enumerated() { try Equation(String(line))?.png(scale: 2)?.write(to: URL(fileURLWithPath: args[i + 2]).appendingPathComponent("\(n + 1).png")) }
        return
    }
    if let i = args.firstIndex(of: "--equations") { for line in try String(contentsOfFile: args[i + 1], encoding: .utf8).split(separator: "\n") { let e = Equation(String(line)); print("\(line)\t\(e?.plain ?? "not understood")\t\(e?.mathML ?? "")") }; return }
    if args.contains("--memory") { return try memory(URL(fileURLWithPath: args[1])) }
    if args.contains("--check") {  // One model or several: PluckBench Models/balanced Models/fast --check. Exits with 1 when anything is off.
        let tally = Tally(), models = args.dropFirst().filter { !$0.hasPrefix("-") }
        checkRest(tally)
        for model in models {
            print("— \(model)")
            try autoreleasepool { try checkReading(Engine(directory: URL(fileURLWithPath: model)), doubt: model.hasSuffix("fast") ? 0.88 : 0.95, tally) }
        }
        exit(tally.failures > 0 || models.isEmpty ? 1 : 0)
    }
    let t0 = CFAbsoluteTimeGetCurrent()
    let engine = try Engine(directory: URL(fileURLWithPath: args[1]))
    print(String(format: "load %.0f ms", (CFAbsoluteTimeGetCurrent() - t0) * 1000))
    if let i = args.firstIndex(of: "--any") { print(anyArea(Int(args[i + 1])!)); return }
    if args.contains("--awkward") { let r = try tryAwkward(engine); print("\(r.right) right, \(r.worse) worse"); return }
    if let i = args.firstIndex(of: "--edges") { for slip in [0.8, 1.6, 2.6] as [CGFloat] { print("slip \(slip) pt"); _ = try edges(engine, Int(args[i + 1])!, slip: slip, seed: UInt64(args.count > i + 2 ? args[i + 2] : "") ?? 7, verbose: args.contains("-v")) }; return }
    if args.contains("--scenes") {
        let joined: TextOptions = { var o = TextOptions(); o.keepLineBreaks = false; return o }()
        let tabs: TextOptions = { var o = TextOptions(); o.tables = .tabs; return o }()
        func show(_ name: String, _ image: CGImage, _ o: TextOptions = TextOptions(), quiet: Bool = false) throws {
            let p = try engine.read(image)
            print("## \(name)  \(image.width)x\(image.height) det \(Int(engine.timing.detect * 1000)) rec \(Int(engine.timing.read * 1000)) ms, \(p.lines.count) lines")
            if !quiet { print(p.text(o)) }
        }
        if !args.contains("--page") {
        try show("columns", columnsScene())
        try show("columns joined", columnsScene(), joined)
        try show("table", tableScene(), tabs)
        try show("tilted 8", scene(420, 120, [("Slide text at a slight tilt", 30, 80, 20, 8)]))
        try show("sideways", scene(120, 300, [("Vertical axis label", 70, 280, 16, 90), ]))
        try show("cjk", scene(420, 130, [("今日は天気がいいですね。", 20, 40, 18, 0), ("你好，世界！中文 English 混合", 20, 70, 16, 0), ("안녕하세요 Ünïcödé café", 20, 100, 16, 0)]))
        try show("symbols", scene(420, 130, [("⌘C  ⇧⌘2  ⌥→  50 °C  ±0.5  © 2026", 20, 40, 14, 0), ("7", 20, 70, 14, 0), ("l1I|  O0o  rn m  5S 8B", 20, 100, 14, 0)]))
        try show("blank", scene(300, 200, []))
        try show("tiny", scene(12, 8, [("a", 1, 7, 8, 0)]))
        }
        if args.contains("--page") {
            for _ in 0..<3 { try show("one line", Specimen(name: "", lines: [prose[1]], font: .systemFont(ofSize: 13)).render(), quiet: true) }
            try show("page of 40", pageImage(40), quiet: true)
            try show("full screen", fullScreen(), quiet: true)
        }
        return
    }
    let verbose = args.contains("-v")
    for scale in args.contains("--scales") ? [1, 0.75, 0.5] as [Float] : [1] {
        engine.forcedScale = scale
        var errors = 0, spaces = 0, total = 0
        print("detection scale \(scale)")
        for s in specimens() {
            let image = s.render()
            let first = CFAbsoluteTimeGetCurrent()
            var page = try engine.read(image)
            let cold = CFAbsoluteTimeGetCurrent() - first
            page = try engine.read(image)
            let lines = page.lines
        let truth = s.lines.joined(separator: "\n").replacingOccurrences(of: "…", with: "...")
            let got = page.text().replacingOccurrences(of: "…", with: "...")
            let e = distance(got, truth)
            let n = distance(got.replacingOccurrences(of: " ", with: ""), truth.replacingOccurrences(of: " ", with: ""))
            errors += n; spaces += e; total += truth.count
            print(String(format: "%-22@ first %4.0f  det %4.0f rec %4.0f ms  %2d lines  err %3d (%d without spaces) conf %.2f", s.name as NSString, cold * 1000,
                         engine.timing.detect * 1000, engine.timing.read * 1000, lines.count, e, n, lines.map(\.confidence).min() ?? 0))
            if verbose, e > 0 { for (g, t) in zip(got.split(separator: "\n"), truth.split(separator: "\n")) where g != t { print("   got  \(g)\n   want \(t)") } }
        }
        print(String(format: "CER %.2f%%  without spaces %.2f%%", 100 * Double(spaces) / Double(total), 100 * Double(errors) / Double(total)))
    }
}
try run()
