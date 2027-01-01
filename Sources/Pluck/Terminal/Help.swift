import Foundation

enum Help {
    static func show(_ topic: String?) throws -> Int32 {
        guard let topic else { Command.say(main); return 0 }
        guard let page = pages[topic] else { throw Complaint(typed: "there is no help for \(topic). Try pluck help") }
        Command.say(page)
        return 0
    }

    private static let main = """
        Reads the text in pictures. It goes by the settings of the app.

          pluck picture.png              one picture, or a PDF with all its pages
          pluck *.png                    several, one after the other
          pluck Scans                    every picture in a folder
          pluck clipboard                the picture you copied
          curl -s https://… | pluck      a picture from another command
          pluck watch ~/Desktop          each new picture in a folder, until you press ⌃C

          -o text.md                     saves the text in a file
          --copy                         copies it
          --save                         saves it in History

          pluck capture                  select an area of the screen
          pluck history                  what you captured
          pluck settings                 every setting, to see and to change
          pluck update                   gets the newest version
          pluck models                   the extra readers, to get and to remove
          pluck open                     opens Settings or History
          pluck status                   how things are
          pluck quit

          pluck languages                the languages it reads
          pluck changelog                what is new in this version
          pluck --version

        More: pluck help, and then read, save, watch, capture, history, settings, update, models or open
        """

    private static let pages = ["read": """
        What to read
          --pages 3                      one page of a PDF. Also 2-5,9 and 4- and last
          --subfolders                   the folders inside a folder too
          --formula                      a formula, as LaTeX
          --codes                        only what its QR codes say

        How to read it, for this one time
          --accurate, --fast             how carefully
          --language hindi               or any other from pluck languages, or automatic
          --no-line-breaks               joins the lines of a paragraph
          --no-indentation               leaves out the spaces that code begins with
          --tables markdown              or text, tabs, csv
          --no-emoji, --no-symbols, --no-bullets, --no-blank-lines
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
        Into a file, whose name says what kind
          -o text.txt                    plain text
          -o text.md                     Markdown, with its tables
          -o table.csv, -o table.tsv     only the tables
          -o document.pdf                the pages as they look, and text you can search and select
          -o text.json                   every line, where it is and how sure Pluck is
          -o Texts/                      a file for each picture, in a folder

          --add                          at the end of a file that is there already
          --replace                      over a file that is there already
          --as markdown                  the kind, without a file or when the name doesn’t say it:
                                         text, markdown, csv, tsv, json or pdf

        Onto the clipboard
          --copy                         instead of what you copied last
          --copy --add                   after what you copied last

        Into History
          --save                         by the same rules as what you capture

          --quiet                        doesn’t say what was saved
        """, "watch": """
        Reads each new picture in a folder, such as your screenshots, until you press ⌃C.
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
        What you captured. Touch ID or your password opens it for ten minutes, in this window only.
          pluck history                  the list, newest first
          pluck history invoice          only what has this word
          pluck history show 3           all of its text. Also 1-4,7
          pluck history copy 3
          pluck history pin 3            keeps it. unpin lets it go
          pluck history delete 3
          pluck history clear            everything that isn’t pinned
          --pinned-too                   what is pinned as well
          -o captures.md                 into a file: text, Markdown or JSON, by its name
          --as json                      the same, without a file
          --yes                          doesn’t ask first
        """, "settings": """
        Every setting, by name
          pluck settings                 all of them, and how they are
          pluck settings tables          one, and what it can be
          pluck settings tables csv      changes it
          pluck settings reset tables    as in a new Pluck. reset all does it for each of them

        Shortcuts
          pluck settings shortcut capture cmd+shift+2
          pluck settings shortcut history none

        Lists: add and remove
          pluck settings replacements add "teh" "the"
          pluck settings skip-apps add Safari
          pluck settings skip-phrases add "Top secret"
          Also only-apps and only-phrases

        For another Mac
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
          pluck open welcome             the first steps, such as allowing Screen Recording
        """]
}
