# Changelog

Everything people will notice, newest first. Versions are three numbers: the first for changes that break something, the second for new things, the third for fixes.

## Next

- **A window for new versions.** It says what is new in every version since yours, with Update, Later and Skip This Version. About has one card for checking and for going back a version.
- **Check once a week**, a switch on About, off until you turn it on. Pluck then tells you about a new version by itself.
- **Capture and Paste**: a shortcut of its own, under Settings, Shortcuts. Press it, select, and the text is typed where your cursor is. It needs macOS's Accessibility permission, and without it the text is on your clipboard as always.
- **Formulas as LaTeX.** Under Settings, Text, download the formula reader (59 MB). Then Capture Formula, in the menu or with a shortcut, copies an equation as LaTeX, ready for a paper or for notes. It reads the equation on your Mac, in about a third of a second. In our test on 80 formulas from Wikipedia, 73 came out right.
- After a macOS update, macOS's own text reader can be busy for minutes. Pluck now waits for it for about three seconds at most, and only once. It could hold up each picture for five.

## 1.5.0

- **Updates are about a sixth of the size**, from the update after this one. Pluck keeps its reading models, which hardly ever change, and downloads only the rest. The signature of the whole app is checked as before, and if anything is wrong with the small file, it takes the whole one.
- OCR an Image reads SVG pictures. You could always choose one, but nothing came of it.

## 1.4.3

- In History, the box that asks for a link opens right below its button. It used to stand in the middle of the window.
- The note that says what a button does no longer comes up over the menu you have just opened with it.

## 1.4.2

- **The welcome is dark in dark mode**, pictures included. Its paper used to stay white.
- The pictures in the welcome and the previews in Settings show a selection as it really looks, not the blue one of earlier versions.
- Keys look the same everywhere: in the tip, the welcome and Shortcuts, where they were only words.
- Coloured words are easier to read: "Allowed", "Recommended" and the warning about a shortcut that is taken. The state of a permission stands on a small pill.
- The rows in Shortcuts have the names of the menu: Capture Text, Show History.
- Small text has one size, the bottom line of History is level from end to end, and a shortcut is removed with the same icon as everything else.
- Colours and text sizes are checked against the design document on every push, so they stay one set.

## 1.4.1

- Nothing changes in how Pluck looks or works. Its own checks take half the time, every push is checked for private files and stray networking, and the check that keeps the handwriting helper offline can no longer miss anything.

## 1.4.0

- **A new look.** A new app icon: a slip of glass with lines of text, lifted out from between its crop marks. Every icon in the menu, the notification and Settings is now drawn as one set, in fresher colours, and each colour means one thing everywhere.
- **The History window is new.** Captures stand in groups by day, each with the icon of what it is. Pin the ones you need often: they stay on top, and no limit removes them. Click a capture's icon to copy it, swipe or drag it aside, or right-click it. Select several to copy, pin or delete them together. What you delete can be undone.
- **Tools for the text in History**: bold, italic, underline, strikethrough, highlight, links, lists, upper and lower case. Tidy joins broken lines, takes out blank lines and extra spaces, and applies your Clean Up settings. Copy as plain text, Markdown or one paragraph, or share. On a Mac with Apple Intelligence, Apple's Writing Tools are one click away. Formatting goes along when you copy, and captures without any copy exactly as before.
- History's sidebar can be hidden, and comes out when the pointer goes to the left edge. The foot says how many words, characters and lines there are, and exactly when it was captured.
- **The menu bar icon says what happened**: the icon of what was copied, or of what went wrong, in its colour. It used to show the same tick for everything.
- The pointer for selecting is made of crop marks, and they become the corners of the selection as you drag. The selection itself leaves the words as they are: a fine line, round corners and a soft shadow show the area, in place of a near white box. A faint shadow under the pointer keeps it easy to see on bright pages.
- **Click the menu bar icon to capture**, if you like: a new setting under General. The menu is then a right-click away.
- Settings: the sidebar can be collapsed to icons. Text and Clean Up show what they do in a clearer preview. The language is chosen from a list you can search, by name. About shows which permissions Pluck has, and what each is for.
- Settings and History always take their colours from your wallpaper, whatever other window lies behind them. They follow along when you choose another one, and with wallpapers that change with light and dark or through the day. In Settings, the crop marks close in on the tab you choose.
- **A tip for two keys worth knowing** comes up in your first three captures: hold ⇧ to add to what you copied before, ⌥ to copy without line breaks. Settings now says it in the same plain words.
- **Handwriting, photos, scans and Arabic read better.** Where Pluck's own model is unsure, it now asks the text reader that's built into macOS and takes the better of the two. In our test, wrong letters in handwriting fell from 18 to 11 in 100. Ordinary captures don't ask and are as fast as before. Everything stays on your Mac.
- **Better handwriting**, a download under Settings, Text (1.8 GB, off until you ask for it): an extra reader for what Pluck isn't sure of. In our test it cut the wrong letters in handwriting from 11 to 3 or 4 in 100. It also reads Hebrew and Punjabi, and Persian far better. It takes a few seconds, and only there.
- Handwriting is no longer taken for Gujarati and turned away.
- Reading a photo no longer brings up emoji that aren't there. A "1" on a receipt could come out as a white cane.
- In the menu, Copy Recent is now called History and stands below OCR an Image. Capture Without Saving is a row of its own. It used to show only while you held ⌥.
- **A new sound**, also called Pluck, is the default: a soft rise. The older sound of that name is now called String, and your own choice stays. When something goes wrong, or no text is found, you hear that too. None turns both off.
- **The window buttons, switches, tabs and sliders have macOS's current look**, instead of the one of 2023. On macOS 26 and later, buttons and toolbars are real glass.
- **The welcome teaches Pluck in five short steps**: the permissions, a first capture, the two keys, and where everything is. It goes on where it was after macOS has Pluck restart. Go back and forward with the arrows, or skip it.
- **Off the grid**, a button under About: Pluck then makes no connections at all, whatever you press.
- Rest the pointer on a button to see what it does, in a note right beside it. VoiceOver says it too.
- Settings and History no longer drop behind other windows when you click something in the menu bar.
- General in Settings opens more than twice as fast.
- When you quit Pluck while macOS is still helping it read, nothing is left running.
- About says who makes Pluck. Rest the pointer on that line. Its heart takes your accent color.
- **Choose what windows lie on**, under Appearance in General: your wallpaper, whatever is behind the window, one soft color, or plain light and dark.
- **Use exact text from apps**, on for new people and off for everyone who updates. Many apps can tell Pluck the text they show, and it corrects what was read with it: 0 and O, l and 1, small print. It needs macOS's Accessibility permission. Chrome and apps built like it, such as Discord, share theirs only when told to, so Pluck tells them while you capture and stops five minutes later. The first capture there may still be read the ordinary way. Where an app doesn't share its text, everything works as before.

## 1.3.0

Was never out on its own. All of this came with 1.4.0.

- History's app rules work with the Dock in sight. "Every app except these" saved captures from the apps you had listed, because the Dock's clear, screen-sized window was taken for the app you captured.
- Settings has a new look: a sidebar where the open pane lies between Pluck's crop marks, your desktop showing softly through the whole window, and a Quit button. It can be resized, stays tidy down to its smallest size, and opens again where you left it. The arrow keys and ⌘1 to ⌘6 go from pane to pane.
- The notification has a deeper background in dark mode, and a slightly deeper one in light mode, so its words are easier to read over anything bright. It matches Settings.
- On the About pane, Source Code is now called GitHub.
- From iPhone or iPad is always in the menu. When no device is found it says what is needed, instead of staying away without a word.
- A selection need not be exact. A letter that the edge cuts through is read whole when most of it was meant, and left out when it only peeks in. Part of a "/" beside a word no longer comes out as an apostrophe, and a line drawn too flat keeps its tops and tails.
- The language list names English, Spanish and French instead of "Latin". They were always read, accents included.
- Pictures with a clear background are read when their text is light, and some grey ones no longer come out empty.

## 1.2.0

- OCR an Image can use your iPhone or iPad: take a photo, scan a document or draw, and the text lands on your clipboard. Every page of a scan is read. It is macOS's own menu, and shows when a device is nearby.
- A shortcut can be set on macOS 26. The field stopped listening the moment it was clicked.
- Closing a Pluck window, or its file window, gives the keyboard back to the app you were in. Typing used to go nowhere until you clicked.
- The menu opens with nothing chosen. The Quit button used to be lit, and Return could have quit Pluck by accident.
- In the menu, the icon of the chosen row turns white, where its colour used to vanish on the blue. Capture Text stands level with its icon.
- Copying something from Copy Recent shows the tick in the menu bar.
- The History window keeps its shape while you search. Delete and Copy work on several captures at once.
- Text added to the clipboard says so when it is a link, too.
- Several pictures opened with Pluck are all read, not only the first.
- Shortcuts with arrows, Return and the like show in the menu.
- Settings stays in place while you go through its tabs, and says when captures are not saved yet because the keychain is locked.

## 1.1.0

- Copies tables as CSV, Markdown or tabs for a spreadsheet. Choose in Settings, Text. Empty cells keep their place, wrapped cells stay in one row, and the text around a table stays text.
- Find and replace in Clean Up: your own list of what should become what, applied to everything you copy.
- One level of dimming while you select, with a smooth fade in and out. It used to get darker again as you began to drag.
- New sounds. Drop, a quick rising blip, is the default. Settings, General has seven more of Pluck's own, five of the Mac's, or none. They are all about equally loud, and you hear each one as you choose it.
- A new menu: one big Capture Text row, coloured icons, About Pluck and Check for Updates, and the version beside Quit. Read Image is now called OCR an Image.
- The menu bar icon shows a tick when text is copied.
- Choose how long the pop-up notification stays: Quick, Normal, Relaxed or Long. It shows itself as you choose.
- With the pop-up notification off, "Reading" stays away too, and only problems show.
- A new notification. It says what happened, such as "Text copied, 3 lines", and no longer shows the text to people looking on. Each kind has its own icon and colour, on a card that lets the colours behind it through. A link names its site next to the Open button. It changes shape smoothly instead of jumping.
- History has a Delete button, and says "Just now" instead of counting seconds. Settings opens where you left it.
- Both new features are part of exported settings. Importing shows every rule before anything changes.
- What history skips is judged by the text on the screen too, so clean-up can't hide a password or a blocked phrase.
- Closing Settings or History gives memory back: Pluck then rests at about 32 MB instead of 47. It is about 20 when neither was opened.
- On a small screen, a tall settings tab no longer ends under the Dock.

## 1.0.1

- Pluck goes back to about 20 MB between captures. After one with colour in it, some 50 MB of emoji pictures used to stay behind.
- Captures with colour in them are up to a quarter of a second faster.
- The welcome window keeps asking for screen recording when a picture was read before it was allowed.
- The Clean Up tab has its icon on macOS 14.
- After an update, or a step back, Pluck names the version it installed.
- Reading is guarded against damaged pictures: Swift's safety checks are on again, at no cost in speed.

## 1.0.0

First release.

- Copy text from anywhere on the screen: press the shortcut, drag, let go, paste.
- Reads Latin script, Chinese, Japanese, Korean, Cyrillic, Greek, Arabic, Hindi, Thai, Tamil and Telugu, and tells them apart by itself.
- Reads keyboard symbols such as ⌘, ⌥ and ⇧, check marks, arrows, hearts, notes and currency signs.
- Reads the Mac's emoji, and pictures made of Braille dots.
- Keeps line breaks, code indentation, table columns and reading order.
- Reads QR codes, image files and pictures on the clipboard.
- Cleans up on request: leaves out emoji, symbols, bullets or blank lines, fixes capitals, and uses plain quotes and dashes.
- Encrypted history with nothing to set up. Text that looks like a password, key, card number or one-time code is copied but not saved, and you can skip apps and phrases.
- Captures without saving. Anything history skips is also marked private, so clipboard managers that respect the mark leave it out.
- Exports settings to another Mac.
- Notification, sound, shortcuts and two model sizes in Settings.
- Updates only when you press Check for Updates, and can go back one version.
- No telemetry, in Pluck or in the library it reads with. Microsoft's ready-made ONNX Runtime reports usage, so Pluck compiles its own without that code.
