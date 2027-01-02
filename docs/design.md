# Design

How Pluck looks, moves, sounds and speaks. Read it before changing anything people can see or hear, and change it in the same commit when the design changes. A decision about the design is settled only once it is written here, with its numbers and the reason. Where this page and the code differ, one of the two is a mistake.

| | |
|---|---|
| ![Clean Up in Settings, in light mode](images/clean-up.png) | ![General in Settings, in dark mode](images/settings-dark.png) |

## Where it stands

All of it is built, and was used on macOS 14 and 27. Not tried yet: Apple's Writing Tools, a swipe on a trackpad, a second display, macOS 15, and VoiceOver.

On 2026-12-29 the app was compared with this page, and what differed was settled, one by one. `scripts/check-design.py` keeps the colours and text sizes from drifting apart again.

## The idea

**A paste-up desk.** Before computers, pages were put together by hand: strips of type on a sheet, held between printer's crop marks, ruled in a pale blue that cameras could not see. Pluck does the same with a screen. It marks an area, lifts out the text and gets out of the way.

Everything follows from six rules:

1. **Out of the way first.** Pluck is on screen only while it is needed. Nothing waits for an animation, and nothing takes the keyboard without being asked.
2. **One signature.** The crop marks are the only ornament. Each surface has one thing between crop marks: the thing that matters there.
3. **A Mac app.** Standard switches, menus, buttons and keys, in the accent colour people chose. Pluck adds its own drawing only where macOS has nothing that fits.
4. **Colour means something.** A colour says which part of Pluck this is, or that something went wrong. It never decorates.
5. **Found without being told.** Everything Pluck can do has a place where someone who just installed it would come across it. A held key, a swipe or a right-click may be a faster way there, never the only one.
6. **Light on its feet.** An effect that costs time, memory or processor use while Pluck rests is not worth having, however good it looks.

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
| Large | 4 | 1.75 | 7 | alone: the pointer, the line in the welcome picture, and the app icon, where it is drawn 16 times larger. Also round the menu bar icon on the welcome's last page: "it acts more like the logos cropmark" (2026-12-29) |

- **Choose a size, never a number.** A new place that fits none of the three is a reason to think again, not to add a fourth.
- For drawing: measured from the point where the two marks would cross, a mark begins after 1½ squares.
- Marks round a shape, such as a tab or a selection, cross exactly at its corners. Marks round a symbol leave it about one square of room, a little less in the menu bar, to the nearest ¼ point, so that they fall on whole pixels.
- macOS gives a menu bar icon 22 points of height. Small marks round a box of 10.75 fill exactly that, so the symbol between them is 9. Two squares would leave room for a larger symbol, but look like dashes.
- The pointer turns into the selection by going from Large to Medium.
- One exception: in the app icon at 32 pixels and below the marks are thicker and shorter, to be seen at all.

Colours: the ink of what they hold, at 65% round the open tab. White round a selection. `#0A86C8` for the pointer. One colour, chosen by macOS, in the menu bar at rest.

In the code there is one way to draw them, and it takes a size: small, medium or large. It takes no gap, length or thickness, so nothing can drift.

- **Do** put them round one thing per surface.
- **Don't** let two lines meet in a corner. That is a viewfinder or a scanner, not a crop mark.
- **Don't** round them, fill them, or use them round a button, a heading or a group.
- **Don't** put them round the name. They would compete with the thing that matters.

## Icons

Apple's symbols, in line style, and a few of Pluck's own where Apple has none. **Every icon is one drawing in two versions.** A place chooses a version, never a shape or a weight:

| Version | Ink | Lines | Bars, as in text and plus | For |
|---|---|---|---|---|
| **Regular** | about 14.5 | 1.5 | 2 | nearly everywhere: the menu, Settings, the notification, History |
| **Condensed** | about 9 | 1.25 | 1.5 | where there is little room: the menu bar, and Capture Text in the menu |

Every icon has both, whether condensed is used yet or not. **An icon's lines are as thick as the crop marks beside it**, so they don't shrink as fast as the icon does: an exact copy at 9 points would have lines under 1 point.

**Icons that stand together look equally large.** The same height isn't enough: a bolt as high as a bug is a sliver beside it. What counts is the area inside a line stretched tight around the icon.

| | Regular | Condensed |
|---|---|---|
| Area inside the tight line, within 5% | 165 square points, as for the gear, or a ring of 14.5 | 64, as for a ring of 9 |
| Longest side, at most | 17.5 | 11 |

- An icon that reaches the longest side first stops there and stays a little smaller: a bolt, or `</>`.
- Its lines stay as thick as the table above says, however much the shape is scaled. An icon of Apple's with fine parts, such as `ladybug`, takes the heaviest weight in which they stay open.
- The middle of its ink lies in the middle of its box, 20 for regular.
- Measure it on the drawing, for the whole set, whenever one icon in it is new or changes.

Turned down 2026-12-30: fitting each icon into the same box, 18 by 16. The areas came out between 56 and 127, so one icon looked twice as large as another.

**Condensed is the same icon.** It only leaves out what nobody would see at its size:

| Icon | Condensed |
|---|---|
| Last area | two dashes, not three |
| Not saved | a shorter tail beyond the badge |
| Picture | a little squarer, 10 by 9 instead of 16 by 13. Both mountains stay |
| Table | four cells, not six. Regular has two across and three down, as in Apple's `tablecells`, with a header. In both the cells are equally large |
| Clean Up | nothing: a hollow handle, a solid tip and three stars, drawn anew with a wider handle |
| Shortcuts, Something went wrong | drawn anew, since Apple's heavy weights fill up or get squat |
| Sidebar | no lines in the sidebar |
| Copy | no folded corners |
| Delete | no lines inside |
| all others | the same parts |

**Round arrows share one tip:** Last area, History, Not saved, Updates. It is a triangle with soft corners that lies along the ring, as in Apple's `arrow.triangle.2.circlepath`: 4.25 wide and 3 long in regular, 3.5 and 2.5 in condensed. It always points straight along an axis, never at a slant, or it looks like a hat. History and Time on screen have the same clock hands. **A tick has the same angles in both versions**, 57.3° for the long arm and 50.8° for the short one: those of Apple's heavier tick, which feel the most natural.

A new icon:

1. Draw it in outline as Regular. Then make Condensed from it: the same parts and proportions, without what is lost at 9 points.
2. One of Apple's: draw it at 100 points and make it smaller. macOS stretches a small symbol to whole points, by up to an eighth of its size. Take whichever of its weights comes closest to the lines of that version, measured on the drawing. The name of a weight says little; a link needs heavy where a tick needs medium.
3. Place it by its **ink**, what is really drawn, not by the box macOS gives it. The boxes have uneven room, up to 0.8 points. A triangle stands 0.3 to 0.5 points high.
4. Put straight lines on **whole pixels** of a Retina display where you can. Fine parts inside, such as the rules of a table, may be 1 point.
5. Give it the size of the others: the area and the longest side above. Look at the whole set side by side, and then at its real size.
6. Where a line is broken, such as between a tip and its tail, leave about **a line and a half**, as between a crop mark and its corner. Never less than about one line, or the parts look joined.

The small ones on controls, such as the arrows of a list or the cross of a search field, are 8 to 14 points in a box of 12 to 16.

### Which icon means what

One meaning, one icon, in every place it appears. Names are Apple's symbols, unless they are Pluck's own.

| Meaning | Icon | Where |
|---|---|---|
| Text | three lines, the last one short *(own)* | Capture Text, "Text copied", "Text pasted", Text in Settings |
| The last area | a round arrow whose way back is broken up into three dashes *(own)* | Capture Last Area, "Last area copied" |
| Not saved | the History clock with an x on a badge *(own)* | Capture Without Saving, "Copied, not saved" |
| A picture | a framed landscape *(own, after `photo`)* | Capture from File, "Image text copied", "PDF text copied" |
| Added to the clipboard | a plus *(own)* | "Added to clipboard" |
| Formula | `x.squareroot` | Capture Formula, "Formula copied" |
| Table, QR code | *(own, after `tablecells` and `qrcode`)* | what was found |
| Link, email address | `link`, `at` | what was found |
| History | a clock that runs backwards *(own, after `clock.arrow.circlepath`)* | History in the menu and in Settings |
| Nothing found | `magnifyingglass` | the notification |
| A problem | `exclamationmark.triangle` | the notification |
| An update | two round arrows *(own, after `arrow.triangle.2.circlepath`)*; once done, `checkmark` | Check for Updates, Updates in Settings, the notification |
| Settings, General | `gearshape` | the menu, the sidebar |
| Clean Up, Shortcuts, About | `wand.and.stars`, `command`, `info.circle` | the sidebar, the menu |
| Terminal | a window with the sign that waits for words *(own, after `apple.terminal`)* | the sidebar |
| Capture | the corners of a selection round two lines of text *(own)* | the sidebar of the guide. Crop marks reach further out than the icons beside it |
| Tidy, in History | the Clean Up wand | History |
| Remove | `minus.circle` | a shortcut, a rule, an app, a phrase. Until 2026-12-29 a shortcut had a cross. The cross is only for emptying a search field |
| Pinned | `pin`, `pin.fill` | History |
| Collapse the sidebar | a window with its sidebar *(own, after `sidebar.squares.left`)* | Settings |
| Opens a list, a menu or more rows | `chevron.down`, everywhere. It turns over while its rows are open | Settings, History |
| Allowed, missing | `checkmark.shield`, `xmark.shield`, the shield pale and the sign strong | About |

#### Kinds of change

Settled 2026-12-30, their look on 2026-12-31. In the Updates tab a kind is said once in a version, and its lines stand beside it. In `CHANGELOG.md` and in the notes on GitHub every line begins with the name and a colon: "Fixed: Button hints no longer cover open menus." A line that begins with "Security fix:" closes a hole: it looks like Security, and going back from that version warns. A line without a kind has nothing at its left.

**Within a version the kinds stand in the order of this table** (2026-12-30, his: "i dont like them scattered"), and lines of one kind as they were written. A line without a kind comes last. `CHANGELOG.md` is written in that order, and Pluck puts what comes from GitHub in it too.

| Kind | Icon | Ink, light and dark | For |
|---|---|---|---|
| New | sparkles: a large one on the left, two small ones on the right *(own)* | `cyan` | something Pluck couldn't do |
| Improved | two chevrons *(own, after `chevron.up.2`, which macOS 14 lacks)* | orange, `#F27A1F` and `#FFA057` | works or looks better |
| Optimized | `bolt` *(own)* | `yellow` | faster, smaller, lighter |
| Security | a shield with a keyhole *(own)* | `violet` | what keeps text and the Mac safe |
| Fixed | `ladybug` | `green` | something that went wrong |
| Upkeep | `</>` *(own)* | `grey` | tests and tidying nobody notices |

- **The label** is the icon, condensed, in the kind's ink, and 6 beside it the name in 11 semibold in the ink's word colour, so every name has a contrast of 4.5 to 1. No box round it. It has a column of 76, the lines start 14 after it, and it stands on the baseline of the first of them. The words of a line are 13, and what is bold in them is larger than the label, so the news leads and the label only sorts. VoiceOver reads the kind before each line.
- Turned down 2026-12-31: the label as a tag like a hint and as a pill, which both stood out more than the news; the name only as a hint on the icon, as it was in 1.6.0, which nobody finds without being told. "Housekeeping" was too long for its column ("i think lets use upkeep"), and "Chores" was the other choice. Pluck still reads the old word, for notes written before.
- All six have the one size under Icons. The keyhole is a circle of 1.7 radius with a foot that ends 5.8 below the top of the circle, 2.2 wide at its end.
- On light ground the orange has a contrast of 2.8 to 1 on white, a little under the other inks. A deeper one, 3.6 to 1, looks like the yellow of the bolt beside it. The dark orange in both modes was turned down 2026-12-30: 2 to 1, too pale.
- Turned down for New: a rocket, which says speed and stands beside the bolt; confetti, too busy when small; a gift, which nobody understood; a plus, which means "Added to clipboard". For Improved: sparkles, which say new. For Security: a lock, which says "locked" or "needs a password", and a plain shield, which stands for permissions on About.

In the menu only Capture Text stands between crop marks. It is the everyday action, and marks round the others would take that from it.

## App icon

A slip of white glass with four dark lines of text on it, lifted out from between its crop marks. It leaves a blue square where it lay, stands an eighth of that square to the right of it and three sixteenths above, and leans 10° to the right. About 30% of what is below shows through. The first three lines are equally long, the last one is short. Drawn by `scripts/icon.swift` the way macOS draws its own icons: a plain ground lit from above, layers of glass on it, light along their edges, soft shadows in their own colour, and the outline of Apple's icons (corner 212 of 824). At 32 pixels and below the marks are thicker, the slip is larger, and there are three lines, or two at 16.

| Colour | For |
|---|---|
| Paper | Pluck |
| Night | the test build, Pluck Nightly, so that nobody takes one for the other |

The name beside it is always "Pluck" in the serif.

## Colour

All in `Ink` (`Sources/Pluck/App/Ink.swift`). No colour of Pluck's own is written anywhere else, apart from the tints under Glass, the sky under Who makes it, and what is part of a small picture. Each of those stands in `scripts/design-exceptions.txt`.

| Token | Light | Dark | For |
|---|---|---|---|
| `pencil` | `#8CD9F5` | the same | the ruling of the welcome picture. Never on a control |
| `cyan` | `#1C8FC9` | `#5CCCF7` | capturing, General |
| `magenta` | `#E55088` | `#FF7AB2` | what stays out of history, before and after the capture; Shortcuts |
| `yellow` | `#BB7903` | `#FFCC47` | pictures, Text |
| `green` | `#329950` | `#70DB8C` | a finished update, Clean Up |
| `violet` | `#8972F6` | `#BAA3FF` | History, in the menu and in Settings; Security in the changelog |
| `teal` | `#00958D` | `#40D0C6` | Updates: the tab, a version that waits, its row in the menu |
| `lime` | `#748C00` | `#C8E23C` | the Terminal tab. Used for nothing else |
| `orange` | `#F27A1F` | `#FFA057` | Improved, in the changelog. Used for nothing else |
| `red` | `#E75643` | `#FF8C80` | something went wrong |
| `grey` | `#66666E` | `#B8B8BF` | the app itself, and nothing found |
| `link` | `#00598C` | `#7ADBFF` | Open and Write in the notification |
| `redWords` | `#AD211A` | `#FF9E96` | words that say something is wrong |
| `remove` | `#AD211A` | `#FF7066` | Quit, and the minus under the pointer |
| `removal` | `#BD3329` | `#BD3329` | behind the white words of a button that removes for good |
| `greenWords` | `#236C39` | `#70DB8C` | words in green: "Allowed", "Recommended" |
| `yellowWords` | `#845502` | `#FFCC47` | words in yellow: "Allowed after a restart" |
| `greyWords` | `#5A5A62` | `#B8B8BF` | words in grey: "Off" |
| `tealWords` | `#006660` | `#40D0C6` | the number of a newer version |
| `orangeWords` | `#8A3D00` | `#FFA057` | "Improved", the name of a kind of change |
| `violetWords` | `#5A41BD` | `#BAA3FF` | "Security", the name of a kind of change |
| `limeWords` | `#566800` | `#C8E23C` | in a command, the examples to replace |
| `heading` | `#333338` | `#CCCCD1` | headings of a group in Settings |
| `detail` | text colour at 72% | the same | small words that explain, on glass, where macOS's own grey is too faint |
| `bubble` | `#F4F5F6` | `#2B2B2F` | the ground of a hint, and of History's sidebar when it floats: solid, or the words below would show |
| `paper` | `#FBFCFE` | `#212428` | the sheet the pictures of the welcome and of the guide lie on |
| `terminal` | `#1D2430` | the same | what Terminal answers, in the guide. Dark in light mode too, as most windows of Terminal are |
| `pointer` | `#0A86C8` | the same | the pointer while an area is drawn. Used for nothing else |
| `marker` | `#FFCC47` at 35% | the same | Highlight, in the text of a capture |
| `swipeCopy`, `swipePin`, `swipeDelete` | `#1A83B8`, `#7A62EA`, `#D8453A` | the same | behind a capture that is swiped aside, under white icons |

- They are printing inks: deeper on light ground, brighter on dark. A new one needs both, made with `Ink.tone`. **On light ground every ink has a contrast of about 3.6 to 1 on white**, no more: enough to see a thin icon, and as fresh as it gets. Yellow has to turn brown for that. Grey is deeper, since it has no colour to be seen by.
- Inks colour icons and marks. Words stay in the system's text colours, except `link`, `redWords`, `heading` and `detail`, Quit, and the state on a pill.
- **A coloured word never takes the ink of an icon.** In light mode those are too pale to read, about 3.3 to 1. `Ink.words` gives the deeper one, at least 4.5 to 1, on a pill of the icon's ink too (2026-12-29, "sure we can do b"). Until then "Allowed", "Recommended" and the warning in Shortcuts had 3.3, 2.7 and 3.3, and the warning was macOS's red.
- Switches, sliders, default buttons and chosen menu rows keep the system's accent colour.
- The pointer has a blue of its own, `#0A86C8`, that shows on white and on black. It is used for nothing else.
- Colour is never the only sign. There is always a word or a shape as well.

### On glass and off it
Settled 2026-12-31, his: "the red color on the non-glass minus button looks good. yet when we made it glass, the same color didnt look good; it looked pale." A colour is chosen for the ground it lies on, and there are two:

| | Normal | Glass |
|---|---|---|
| What it is | anything Pluck draws flat: rows, lists, pills, notes, small tools. The sheet that windows lie on counts as this too | buttons and capsules of macOS's own glass, from macOS 26 on. All of them come from `GlassParts.swift` |
| Ground, dark mode | the ink itself, see-through: 12 to 30% | **a deep shade of the ink, nearly solid**: for red `#5E1F21` at 65% |
| Ground, light mode | the ink itself, see-through: 12 to 30% | the same, but weaker: red at 14% |
| Icon on it, dark mode | the ink | a full ink, never the pale one for words: for red `remove`, `#FF7066` |
| Icon on it, light mode | the ink | the same as on normal ground |

- **Why:** glass adds light of its own. Measured in dark mode on Quit as it was until 2026-12-31, a red of 22% that would be `#613333` when flat comes out as `#794B4C`: about 24 lighter in red, green and blue alike, which is grey. So a see-through colour turns pale, and a pale word on it fades as well. More of the same red only makes it louder. In light mode the difference at rest is 4, too little to see.
- **How strong:** a subtle tint, with the word or icon clearly visible on it: 3 to 1 or more for an icon, 4.5 to 1 for a word. Not so deep that it looks like danger.
- **A colour is never carried over** from normal ground to glass or back. When a part becomes glass, its colours are chosen again, and measured on the real window at rest and under the pointer, since glass grows lighter there.
- On macOS 14 and 15 there is no glass, and the few parts with a colour of their own keep the one for glass. They haven't been looked at there yet.
- What follows this: Quit and the minus beside a shortcut (glass), and the minus in a list (normal). Their numbers are under States. Select and the button that Return presses have the accent colour, which macOS makes solid by itself.

### States
Settled 2026-12-31, his: "for the various hover states: rest/hovered/clicked. thats another thing which should be set within our design docs. its little things like this that pile up and lead to drift". Everything that Pluck draws and that can be pressed is one of these. A new one takes a row that is here, or gets one here first.

| What | At rest | Under the pointer | Pressed |
|---|---|---|---|
| **Quit** (glass; the same in the menu), light | `remove` on macOS's red at 10% | 18% | 26% |
| Quit, dark | `remove` on `#451A1C` at 65% | `#5E1F21` at 65% | `#702126` at 80% |
| **The minus beside a shortcut** (glass), light | `detail`, clear glass | `remove` on red at 14% | 26%, as Quit |
| the same, dark | `detail`, clear glass | `remove` on `#5E1F21` at 65% | `#702126` at 80%, as Quit |
| **The minus in a list** (normal), light | `detail`, no ground | `remove` on red at 30% | 44% |
| the same, dark | `detail`, no ground | `remove` on red at 20% | 34% |
| **Tools and small buttons**: History's header and foot, rows of the language list (`HeaderLook`) | no ground | black at 8%, white at 12% in dark mode | 14%, 20% |
| The icon that copies, in History and beside a command, the pin of a row, the welcome's arrows and Skip Welcome (`ToolStyle`) | no ground | the same 8% and 12% | 14%, 20% |
| Undo, and Select before macOS 26 | black at 5%, white at 8% in dark mode | 9%, 14% | 14%, 20% |
| Words that open a list, in Settings (`ListGround`). The ground reaches 8 out at the sides and 2 above and below, and takes no room | no ground | 8%, 12% | 14%, 20%, for as long as the list is open |
| The cross that empties the search field | text colour at 26% | 55% | 85% |
| Copy, pin and delete behind a swiped capture | their own colour | black at 12% over it | 24%. Never lighter, since white has to be read on it |
| The four window backgrounds | no ring | the ring at 25% | 50%; chosen 100% |
| Words that are a link: Change…, Allow… (`LinkButton`) | macOS's link | underlined | underlined, in macOS's darker blue, lighter in dark mode |
| **Pills that show a state**: permissions, connection | their ink at 12% | 22% | 30% |
| The notification, as far as it can be clicked | no ground | text colour at 6%; Open and Write their ink at 18% | 12%; 30% |
| Buttons, switches and choices of macOS | macOS's | macOS's, which for most is nothing | macOS's |

- **Quit and the minus differ at rest, and all of them go deeper when pressed.** Quit is red all the time, since there is one of it and it is the way out. The minus is grey, since a list of ten red ones would shout. Under the pointer in dark mode both have the very same red. In light mode Quit is a little stronger there, or nobody would see it change. Pressed, Quit and the minus beside a shortcut have the same red again.
- Measured on the real window, dark and light. Quit in Settings: 4.6 and 5.0 to 1 at rest, 4.1 and 4.5 under the pointer, 3.8 and 4.0 pressed. In the menu it depends on what is behind: 4.0 and 3.2 over an orange bridge, the worst there was. The minus beside a shortcut 4.2 and 5.3 under the pointer, 4.0 and 4.5 pressed; in a list 4.1 and 4.4, then 3.4 and 3.5.
- **A button with a colour of its own isn't macOS's `.glass` button**, but a ground of the same glass (`glassGround`), which goes deeper. macOS lights its own up while they are pressed, which turned the minus pale, 2.8 to 1, and a little larger, while Quit went deeper. Changed 2026-12-31. On macOS 14 and 15 it is still macOS's button, with the red of the pointer while it is pressed.
- **Every button has all three** (2026-12-31, his: "yes every button should have a rest/hover/pressed state"). SwiftUI's `.plain` has only one and dims, so it isn't used. The one that is left is a list that is a menu: a style of its own would reach the rows of the menu, so it gets its ground from outside.
- Each state has to look different from the one before. The first try had one red in dark mode, 65, 80 and 95% of it, and no one could have told them apart.
- **A button lights up softly, but at once:** 0.08 s in, 0.15 s out, `easeOut` (until 2026-12-31 0.10 and 0.20; his, after trying it: "make it a TOUCH quicker?"), so that most of the colour is there in the first moment (`hoverFade`; his: "smooth, instead of instant color swapping"). Pressing it has no fade, since the click is felt already. Rows of a list, tabs and the menu have none either, as in macOS: the pointer runs over many of them, and a trail of fading rows would follow it. With Reduce Motion nothing fades.
- `scripts/check-design.py` finds a button that reacts to the pointer without `hoverFade`, one with `.plain`, and a style that doesn't say what pressed looks like.

## Type

The system font, at these sizes. Weight and colour do more than size.

| Role | Size, weight | Where |
|---|---|---|
| Version | 30 medium **serif** | the number on the sheet of the Updates tab |
| Version in a list | 22 medium **serif** | the changelog in the Updates tab |
| Specimen | 30 medium **serif** | the line in the welcome picture |
| Name | 27 bold **serif** on About, 25 in the sidebar | "Pluck" |
| Title | 20 semibold in the welcome, 19 for a pane and for History | what this page is |
| Main action | 15 semibold | Capture Text in the menu, and the line to read on the welcome's second page |
| Tab | 14; semibold when chosen | the sidebar |
| Captured text | 14, or 13 fixed-width for code | History |
| Row | 13; semibold as the title of a notification | rows in Settings, captures in the list, buttons, lists to choose from |
| Heading of a group | 12 semibold, `heading` | above a box in Settings |
| Name on a pill | 12 medium | Quit, Select, the permissions, the connection. In a note, semibold |
| Example | 12, or 11 fixed-width for code | in a preview, a command in Terminal |
| Key | 12 semibold for a sign, 11 for a word | see Keys |
| **Every small line** | 11, `detail` | a description, a hint, what is said under or beside something, the foot of History, the version (medium) |
| Heading in a list | 11 semibold, `detail` | the days in History, the languages |
| State | 11 medium | on a pill, see Hints |

**The serif is Pluck's voice**, and it is only for the name, the welcome line, the number of a new version, and Up So High, the name behind it. Rows, titles and buttons are never set in it.

- **A place takes a role, never a number.** Something new that fits no role is a reason to think again, not to add a size.
- **A small line is 11, whatever it says.** Until 2026-12-29 the last line in About was 10, the one under the preview in Clean Up, those about updates and those in an empty History were 12, and code in a preview was 11.5.
- One exception: the second line of the connection pill is 10. At 11 its words are cut off.
- `scripts/check-design.py` refuses a size that isn't in this table.

## Keys

`KeyCap`, the same wherever a key is shown: the tip, the welcome, and Shortcuts. **A square of 20, corners 5**, flat: the text colour at 10%, with an edge of 0.5 at 18%. Space and Esc are words, 7 of room at the sides, as high as the rest and as wide as they need, like the keys of a keyboard (2026-12-29).

Until then the tip had 19 by 17, the welcome about 26 by 24, and Shortcuts only words. Turned down: raised white keys, which vanish on white paper; outlined ones; signs for Space and Esc, since hardly anyone knows the second.

## Space, corners and lines

| | |
|---|---|
| Corners | paper slip 1.5 to 2 · tiny windows in a picture, and the selection, 4 · key 5 · **row, field, small button and the label by the pointer 6** · small desktop 7 · hint 8 · **box, preview, note 10** · History's floating sidebar 12 · notification 16 · pill fully round · hover in the menu and windows by macOS |
| Under the pointer | white at 12%, black at 8% in light mode. Pressed 20% and 14%. The same in History, the language list and the welcome (`HeaderLook`) |
| Lines between rows | 1 pt, black or white at 10% |
| Edge of a box | 0.5 pt, black or white at 12% |
| Row in a box | 12 at the sides, 8 above and below, at least 36 high |
| Between groups | 18; heading to box 7 |
| Pane | 20 at the sides, 8 above, 22 below |
| Sidebar | 168 wide, or 92 collapsed; rows 32 high, 6 apart, icons in a column of 20 |

Things that are cut from paper have nearly square corners. Things that macOS would draw have macOS's round ones.

## Glass

Settings, History and the notification lie on the same sheet, `Glass`: what is behind it is blurred, so that colours come through and shapes do not, and a tint goes on top.

**What windows lie on is chosen under General, Appearance.** `Backdrop` in `Glass.swift`; it holds for Settings and History.

| Window background | What it is | Costs |
|---|---|---|
| **Wallpaper**, the default | the wallpaper alone, blurred by Pluck, as below | 35 ms once, 1 MB |
| See-Through | whatever is behind the window, blurred by macOS (`popover`), under the same tint | nothing |
| Tinted | macOS's flat colour of the wallpaper (`windowBackground`), no tint of ours | nothing |
| Plain | the solid window colour | nothing |

It is chosen from four small desktops with a window on each, drawn on the wallpaper that is there now: 66 high, corners 7, the chosen one in a ring of the accent colour as in System Settings. **Each shows what the window really does**: for Wallpaper as much of it as the window lets through; for See-Through the colours were measured on a real window with an orange one behind it, so 24% of what is behind comes through in dark and 26% in light, with its edge blurred by 4. Under the pointer and pressed, a tile answers with its ring at 25% and 50%, and never dims: dimming thins each layer by itself, and the window behind showed through the one in front. The window itself changes at once. With Reduce Transparency all of them are plain, and the row says so. It also says so when the wallpaper can't be read and Wallpaper looks like Tinted.

**Behind a window that is always the wallpaper**, whatever other window lies in between, so that Settings and History look the same over a white page as over a dark one. macOS has nothing for this: its materials show either every window behind, or one flat, faint colour of the wallpaper. So Pluck reads the file of the wallpaper (`Wallpaper.swift`), makes it 192 wide, blurs it, raises its colours by 1.6 and lets it stand still while the window moves over it. While a window is dragged macOS tells its app only ten times a second where it is, so for as long as the button is down Pluck asks the window server with every picture the display shows, and lets the ground follow 0.05 s behind. It is not asked at any other time: in Mission Control it tells where the small picture of the window is, and the ground jumped there. It looks again when a window opens or comes to the front, when another wallpaper is chosen, and when light turns to dark, and the new colours come in over 0.24 s.

| Wallpaper | What the windows take |
|---|---|
| A picture, or one plain colour | that picture |
| One that changes with light and dark, with the clock or with the sun | the picture that macOS shows at that moment. Where the sun stands is worked out from the city of the time zone, so nobody is asked where they are |
| "Light (Still)" or "Dark (Still)" in System Settings | that one |
| A moving one | the still that macOS keeps of it, always the same one. This is how Pluck draws it, and meant so: the window belongs to the wallpaper and doesn't follow its movement. Of 78 compared at four moments each, in dark mode, 68 are at most a shade away from the desktop, and 10, such as Mac Blue and Tahiti Waves, can be further |
| One that macOS draws itself, such as Tahoe, Sequoia and Macintosh | macOS's flat colour: there is no file |
| A picture on the desktop, in Documents, Downloads or iCloud, or on another disk | macOS's flat colour: reading it would make macOS ask for permission |

**The screen is never looked at for this**, though it would be exact for every kind: macOS shows its sign for a recorded screen each time, and a window with settings must not do that. **Behind the notification** it is whatever is there, since it only lies on top for a moment.

| | Dark | Light |
|---|---|---|
| Blur, under a window | the wallpaper, under `#1A1A1A` at 42% | the wallpaper, under white at 64% |
| Blur, under the notification | macOS's `popover` material | the same |
| Tint | `#1F1F21` at 66% | white at 36% |
| What is left of the wallpaper under a window | 20% | 23%. At 31% it was more colour than white, at 16% close to plain |
| Ink that soaks in | none | the ink of the pane or icon, 18% at the corner or side, gone after 330 pt or 170 pt |
| Settings side of the divider | black at 18% | white at 32% |
| Boxes | white at 5% | white at 50% |

- Dark gets the deeper tint. In light mode a deep tint is plain white, and nothing would show through.
- With Reduce Transparency the sheet is the solid window colour.
- Words have to be readable with a white page behind the window in dark mode, and a black one in light mode. Check both.
- Menus use macOS's own material.

## The parts

### Menu bar icon
**At rest** it is the app icon in one colour, which macOS picks: small crop marks round a box of 8.75, and a solid slip. As in the app icon, the slip is **large and lies on the top right marks**.

| The slip | |
|---|---|
| Size | 10, corners 1.35 |
| Middle | 1.5 to the right and 2 up from the middle of the marks |
| Leans | 10° to the right |
| Clear edge | 0.75 all round, cut out of the marks. One colour can't show otherwise what lies on what |

It covers part of the two marks at the top right and touches no other. The blue square below and the lines of text are left out: at this size they are only noise.

**After a capture** it says what happened: the notification's own symbol, condensed, between the marks and in the same ink. The colours follow the menu bar, not the windows: it can be dark while they are light.

| Moment | What moves | Time |
|---|---|---|
| Caught | the marks close in by a square, and the slip straightens and shrinks to 8 to fit between them | 0.09 s |
| Coloured | marks and slip take the ink | by 0.13 s |
| Turned over | the slip turns like a card, and its other side is the symbol. The marks move out by a point to make room | by 0.28 s |
| Held | a success 1.6 s; a problem, or nothing found, 3 s | |
| Back | the same the other way round | 0.3 s |

- Something copied from History shows the History clock in violet, for as long as a success. There is no notification then.
- With Reduce Motion the symbol is simply there, and then it isn't.
- Drawn on a canvas of 22, the most that macOS gives. The picture is a template at rest, and must not be one while it has a colour.

**A click opens the menu.** Under General, "Click the icon to capture text" turns that round: a click captures, and a right-click or a Control-click opens the menu. It is off by default, because the menu would be hard to find otherwise. VoiceOver always gets a way to the menu.

### Menu
One big row for the everyday action. Below it the other captures, then History, which is not one, then the app itself, then the version and the way out.

| Row | Icon ink | |
|---|---|---|
| Capture Text | cyan | the big row |
| Capture Last Area | cyan | |
| Capture Without Saving | magenta | not there while history is off |
| Capture Formula | cyan | only once the formula reader is downloaded |
| Capture from File | yellow | Browse…, From Clipboard…, From iPhone or iPad. All three open the window to choose what to read. Until 2026-12-31 "OCR an Image", with From File…: a word nobody has to know, and it read pictures only |
| History | violet | the pinned captures, up to eight, with their pin; then the newest eight; a click copies one; then Show History. Until 2027-01-01 a pinned one dropped out once eight newer ones had come |
| About Pluck, Check for Updates…, Settings… | grey | teal while a new version waits: "Update to 1.6.0…" |

- A row wears the ink that its subject has everywhere else. All icons are regular. Capture Text has the condensed one between small crop marks, exactly as in the menu bar.
- It opens with **nothing chosen**. Up to macOS 15 the icon of the chosen row turns white, or its colour would be lost on the blue.
- A row that can't work right now stays, and says what is missing.

### Selection
The screen dims by only 8%, and **the area is a little lighter than it was**: white at 10%. What shows the area is its edge: corners rounded by 4, a line of 1 inside it, white at 24%, and a soft shadow around it, black at 14%, blurred by 18 and 3 lower, none of which falls on the area. The marks round it are solid white and stand where a square corner would be. His own numbers, found by dragging on a page made for it (2026-12-28).

It was `pencil` at 18%, square, with the screen dimmed by 28%, until 2026-12-27: "it feels a bit too solid white". Turned down since: the pointer's own blue ("i dont really want the deep tinted blue look"), `pencil` at half its strength, a sky blue at 12% and at 7% ("the highlight still doesnt feel good"), softer marks, and his first numbers from that page (`#BEE2FF` at 2%, the line at 10%, dimming by 24%). TextSniper and macOS do the opposite: no dimming, gray at 25% on the area, a white line around it. Any even tint with a hard edge looks like a slab laid on the page.

**A selection in a picture is the real one** (2026-12-29: "The highlight box is not the same as the real thing"): in the welcome and in the previews of Settings, drawn by `Selected` with the numbers above, on `paper`, white marks included. What lies round it is darker, as the screen is: the welcome's sheet dims by the same 8%, the preview has its recess. Until then they were tints of `pencil` and `cyan` between blue marks, left over from the old selection. The line of type nobody has captured yet keeps its large blue marks: it is Pluck's sign, not a selection.

While a drag is under way, a small label by the pointer says what a held key will do, in the words of the tip below: white, 12 medium, on `#141414` at 90% in both modes, corners 6, since it can lie on anything. The moment the button is up the frame is gone, and the app below has the mouse and keyboard back.

**The pointer is made of crop marks:** the four marks of one corner, all round the point, large and in `#0A86C8`. Its middle is empty, so the letter below stays visible. **A soft shadow lies under it**, black at 25%, blurred by 2, to all sides alike, so that the blue stands out from bright pages; the subtlest of three, his pick. It goes as the marks turn white. **It becomes the selection.** Over the first 14 points of the drag the four marks part and become the corners, and go from large and blue to medium and white, while the edge and the shadow come in. This follows the hand, not a clock: go back, and it goes back. The pointer itself is hidden meanwhile.

**The tip for the keys** (`KeysTip.swift`) comes in the first three captures, where notifications appear and looking like one: a light bulb in `cyan` between medium crop marks, "Tip: hold a key while you select", and below it the two keys (see Keys).

| Key | It says |
|---|---|
| ⇧ | Add to what you copied before |
| ⌥ | Copy without line breaks. With Keep Line Breaks off: Keep the line breaks |

- These words are the same everywhere: in the tip, on the label by the pointer, and under Shortcuts. They say what happens to the text. "Clipboard" and "join" were not understood.
- It comes 0.4 s after the screen dims, over 0.18 s. Whoever drags sooner never sees it, and that doesn't count as one of the three.
- It leaves in 0.1 s as the drag begins. The mouse goes through it, and it fades while the pointer is within 28 of it, so that text below can be selected.
- Not when a capture was started by its own shortcut for adding or for joining, and not when notifications are turned off.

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
`ResultCard`. Top centre, under the menu bar or notch, on the display the text came from. A regular icon between medium crop marks round a box of 18.5, a title, and a description of at most three lines.

| What happened | Icon ink | It says |
|---|---|---|
| Text, a table or a QR code copied | cyan | "Text copied", and how much |
| A formula | cyan | "Formula copied", "As LaTeX" |
| Code | cyan | "Code copied" and its language, or how much when Pluck isn't sure of it. The brackets of Upkeep |
| Text pasted with Capture and Paste | cyan | "Text pasted", and how much. Without the permission, yellow: "Copied, not pasted", "Allow Accessibility first" |
| A link or an email address | cyan | "Link copied" and the name of its site, with Open or Write beside it |
| Text from a picture | yellow | "Image text copied", and how much |
| Text from a PDF | yellow | "PDF text copied", and how much |
| Kept out of history | magenta | "Copied, not saved" |
| Nothing found | grey | "No text found", and what to try |
| A problem | red | what went wrong, and what to do |

- **An arrow for Copy As**, 38 wide at its right end, in the ink of the icon, behind a line as Open has. Only for a table, code or an equation, and **only when notifications stay the longest** (his, 2027-01-01: "if the user has the notification delay set to 1, 2, or 3.. then don't show the button. but if their delay is set to 4 (the longest), then show the arrow"): nobody reaches it in two seconds. Turned down: a button that says "Copy As". It waits while the menu is open, and then says what was done: "Copied as a table", "Table.docx saved".
- It **never shows the text**. Someone else may be looking.
- It never takes the keyboard. It waits while the pointer is on it, and a click opens the capture in History.
- Successes can be turned off. Problems can't, and they never leave early.
- How long it stays is one of four moments between Shorter and Longer. Never a number.

### Settings
A sidebar and a pane, with a line between them. The window opens at 684 by 661, on the pane, at the size and in the place it was left. The tabs are General, Text, Clean Up, History, Shortcuts, Terminal, Updates, About.

**The top of the sidebar.** The window's three buttons have the first line to themselves, with the button that collapses the sidebar at its right end. Icon and name stand below them.

**A sidebar row** is a slip of paper, 22 high in a row of 32, with nearly square corners.

| State | Looks like |
|---|---|
| At rest | icon in its ink, the name |
| Pointer on it | medium crop marks in its ink at 65%, a little open. No tint |
| Chosen | the marks, the slip in its ink at 10%, and the name semibold |
| Reached with the keyboard | the marks at full strength |

**The marks close in on a tab, the way a camera finds its focus.** Nothing travels from tab to tab.

| Moment | The marks | The slip and the name |
|---|---|---|
| The pointer comes | appear in 0.08 s, coming in from 7 to the sides and 2.5 up and down, and stay a little open: 3 and 1 off the slip | nothing |
| Pressed, which chooses it | close on the slip in one movement that slows down evenly, `smooth(duration: 0.22)`, without a bounce | the slip fades in on the same curve. The name is semibold at once |
| Left | go out where they stand, in 0.06 s | the slip goes in the same time, the name is regular at once |

- **Settling is one movement.** It starts when the button goes down, as in macOS's own sidebars, and marks, slip and ink share one curve (`SettingsPlace.settle`). At first the marks went halfway in on the press, the rest on letting go, and then a hair too far and back: "it feels like a 2 step animation" (2026-12-27).
- **Leaving is quick and still.** At first the marks opened again as they faded, in 0.14 s: "that moment feels like it lingers too long" (2026-12-27).
- They open mostly to the sides, since the marks of the next tab are close above and below.
- With the arrow keys, where no pointer went before, the marks come in from the outside all the same.
- The pane is there at once and comes up in 0.16 s; the old one doesn't fade, since words fading through words can't be read.
- With Reduce Motion on, the marks don't move, they only fade.
- **Turned down** (2026-12-27, "it still doesnt feel good/refined"): one highlight that slides to the next tab. The marks of the pointer were there already, so for a moment there were two sets; the slip lay across the names of the tabs on its way; it crept into place for half of its time; and the name, fading between two weights, looked doubled.

The arrow keys go up and down, and ⌘1 to ⌘8 go straight to a pane.

**Collapsed**, the sidebar is 92 wide and shows icons only, on square slips of 44, one every 60, or a little closer where a low window has no room. Icons are 1.45 times as large, and Pluck's own 1.28 times. Names, version and the word "Pluck" are gone; an icon says its name when the pointer rests on it, and to VoiceOver. The button moves to the left of the pane's title. It says Collapse Sidebar or Expand Sidebar and answers to ⌃⌘S, as in other Mac apps. The window keeps its width, unless the pane would get narrower than 516. The width never depends on the window's: the sidebar changes only when someone asks. Pluck remembers it, after quitting too.

**A box** (`Card`) holds rows with a line between each two. It can have a heading, a description under the heading, and a footer. Pluck draws these itself, because macOS draws its grouped forms in greys that get lost on glass and that nothing can change.

**A row** has words on the left and one thing on the right. The words may take a second line. The thing on the right never gives way.

| For | Use |
|---|---|
| on or off | `Toggle` |
| one of many | `Choice` |
| one of two or three, worth seeing at once | a segmented `Picker` |
| a few moments between two ends | a slider with a word at each end |
| something that opens or does something | `LabeledContent` with a button, "…" when more is asked |
| anything else | `LabeledContent` |

**Sizes.** Never smaller than 684 by 526, or 608 by 526 with the sidebar collapsed (512 high before macOS 26, whose title bars are lower), and at that size **nothing may wrap** in English. The rows stop growing at 700, so that a switch never stands far from its words; a wider window gets empty space on both sides. Rows that scroll fade out over 8 pt below the title. Scroll bars are thin, unless macOS was told to always show them.

**Show, don't explain.** An option that changes text has a **preview** beside it, the same in Text and in Clean Up, called "Preview" with "What these settings do." below. It is a recess, not one more box of rows: darker than the pane, with a soft shadow along its inner edge.

- **In Clean Up it comes first** (2027-01-01). With four more switches it would have been below the edge of the window. It has three examples, Text, Web Page and Code, and a switch brings up the one it matters to.
- Left, **On screen**: the example as a selection. This is the area being captured.
- An arrow.
- Right, **Copied**: a slip of paper. It lights up for 0.7 s when a setting has changed it.
- Both sides are as tall as the longer text. A setting that matters to one kind of text brings up that example.

**The language list** opens as a small window of 290 by 372: a search field, then Automatic with "Recommended" on a green pill, then the languages this Mac uses, then all of them by name, each with its own spelling at the right. A language the chosen model can't read is dimmed and says "Needs Accurate": with Fastest those are Japanese and Vietnamese, whose letters it doesn't have.

**What Pluck says about going online** (2026-12-30, from his draft): "Pluck is private and runs entirely on your Mac. It doesn't track you or what you do. It only goes online when you choose to update or download extra models." That is the README, PRIVACY.md and docs/product.md, word for word. About has one line: "Nothing you copy is ever sent anywhere." Turned down: a list of the cases, and "offline" beside "goes online".

**Updates have a tab of their own**, teal, between Shortcuts and About (2026-12-30, his idea: "what if we move about's "update" and the update window into a tab of its own? so no additional window, it all sits on its own dedicated tab?"). Nothing about versions is anywhere else.

| Part | What it is |
|---|---|
| On top, one box | a row of 60 on ruled `paper`, with how things stand (14 semibold, then 11 in `detail`) and what can be done about it. The rules fade in from 41% to 71% of its width, so they stay out from under the words. The version number is in `tealWords`. Then a line, and a row of 48 with "Check once a week", off until turned on |
| In the middle | the whole changelog, back to 1.0.0, and the only part that scrolls. It fades out over 14 above and 28 below. Each version has its number as a heading, 22 in the serif: a newer one in `tealWords`, this one in the text colour, older ones in `detail`. 10 beside it, on its baseline, the day it came out in UTC, 11 in `detail`: "Dec 30, 2026". 17 below come the kinds, 13 apart, their lines 6 apart. Before each line a dot of 4 in `detail` at 60%, and 7 after it the words. 20 above and below the line between two versions |
| At the foot | "Go back to 1.4.3", 20 from the edge of the window, however tall it is |

| When | It says | Buttons |
|---|---|---|
| Nobody has asked yet | "You have Pluck 1.5.0", "Last checked 3 days ago." | Check |
| Asking | "Asking GitHub…", "Nothing about you is sent." | a spinner |
| Nothing new | "Pluck 1.5.0 is up to date", "Last checked today." | Check |
| Something new | "Pluck 1.6.0 is ready", "Current: v1.5.0 · Update: 8.6 MB · Pluck restarts by itself" | Skip, **Update** |
| The same, after Pluck has been restarted | "Pluck 1.6.0 is ready", "Check again to see what's new." | **Check** |
| Skipped | "You skipped 1.6.0", "Pluck stays quiet until the next one.", and the number has no colour | **Update** |
| Downloading | "Downloading 1.6.0", a thin bar, "3.6 of 8.6 MB" | Cancel |
| Installing | "Installing 1.6.0", "Pluck restarts in a moment." | none |
| It failed | "That didn't work", and why | Download Page, **Try Again** |
| Off the grid | "You have Pluck 1.5.0", "Pluck is off the grid." | Check, greyed out |

- The box never changes its size, so the list below stays where it is.
- **What says that a new version waits:** a teal dot of 7 at the end of the tab's row (on the shoulder of the icon while the sidebar is collapsed), and "Update to 1.6.0…" in teal in place of "Check for Updates…" in the menu. Both stay after a restart, and go when it is skipped. The weekly check also shows a notification, once for each version: "Pluck 1.6.0 is ready", "Click to see what's new". It never opens a window by itself.
- Under "Check once a week": "Next check: Wednesday, January 6." with a date, since nobody knows what a week is counted from. While it is off, "Pluck tells you when a new version is out." That is all it needs: it has no hint, except off the grid, where one at the left of the switch says why it can't be used. (Until 2026-12-31 the whole row had one, which came up in the middle of the tab and covered the version above: "this popup seems odd here?")
- Pluck carries the changelog, so it is there without going online. Only the lines of newer versions come from GitHub.
- Return doesn't press Update: a key pressed by accident should never restart Pluck.
- **How the changelog is written:** short and straight to the point, one or two sentences, what changed for the person and not how. A wink now and then where it fits, never on every line (his: "like humor when its warranted, not always. people dont want to read long sentences for bug fixes").
- **No banner above the row** (2026-12-31, his: "i like A. it sets it apart", with the number in teal). It was a sheet of 124 with the version between crop marks, then 64 since "it takes up a lot of vertical space". It said the version a second time. Turned down: a lower banner, a plain row, and a row with Pluck's icon.
- **A version that was finished but never came out by itself** has its day like the others and nothing more: "is that really needed tho? like mentioning it?" `CHANGELOG.md` marks it, "## 1.4.2 (2026-12-30, not released)", since there is no going back to it.
- Turned down: a card on About together with a window of its own, which said the same things twice ("would the about page vs the update window basically be redundant?"); the news inside About; a window like Sparkle's; rows like in the other tabs without the sheet; the buttons beside every version in the list; blue, which is General's, and a second grey, which is About's; "Pluck looks only when you ask."

**About** has no title above it, and everything on it stands in the middle of the pane: icon, name, version, and how the permissions stand. The second one, Accessibility, is there only while exact text is on.

**Permissions are always pills**, 26 high and 10 apart, one for each, with a small shield and the name, in their ink at 12%, 22% under the pointer. A missing one has a cross in its shield and another ink, and that is all: the note says the rest. The pill answers the pointer at once, see States. A note says what the permission is for, see Hints. A click opens it in System Settings. (Until 2026-12-28 both waited, and the note came up below.)

| State | Shield and ink | The note says | A click |
|---|---|---|---|
| Allowed | tick, green | "Allowed", and what it is for | opens System Settings |
| Missing | cross, red; yellow for Accessibility | "Not allowed yet", and what doesn't work without it | opens System Settings |
| Allowed, but not in force yet | cross, yellow | "Allowed after a restart" | restarts Pluck |

Until 2026-12-28 a missing one turned them all into a box of 408 with large shields: "i think we should just keep the design of the pills even when permissions are missing. since the hover hint already states the info".

While screen recording is missing, or not in force yet, General says so too, in the same words, at its top: nothing works without it.

#### Words that are settled

| Row | Description |
|---|---|
| Show menu bar icon | If off, open Pluck again to get back to Settings. |
| Click the icon to capture text | Off: "A click opens the menu." On: "Right-click it for the menu." |
| Freeze the screen while selecting | none |
| Show a pop-up notification | On: "Appears at the top of the screen." Off: "Appears only when something goes wrong." |
| Adding to the clipboard *(heading)* | Hold ⇧ while selecting, and the new text is added to what you copied before. |
| Put between them | New line, Blank line, Space |
| Language | Automatic: "Recommended. Works just as well as picking one." Any other: "Automatic works just as well." |
| Text recognition | Accurate: "About 0.1 seconds. Best in every language." Fastest: "About 0.05 seconds. Nearly as accurate in English, less so in others. Can't read Japanese or Vietnamese.", each sentence on its own line |
| Capture and Paste, in Shortcuts | below its name "Types the text where your cursor is.". With a shortcut but without the permission: "Needs Accessibility to paste." and the link "Allow…" |
| Use Pluck in Terminal | Not set up: no words, only Set Up, and below the command "Set Up runs this in Terminal to link it with Pluck. Your Mac will ask for your password." Set up: "The commands below work now." Beside the name a pill says how it stands: Pending setup (`grey`), Linked (`green`), and in `yellow` Link broken, Linked to another copy, Name in use, Move Pluck first. The app has moved: "Pluck has moved since it was set up. Set it up again." Another copy: "It opens another copy of Pluck. Set it up again for this one." Another command of that name: "Another command is called pluck already. Setting this up replaces it." Never moved out of Downloads: "Move Pluck to your Applications folder first, and open it again." |
| Formulas | The same row and the same states, with Download 59 MB and "Copies an equation as LaTeX, for papers and notes." There: "Capture Formula", "Select one equation, and its LaTeX is copied.", with its shortcut right there |
| Better handwriting | Not there: "Reads messy writing and Persian better.", with the button Download 1.8 GB. On its way: "Downloading. You can close this window.", with how much has come, a bar of 120 by 5 in `cyan`, and Stop. There: a switch, "Steps in when writing is hard to read. Takes a few seconds.", and under it a row "Extra reader", "1.8 GB on this Mac.", with Remove…. While it is checked: "Checking what was downloaded.", with a full bar. Broken off: "Stopped at 612 MB. Check your connection.", with Remove and Continue. Not begun: "The download didn't start.", the reason, and Try Again. |
| Use exact text from apps | Fixes reading mistakes with the app's own text, in apps that share it. On for new people, and the welcome asks for its permission. Off for whoever had Pluck before. |

**Terminal has a tab of its own**, between Shortcuts and Updates (2026-12-31): "i'd also move it to its own tab". Until then it was a box at the end of Shortcuts. In `lime`, with the window icon, his pick.

- **The setup stands on top, its command in plain sight** (his: "i'd show the raw command as a copy paste block alongside the "set up" option which opens terminal and runs the command, so they can enter their password"). Set Up is beside the name, where every row has its control. The command lies below in full, 11 fixed-width with 3 between its lines, in a recess with corners 7, with the icon that copies in its corner. Once it is done the block goes: a row of 52 with the pill Linked, which opens to show how to undo it.
- **Set Up opens Terminal and runs the command there.** Pluck never sees the password. Terminal shows the command first, then whether it worked, and stays open to try it. Once it is linked, **Unlink** stands in its place and takes the link away in the same way; what it runs is behind the chevron, to copy (2027-01-01, his: "yeah").
- **Below it the commands, in three boxes**: Read, Keep the text, Use Pluck. Each row, 36 high, has the plainest command of its kind. **Its chevron opens more of them** (his: "like a dropdown icon for each of the rows which expands the row and reveals the additional flags/options/etc."). The whole row opens it, and everything starts closed.
- **Opened**, the rows below are 31 high, 12 further in, words at 12 in `heading`, on black at 3%, or 15% in dark mode. They come out from under the row in 0.22 s, without a bounce, while the chevron turns over. With Reduce Motion on they are there at once. Under the pointer a row has black at 3%, or white at 4% in dark mode.
- **A command lies in a recess**, the colours of the preview's: black at 22% in dark mode and 6% in light, a soft shadow along the inner edge, an edge of 0.5 at 12%. 24 high, corners 6, 8 of room at the sides, 11 fixed-width. In an opened row it has none, and the words that the row above has already are at 50%, so that what is new stands out.
- **What is in color is an example to replace**, in `limeWords`. The line at the end says so: "The colored words are examples. Type your own file instead, or drag it into Terminal." Turned down: "Put your own names where the color is" (his: "i dont like the wording").
- **One line says what the setup does, not two** (his: "i'd rather have 1 hint line, rather than 2 separate ones"). It lies below the command: "Set Up runs this in Terminal to link it with Pluck. Your Mac will ask for your password." It has to fit on one line in the smallest window. Beside the name there are words only when something is unusual, such as Pluck having moved.
- **Help in Terminal** has headings in bold and what is typed in the green of the window itself. In a file, or where colors are turned off, it is plain. No line is longer than 84 characters, and `pluck help all` has every option there is.
- **The icon that copies stands beside it**, 4 away, 24 by 24, `ToolStyle`: `detail` at rest, the text colour under the pointer, and a green tick for 1.6 s after a click. Those of the opened rows stand below it in one line.
- **No command is cut off**, at the smallest width either. A new one is tried there with every row open.
- The setup links to the app where it is, wherever that is.

**The guide** is a window of its own, "Guide", 920 by 661 and never smaller than 890 by 526 (2027-01-01). "Open Guide" stands in a row below the setup, his pick over the top corner of the tab: "Say what you want, and get the command for it." `pluck open guide` opens it too.

- **You choose, and the command writes itself.** At the left what Pluck can do, as in the sidebar of Settings. At the right the command, its picture, what Terminal answers, and below them everything there is to choose. Every option is in sight, and whoever reads it sees what goes together.
- **The picture, the command and the answer have a height of 140 together, whatever they say**, so nothing below them moves, and nothing lies over it. An answer has 4 lines of 64 letters, and `private/scripts/quiet-tests.sh guide` measures that. In the drawing a long answer ran over the choices: "make sure thats not an issue on the real build".
- **Rows are 25 high**, words at 12, what they type at 11 fixed-width on the right. A round mark where one is chosen, a square one where any number is. Chosen: `lime` at 13%. Under the pointer 3% black, or 4% white in dark mode; pressed 8% or 10%. What can only be for one thing brings that along: Only some pages chooses a PDF too, and its hint says so. What could be for several is at 40% and can't be pressed, and its hint says why. Nothing is ever hidden, or the list would jump. Of two that exclude each other, such as Add to it and Replace it, the new one takes the place of the other.
- **The command can be typed in**, and the choices follow (his: "it always pre-types "2-5,9" but what if the user wants a different set of pages? ... it's "build the command" for a reason"). What is an example is in `limeWords` with a dotted line below. A click on a row selects its example, so that typing goes over it, and Tab goes to the next. What somebody typed stays for as long as Pluck is open, also when another row is chosen in between. An option without a row, such as --no-emoji, is kept. In use the field has an edge of 1.5 in `lime`. It has one to three lines, and breaks only between options.
- **A file goes in by dropping it anywhere in the window, or with "Choose File…"**. Its kind chooses the row. Paths are short where they can be (`~/`), in quotation marks where they have to be.
- **Where there is a list to choose from**, the row ends in the chevron of every list: languages, settings and their values, readers, windows.
- **What isn't a command says why**, in the command's own words and by the command's own checks: "This isn't a command yet" in `yellow`, and "Pages look like 3, 2-5,9 or last, and not like abc." below. The choices stay as they were until it is one again.
- **"Example of what Terminal answers"** stands over the answer, and the note in the picture has the same words as the answer (his: "where did that info come from? like its not clear that the terminal answer is just an example"). The names below the pictures are those in the command.
- **The lists are called after what they are for**: "What to read", "Where the text goes", "If something is there already", "Options". Not "If you like": "i dont like the label wording".
- **The pictures** are drawn on a canvas of 74 by 80, shown at 64 by 69 on ruled `paper`, lines of 1.6, what matters in `lime`. What goes in, an arrow, what comes out. "The visuals drawing are fine, tho maybe a bit smaller/more compact."
- **What it says Terminal answers is what the command answers.** The test runs the commands and compares. Examples are only what a test can't have: captures, formulas, QR codes, downloads and new versions.
- **Turned down:** a command at the left and its page at the right; one long page; a cheat sheet without pictures ("the way some of the info is presented, its not intuitive"); a list of things one might want to do, which doesn't show how commands go together.

**Choosing what to read** is a window of its own, 920 by 640 and never smaller than 760 by 420 (2027-01-01). Browse, From Clipboard and a picture or scan from the phone open it (his: "instead of just assuming the user wants to ocr the entire pdf/file/image... can it then proceed to open a window"). A picture that is opened with Pluck in the Finder is still read at once. A PDF, or a TIFF of several pages, opens the window there too: read at once, it gave its first page alone. **Pluck stands under Open With for pictures and PDFs** (my idea, his "sure", 2027-01-01), and never becomes the app that opens them: its rank is `Alternate`, behind every app that is meant for the file. Started that way, it leaves out the welcome, which would lie over the file.

- **Everything is chosen when it opens**, and Copy Text is what Return presses, so that reading all of it costs one key. Afterwards the window is gone.
- **At the left the pages** of a PDF, or the files, 78 wide, with a round tick of 20 where they are read. What isn't read is at 45%. One picture has no list. The arrow keys go through it, and Space ticks.
- **In the middle one page**, as large as fits. Dragging on it draws a box, with the light and the crop marks of a selection on the screen in `pointer`, its number at one corner and a minus at the other. The first box while everything is chosen means this page alone. Of a page with boxes only the boxes are read, in the order they were drawn.
- **At the right the text**, 262 wide, as it will be copied (my addition, his: "ur pics and addition are good"). It is read while somebody looks, what they look at first. Of a long document no more than 12 pages ahead: a book would keep the Mac busy for minutes. The rest is read when it is wanted, with a count and Stop.
- **Pages can be typed**, as in Terminal: 3, 2-5,9 or last. What isn't a page gets an edge in `red`. An empty field is none, and no mistake. The row it stands in lies in front of everything that scrolls: macOS lets that go on behind a title bar, and the text took the clicks meant for the field.
- **Copy Text** is in the accent colour, and the arrow beside it opens Copy As and Save As, with a searchable PDF as well. A PDF is always made of whole pages.
- **A PDF with a password** asks for it in the place of its page. It isn't kept, and what was typed for one is gone at the next.
- **Nothing goes missing without a word.** A file that can't be opened, or a page that can't be read, is named in `redWords` below the count. Copy Text takes the rest then, and the window stays and says "The rest is copied. Page 4 can't be read."
- The line below the count may take two lines, so that the smallest window shows it whole.
- **Escape** is Cancel, and Stop while pages are read.
- **Turned down:** all pages first and a box only after opening one. Better for long documents, one step more for everything else.

**Better handwriting is a row in Reading, right under Text recognition**, chosen over a box of its own (2026-12-27). It stands beside the setting it improves, and reads as an addition. It is never a third choice next to Accurate and Fastest: it is slow, and worse at small text. The button says the size, so nobody starts 1.8 GB by accident. Nothing is downloaded until it is pressed. The drawing said "An extra reader for what Pluck isn't sure of", which wrapped in the smallest window. It also said "1 to 7 seconds"; that was one Mac, and others are slower. Stop throws away what has come, since whoever presses it doesn't want it; a download that breaks off by itself keeps it.

**What removes something is red when it matters** (Harkirat, 2026-12-30):

- **The minus** is grey (`detail`) at rest. Under the pointer the icon takes `remove` on a ground of red, see States, 22 by 22 with corners of 6. The ground takes no room, so nothing in the row moves. It lights up at every move, so a row that slides under the pointer after a removal shows it too. Until then it had only its hint, "no like indication that its a clickable button"; the red was his idea, "to signify deletion/removal". His pick 2026-12-31: "b, red under the pointer is fine". Turned down: a grey ground, and always red, which would shout in a list of ten.
- **Beside a shortcut the minus is a small twin of the field** (2026-12-31, his pick): a button of the same glass, 24 by 24, 6 after the field. Under the pointer the icon takes `remove`. Its ground is a red of 14% in light mode, and in dark mode `#5E1F21` at 65%, since glass grows light there under the pointer. The rule is the same in both modes: a subtle tint, and a minus that is clearly visible, 3 to 1 or more. Turned down on 2026-12-31: the pale red of the Quit pill on 14% ("very pale on dark mode", 2.6 to 1), and a full red on a deep one, `#480D0A` at 80% ("too deep/danger implying"). The bare icon looked lost there, "something just doesnt feel right about it". Without a shortcut there is no minus, and the field takes its room, 148 in place of 118. In the lists on Clean Up and History it stays bare, since nothing of glass is beside it. Turned down: an x inside the field, which he doesn't want, and one button in two halves.
- **The button that does it for good**, as in "Clear all saved captures?", has white words on `removal`, 5.7 to 1. macOS 27 writes them in red on red, 2.3 to 1: "needs a legibility improvement". It allows only white on a button with a colour of its own, so not `remove`. Return doesn't press it, Escape cancels. All such questions go through `NSAlert.ask` or `addRemoval`: Clear History, Start Over, and Remove for both readers.

### Connection pill
In About, 10 below the permission pills and as wide as the two of them: 260 by 36. It shows a state as they do, so it looks like them: a capsule in its ink at 12%, 22% under the pointer at once, 30% pressed, and no glass. It has a second line, which says what the state means. A click turns it round, and its size never changes. His words, place and look (2026-12-28). Before that it was a pill at the foot of the sidebar, then a glass button with round corners below the sentence.

| | Icon, regular | First line, 12 medium | Second line, 10 in `detail` | Ink |
|---|---|---|---|---|
| Allowed | Wi-Fi | "Connections allowed" | "For updates and downloads you choose." | `cyan` |
| Off | Wi-Fi struck through | "Off the grid" | "Pluck can't go online, whatever you press." | `grey` |

- **Off the grid means that nothing in Pluck makes a connection.** Both places that can go online ask the setting before every request, and a download on its way stops and keeps what it has. `scripts/check-public.sh` checks that neither forgets to ask.
- What needs the internet stays where it is, greyed out, and its hint says why: "Pluck is off the grid, so this can't be used. Allow connections under About." In the menu: "Check for Updates: Off the Grid".

### Who makes it
At the very foot of About, 26 from the edge, however tall the window is: "Made with ♡ by Up So High", 12 in `detail`, the name 13 semibold in New York like Pluck's own. Up So High is the name for a family of apps. It isn't a button.

**Under the pointer a pastel sky opens around the words, with cotton candy clouds** (both are his names for it). It is never one solid cloud: the clouds are separate, with gaps between them and thin places, where the window shows through. His idea, after a photograph of an evening sky; the clouds are worked out, not taken from it (`App/Sky.swift`).

**Depth comes from four things at once.** What is near is larger, lower, quicker and stronger than what is far away, and each near cloud casts a soft shadow on the ones behind it.

| From the back to the front | Size | Stands | A second |
|---|---|---|---|
| Haze, thin | broad | everywhere | 3 points |
| Far clouds, out of focus | 40 | high up | 6 |
| Middle clouds, out of focus | 76 | around the words | 14 |
| Near clouds | 118 | low | 30 |
| The words | | | |
| A front bank | 130 | below the words, never over them | 54 |

**The colour isn't the clouds' own: it is a light behind them, and it moves.** Warm where the light stands, then pink, lilac and aqua the farther away. It shows only through the clouds, never in the gaps. It is subtle (his word): once around in 110 s, over 900 points, the other way than the clouds. Nobody sees it go, but a cloud that was pink has turned lilac by the time it leaves. Each layer is lit from another part of the sky, so that neighbours differ in colour.

**There are two of them: day in light mode, evening in dark mode.** In the evening aqua takes a third of the sky, or it all looks purple. The same clouds in the same places. Light mode is how it was meant; dark mode is to feel the same. Pale colours laid thinly over a dark window turn grey and brown, so there they are deeper, more of the window comes through, and the words are light.

| | Day | Evening |
|---|---|---|
| Where the light stands | peach `#FFC78F` | peach `#FFA1A3` |
| Then | pink `#FF99BD` | pink `#FF80BD` |
| Then | lilac `#BDA8F7` | lilac `#A38FFF` |
| Farthest | aqua `#80DBF5` | aqua `#4DC2FF` |
| Strength at most | 86% | 54% |
| Pale clouds | all of them | every other one, up to 60% paler than its light (`#F2F5FF`), most of all the far ones and the front bank |
| The words | `#3D2E5C` | white 95%, with a soft dark shadow (80%, 3) |
| The heart, at rest too | the accent colour chosen in macOS; with Multicolour red `#E32133` | the same; red `#FF4A4F` |

| | |
|---|---|
| Size | 400 by 92. Both ends thin out over a long way, top and bottom over a shorter one |
| Opening | in 0.3 s, swelling from 82% on a spring, from another place each time. Gone in 0.3 s |
| The heart | an outline at rest. On the sky it fills from the middle in 0.35 s |
| **One round, every 8.5 s** | bounce, echo, light, rest: slow, and one thing at a time |
| 1. The bounce | swells to 126% in 0.42 s, back to 95%, 103%, and still after 1.7 s |
| 2. The echo | two thin outlines, 0.4 s apart, leave the heart at the top of the bounce, grow to nearly three times its size and dissolve, gone after 2 s. They pass behind the words. In the evening a little brighter |
| 3. The light | sets out at 1.6 s and takes 4.4 s at an even pace, 2 s of them from the first letter to the last. Easing made it rush across the letters |
| 4. The rest | 2.5 s in which only the clouds move |
| The light in the name | **a glow around the letters, not a colour in them**, as on the boost card of Motoko: in the evening pink `#FF4DA1`, blurred 9, 4 and 1.8; **by day white**, blurred 9, 6, 4, 3, 3 and 1.8, since a colour doesn't show between dark letters and pale clouds, falling off as a bell does with no edge anywhere, wider than half the name. It begins and ends at nothing. **There is only one set of letters, whose own colour changes**: pale ones laid over the dark ones showed a dark edge and flashed. In the evening the letters hardly change, white to `#FFD6F2`. By day they shine themselves: from `#3D2E5C` over `#9E66F2` to `#E4D4FF` in the middle of the light, nearly white with a breath of lilac. The same for everyone, never the heart's colour. Turned down for the day: pink, orange, violet and blue letters, pure white letters, which melt into the glow; dark letters that stay as they are |
| The dark shadow of the evening | under the words only. Around everything it swallowed the glow and the echoes |

- **No line may show in it.** Each layer is one picture whose end goes over into its beginning; two side by side showed a seam. Clouds taper sideways: an upright end looks like a seam too.
- **No object may show that isn't a cloud.** No glow, oval or plate behind the words. They stay readable by their colour.
- With Reduce Motion the sky is simply there and stands still. macOS moves the clouds, at 60 pictures a second, and out of sight nothing moves.
- It is the one place in Pluck that is there for fun, and it stays the only one.
- **Turned down (2026-12-28):** one patch of solid cloud with an outline of its own; an oval of light behind the words, which showed in the gaps; the day's colours in dark mode; a colour of its own for each cloud, which stood still; a light that crosses in 17 s, too much.

### Hints
Every button says what it does when the pointer rests on it, and to VoiceOver. One short sentence that adds something to the name on the button: what happens, what it leaves alone, or that you're asked first. An icon alone gets its name in Title Case, as a button would, with its shortcut: Write Email, More Formatting, Tidy, Copy As. VoiceOver doesn't say those twice. Cancel and Done, which everyone knows, have none.

**All of them are one bubble** (`App/Hint.swift`, `.hint` in place of `.help`). macOS's own slip comes up wherever the pointer happens to be, over the words next to it, and can't be placed.

| | A sentence | A note, for a state |
|---|---|---|
| Where | the permission and connection pills have notes, everything else sentences | |
| Ground | `bubble`, corners 8, 10 and 7 of room, shadow 22% | `bubble`, corners 10, 12 of room, shadow 28% |
| Words | 11, at most 212 wide, and only as wide as the same number of lines needs, so that no word is left alone | the name, 12 semibold, and the state on a pill beside it; 11; and what a click does in `detail`. 236 wide |

- **It stands 7 from the button, in the middle of it**: above, where the hand doesn't cover it; below along the top of a window; to the right in the sidebar; to the left of a switch with a button above it. Without room on the screen it goes to the other side.
- It comes after 0.5 s, in 0.12 s, and leaves in 0.08 s. From one button to the next there is no second wait. A click, a key or scrolling ends it.
- What can't be used has a hint too, and it says why.
- **Never on a whole row.** A hint belongs to the button or the switch, or it stands in the middle of the window, on the words above. What the line under a name says already needs none.
- **A state is a word on a pill** (`StatePill`), the same in every place: 11 medium in the deeper ink for words, on the icon's ink at 20%, 6 of room at the sides and 1 above and below. "Allowed" in a note, "Recommended" in the language list (his: "also implement the pill behind \"allowed\"", 2026-12-29).

### Quit pill
The red of the minus, on a quieter ground at rest, 22 high; its colours are under States. His pick 2026-12-31: "yeah A looks good". Until then it had a pale red of its own, `#FF9E96` on red at 22%, which glass made paler still. Turned down: grey until the pointer is on it. At the end of the menu and at the foot of the sidebar, always with ⌘Q and with the version beside it. In the sidebar that is "v1.3.0", since "Version" would touch it, and nothing when collapsed. The only other red one is Delete behind a swiped capture.

### Copy As
One menu in three places (`CopyAs.swift`): the arrow in the notification, the arrow beside Copy Text, and the chevron beside Copy in History. His idea, 2027-01-01: "giving pluck a real solid feature set to call its "own", instead of "another ocr app"". **The everyday copy stays as quick and as plain as it was.** Copy As only swaps what is on the clipboard.

It has two parts with a grey heading each, "Copy as" and "Save as", and shows **only what fits**:

| A capture is | Copy as | Save as |
|---|---|---|
| Text | Plain Text, Markdown, One Paragraph, Bullets, Checklist | Text, Markdown, Word |
| A table | Plain Text, Table, CSV, Markdown, Bullets, JSON | CSV, Markdown, Word |
| Code | Code, Markdown | a file of its language, Text |
| An equation | LaTeX, Markdown, Word Equation, Plain Text, Picture | Picture, Text |

- **Table** is HTML with tabs beside it: a table in Notes and Word, cells in Numbers. Tabs alone are only text with gaps in Notes. Bullets are a real list there too.
- **Word Equation** is MathML as plain text. As HTML, Notes takes it apart. **Picture** is drawn by Pluck in STIX Two Math, black on white, at 24 points and four times as sharp.
- **Bullets of a table:** two columns are one line, "Name: value". With more, the first is the bullet and the others stand below it with their heading.
- **Language** is a last row for code, with the one Pluck found. Another one is kept with the capture, for its file and for Markdown. Pluck names a language only when it is clearly ahead.
- What a capture was made of is kept with it in History, and dropped when its text is changed.
- Every row has an icon: `tablecells` own, `rectangle.split.3x1` for CSV, `number` for Markdown, `curlybraces` for JSON, `doc.richtext` for Word.
- A capture that was kept out of History stays marked as private in every form.
- The menu opens above its button when there is no room below.

### In front of other windows
Pluck has no Dock icon, so the menu bar isn't its own while a window of it is open: it still belongs to the app that was in front before. A click anywhere up there, on another app's icon too, makes macOS bring that app forward. **Pluck's windows then stay before it** (`Focus.holdPlace`). Whatever else opens, or is clicked, comes forward as usual.

### History
The same sheet of glass as Settings, with the same tint, blur and darker pane, and violet as the ink that soaks in. Sidebar 240, window at least 720 by 360, so that the header always fits, with Open Link too. It opens at 758 by 586, his size (2026-12-28). The toolbar never changes shape: what can't be used is dimmed, not removed.

**The top of the sidebar** is as in Settings: the window's buttons, and at the right end the button that hides the sidebar (⌃⌘S). Below it the title "History", 19 semibold, with Select at its right, then the search field.

**Hidden, the sidebar is tucked away, not gone.** The writing area fills the whole window, with one ground from edge to edge and no strip or line of its own for the sidebar. All that is left is the edge of the panel, 11 wide with corners of 12, lying on the left side of the text. The text starts 44 from the window, and **the sidebar reacts only to the left of it**. The start of a line can be reached, and missed by a little, without anything moving.

**One number moves the panel:** how much of it is in sight. A spring without bounce takes it from where it is, at the speed it has, to where it belongs, so it starts softly, never jumps, and never stops between two movements. Its ground, its shadow and its words come in with the same number.

| | In sight | Spring |
|---|---|---|
| At rest | 11 | |
| The pointer comes near, from 36 to 12 away | 11 to 25, following the hand | 16 |
| Out: the pointer is within 12 of the edge, on the panel itself, for 0.13 s, someone clicks there, or ⌘F. Never while a button is down, since that is selecting text | 248, all of it: 8 from the left, 10 from the foot | 10.5, `smooth(duration: 0.6)` in SwiftUI |
| Back: 0.22 s after the pointer has left it, a click on the text, or Escape | 11 | 11.5, `smooth(duration: 0.55)` |

It never goes back while its search field is in use or one of its menus is open. Out, it is solid with a soft shadow.

**The button is an answer to a click, so it is quick:** a spring of 19, `smooth(duration: 0.33)`; most of the way in a quarter of a second. Sidebar, line, ground, text and tools slide as one piece, and the sidebar keeps its shape. Only when it is gone does the edge of the panel look out. Pressed again halfway, it turns round without a stop. The text is laid out once, at the press, and only moved after that; laying it out anew in every frame is what makes it stutter.

With Reduce Motion everything is simply there. Whether the sidebar is hidden is remembered, as in Settings.

**The header** has four groups, each on a ground of its own (glass from macOS 26 on, see What macOS draws): Text at the left, then Copy, Pin and Delete at the right:

| Group | Holds |
|---|---|
| **Text** | Bold ⌘B, Italic ⌘I, Underline ⌘U, then three menus, More, Lists and Tidy, and at the end Writing Tools: one icon, which opens Apple's own panel |
| **Copy** ⇧⌘C | with a menu for other ways to copy |
| **Pin** | the pin is filled when everything selected is pinned, and a click unpins |
| **Delete** ⌫ | |

| Menu | Holds |
|---|---|
| More *(`textformat`)* | Strikethrough ⇧⌘X, Highlight ⇧⌘H, Link… ⌘K · Sentence case, Title Case, UPPER CASE, lower case · Clear Formatting |
| Lists *(`list.bullet`)* | Bulleted ⇧⌘7, Numbered ⇧⌘9 · Indent ⌘], Outdent ⌘[ |
| Tidy *(the Clean Up wand)* | Join Lines, Remove Blank Lines, Remove Extra Spaces, Use Plain Quotes and Dashes · Apply My Clean Up Settings |
| Copy As | what fits, see Copy As; the first is ⌥⇧⌘C · Share… |

Tidy is what makes this Pluck and not a notes app: it mends what text off a screen usually needs, with the code that Clean Up already has. A tool works on what is selected, or else on all of the text, and Undo takes it back. Tables and code keep their lines.

| Part | Looks like |
|---|---|
| Group | corners 9, white at 8% (black at 5% in light mode), 2 of room inside, 10 between groups |
| Button | 32 by 26, corners 7, a regular icon. With a menu 40 wide, with a small chevron |
| Icon | the text colour at full strength. Never macOS's own shade for toolbars, which is 25% here and looks switched off (2.1 to 1) |
| Pointer on it; pressed, menu open, or on where the cursor is | white at 12%; 20% (black at 8%; 14%) |
| Just copied | the icon is a tick for 1.6 s |
| Nothing selected | 35%. The only time they are dimmed |

- **Writing Tools are Apple's own**, never something like them. The icon is there only on a Mac that has them: macOS 15.2 or later with Apple Intelligence.
- **Link…** opens a small sheet below the header with one field and Add. The link goes on what is selected, or on the word at the cursor; with neither, the address is written out. "https://" is put in front when it is missing, and an email address becomes one that can be written to. On a link that is there already it offers Change and Remove. Links have the `link` ink and a line below; ⌘-click opens them. Copied as Markdown they are `[words](address)`, as plain text only the words.
- Open Link, for a capture with a link in it, stands beside Copy in its group. With several it has a chevron and lists them, without "https://", at most 48 letters each and 20 in all.
- **What a search found is shown in the text**, with macOS's own yellow mark. A space in the search stands for the end of a line too, and capitals and accents make no difference.
- **Formatting is extra.** A capture stays plain text, and what someone makes bold is kept beside it. Copy adds a formatted version only when there is some, so everything else copies exactly as before.
- **Every row of a menu has an icon**, regular, at 85% of the text colour.

**The list** is in groups: Pinned, Today, Yesterday, Last 7 days, Last 30 days, then by month. Each capture has the icon of what it is, in grey: text, link, email address, table. A pinned one has a small pin at its right. A click on that pin unpins it, and under the pointer it turns into a pin with a stroke through it. The others show nothing there.

- **The icon copies.** Under the pointer it turns into the Copy icon on a small ground of 24 by 22, and after a click into a green tick for 1.6 s. It doesn't select the capture. While several are being selected its place is taken by the round box.
- **Icon and text are lined up by eye, not by box:** the middle of the icon stands 9 below the top of the first line, halfway between the middle of the capitals (8.4) and of the small letters (9.6). Rows with one line are 30 high, with two 46.

- **Right-click a capture** for Select, Copy, Pin and Delete. With several selected the rows say how many: "Copy 3 Captures". A double click and Return copy too. A capture that isn't selected becomes the selected one first.
- **Select** is a pill like Quit, 24 high, on the ground of the header's groups, with a tick in a ring. It turns into **Done**, in the accent colour, since that is then the way out.

 Pinned captures are never removed by the limits under History in Settings.

- **Swipe a capture to the left** with two fingers, or drag it with the mouse: Copy (`#1A83B8`), Pin (`#7A62EA`) and Delete (`#D8453A`) come out from the right, 126 wide together. Past 45% they stay, else they go back. Only one row is open at a time. A swipe alone never deletes, however far.
- **Several at once:** ⌘-click, ⇧-click, ⌘A, or Select, which gives every row a round box. The foot of the sidebar then says how many are selected, with All, Copy, Pin and Delete. Copied together, they are joined with a new line between them.
- **Deleting can be undone** for 6 s, in a small note at the top right, on the ground of the hints with corners of 10, and with ⌘Z.
- **What a formatted copy looks like elsewhere:** Helvetica 13, and a highlight of `#FFEB99`, a little stronger than `marker`, since it lands on white. Browsers use a yellow of their own.

**The foot of the sidebar** says how many captures there are, and has **Clear History…** in small grey words: it is there, but never the first thing seen. It asks "Clear all saved captures?" and says that pinned ones stay, with a box to clear those too. The same in Settings.

**The foot of the text** says how many words, characters and lines there are, or are selected, and at the right exactly when it was captured: "26 December 2026 at 10:24 PM". Never "3 days ago"; the headings in the list say that already. The order and the 12 or 24 hours follow the Mac's own settings. 11, `detail`.

**Both feet are one line:** everything in them is 11, and its middle stands 17.5 from the edge (`HistoryStage.footLine`). Until 2026-12-29 the right side stood 2.5 lower, and "Clear History…" was 12.

### What macOS draws
Switches, tabs, sliders, buttons, text fields, check boxes, dialogs and the window's own buttons are macOS's, in the look of the macOS that Pluck runs on: glass window buttons, blue tabs and wide switches from macOS 26 on, the older ones on 14 and 15. Decided 2026-12-27: "yeah the other changes are fine. i dont mind them".

- macOS goes by the SDK that a program says it was built with. SwiftPM with the Command Line Tools writes down macOS 14 there, whatever it used, so `scripts/make-app.sh` puts in the true one. Without that step everything above falls back to the look of 2023.
- **Everything small that can be pressed is macOS's glass**, from macOS 26 on (2026-12-27, chosen as "C" over glass for buttons and toolbars only, where glass and flat would have stood side by side). All of it goes through `Sources/Pluck/App/GlassParts.swift`; nothing else calls macOS's glass.

| Part | Glass | On macOS 14 and 15 |
|---|---|---|
| Buttons in Settings, the welcome and the link sheet | `.glass`, and `.glassProminent` for the one that Return presses | macOS's own buttons |
| The four groups of History's header | a capsule each, 30 high. The ground under a pressed or chosen tool has corners of 13 | corners 9, the greys in the table of the header |
| The button that hides the sidebar | a circle of 28. With the sidebar hidden, its room begins 90 from the left in History, clear of the green button | 28 by 24, a ground only under the pointer |
| Select, and Done in the accent colour | a capsule, 24 high | the pill |
| Quit in Settings | a capsule, its reds under States | the same reds, without glass |

  Not glass: the crop marks and the tabs in the sidebar, which are Pluck's own; the arrows and Skip Welcome in the welcome, which are meant to be quiet; the small tools in the foot and the list of History; menus, which are glass as a whole.
- The new tabs and buttons are wider. A row that has them gets short words: "What these settings do.", "About 0.1 seconds."

### Welcome
Five short steps in one window of 500, always the same height, so that the buttons stay where they are. On top a sheet of `paper`, ruled in `pencil`, with one picture. **The sheet is white, and dark in dark mode**, with everything on it: slips at 13% white, words, icons and marks in their dark inks. The ruling is 22% on white and only 4.5% on dark, where it is quickly too much (his, 2026-12-29: "reduce the strength of the grid"). Until then it was white in both, and the icons in the drawing of the menu were too pale for it. Below it a title, one to three sentences, five dots for the way between a chevron back and one forward, and at most two buttons. The blue one always goes on.

| Step | On the sheet | Buttons |
|---|---|---|
| Let Pluck see the screen | the line of type between crop marks | Allow Screen Recording…, then Restart Pluck. Gone back to when it is allowed: "Pluck can see the screen", Continue |
| Get every letter right | a key such as 5O8B-l1I7, selected, read from the picture alone and with exact text | Not Now, Allow Accessibility… |
| Try it on the text above | the line again. After a capture it is shown selected, as it was on the screen | Capture Text, then Continue. Without the first permission: Go to the First Step |
| Two keys worth knowing | the whole way for each key, in three columns: You copied before, Now you select, On your clipboard. ⌥ has nothing in the first, since nothing is added to | Continue |
| Pluck waits in the menu bar | its icon between crop marks, and the first rows of its menu with the very icons of the menu. Start Pluck at login below | Done |

- **It goes on where it was.** macOS has Pluck quit and reopen for the first permission, whether by our button or its own. The welcome counts as seen only when it is closed by hand after that permission.
- **Back and forward** (2026-12-27): chevrons of 11 semibold in 24 by 24, `primary` at 72%, at 22% where there is no step, with the usual ground under the pointer. The chevron, not its room, lines up with the words above. ← and → do the same. They only look at another step and decide nothing: forward past exact text leaves it as it is, and only Not Now turns it off.
- **Below the paper lies the ground of the sidebar in Settings**: the wallpaper, or whatever is chosen under Window background, with `cyan` soaking in from the left. Never the lighter layer that the rows of Settings lie on (2026-12-27). Words in `detail`, as on every such ground.
- It can be minimized, since the first step sends people to System Settings. No green button: the size never changes.
- **Skip Welcome** in the corner across from the window's buttons, its middle on the same line, 11 medium, `detail`, at full strength under the pointer. While the pointer is on it the window can't be moved: held by it, the window came along, and letting go closed the welcome (found and mended 2026-12-31). Quiet, since the welcome takes a minute and most people are better off with it. It counts as seen from then on. Without the first permission the welcome still comes when Pluck starts, since nothing works without that. Not on the last step, where Done says the same. There is no Skip for a single step: that is what forward is for.
- Not Now turns exact text off, so that nothing asks for it again.
- The tip for the keys waits until the welcome is closed.
- From one step to the next the picture and the words fade over in 0.18 s.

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
| The pointer becomes the selection | no time: the first 14 pt of the drag |
| The menu bar icon says what happened | 0.28 s there, 0.3 s back; it stays 1.6 or 3 s |
| The sidebar opens or collapses | 0.24 s |
| A button under the pointer | 0.10 s in, 0.20 s out |
| Crop marks close in on a tab | 0.22 s, gone in 0.06 s; the pane comes up in 0.16 s |
| A preview shows what changed | 0.7 s, fading, the one exception |

- Nothing moves while an area is being drawn, except the frame itself.
- **Nothing that is drawn waits for macOS to answer.** Whether Pluck starts at login and may record the screen is asked in the background, and a tab begins with the last answer. Asked first, they held General back by 0.1 s.
- Nothing travels when the tab changes, neither in the pane nor in the sidebar.
- With Reduce Motion the notification only fades, and everything else changes at once.
- Nothing runs while Pluck rests.

## Sound

**Calm, never sharp.** A sound swells in rather than strikes, and nobody should ever be startled by one.

| | |
|---|---|
| Success | "Pluck", the default: a soft rise. Stored as `rise` |
| Failure, and nothing found | one short sound, 0.38 s, the same whichever success sound is chosen |
| None | turns both off. There is no second setting |

- There are nine sounds of Pluck's own to choose from, and five of the Mac's. All are about equally loud and at most 0.7 s long. Choosing one plays it.
- They are worked out when they are needed, in `Chime.swift`, and never added as files. The failure sound is the one exception: a trimmed recording, whose maker is named with the other licences.
- The older sound called Pluck, a plucked string, is now "String". It keeps its stored value, `pluck`, so that nobody's choice changes.

## Words

- **Case.** Sentence case for sentences, settings and notifications. Title Case for menus and buttons, as macOS does. **A command keeps its name everywhere**: the rows in Shortcuts read exactly as the menu does, Capture Text, Show History (2026-12-29).
- **Say what happened, then what to do.** "No text found. Try a slightly larger area." No apologies, no exclamation marks.
- **Name things by what people see**, not by how they work: "Keep line breaks", not "Preserve newline characters".
- **A setting says what it does when it is on.** Its description adds what the name can't: an exception, or why. One line.
- **Short, everyday words.** No jargon, no "please", no "simply".
- "…" on a button means that Pluck will ask something first.
- Pluck is "Pluck", never "the app", "we" or "I".
- **American spelling in the app**, examples included: color, license, math, harbor (his choice, 2026-12-29). These documents may spell as they like.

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
| The commands for Terminal as a box in Shortcuts, with "Then try it" | It sounded like part of the setup, and there is far more to show than one example |
| Copy Setup as the only way | Opening Terminal and finding the place to paste is the hard part. Set Up does both |
| Set Up as a small arrow inside the command, or below it | The arrow doesn't say what it does, and a button below the command stands where no other row has one |
| Indigo, copper or orange for Terminal | Indigo is too close to History. Copper and orange are too close to Text and to Improved |
| A prompt alone, or one between crop marks, for Terminal | The prompt is thin beside the others. Crop marks are what chooses a tab |
| Every command in one long list, or History's always open | Too much at once. The plainest one of each kind is enough to start |
| Two chevrons, triangles, or a chevron in a ring for a list | One chevron is the simplest, stays clear when tiny, and points to where the list opens |
| A strip of its own for the hidden sidebar | Two portions with a gap between them. The writing area should fill the window |
| A pin on every row under the pointer | It gets in the way. Swipe, right-click and the header do it |
| History in macOS's plain grey | Ugly beside Settings |
| The deep tint in light mode | Plain white, and nothing shows through |
| The captured text in the notification | Others may be looking |
| Menu rows with filled, coloured icons | Too loud for something that opens many times a day |
| Seconds for how long the notification stays | A moment is easier to choose than a number |
| Drops of water with an echo, as the sound | About fifteen were tried. None was better than Drop, and the rise that became the default grew out of it |
| Sharp plucks, high piano notes | Not calm |
| A setting of its own for the failure sound | One choice is enough. None turns both off |
| A gap and a length of its own for each place with crop marks | Every place looked a little different, and nobody could say why |
| Crop marks two squares long in the menu bar | Stubby. They look like dashes |
| A small slip between the marks in the menu bar | It didn't look like the app icon, where the slip is large and lies on the marks |
| A slip as large there as in the app icon, 11.2 | Its corners also bite into the marks at the top left and bottom right |
| Crop marks 1 point thick in the menu bar | Too thin, even on a Retina display |
| Deeper light inks, up to 5.7 to 1 | Dark and heavy, and uneven beside each other |
| One block for the pattern of a small QR code, one mountain, a plain wand with thin stars | Condensed should look like the same icon. They left out too much |
| An open tip on Last area, and a sharp one on History | Three kinds of tip in one set of icons |
| An icon drawn again for every place, or in another weight | Text had three lines here and four there, and the same arrow was much bolder in one place than in another |
| Capture Without Saving in place of Capture Text while ⌥ is held | Nobody finds it, not even those who know the app well |
| History between Capture Last Area and Capture from File | It is not a capture, and split them |
| A tick after copying from History | The tick means an update is done. The clock says where the text came from |
| Copy Recent, as the name of the menu's History | Two names and two colours for one thing |
| Icons filled, in two tones, or on tiles | Line icons go with crop marks |
| Crop marks round Capture Last Area and Capture Without Saving | Capture Text no longer stands out, and the clock is hard to read that small |
| A letter as the app icon: P, or a small p | Lines of text say what Pluck does. A letter doesn't |
| Flat colours for the app icon | It looked foreign among the Mac's own |
| Two boxes beside each other for the permissions, or two halves with the words at the left | They looked slapped on. The page is centred, so its parts have to be |
| A box for the permissions while everything is allowed | It says a lot about something that is fine |
| Whatever window lies behind as the ground of Settings and History | They looked different every time, and muddy over some apps |
| A click on the menu bar icon that captures, for everyone | People would lose the menu. It is a setting |
| A sidebar that narrows with the window | A button does what was asked, and only then |
| Colours from a picture of the desktop, taken as a window opens | macOS shows its sign for a recorded screen. It also took 90 to 490 ms |
| A tint under the pointer in the sidebar | Crop marks alone say it, and the tint is left for the chosen tab |
| A list of the keys beside the pointer | "Feels like a pop-up selection menu" |
| One key at a time in the tip | Both belong together |
| A pointer that turns white only at the end | The frame is gone by then, so it would only flash |

## Before it ships

1. Does it follow the six rules? Could a new user find it without being told? Has the surface still only one thing between crop marks?
2. Are its colours in `Ink`, with a light and a dark one? Are its sizes in the tables above? `scripts/check-design.py` tells, in the tests and on GitHub, and what it lets through stands in `scripts/design-exceptions.txt` with the reason. Is a colour on glass one that was chosen for glass? Do its crop marks and icons come in one of the sizes, with nothing set by hand?
3. Look at the **real thing**, not a drawing: light and dark, over a busy desktop, with the pointer on it, pressed, chosen and disabled.
4. Settings: at 684 by 526, collapsed at 608 by 526, very wide, and scrolled. History: at 720 by 360, with the sidebar hidden, and with it out.
5. The newest macOS by hand, everything. Then every window and every menu once on macOS 14, open and in sight: it lacks some of Apple's symbols and draws others differently.
6. Reduce Transparency, Reduce Motion, the keyboard alone.
7. What does it cost in time, memory and processor use, before and after?
8. Is this page still right? Every new decision, number and turned-down idea is in it, and "Where it stands" is up to date.

| What | Where |
|---|---|
| Colours, crop marks, menu bar icon | `Sources/Pluck/App/Ink.swift` |
| Glass | `Sources/Pluck/App/Glass.swift` |
| Icons, both versions of each | `Sources/Pluck/App/Icon.swift` |
| Menu rows, Quit in the menu | `Sources/Pluck/App/MenuParts.swift`, `AppDelegate.swift` |
| What the menu bar icon says after a capture | `Sources/Pluck/App/MenuMark.swift` |
| Settings window, sidebar, Quit pill | `Sources/Pluck/Settings/SettingsWindow.swift` |
| Boxes and rows | `Sources/Pluck/Settings/Cards.swift` |
| The Terminal tab | `Sources/Pluck/Settings/TerminalPane.swift` |
| The guide to the command | what it knows: `Sources/Pluck/Settings/Guide.swift`; how it reads what is typed: `GuideWriting.swift`; the field: `GuideField.swift`; its pictures: `GuideArt.swift`; its window: `GuideWindow.swift` |
| Choosing what to read | what it remembers and reads: `Sources/Pluck/Capture/Sheets.swift`; its window: `SheetsWindow.swift` |
| Panes, the language list | `Sources/Pluck/Settings/SettingsPanes.swift`, `Languages.swift` |
| The Updates tab, the kinds of change | `Sources/Pluck/Updates/UpdatesPane.swift`, `Changelog.swift` |
| The small bubble with a name | `Sources/Pluck/App/Hint.swift` |
| History: the window and its motion | `Sources/Pluck/History/HistoryStage.swift` |
| History: list, header, text | `Sources/Pluck/History/HistorySidebar.swift`, `HistoryHeader.swift`, `Writing.swift`, `Looks.swift` |
| Selection | `Sources/Pluck/Capture/Overlay.swift`, the tip in `KeysTip.swift` |
| Notification | `Sources/Pluck/Capture/ResultCard.swift` |
| Sounds | `Sources/Pluck/Capture/Chime.swift` |
| App icon | `scripts/icon.swift` |
