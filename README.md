<div align="center">

<img src="docs/images/icon.png" alt="Pluck's icon: a slip with lines of text, lifted out from between crop marks" width="128">

<h1>Pluck</h1>

<p><b>Copy text off your screen, even when it can't be selected.</b></p>

<a href="https://github.com/HarkiratMangat/Pluck/releases/latest"><img src="https://img.shields.io/badge/Download%20for%20Mac-2F7FB5?style=for-the-badge" alt="Download for Mac"></a>

<p>
<a href="https://github.com/HarkiratMangat/Pluck/releases/latest"><img src="https://img.shields.io/github/v/release/HarkiratMangat/Pluck?style=flat-square&label=&color=2F7FB5" alt="latest release"></a>
<img src="https://img.shields.io/badge/macOS%2014%2B-E8E8ED?style=flat-square" alt="macOS 14 or later">
<img src="https://img.shields.io/badge/Apple%20silicon-E8E8ED?style=flat-square" alt="Apple silicon">
</p>

<img src="docs/images/capture.png" alt="The words If you can see it, you can copy it, framed by crop marks" width="560">

</div>

Press a shortcut, drag across the text, let go. It's on your clipboard about a tenth of a second later, whether it came from a video, a picture, an error dialog or a scanned page.

<img src="docs/images/in-use.webp" alt="A short film: the shortcut is pressed, the screen dims, a selection is drawn around the words on a poster, a notification says that three lines were copied, and they are pasted into a note" width="100%">

## Free for real

No account, no ads, no tracking, no paid tier. Everything is read on your Mac with a model that ships inside the app. For handwriting, photos and Arabic it also asks the reader built into macOS.

**Pluck is private and runs entirely on your Mac. It doesn't track you or what you do. It only goes online when you choose to update or download extra models.** It asks GitHub for the latest version when you press Check, or once a week if you turn that on. The extra models are a reader for handwriting, from Hugging Face, and one for formulas, from GitHub. [PRIVACY.md](PRIVACY.md) is the whole story, and the whole of that code is in [Updates](Sources/Pluck/Updates). To rule out even that, click **Connections allowed** in Settings, About. It turns to **Off the grid**, and Pluck makes no connections at all.

## Install

1. Download `Pluck-<version>.zip` from the [latest release](https://github.com/HarkiratMangat/Pluck/releases/latest), open it, and drag **Pluck** into Applications.
2. Open it. macOS will refuse the first time, because Pluck is signed with a free certificate and not Apple's $99-a-year one.
3. Go to **System Settings, Privacy & Security**, scroll down and press **Open Anyway**. You only do this once.
4. Allow screen recording when Pluck asks. macOS wants it restarted after that, and the welcome goes on from there. Now and then macOS asks again whether Pluck may "bypass the system private window picker". It asks that of every app that can see the screen, and **Allow** is the answer that keeps Pluck working.

Prefer Terminal? This replaces step 3:

```bash
xattr -dr com.apple.quarantine /Applications/Pluck.app
```

## Use

| To | Do this |
|---|---|
| Capture text | <kbd>⇧</kbd><kbd>⌘</kbd><kbd>2</kbd>, then drag |
| Add to what you copied before | hold <kbd>⇧</kbd> as you let go |
| Copy without line breaks | hold <kbd>⌥</kbd> as you let go |
| Move the selection | hold <kbd>Space</kbd> while dragging |
| Cancel | <kbd>Esc</kbd>, a right-click, or the shortcut again |
| Capture the same area again | menu bar, **Capture Last Area** |
| Copy something from earlier | menu bar, **History** |
| Capture and paste where your cursor is | set a shortcut under Settings, Shortcuts, **Capture and Paste** |
| Copy a formula as LaTeX | Settings, Text, download **Formulas** (59 MB), and give **Capture Formula** a shortcut |
| Capture without saving it | menu bar, **Capture Without Saving**, or set a shortcut |
| Read a picture or a PDF | menu bar, **Capture from File**, then choose pages or draw boxes, or press <kbd>Return</kbd> for all of it. From the Finder, **Open With**, Pluck: a picture is read at once, and a PDF opens the same window |
| Read paper with your iPhone or iPad | menu bar, **Capture from File**, **From iPhone or iPad**. Both need Bluetooth and Wi-Fi on, and the same Apple Account |

<img src="docs/images/clean-up.png" alt="The Clean Up pane in Settings, with an example before and after" width="430" align="right">

**Clean up as you copy.** Settings can leave out emoji, symbols, bullets, blank lines, footnote numbers, line numbers and the tracking in links, start sentences with a capital, turn ALL CAPS into normal sentences, and use plain quotes and dashes. You can also keep a list of your own words to find and replace. All of it is off until you turn it on.

**Out in the form you need.** Copy a table as a real table for Notes and Word, or as CSV, Markdown, bullets or JSON. Copy an equation for Word, as LaTeX or as a picture. Save code as a file of its own language, and anything as Word, Markdown or text. It is all under **Copy As**, in History and when you read a file.

**History that keeps secrets out.** Search, correct, format and pin what you captured. The last 50 captures are encrypted with a key in your keychain, with nothing to set up. Passwords, access keys, card and bank account numbers and one-time codes are copied but not saved. You can also skip apps or phrases, or save only from the ones you choose.

**More than one Mac?** Export your settings on one and import them on the other.

Shortcuts, language, notification, sound, line breaks, code indentation and QR codes are in Settings too.

<br clear="right">

<img src="docs/images/history.png" alt="The History window: captures by day at the left, one of them pinned, and the text of one at the right with tools above it" width="100%">

### In Terminal

All of Pluck works from Terminal too, for scripts and the Shortcuts app. To set it up, press **Set Up** in Settings, Terminal, where all the commands are too. Or paste this in Terminal once:

```bash
sudo mkdir -p /usr/local/bin && sudo ln -sf /Applications/Pluck.app/Contents/Resources/pluck /usr/local/bin/pluck
```

| Type | To get |
|---|---|
| `pluck picture.png` | the text of a picture, or of a PDF with all its pages |
| `pluck book.pdf --pages 2-5` | only some of its pages |
| `pluck Scans -o Texts/` | every picture in a folder, and a text file for each |
| `pluck scan.pdf -o new.pdf` | a PDF with text you can search and select. Also `.md`, `.docx`, `.csv` and `.json` |
| `pluck watch ~/Desktop` | each new screenshot, as it comes |
| `curl -s https://… \| pluck` | the text of a picture from another command |
| `pluck capture` | an area you select on the screen |
| `pluck history` | what you captured, after Touch ID or your password |
| `pluck settings` | every setting, to see and to change |
| `pluck update`, `pluck models` | the newest version, and the extra readers |

`pluck help` shows the rest, and **Open Guide** in the same tab writes the command for you. Reading a file uses the settings of the app, and leaves your clipboard and history alone unless you add `--copy` or `--save`.

## What it reads

| Script | Languages |
|---|---|
| Latin | English, French, German, Spanish, Polish, Czech, Turkish, Vietnamese and about 40 more |
| Chinese, Japanese | simplified and traditional, kanji and kana |
| Korean | |
| Cyrillic | Russian, Ukrainian, Bulgarian, Serbian and more |
| Greek | |
| Arabic | Arabic, Persian, Urdu |
| Devanagari | Hindi, Marathi, Nepali |
| Bengali | Bengali, Assamese |
| Gujarati, Punjabi, Odia | |
| Tamil, Telugu, Kannada, Malayalam | |
| Hebrew, Georgian | |
| Thai | |

It works out the script line by line, so mixed pages are fine. You can also fix one in Settings.

Symbols come through as well: ⌘ ⌥ ⇧ ⌃ and the other keys, ✓ ✗ ★ →, currency signs, and maths such as ≤ ≠ √.

Emoji are read by comparing them with the Mac's own, so 🎉 comes out as 🎉. Pictures made of Braille dots are copied dot for dot.

**Weak spots:** emoji drawn by other apps, such as Discord's, and very small ones are often missed. The Fastest model doesn't read Japanese.

**Handwriting:** so-so as it comes, about 11 wrong letters in 100. **Better handwriting** under Settings, Text downloads an extra reader (PaddleOCR-VL, 1.8 GB) that brings it down to 3 or 4. It also reads Persian far better. Pluck uses it only where it isn't sure, and it takes a few seconds there.

## How it compares

| | Wait | Peak memory | Errors, English | Errors, small text |
|---|--:|--:|--:|--:|
| **Pluck, Accurate** | 0.12 s | 228 MB | 0.3 | 0.4 |
| **Pluck, Fastest** | 0.05 s | 135 MB | 0.6 | 1.2 |
| Tesseract | 0.29 s | 169 MB | 0.5 | 3.9 |
| docTR | 0.36 s | 910 MB | 2.0 | 6.0 |
| EasyOCR | 2.0 s | 4.8 GB | 4.8 | 14.1 |
| PaddleOCR-VL | 1.4 s | 2.3 GB | 0.1 | 0.7 |

Errors are wrong, missing or extra letters per 100. Measured on an M1 Pro with screen text only. PaddleOCR-VL is better at Arabic, Persian and a few other scripts, for about twelve times the wait. We made the test ourselves, so read [how it was done](docs/comparison.md) before trusting it, with every engine and the reasons to doubt it.

## Build

You need a Mac with Apple silicon, macOS 14 or later, and the Command Line Tools (`xcode-select --install`). Xcode isn't required.

```bash
git clone https://github.com/HarkiratMangat/Pluck.git
cd Pluck
scripts/make-app.sh
```

The first build compiles ONNX Runtime from source without its telemetry, which takes about ten minutes on an M1 Pro and needs `brew install cmake`. It also compiles the helper that runs the extra reader, from the source of llama.cpp, in about a minute. The app lands in `dist/Pluck.app`.

Without a certificate, macOS treats every build as a new app and asks for screen recording again. `SIGN_IDENTITY="name" scripts/make-app.sh` signs with one from your keychain and avoids that.

| Folder | What's in it |
|---|---|
| [`Sources/Pluck`](Sources/Pluck) | the app: `App`, `Capture`, `History`, `Settings`, `Updates` |
| [`Sources/PluckCore`](Sources/PluckCore) | `Reading` finds and reads text, `Layout` puts it in order and cleans it up |
| [`Sources/PluckBench`](Sources/PluckBench) | accuracy and speed checks |
| [`Sources/Keeper`](Sources/Keeper) | the small helper that holds the history key |
| [`Sources/Scribe`](Sources/Scribe) | the helper that runs the extra reader for handwriting |
| [`Sources/COnnx`](Sources/COnnx) | the bridge to ONNX Runtime |
| [`Models`](Models) | the reading models |
| [`scripts`](scripts) | building, releasing, and [teaching the model](scripts/teach) |
| [`docs`](docs) | product, design and comparison notes |

## Contribute

Fixes, ideas and pictures of text it got wrong are all welcome. [CONTRIBUTING.md](CONTRIBUTING.md) has the short version, and [SECURITY.md](SECURITY.md) says what Pluck can see and how to report a problem privately.

## Licence

Copyright © 2026 Harkirat Mangat. **GPL-3.0-or-later**, see [LICENSE](LICENSE). Use it for anything, change it, share it. If you hand out a changed version, its source has to be open too.

Pluck reads with [PP-OCRv6 and PP-OCRv5](https://github.com/PaddlePaddle/PaddleOCR) by PaddlePaddle (Apache 2.0) on [ONNX Runtime](https://github.com/microsoft/onnxruntime) by Microsoft (MIT).
