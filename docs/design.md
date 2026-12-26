# Design

How Pluck looks, moves, sounds and speaks. Read it before changing anything people can see or hear, and change it in the same commit when the design changes. The numbers are the ones in the code; where they differ, one of the two is a mistake.

| | |
|---|---|
| ![Clean Up in Settings, in light mode](images/clean-up.png) | ![General in Settings, in dark mode, with the pointer on another row](images/settings-dark.png) |

## The idea

**A paste-up desk.** Before computers, pages were put together by hand: strips of type on a sheet, held between printer's crop marks, ruled in a pale blue that cameras could not see. Pluck does the same with a screen. It marks an area, lifts out the text and gets out of the way.

Everything follows from five rules:

1. **Out of the way first.** Pluck is on screen only while it is needed. Nothing waits for an animation, and nothing takes the keyboard without being asked.
2. **One signature.** The crop marks are the only ornament. Each surface has one thing between crop marks: the thing that matters there.
3. **A Mac app.** Standard switches, menus, buttons and keys, in the accent colour people chose. Pluck adds its own drawing only where macOS has nothing that fits.
4. **Colour means something.** A colour says which part of Pluck this is, or that something went wrong. It never decorates.
5. **Light on its feet.** An effect that costs time, memory or processor use while Pluck rests is not worth having, however good it looks.

## Crop marks

At each corner of an area stand two short lines, one level and one upright. They **point outwards**, they **stop short of the corner**, and they **never touch each other**. The area inside is clean.

```
   ╵          ╵
╴                ╶
     the area
╴                ╶
   ╷          ╷
```

Square ends, straight lines. **A mark is a row of squares**, and a square is as wide as the mark is thick. The corner itself stays empty, so does the square after it, and then the mark begins:

```
            ■
            ■
            ■
            □   empty
■  ■  ■  □  □   corner
```

A mark is **three squares long**. Where the marks themselves lead, in the pointer and the logo, it is four. There are **three thicknesses**, ¼ point apart, which makes three sizes and nothing in between.

| Size | Squares | One square | Length | For |
|---|---|---|---|---|
| Small | 3 | 1.25 | 3.75 | inside an icon: the menu bar, Capture Text in the menu |
| Medium | 3 | 1.5 | 4.5 | round something in the interface: the notification's icon, the open tab, a preview, the selection |
| Large | 4 | 1.75 | 7 | alone: the pointer, the line in the welcome picture, and the app icon, where it is drawn 16 times larger |

- **Choose a size, never a number.** A new place that fits none of the three is a reason to think again, not to add a fourth.
- For drawing: measured from the point where the two marks would cross, a mark begins after 1½ squares.
- Marks round a shape, such as a tab or a selection, cross exactly at its corners. Marks round a symbol leave it about one square of room, a little less in the menu bar, to the nearest ¼ point, so that they fall on whole pixels.
- macOS gives a menu bar icon 22 points of height. Small marks round a box of 10.75 fill exactly that, so the symbol between them is 9. Two squares would leave room for a larger symbol, but look like dashes.
- The pointer turns into the selection by going from Large to Medium.
- One exception: in the app icon at 32 pixels and below the marks are thicker and shorter, to be seen at all.

Colours: the ink of what they hold, at 65% round the open tab. White round a selection. `#0A86C8` for the pointer. One colour, chosen by macOS, in the menu bar at rest.

*Settled for the new look, which is being built on this branch. Until it is in, `Ink.cropMarks` still has the older numbers: 1.5 thick, with gaps from 1 to 5 and lengths from 3.25 to 16.*

- **Do** put them round one thing per surface.
- **Don't** let two lines meet in a corner. That is a viewfinder or a scanner, not a crop mark.
- **Don't** round them, fill them, or use them round a button, a heading or a group.
- **Don't** put them round the name. They would compete with the thing that matters.

## Icons

Apple's symbols, in line style, and a few of Pluck's own where Apple has none. **Every icon is drawn once.** A place chooses a size, never a shape or a weight:

| Size | Ink | Lines | Bars, as in text and plus | For |
|---|---|---|---|---|
| Small | about 9 | 1.25 | 1.5 | between small crop marks: the menu bar, Capture Text in the menu |
| Regular | about 14.5 | 1.5 | 2 | the menu, the sidebar, the notification |

**An icon's lines are as thick as the crop marks of its size.** So lines don't shrink as fast as the icon does: an exact copy at 9 points would have lines under 1 point, too faint beside the marks. Should a larger size ever be needed, it goes on the same way: 5.5 points larger, ¼ point thicker.

A new icon:

1. Draw it in outline at Regular. The same parts in the same proportions make Small. Nothing is left out or added.
2. One of Apple's: take whichever of its weights comes closest to the lines of that size, measured on the drawing. The name of a weight says little; a link needs heavy where a tick needs medium.
3. Place it by its **ink**, what is really drawn, not by the box macOS gives it. The boxes have uneven room, up to 0.8 points. A triangle stands 0.3 to 0.5 points high.
4. Put straight lines on **whole pixels** of a Retina display where you can. Fine parts inside, such as the rules of a table, may be 1 point.
5. Look at both sizes side by side, at the same height. They should look like one drawing.

The small ones on controls, such as the arrows of a list or the cross of a search field, are 8 to 14 points in a box of 12 to 16.

*Settled for the new look, like the crop marks.*

## App icon

A slip of white glass with four dark lines of text on it, lifted out from between its crop marks. About 30% of what is below shows through. Drawn by `scripts/icon.swift` the way macOS draws its own icons: a plain ground lit from above, layers of glass on it, light along their edges, soft shadows in their own colour, and the outline of Apple's icons (corner 212 of 824). At 32 pixels and below the marks are thicker, the slip is larger, and there are three lines, or two at 16.

| Colour | For |
|---|---|
| Paper | Pluck |
| Night | the test build, Pluck Nightly, so that nobody takes one for the other |

## Colour

All in `Ink` (`Sources/Pluck/App/Ink.swift`). No colour of Pluck's own is written anywhere else, apart from the paper of the welcome picture and the icon.

| Token | Light | Dark | For |
|---|---|---|---|
| `pencil` | `#8CD9F5` | the same | the frame round the area being captured, and the ruling of the welcome picture. Never on a control |
| `cyan` | `#0085BF` | `#5CCCF7` | capturing, General |
| `magenta` | `#CC216E` | `#FF7AB2` | what stays out of history, copying again, Shortcuts |
| `yellow` | `#C27D00` | `#FFCC47` | pictures, Text |
| `green` | `#1C8A42` | `#70DB8C` | a finished update, Clean Up |
| `violet` | `#6B4FD1` | `#BAA3FF` | History in Settings |
| `red` | `#CC3B2B` | `#FF8C80` | something went wrong |
| `grey` | `#66666E` | `#B8B8BF` | the app itself, and nothing found |
| `link` | `#00598C` | `#7ADBFF` | Open and Write in the notification |
| `quit` | `#AD211A` | `#FF9E96` | the words on the Quit pill |
| `heading` | `#333338` | `#CCCCD1` | headings of a group in Settings |
| `detail` | text colour at 72% | the same | small words that explain, on glass, where macOS's own grey is too faint |

- They are printing inks: deeper on light ground, brighter on dark. A new one needs both, made with `Ink.tone`.
- Inks colour icons and marks. Words stay in the system's text colours, except `link`, `quit`, `heading` and `detail`.
- Switches, sliders, default buttons and chosen menu rows keep the system's accent colour.
- Colour is never the only sign. There is always a word or a shape as well.

## Type

The system font, at these sizes. Weight and colour do more than size.

| Role | Size, weight | Where |
|---|---|---|
| Name | 25 bold **serif**; 27 on About | "Pluck" in Settings |
| Specimen | 30 medium **serif** | the line in the welcome picture |
| Title | 19–20 semibold | the open pane, the welcome window |
| Main action | 15 semibold | Capture Text in the menu |
| Row | 13; semibold when chosen | rows in Settings, titles in the notification |
| Heading of a group | 12 semibold, `heading` | Settings |
| Pill | 12 medium | Quit |
| Description | 11, `detail` | under a row, in the notification, the version |
| Captured text | 14, or 13 fixed-width for code | History |

**The serif is Pluck's voice**, and it is only for the name and the welcome line. Rows, titles and buttons are never set in it.

## Space, corners and lines

| | |
|---|---|
| Corners | paper slip 1.5 · example box 6 · hover in the menu by macOS · box in Settings 10 · notification 16 · pill fully round · windows by macOS |
| Lines between rows | 1 pt, black or white at 10% |
| Edge of a box | 0.5 pt, black or white at 12% |
| Row in a box | 12 at the sides, 8 above and below, at least 36 high |
| Between groups | 18; heading to box 7 |
| Pane | 20 at the sides, 8 above, 22 below |
| Sidebar | 184 wide; rows 32 high, 3 apart, icons in a column of 20 |

Things that are cut from paper have nearly square corners. Things that macOS would draw have macOS's round ones.

## Glass

Settings and the notification lie on the same sheet, `Glass`. macOS blurs what is behind it, so that colours come through and shapes do not, and a tint goes on top.

| | Dark | Light |
|---|---|---|
| Blur | macOS's `popover` material, behind the window | the same |
| Tint | `#1F1F21` at 66% | white at 36% |
| Ink that soaks in | none | the ink of the pane or icon, 18% at the corner or side, gone after 330 pt or 170 pt |
| Settings side of the divider | black at 18% | white at 32% |
| Boxes | white at 5% | white at 50% |

- Dark gets the deeper tint. In light mode a deep tint is plain white, and nothing would show through.
- With Reduce Transparency the sheet is the solid window colour.
- Words have to be readable with a white page behind the window in dark mode, and a black one in light mode. Check both.
- Menus, History and the welcome window use macOS's own materials.

## The parts

### Menu bar icon
A letter between crop marks, one colour, drawn by `Ink.menuIcon`. After a copy the marks close on the letter, let go of a tick, and a second later everything is as it was.

### Menu
One big row for the everyday action. Below it the other captures, then the app itself, then the version and the way out.

- Capture rows have line icons in ink: cyan, magenta, yellow. The app's own rows are grey. Icons are 13.5 medium; the big one is 18.
- It opens with **nothing chosen**. Up to macOS 15 the icon of the chosen row turns white, or its colour would be lost on the blue.
- A row that can't work right now stays, and says what is missing.

### Selection
The screen dims to 28%, the pointer becomes a cross, and the frame is `pencil` with crop marks outside it. A small label by the pointer says what a held key will do. The moment the button is up the frame is gone, and the app below has the mouse and keyboard back.

What is read is what was meant, not what the frame happens to cut (`Sources/PluckCore/Reading/Edges.swift`):

| The edge runs through | What happens |
|---|---|
| The first or last letter of a word that is inside | the whole letter is read, however little of it shows |
| A letter in the middle of a word | read whole when a third of it shows, else left out |
| The next word along | left out, unless most of its first letter shows |
| A mark between words, such as / . - ( " | left out. One that is wholly inside stays |
| The tops or tails of a line | the line is read whole. A line that barely shows is left out |
| Anything else: a frame, a photograph, a pattern | cut where the edge is |

Nothing beyond the edge is read otherwise, and a selection that cuts nothing is read exactly as it is.

### Notification
`ResultCard`. Top centre, under the menu bar or notch, on the display the text came from. 32 pt icon between crop marks, a title, and a description of at most three lines.

| What happened | Icon ink | It says |
|---|---|---|
| Text, a table or a QR code copied | cyan | "Text copied", and how much |
| A link or an email address | cyan | "Link copied" and the name of its site, with Open or Write beside it |
| Text from a picture | yellow | "Image text copied", and how much |
| Kept out of history | magenta | "Copied, not saved" |
| Nothing found | grey | "No text found", and what to try |
| A problem | red | what went wrong, and what to do |

- It **never shows the text**. Someone else may be looking.
- It never takes the keyboard. It waits while the pointer is on it, and a click opens the capture in History.
- Successes can be turned off. Problems can't, and they never leave early.
- How long it stays is one of four moments: Quick, Normal, Relaxed, Long. Never a number.

### Settings
A sidebar and a pane, with a line between them. The window opens at 760 by 640, on the pane, at the size and in the place it was left.

**The top of the sidebar.** The window's three buttons have the first line to themselves. The name stands below them.

**A sidebar row** is a slip of paper, cut to size.

| State | Looks like |
|---|---|
| At rest | icon in its ink, the name |
| Pointer on it | the slip, in its ink at 12% |
| Pressed | the same at 20% |
| Chosen | the slip in white, 8% in dark and 62% in light, between crop marks, and the name semibold |

The arrow keys go up and down, and ⌘1 to ⌘6 go straight to a pane.

**A box** (`Card`) holds rows with a line between each two. It can have a heading, a description under the heading, and a footer. Pluck draws these itself, because macOS draws its grouped forms in greys that get lost on glass and that nothing can change.

**A row** has words on the left and one thing on the right. The words may take a second line. The thing on the right never gives way.

| For | Use |
|---|---|
| on or off | `Toggle` |
| one of many | `Choice` |
| one of two or three, worth seeing at once | a segmented `Picker` |
| a few moments between two ends | a slider with a word under each stop |
| something that opens or does something | `LabeledContent` with a button, "…" when more is asked |
| anything else | `LabeledContent` |

**Sizes.** Never smaller than 700 by 512, and at that size **nothing may wrap** in English. The rows stop growing at 700, so that a switch never stands far from its words; a wider window gets empty space on both sides. Rows that scroll fade out over 8 pt below the title. Scroll bars are thin, unless macOS was told to always show them.

**Show, don't explain.** An option that changes text has an example beside it, On screen and Copied. Both boxes are as tall as the longer text. They are always `Example`: 6 round, half of the text background, with the same edge as a box.

### Quit pill
Red at 15%, 30% under the pointer, 40% pressed, 22 high. At the end of the menu and at the foot of the sidebar, always with ⌘Q and with the version beside it. Pluck draws no other red button.

### History
A macOS split window with a list, a search field and the text. The toolbar never changes shape: what can't be used is dimmed, not removed.

### Welcome
A paper sheet, white in both looks, ruled in `pencil`, with a line of type between crop marks to try Pluck on. Below it one title, one or two sentences, and one button.

## Motion

Under a quarter of a second. It shows where something came from or that something changed.

| What | How long |
|---|---|
| The screen dims | 0.24 s |
| and lifts | 0.2 s, starting fast |
| The last area, shown again | 0.35 s |
| The notification comes | 0.18 s, 10 pt down, curve 0.23, 1, 0.32, 1 |
| and goes | 0.14 s |
| "Reading" turns into the answer | old words out 0.06 s, the card resizes 0.24 s, new words in 0.14 s |
| The tick in the menu bar | 1.05 s, the one exception |

- Nothing moves while an area is being drawn, except the frame itself.
- Panes in Settings change at once.
- With Reduce Motion the notification only fades.
- Nothing runs while Pluck rests.

## Sound

Drop by default: a quick blip that rises. There are eight sounds of Pluck's own, worked out when they are needed, and five of the Mac's. All are about equally loud and at most 0.7 s long. Choosing one plays it. A new one is made in `Chime.swift`, never added as a file.

## Words

- **Case.** Sentence case for sentences, settings and notifications. Title Case for menus and buttons, as macOS does.
- **Say what happened, then what to do.** "No text found. Try a slightly larger area." No apologies, no exclamation marks.
- **Name things by what people see**, not by how they work: "Keep line breaks", not "Preserve newline characters".
- **A setting says what it does when it is on.** Its description adds what the name can't: an exception, or why. One line.
- **Short, everyday words.** No jargon, no "please", no "simply".
- "…" on a button means that Pluck will ask something first.
- Pluck is "Pluck", never "the app", "we" or "I".

## For everyone

- Every control has a name for VoiceOver. Crop marks and other drawing are hidden from it. Headings are marked as headings, and the chosen row as chosen.
- Everything works with the keyboard alone.
- Small text needs a contrast of 4.5 to 1 against what may lie behind it.
- Reduce Transparency, Reduce Motion and Increase Contrast are followed. Increase Contrast makes the lines in Settings three times as strong.

## Tried and turned down

So that nobody has to try them again without a reason.

| Idea | Why not |
|---|---|
| Corner brackets whose lines meet, square or rounded | Any app could have them. They are not crop marks |
| Crop marks round the name | Two frames in one sidebar compete |
| The name beside the window buttons | Too small, and too close to them |
| A sidebar as a floating panel | The look of macOS 26. Since macOS 27 a sidebar reaches the edge of the window |
| The deep tint in light mode | Plain white, and nothing shows through |
| The captured text in the notification | Others may be looking |
| Menu rows with filled, coloured icons | Too loud for something that opens many times a day |
| Seconds for how long the notification stays | A moment is easier to choose than a number |
| Drops of water with an echo, as the sound | About fifteen were tried. None was better than Drop |

## Before it ships

1. Does it follow the five rules? Has the surface still only one thing between crop marks?
2. Are its colours in `Ink`, with a light and a dark one? Are its sizes in the tables above?
3. Look at the **real thing**, not a drawing: light and dark, over a busy desktop, with the pointer on it, pressed, chosen and disabled.
4. Settings: at 700 by 512, very wide, and scrolled.
5. macOS 14 and the newest one. They draw differently.
6. Reduce Transparency, Reduce Motion, the keyboard alone.
7. What does it cost in time, memory and processor use, before and after?
8. Is this page still right?

| What | Where |
|---|---|
| Colours, crop marks, menu bar icon | `Sources/Pluck/App/Ink.swift` |
| Glass | `Sources/Pluck/App/Glass.swift` |
| Menu rows, Quit in the menu | `Sources/Pluck/App/MenuParts.swift`, `AppDelegate.swift` |
| The tick | `Sources/Pluck/App/MenuMark.swift` |
| Settings window, sidebar, Quit pill | `Sources/Pluck/Settings/SettingsWindow.swift` |
| Boxes and rows | `Sources/Pluck/Settings/Cards.swift` |
| Panes | `Sources/Pluck/Settings/SettingsPanes.swift` |
| Selection | `Sources/Pluck/Capture/Overlay.swift` |
| Notification | `Sources/Pluck/Capture/ResultCard.swift` |
| Sounds | `Sources/Pluck/Capture/Chime.swift` |
| App icon | `scripts/icon.swift` |
