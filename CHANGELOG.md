# Changelog

Everything people will notice, newest first. Versions are three numbers: the first for changes that break something, the second for new things, the third for fixes.

## Next

- New: Copy As turns a capture into another form: a real table for Notes and Word, CSV, Markdown, bullets, JSON or a checklist.
- New: Equations can be copied for Word, as plain text, or as a picture.
- New: Captures can be saved as text, Markdown, Word or CSV, and code as a file of its own language.
- New: Pluck notices code and tells 19 languages apart.
- New: Clean Up can leave out line numbers, the $ or % before commands, footnote numbers, and tracking in links.
- New: Find and replace can look for whole words only, or any capitals.
- New: Links inside a longer text open from History.
- Improved: Searching History finds words across the end of a line, and cafe finds café.
- Improved: Pinned captures are always in the menu.
- Improved: Clean Up starts with its preview, and has an example for each kind of switch.
- Improved: Pluck finds more real tables, and takes fewer lists and captions for one.
- Security: Bank account numbers are copied but not saved, like card numbers.
- Fixed: File names such as main.rs and setup.py are no longer taken for links.
- Fixed: Code with line numbers beside it keeps its indentation.
- Fixed: Joining lines keeps the hyphen in words like well-known, and mends words that were split.
- Fixed: After an update, Pluck always opens again by itself. Now and then it stayed closed.

## 1.7.0 (2027-01-02)

- New: Pluck reads Hebrew, Georgian, Bengali, Assamese, Gujarati, Punjabi, Kannada, Malayalam and Odia.
- New: Pluck reads upside-down text.
- New: A command for Terminal reads pictures, PDFs and whole folders, and saves them as text, Markdown, tables or searchable PDFs.
- New: The command does all that the app does too: capture, History, every setting, updates and models. Settings has a tab for it, with Set Up, every command to copy, and a guide that writes the command for you.
- Improved: "OCR an Image" in the menu is now Capture from File. It reads PDFs too, several files at once, and only the pages or parts you choose.
- Improved: Right-click a picture or a PDF in the Finder, and Pluck is there under Open With.
- Improved: Quit has a clearer red, the same as the minus buttons.
- Improved: Every button changes softly under the pointer, and again when you press it.
- Improved: Pluck recognizes more emoji, gray ones and whole rows of them included, and mistakes far fewer buttons and icons for one.
- Improved: Hindi, Marathi, Nepali, Tamil and Telugu come out with far fewer mistakes.
- Optimized: Pluck takes up 5 MB less.
- Optimized: Pluck needs less memory while it reads a large picture.
- Fixed: Dates and numbers full of ones, like 11/11/2011, no longer come out with spaces in them.
- Fixed: A PDF opened with Pluck in the Finder, or a scan of several pages in one TIFF, is read to the end. Only the first page was.
- Fixed: Quitting Pluck while it reads no longer ends in a crash.
- Fixed: Dragging the welcome window by Skip Welcome no longer closes it.
- Fixed: The weekly update check no longer shows a redundant hint over the version above it.
- Fixed: An emoji in an Arabic or Persian line stays where it belongs. It used to end up at the wrong end.

## 1.6.1 (2026-12-31)

- Improved: The minus buttons in Settings turn red under the pointer. The one beside a shortcut looks like a button now.
- Improved: The changelog is easier to read. New things come first, every version has its date, and the banner above it is gone.
- Fixed: You can read "Clear History" now. It was red on red.
- Fixed: Leaving out symbols no longer takes the bullets of a list with it. They have their own switch.
- Fixed: Pluck cleans up after an update. Each one used to leave its download behind, up to 160 MB, until macOS cleared it away.

## 1.6.0 (2026-12-30)

- New: **Copy an equation, paste it as LaTeX.** Download the formula reader in Settings, under Text.
- New: **Capture and Paste** puts text right where your cursor is. Set its shortcut in Settings.
- New: Pluck can check for updates once a week. It's off until you turn it on.
- Improved: Updates have their own tab now.
- Optimized: Pluck waits three seconds at most when macOS's text reader is busy.

## 1.5.0 (2026-12-30)

- Optimized: Updates got a lot smaller. They're about a sixth of the size.
- Security: Smaller updates get the same signature check.
- Fixed: OCR an Image now reads SVGs instead of ignoring them.

## 1.4.3 (2026-12-30)

- Fixed: The hyperlink box in History now opens below its button, not center stage.
- Fixed: Button hints no longer cover open menus.

## 1.4.2 (2026-12-30, not released)

- Improved: The welcome finally got the memo about dark mode.
- Improved: Pictures in the welcome and Settings show today's selection, not the old blue one.
- Improved: Keys look like keys everywhere.
- Improved: Colored words, like Allowed and Recommended, are easier to read.
- Improved: Shortcuts uses the same names as the menu.
- Improved: Small text is all one size, and History's bottom line is level.
- Upkeep: Colors and text sizes are checked automatically.

## 1.4.1 (2026-12-29, not released)

- Security: Every change to Pluck is checked for stray networking and private files.
- Upkeep: Pluck's own tests run twice as fast.

## 1.4.0 (2026-12-28)

- New: **New look, new icon.** Every icon was redrawn, and each color means one thing.
- New: **A new History window.** Captures are grouped by day, and the ones you pin stay on top.
- New: Undo brings back what you deleted.
- New: **Edit text right in History.** Bold, links, lists, highlights, and Tidy for messy line breaks.
- New: Copy a capture as plain text, Markdown or one paragraph.
- New: On Macs with Apple Intelligence, Writing Tools are one click away.
- New: Click the menu bar icon to capture, if you like. Turn it on in Settings, under General.
- New: Choose what Pluck's windows lie on: your wallpaper, what's behind them, one color, or plain.
- New: Hold ⇧ to add to what you copied, or ⌥ to copy without line breaks. A tip shows you both.
- New: **Better handwriting**, as a 1.8 GB download. It cuts wrong letters from 11 to 3 or 4 in 100.
- New: The same download reads Hebrew and Punjabi, and Persian far better.
- New: A new default sound, called Pluck. The old one is now String.
- New: You also hear when no text is found, or something goes wrong.
- New: Rest the pointer on a button to see what it does.
- New: **Fewer mix-ups between 0 and O, or l and 1.** Turn on "Use exact text from apps" in Settings, under Text.
- Improved: History counts words, characters and lines, and its sidebar can hide.
- Improved: The menu bar icon shows what you copied, or that something went wrong.
- Improved: You select with crop marks now, and the words under them stay readable.
- Improved: Settings has clearer previews, a language search and a sidebar that shrinks to icons.
- Improved: About shows which permissions Pluck has, and what each is for.
- Improved: **Handwriting, photos, scans and Arabic read better.** Pluck asks macOS's reader when it isn't sure.
- Improved: Copy Recent is now called History, and Capture Without Saving has its own row.
- Improved: Buttons, switches and sliders have macOS's current look.
- Improved: **The welcome teaches Pluck in five short steps.** You can skip it.
- Improved: About says who makes Pluck. The heart takes your accent color.
- Optimized: General in Settings opens more than twice as fast.
- Security: **Off the grid**, a button on About, stops every connection.
- Fixed: Pluck no longer mistakes handwriting for Gujarati.
- Fixed: The 1 on your receipt no longer turns into a white cane emoji.
- Fixed: Settings and History no longer drop behind other windows when you click the menu bar.
- Fixed: Quitting Pluck while it reads leaves nothing running.

## 1.3.0 (2026-12-23, not released)

- Improved: Settings has a new look. It resizes, and opens where you left it.
- Improved: The arrow keys and ⌘1 to ⌘6 switch tabs.
- Improved: Notifications are easier to read over anything bright.
- Improved: From iPhone or iPad is always in the menu, and says what it needs.
- Improved: **Your selection can be a little sloppy.** Letters you mostly caught are read, and ones that only peek in aren't.
- Improved: The language list says English, Spanish and French instead of "Latin".
- Security: "Every app except these" no longer saves captures from the apps you listed.
- Fixed: Light text on a clear background no longer comes out empty.
- Upkeep: Source Code, on About, is now called GitHub.

## 1.2.0 (2026-12-23)

- New: **Copy text from a photo or scan on your iPhone or iPad.** It's in the menu, under OCR an Image.
- Improved: Copying from Copy Recent shows the tick, too.
- Improved: Delete and Copy work on several captures at once.
- Improved: Adding a link to your clipboard now says it was added.
- Improved: Settings tells you when a locked keychain keeps captures from being saved.
- Fixed: You can set shortcuts on macOS 26 now.
- Fixed: Closing a Pluck window puts you back where you were typing.
- Fixed: Opening the menu and pressing Return can no longer quit Pluck.
- Fixed: Menu icons no longer vanish on the row you're pointing at.
- Fixed: The History window keeps its shape while you search.
- Fixed: Pluck reads every picture you open with it, not just the first.
- Fixed: Shortcuts with arrows or Return show in the menu.
- Fixed: Settings stays put while you switch tabs.

## 1.1.0 (2026-12-23)

- New: **Copy a table, paste it into a spreadsheet.** Pick CSV, Markdown or tabs in Settings, under Text.
- New: **Find and replace, in Clean Up.** Your own list, applied to everything you copy.
- New: Thirteen sounds to pick from, or none. You hear each one as you choose.
- New: Choose how long the notification stays, from Quick to Long.
- Improved: The screen dims once while you select, not twice.
- Improved: A new menu, with one big Capture Text row. Read Image is now OCR an Image.
- Improved: The menu bar icon shows a tick when text is copied.
- Improved: With notifications off, you only see problems.
- Improved: A new notification says what happened, with an icon for each kind.
- Improved: History has a Delete button, and Settings opens where you left it.
- Improved: Importing settings shows you every rule before anything changes.
- Optimized: Closing Settings or History gives memory back. Pluck rests at 32 MB instead of 47.
- Security: Notifications no longer show your text to people looking on.
- Security: Clean Up can't hide a password from History's rules anymore.
- Fixed: Tall settings tabs no longer end up under the Dock.

## 1.0.1 (2026-12-22)

- Improved: After an update, Pluck tells you which version you're on.
- Optimized: Pluck no longer hoards 50 MB of emoji after a capture with color.
- Optimized: Captures with color are up to a quarter of a second faster.
- Security: Reading is guarded against damaged pictures.
- Fixed: The welcome keeps asking for screen recording until you allow it.
- Fixed: Clean Up has its icon on macOS 14.

## 1.0.0 (2026-12-22)

First release.

- New: **Copy text from anywhere on your screen.** Press the shortcut, drag, let go, paste.
- New: Reads Latin, Chinese, Japanese, Korean, Cyrillic, Greek, Arabic, Hindi, Thai, Tamil and Telugu. Nothing to switch.
- New: Reads emoji, arrows, currency signs and keys like ⌘. Even pictures made of Braille dots.
- New: Keeps line breaks, code indentation and table columns where they belong.
- New: Reads QR codes, image files and pictures on your clipboard.
- New: Clean Up takes out emoji, bullets or blank lines, and straightens curly quotes.
- New: Take your settings to another Mac.
- New: Pick your notification, sound, shortcuts and one of two reading models.
- Security: **Your history is encrypted.** Nothing to set up.
- Security: Text that looks like a password, card number or one-time code is copied, but not saved.
- Security: Capture without saving, when you don't want something in History.
- Security: Pluck updates only when you press Check for Updates, and can go back a version.
- Security: No tracking, in Pluck or in the library it reads with.
