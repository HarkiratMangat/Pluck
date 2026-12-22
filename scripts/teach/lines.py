"""Step 2. Writes lines of text to draw: menu shortcuts, symbols, code, Vietnamese and every script.

    lines.py <count> <seed> <out.json> <folder of source code to quote>
"""
import glob,json,random,os,sys
random.seed(int(sys.argv[2]) if len(sys.argv)>2 else 1)
C={f[:-5]:json.load(open('corpus/'+f)) for f in os.listdir('corpus')}
KIND={**{l:'standard' for l in 'en fr de es pl cs tr vi ro it pt nl sv hu zh ja'.split()},'ko':'korean',**{l:'cyrillic' for l in 'ru uk bg sr'.split()},'el':'greek',**{l:'arabic' for l in 'ar fa ur'.split()},'he':'hebrew','hi':'devanagari','mr':'devanagari','th':'thai','ta':'tamil','te':'telugu','pa':'gurmukhi','bn':'bengali','gu':'gujarati','ka':'georgian','hy':'armenian'}
W="File Edit View New Tab Window Open Close Save Copy Paste Undo Redo Find Zoom In Out Print Quit Hide Show Desktop Settings Force Screen Full Lock Bold Italic Search Next Previous Page Reload Delete Capture Text Select All Minimize Export Import Run Build Stop Toggle Sidebar Terminal Folder Duplicate Rename Move to Trash".split()
wd=lambda a=1,b=3:' '.join(random.sample(W,random.randint(a,b)))
MOD='⌃⌥⇧⌘'; KEYS=list('ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789')*2+list('⎋⌫⌦⏎↩⇥⇤↑↓←→')*4+['Space','F5','F11',',','.','/','`','=','-','\\','[']
def combo(): return ''.join(m for m in MOD if random.random()<.45) or '⌘'
def keyline():
    r=random.random(); c=combo()
    if r<.45: return f'{wd()} {c}{random.choice(KEYS)}'
    if r<.55: return f'{c}{random.choice(KEYS)}'
    if r<.7: return f'Press {" + ".join(list(c)+[random.choice(KEYS)])} to {wd(1,2).lower()}'
    if r<.8: return f'Hold {random.choice(MOD+"⇪")} while {random.choice(["dragging","clicking","typing","scrolling"])}'
    if r<.9: return f'{wd(1,2)} ({c}{random.choice(KEYS)})'
    return f'{random.choice(["Delete","Return","Tab","Escape","Caps Lock","Forward Delete","Enter","Shift","Option","Control","Command"])} {random.choice("⌫⏎⇥⎋⇪⌦↩⇧⌥⌃⌘")}'
S='✓✔✗✘☐☑☒★☆●○◆■□▲▼•→←↑↓↔⇒↗'; CUR='₹₩₿€£¥₽₺₫'; MISC='†‡§¶©®™°±×÷≤≥≠≈∞√∑∫∂∆πµΩ²³½¼¾…–—«»‹›“”‘’'
def symline():
    r=random.random()
    if r<.3: return f'{random.choice(S)} {wd()}'
    if r<.42: return f'{wd(1,1)} {random.choice("→←↔⇒")} {wd(1,1)} {random.choice("→←")} {wd(1,1)}'
    if r<.55: return ' '.join(f'{random.choice(CUR)}{random.randint(1,9999)}' for _ in range(random.randint(1,4)))
    if r<.62: return '★'*(k:=random.randint(1,5))+'☆'*(5-k)+f' {random.randint(10,50)/10}'
    if r<.75: return f'{random.choice("xyabn")}{random.choice("²³")} {random.choice("≤≥≠≈±×÷")} {random.randint(1,99)}{random.choice(["°C"," µm","%"," kΩ",""])}'
    return f'{wd(1,2)}{random.choice(["",""," "])}{random.choice(MISC)} {wd(1,2).lower()}'
code=[l.strip() for f in glob.glob(sys.argv[4]+'/**/*',recursive=True) if f.endswith(('.swift','.py','.c','.sh')) for l in open(f,errors='ignore') if 12<len(l.strip())<80 and l.isascii()]
n=int(sys.argv[1]); out=[]
for _ in range(n):
    r=random.random()
    if r<.17: k,t='standard',keyline()
    elif r<.31: k,t='standard',symline()
    elif r<.42: k,t='standard',random.choice(code)
    elif r<.60: t=random.choice(C['vi']); k='standard'; t=t.upper() if random.random()<.15 else t
    else:
        l=random.choice([x for x in KIND if x in C and C[x] and x!='vi']) if random.random()<.75 else 'en'; k,t=KIND[l],random.choice(C[l])
        foreign=sum(ord(c)>0x36f and c.isalpha() for c in t)
        if k!='standard' and foreign<4: continue
        if k=='standard' and l not in('zh','ja') and foreign and max(ord(c) for c in t)<0x1e00: continue
    out.append((k,t))
# five lines on a page share a kind, so each picture is in one font and one script
g={}; [g.setdefault(k,[]).append((k,t)) for k,t in out]; pages=[v[i:i+5] for v in g.values() for i in range(0,len(v)-4,5)]; random.shuffle(pages)
json.dump([x for p in pages for x in p],open(sys.argv[3],'w'),ensure_ascii=False); print(len(pages)*5,{k:len(v) for k,v in g.items()})
