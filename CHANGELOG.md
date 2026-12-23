# Changelog

Everything people will notice, newest first. Versions are three numbers: the first for changes that break something, the second for new things, the third for fixes.

## Next

- OCR an Image can use your iPhone or iPad: take a photo, scan a document or draw, and the text lands on your clipboard. Every page of a scan is read. It is macOS's own menu, and shows when a device is nearby.
- The Quit button in the menu no longer lights up as soon as the menu opens. Return could have quit Pluck there by accident.
- Capture Text stands level with its icon in the menu.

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
