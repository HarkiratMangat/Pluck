#!/usr/bin/env python3
"""Keeps the app and docs/design.md the same: the palette, colours made outside it, text sizes, and that buttons fade under the pointer. On a Mac it also looks whether
every icon of Apple's exists on macOS 14, since a missing one leaves an empty place there and says nothing.

  scripts/check-design.py           exits with 1 and says what doesn't fit
  scripts/check-design.py --list    writes scripts/design-exceptions.txt anew, keeping the reasons that are there

What doesn't fit stands in scripts/design-exceptions.txt, with how often and why; "open" is not decided yet. One that is no longer needed fails as
well, so the list can only shrink by itself. Black and white, at any strength, and macOS's own text and accent colours need no entry.
It can't see spacing, corners or whether something looks right."""
import collections, glob, os, plistlib, re, sys

os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))
LIST = 'scripts/design-exceptions.txt'
INK = 'Sources/Pluck/App/Ink.swift'
# Rehearsal.swift is the test driver, and not in the app people get.
FILES = [f for f in sorted(glob.glob('Sources/Pluck/**/*.swift', recursive=True)) if not f.endswith('/Rehearsal.swift')]
FROM_MACOS = {'accentColor', 'controlAccentColor', 'labelColor', 'secondaryLabelColor', 'primary', 'secondary', 'clear', 'white', 'black', 'windowBackgroundColor', 'separatorColor'}
HUES = 'red|orange|yellow|green|mint|teal|cyan|blue|indigo|purple|pink|brown|gray|grey|magenta'
# Newer than macOS 14, and all right: Icon.swift has a stand-in, or the button isn't there on older ones.
NEWER = {'characters.uppercase', 'characters.lowercase', 'apple.writing.tools'}
wrong = []


def code(path):
    """The file without its comments. A // inside a string is not one."""
    text = open(path, encoding='utf-8').read()
    return re.sub(r'"(?:\\.|[^"\\\n])*"|//[^\n]*|/\*.*?\*/', lambda m: m[0] if m[0][0] == '"' else ' ', text, flags=re.S)


def section(title):
    doc = open('docs/design.md', encoding='utf-8').read()
    found = re.search(rf'^## {title}\n(.*?)(?=^## |\Z)', doc, re.S | re.M)
    if not found: sys.exit(f'docs/design.md has no section "{title}"')
    return found[1]


def calls(text, start):
    """Every call that begins like `start`, whole, with the brackets inside it."""
    for m in re.finditer(start, text):
        depth, i = 0, text.index('(', m.start())
        for j in range(i, len(text)):
            depth += (text[j] == '(') - (text[j] == ')')
            if depth == 0: break
        yield re.sub(r'\s+', ' ', text[m.start():j + 1])


def number(text):
    try: return float(text)
    except ValueError: return None


def hexed(parts): return '#' + ''.join('%02X' % round(float(p) * 255) for p in parts)


def palette():
    """Every colour of Ink stands in the section Colour with the same values, and every one there is in Ink."""
    ink, doc, seen = code(INK), section('Colour'), set()
    rows = [line for line in doc.split('\n') if line.startswith('| `')]
    tokens = {}
    for name, light, dark in re.findall(r'(\w+) = tone\(\(([^)]+)\), \(([^)]+)\)\)', ink): tokens[name] = [hexed(light.split(',')), hexed(dark.split(','))]
    for name, r, g, b, a in re.findall(r'(\w+) = NSColor\(srgbRed: ([\d.]+), green: ([\d.]+), blue: ([\d.]+), alpha: ([\d.]+)\)', ink): tokens[name] = [hexed((r, g, b))] + ([f'{round(float(a) * 100)}%'] if float(a) < 1 else [])
    for name, share in re.findall(r'(\w+) = Color\.primary\.opacity\(([\d.]+)\)', ink): tokens[name] = [f'{round(float(share) * 100)}%']
    if len(tokens) < 10: wrong.append(f'{INK}: only {len(tokens)} colours could be read, so this check has to learn how they are written now')
    for name, values in tokens.items():
        row = next((r for r in rows if f'`{name}`' in r.split('|')[1]), None)
        if row is None: wrong.append(f'docs/design.md, Colour: `{name}` is missing ({", ".join(values)})')
        elif any(v not in row for v in values): wrong.append(f'docs/design.md, Colour: `{name}` is {", ".join(values)} in Ink.swift, but the table says {" | ".join(c.strip() for c in row.split("|")[2:4])}')
    for row in rows:
        for name in re.findall(r'`(\w+)`', row.split('|')[1]):
            if name not in tokens: wrong.append(f'docs/design.md, Colour: `{name}` is in the table, but not in Ink.swift')


def sizes():
    allowed = set()
    for line in section('Type').split('\n'):
        cells = line.split('|')
        if len(cells) > 3: allowed |= {float(n) for n in re.findall(r'\d+(?:\.\d+)?', cells[2])}
    if len(allowed) < 5: wrong.append('docs/design.md, Type: its table of sizes could not be read')
    return allowed


def odd():
    """What each file does on its own, and how often."""
    allowed, found = sizes(), collections.Counter()
    for path in FILES:
        text, file = code(path), path.replace('Sources/Pluck/', '')
        if path != INK:
            for call in calls(text, r'\b(?:NS|CG)?Color\((?=\s*(?:\w*[rR]ed|\w*[wW]hite|gray|hue|hex|\w*[cC]yan|\.sRGB|\.displayP3)\b)'):
                first = re.match(r'\w+\((?:white|gray): (?:[^,?]+ \? [01] : [01]|[01])[,)]', call)
                if first: continue  # black or white
                found[file, call] += 1
            for name in re.findall(r'(?<![\w.])(?:NS)?Color\.(\w+)', text):
                if name not in FROM_MACOS and not name.endswith('Notification'): found[file, f'Color.{name}'] += 1
            for name in re.findall(rf'(?:(?<=\()|(?<=[?:=,] ))\.((?:system)?(?:{HUES}))\b(?!\()', text, re.I): found[file, f'.{name}'] += 1
        # Buttons light up softly and all alike. A row, or something that only wants to know, stands in the list.
        bare = len(re.findall(r'\.onHover\b', text)) - len(re.findall(r'\.hoverFade\(', text))
        if bare > 0: found[file, 'onHover without hoverFade'] += bare
        # Every button has a look at rest, under the pointer and pressed. macOS's plain one has none, and a style of our own must say all three.
        plain = len(re.findall(r'buttonStyle\(\.(?:plain|borderless)\)', text))
        if plain: found[file, 'a plain button'] += plain
        for style in re.split(r'\bstruct (?=\w+: ButtonStyle)', text)[1:]:
            if 'isPressed' not in re.split(r'\bstruct |\bextension |\benum ', style)[0]: found[file, f'{style.split(":")[0]} without isPressed'] += 1
        for size in re.findall(r'(?:\.system\(size:|[fF]ont\(ofSize:)\s*([^,)]+)', text):
            if number(size) not in allowed: found[file, f'text {size.strip()}'] += 1
        for name in re.findall(r'\.font\(\.(?!system\()(\w+)|\.system\(\.(\w+)', text): found[file, f'text .{name[0] or name[1]}'] += 1
        for call in calls(text, r'(?:NSFont\(name:|\.custom\()'): found[file, f'text {call}'] += 1
    return found


def listed():
    entries = {}
    if os.path.exists(LIST):
        for n, line in enumerate(open(LIST, encoding='utf-8'), 1):
            if not line.strip() or line.startswith('#'): continue
            cells = [c.strip() for c in line.rstrip('\n').split(' | ')]
            if len(cells) != 4 or not cells[2].isdigit() or not cells[3]: sys.exit(f'{LIST}, line {n}: file | what | how often | why')
            entries[cells[0], cells[1]] = (int(cells[2]), cells[3])
    return entries


def symbols():
    try: known = plistlib.load(open('/System/Library/CoreServices/CoreGlyphs.bundle/Contents/Resources/name_availability.plist', 'rb'))
    except OSError: return
    for file in FILES:
        for name in re.findall(r'(?:apple\(|systemSymbolName: |systemName: |systemImage: )"([^"]+)"', open(file, encoding='utf-8').read()):
            since = known['year_to_release'].get(known['symbols'].get(name), {}).get('macOS')
            if not since: wrong.append(f'{file}: macOS has no icon called {name}')
            elif [int(n) for n in since.split('.')] > [14, 0] and name not in NEWER: wrong.append(f'{file}: the icon {name} needs macOS {since}. Draw it in Icon.swift')


found, entries = odd(), listed()
if '--list' in sys.argv:
    head = [l for l in open(LIST, encoding='utf-8') if l.startswith('#')] if os.path.exists(LIST) else []
    with open(LIST, 'w', encoding='utf-8') as out:
        out.writelines(head)
        for (file, what), n in sorted(found.items()): out.write(f'{file} | {what} | {n} | {entries.get((file, what), (0, "?"))[1]}\n')
    print(f'{len(found)} entries in {LIST}. Each needs a reason.'); sys.exit()
palette()
symbols()
for (file, what), n in sorted(found.items()):
    allowed, why = entries.get((file, what), (0, ''))
    if n > allowed: wrong.append(f'{file}: {what}{f" {n} times, {allowed} allowed" if allowed else ""}. ' + ('Text sizes come from the table under Type in docs/design.md' if what.startswith('text ') else 'Colours come from Ink'))
    if why == '?': wrong.append(f'{LIST}: {file}, {what} has no reason')
for (file, what), (n, _) in entries.items():
    if found.get((file, what), 0) < n: wrong.append(f'{LIST}: {file}, {what} is there {found.get((file, what), 0)} times now, not {n}. Shorten the list')
for line in wrong: print('check-design:', line, file=sys.stderr)
if wrong: sys.exit(1)
still = sum(why.startswith('open') for _, why in entries.values())
print(f'The palette and the text sizes are those of docs/design.md, apart from {len(entries)} exceptions' + (f', {still} of them not decided yet.' if still else '.'))
