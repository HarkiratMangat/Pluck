# How Pluck compares

Measured on 22 December 2026 on a MacBook Pro with an M1 Pro and 16 GB, macOS 27.0.1. One engine ran at a time.

## Speed

Fourteen pictures of ordinary screen text: English paragraphs, interface labels and code, light and dark. Models were already loaded.

| Engine | Typical | Slowest | Processor time | Peak memory | Errors per 100 characters |
|---|--:|--:|--:|--:|--:|
| **Pluck, Fastest** | 0.05 s | 0.23 s | 0.26 s | 135 MB | 0.4 |
| **Pluck, Accurate** | 0.12 s | 0.27 s | 0.62 s | 228 MB | 0.1 |
| OpenOCR mobile | 0.26 s | 0.39 s | 0.98 s | 358 MB | 6.4 |
| Tesseract, English | 0.29 s | 0.74 s | 0.34 s | 169 MB | 0.2 |
| docTR, small | 0.36 s | 0.50 s | 1.2 s | 910 MB | 1.6 |
| GLM-OCR | 0.95 s | 2.1 s | 0.83 s | 2.3 GB | 0.2 |
| Granite-Docling | 1.3 s | 5.2 s | 0.62 s | 1.1 GB | 48.9 |
| OpenOCR server | 1.3 s | 7.8 s | 5.2 s | 5.1 GB | 5.8 |
| PaddleOCR-VL | 1.4 s | 3.6 s | 0.74 s | 2.3 GB | 0.0 |
| docTR, PARSeq | 1.6 s | 2.8 s | 6.3 s | 1.3 GB | 1.6 |
| EasyOCR | 2.0 s | 4.2 s | 6.7 s | 4.8 GB | 2.6 |
| Florence-2 | 6.5 s | 10.1 s | 22.5 s | 1.2 GB | 20.9 |

Processor time adds up all cores, so it can be longer than the wait. It leaves out the graphics chip, which PaddleOCR-VL, GLM-OCR and Granite-Docling use. Memory is for a small test program around each engine, and most of the others run in Python, which takes some of it.

## Accuracy

Up to 245 pictures with known text. An error is a letter that is wrong, missing or extra. The slower engines were stopped after a time limit and read fewer pictures, so each cell shows **the engine's errors, then Pluck's on the same pictures**.

| Engine | English | Small text | Code | Symbols | European languages | Other scripts |
|---|--:|--:|--:|--:|--:|--:|
| **Pluck, Accurate** | **0.3** | **0.4** | **0.5** | **0.2** | **0.7** | **3.1** |
| **Pluck, Fastest** | 0.6 · 0.3 | 1.2 · 0.4 | 0.7 · 0.5 | 0.3 · 0.2 | 2.0 · 0.7 | 8.7 · 3.1 |
| Tesseract, English | 0.5 · 0.3 | 3.9 · 0.4 | 0.6 · 0.5 | 15.8 · 0.2 | - | - |
| Tesseract, all scripts | 0.6 · 0.2 | 2.1 · 0.4 | 1.5 · 0.7 | 9.0 · 0.2 | 1.8 · 0.4 | 20.8 · 2.7 |
| OpenOCR mobile | 4.0 · 0.3 | 9.7 · 0.4 | 5.5 · 0.5 | 43.4 · 0.2 | 17.5 · 0.7 | - |
| OpenOCR server | 2.4 · 0.2 | 2.2 · 0.4 | - | 21.2 · 0.4 | 14.9 · 0.4 | - |
| docTR, small | 2.0 · 0.2 | 6.0 · 0.4 | 2.9 · 0.7 | 14.4 · 0.2 | 8.3 · 0.4 | - |
| docTR, PARSeq | 1.6 · 0.2 | 4.0 · 0.4 | - | 24.2 · 0.4 | 10.7 · 0.3 | - |
| EasyOCR | 4.8 · 0.3 | 14.1 · 0.4 | - | - | 1.3 · 0.4 | - |
| PaddleOCR-VL | 0.1 · 0.2 | 0.7 · 0.4 | - | 6.7 · 0.4 | 0.6 · 0.4 | 0.7 · 1.7 |
| GLM-OCR | 1.0 · 0.2 | 3.5 · 0.4 | - | 26.1 · 0.4 | 0.9 · 0.4 | 20.5 · 2.0 |
| Granite-Docling | 30.4 · 0.3 | 21.8 · 0.4 | - | - | 73.2 · 0.4 | 93.2 · 1.0 |
| Florence-2 | 4.0 · 0.4 | 6.5 · 0.4 | - | - | - | - |

A dash means it wasn't tried, or that the model isn't made for it. European languages are French, German, Spanish, Polish, Czech, Turkish, Vietnamese and Romanian. Other scripts are Chinese, Japanese, Korean, Russian, Ukrainian, Bulgarian, Greek, Arabic, Persian, Hindi and Thai. Hebrew and Punjabi were in the test too. Pluck couldn't read either until 1.7.0, so they are left out here.

## Handwriting, scans and photos

Measured on 27 December 2026 with 225 pictures from public collections. Pluck is made for screens, and these are not that: they come up when it reads a photo or a scan.

| Engine | Handwriting | Scanned forms | Photos of receipts | Signs and streets | Typical time |
|---|--:|--:|--:|--:|--:|
| **Pluck, Accurate** | 18 | 89 | 93 | 61 | 0.3 s |
| **Pluck, Fastest** | 24 | 82 | 88 | 47 | 0.1 s |
| **Pluck, Accurate, together with macOS** | 11 | 91 | 93 | 64 | see below |
| GLM-OCR | **2** | 89 | **97** | **85** | 3.6 s |
| PaddleOCR-VL | 2 | 82 | 94 | 69 | 6.1 s |
| Apple's Vision, in macOS | 13 | 78 | 89 | 58 | 0.1 s |
| Apple's Live Text, in macOS | 11 | 91 | 90 | 57 | 0.2 s |
| docTR, PARSeq | 28 | **90** | 94 | 42 | 1.1 s |
| docTR, small | 38 | 88 | 92 | 27 | 0.3 s |
| Florence-2 base | 26 | 65 | 87 | 69 | 6.6 s |
| OpenOCR, large | 36 | 75 | 88 | 54 | 0.5 s |
| OpenOCR mobile | 39 | 52 | 86 | 52 | 0.2 s |
| Tesseract, English | 52 | 59 | 41 | 3 | 0.3 s |
| EasyOCR | 60 | 52 | 64 | 35 | 3.9 s |

Handwriting counts wrong letters in 100, so less is better. The other three count how many of 100 words were found, so more is better. Granite-Docling: 16, 50, 16 and 29, in 1.6 s. EasyOCR ran out of time after 137 pictures.

**The large models read handwriting and photos far better than anything small.** These collections have been public for years, and the large models have probably learned from some of them, so their lead may look bigger than it is.

### Together with macOS

Pluck's own model is the better reader for a screen, and macOS's for handwriting. So Pluck asks macOS too, and takes its word only for lines that its own model was unsure of or missed.

| | Pluck's model alone | Together |
|---|--:|--:|
| Handwriting, wrong letters in 100 | 18 | **11** |
| Scanned forms, words missed in 100 | 11.1 | **8.5** |
| Signs and streets, words missed in 100 | 39 | **36** |
| Receipts, words missed in 100 | **6.7** | 7.0 |
| Arabic and Persian, wrong characters in 100 | 9.5 | **7.2** |
| English on screens, wrong characters in 100 | 0.2 | 0.2 |
| Code, symbols and the other languages | | the same |

- None of the 245 pictures of screen text got worse, and none of the English, code or European ones made Pluck ask while capturing. An ordinary capture is as fast as before.
- Where macOS is asked, a capture takes 0.2 to 0.3 s longer. Capture from File always asks, at the same time as it reads, and takes 0.2 to 0.3 s longer too.
- macOS prepares its Vision reader for each app anew, which took one to two minutes here. Until that is done, Pluck uses Live Text, which is the same reader without the places of the lines. It was ready in half a second.
- The limits were chosen on half of these pictures and checked on the other half, with a first version of the rules.

### With the extra reader

PaddleOCR-VL can be added under Settings, Text. It reads only handwriting (text that Pluck is unsure of, with several words to a line), Persian, and scripts Pluck's own model doesn't know. All 470 pictures went through the finished app, opened with Capture from File:

| | Together with macOS | With the extra reader too | It was asked for |
|---|--:|--:|--:|
| Handwriting, wrong letters in 100 | 11 | **3.3** | 47 of 75 |
| Hebrew and Punjabi, wrong characters in 100 | couldn't until 1.7.0 | **7** | 11 of 14 |
| Arabic and Persian, wrong characters in 100 | 7.2 | **2.0** | 5 of 14 |
| Signs and streets, words missed in 100 | 36 | 35 | 3 of 60 |
| English, code, symbols and European languages on screens | | the same | 0 of 155 |

- As a capture it's 4.4 for handwriting.
- It took 2 s for a typical handwritten picture and up to 9 s for a full page, on an M1 Pro that was busy with other things.
- On street signs it makes things up, about twice as many words as Pluck does. That is why it isn't asked there, and why it can't be chosen for everything.

## What to make of it

- **PaddleOCR-VL reads other scripts better than Pluck**, Arabic and Persian above all, and English by a hair. Pluck is ahead on small text, symbols and European languages. PaddleOCR-VL also takes about twelve times as long, ten times the memory, and a 1.8 GB download.
- **Tesseract is close on clean English.** It falls behind on small text and symbols, and it has to be told the language.
- **Pluck's weak spots** are Arabic and Persian, at 7 to 10 errors in 100 characters with its own model. For Arabic it now asks macOS, which reads it almost without a mistake.
- **The Fastest model** more than halves the wait. It can't read Japanese.

## Why you should doubt this a little

- We made the test, and picked Pluck's model by it. Symbols such as ⌘ and ⌥ were taught to Pluck afterwards, so its symbol score is flattering.
- The first two tables are about clean text drawn by macOS and web pages in Chrome.
- Other engines ran with their usual settings. Someone who knows one well could do better with it.
- docTR and the OpenOCR models aren't made for all eight European languages, which explains part of their numbers there.
- A few pictures per language is enough to see a big gap and not a small one.

## Versions

Handwriting: IAM lines. Scans: FUNSD. Receipts: CORD. Signs and streets: Total-Text and ICDAR 2015.

PP-OCRv6 small in Pluck 1.0.0 · Tesseract 5.5.6, `best` for English and `fast` for all scripts · docTR models through OnnxTR 0.10.0 · OpenOCR 0.2.0 · EasyOCR 1.7.2 · Florence-2 base through Transformers 5.27.1 · PaddleOCR-VL 1.8, GLM-OCR and Granite-Docling 258M through llama.cpp build 13368.
