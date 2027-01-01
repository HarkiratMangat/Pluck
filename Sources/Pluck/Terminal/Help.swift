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

          pluck languages                the languages it reads
          pluck changelog                what is new in this version
          pluck --version

        More about one of them: pluck help read, pluck help save, pluck help watch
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

          --quiet                        doesn’t say what was saved
        """, "watch": """
        Reads each new picture in a folder, such as your screenshots, until you press ⌃C.
        What is in the folder already is left alone.

          pluck watch ~/Desktop
          pluck watch ~/Desktop --copy
          pluck watch ~/Desktop -o notes.txt --add
          pluck watch Scans -o Texts/ --subfolders
        """]
}
