import Foundation

enum Help {
    static func show(_ topic: String?) throws -> Int32 {
        guard let topic else { say(main); return 0 }
        if topic == "all" { say(([main.components(separatedBy: "\n\n# More help")[0]] + order.map { "# pluck help \($0)\n\n" + pages[$0]! }).joined(separator: "\n\n\n")); return 0 }
        guard let page = pages[topic] else { throw Complaint(typed: "there is no help for \(topic). Try pluck help") }
        say(page)
        return 0
    }

    static let order = ["read", "save", "watch", "capture", "history", "settings", "update", "models", "open"]

    /// In a Terminal window the headings are bold and what is typed is green, in the window's own green. Anywhere else it is plain text.
    private static func say(_ page: String) {
        let has = ProcessInfo.processInfo.environment, isInked = isatty(STDOUT_FILENO) == 1 && has["TERM"] != "dumb" && (has["NO_COLOR"] ?? "").isEmpty
        let lines = page.components(separatedBy: "\n").map { line -> String in
            if line.hasPrefix("# ") { return isInked ? "\u{1B}[1m\(line.dropFirst(2))\u{1B}[0m" : String(line.dropFirst(2)) }
            guard isInked, line.hasPrefix("  "), !line.hasPrefix("   ") else { return line }
            let end = line.range(of: "  ", range: line.index(line.startIndex, offsetBy: 2)..<line.endIndex)?.lowerBound ?? line.endIndex
            return "\u{1B}[32m\(line[..<end])\u{1B}[0m\(line[end...])"
        }
        Command.put(Data((lines.joined(separator: "\n") + "\n").utf8))
    }

    private static let main = """
        Pluck reads the text in pictures. It goes by the settings of the app.
        In Terminal, drag a file onto the window to type its name.

        # Read
          pluck picture.png              one picture, or a PDF with all its pages
          pluck *.png                    several, one after the other
          pluck Scans                    every picture in a folder
          pluck clipboard                the picture you copied
          pluck watch ~/Desktop          each new picture in a folder, until ⌃C
          curl -s https://… | pluck      a picture from another command

        # Options
          -o text.md                     saves the text in a file
          --copy                         copies it
          --save                         saves it in History
          --add                          after what you copied, or what is in the file
          --pages 2-5,9                  only these pages of a PDF
          --accurate, --fast             how carefully it reads
          --language hindi               in one language
          --no-line-breaks               joins the lines of a paragraph
          --formula                      a formula, as LaTeX
          --codes                        only what its QR codes say

        # The app
          pluck capture                  select an area of the screen
          pluck history                  what you captured
          pluck settings                 every setting, to see and to change
          pluck update                   gets the newest version
          pluck models                   the extra readers, to get and to remove
          pluck open                     opens Settings, History or the guide
          pluck status                   how things are
          pluck quit                     closes the app

        # About Pluck
          pluck languages                the languages it reads
          pluck changelog                what is new in this version
          pluck --version

        # More help
          pluck help read                every option for reading
          pluck help save                files, the clipboard and History
          pluck help capture             or watch, history, settings, update,
                                         models, open
          pluck help all                 all of it at once
        """

    private static let pages = ["read": """
        # What to read
          --pages 3                      one page of a PDF. Also 2-5,9 and 4- and last
          --subfolders                   the folders inside a folder too
          --formula                      a formula, as LaTeX
          --codes                        only what its QR codes say

        # How to read it, for this one time
          --accurate, --fast             how carefully
          --language hindi               or any other from pluck languages, or automatic
          --no-line-breaks               joins the lines of a paragraph
          --no-indentation               leaves out the spaces that code begins with
          --tables markdown              or text, tabs, csv, bullets, json
          --no-emoji, --no-symbols, --no-bullets, --no-blank-lines, --no-footnotes
          --no-line-numbers, --no-prompts, --no-link-tracking
                                         leaves them out
          --plain-punctuation            plain quotes and dashes
          --sentence-capitals            starts sentences with a capital letter
          --calm-capitals                turns ALL CAPS into normal sentences
          --no-replacements              leaves out your find and replace list
          --no-read-codes                leaves QR codes alone
          --no-handwriting               without the extra reader for handwriting

        Each can be turned round, such as --line-breaks or --no-plain-punctuation.
        A locked PDF asks for its password.
        """, "save": """
        # Into a file, whose name says what kind
          -o text.txt                    plain text
          -o text.md                     Markdown, with its tables
          -o text.docx                   a Word document, with its tables
          -o table.csv, -o table.tsv     only the tables
          -o document.pdf                the same pages, with text you can search
          -o text.json                   every line, where it is and how sure Pluck is
          -o Texts/                      a file for each picture, in a folder

          --add                          at the end of a file that is there already
          --replace                      over a file that is there already
          --as markdown                  the kind, when no name says it:
                                         text, markdown, csv, tsv, json or pdf

        # Onto the clipboard
          --copy                         instead of what you copied last
          --copy --add                   after what you copied last

        # Into History
          --save                         by the same rules as what you capture

          --quiet                        doesn’t say what was saved
        """, "watch": """
        Reads each new picture in a folder, such as your screenshots, until ⌃C.
        What is in the folder already is left alone.

          pluck watch ~/Desktop
          pluck watch ~/Desktop --copy
          pluck watch ~/Desktop -o notes.txt --add
          pluck watch Scans -o Texts/ --subfolders
        """, "capture": """
        Select an area of the screen. Its text is copied, and comes back here as well.
          pluck capture
          --last                         the area you captured last, as it is now.
                                         Terminal needs Screen Recording for it
          --no-line-breaks               joins the lines of a paragraph
          --formula                      a formula, as LaTeX
          --add                          after what you copied last
          --no-save                      leaves it out of History
          -o notes.txt                   into a file as well. --add goes on at its end
        """, "history": """
        What you captured. Touch ID or your password opens it for ten minutes,
        in this window only.
          pluck history                  the list, newest first
          pluck history invoice          only what has this word
          pluck history show 3           all of its text. Also 1-4,7
          pluck history copy 3
          pluck history pin 3            keeps it. unpin lets it go
          pluck history delete 3
          pluck history clear            everything that isn’t pinned
          --pinned-too                   what is pinned as well
          -o captures.md                 into a file: text, Markdown or JSON
          --as json                      the same, without a file
          --yes                          doesn’t ask first
        """, "settings": """
        # Every setting, by name
          pluck settings                 all of them, and how they are
          pluck settings tables          one, and what it can be
          pluck settings tables csv      changes it
          pluck settings reset tables    as in a new Pluck. reset all does them all

        # Shortcuts
          pluck settings shortcut capture cmd+shift+2
          pluck settings shortcut history none

        # Lists: add and remove
          pluck settings replacements add "teh" "the"
          pluck settings skip-apps add Safari
          pluck settings skip-phrases add "Top secret"
          Also only-apps and only-phrases

        # For another Mac
          pluck settings export mac.plucksettings
          pluck settings import mac.plucksettings
          --add, --replace               to the lists you have, or instead of them
          --yes                          doesn’t ask first
        """, "update": """
        Goes online only when you ask.
          pluck update                   gets the newest version, and opens it
          --check                        only looks whether there is one
          --back                         goes back to the version before
          --skip                         leaves the newest one out
        """, "models": """
        Extra readers, which Pluck can do without
          pluck models                   which are here, and how large they are
          pluck models get handwriting
          pluck models get formulas
          pluck models remove formulas
          --yes                          doesn’t ask first

        A download that was stopped goes on where it was.
        """, "open": """
          pluck open                     Settings
          pluck open settings updates    one of its tabs
          pluck open history
          pluck open guide               every command, with pictures
          pluck open welcome             the first steps, such as permissions
        """]
}
