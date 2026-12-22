"""Step 2b. More lines to draw, with hearts, stars, notes and arrows between words. Reads decor.txt, writes decor.json."""
import json,random,sys
random.seed(11); D=[c for c in open('decor.txt').read()]; C={l:json.load(open(f'corpus/{l}.json')) for l in('en','fr','de')}
box=set('╰╭╮╯─│━┃═║╔╗╚╝┌┐└┘├┤┊┆'); deco=[c for c in D if c not in box]; words=[w for t in C['en'] for w in t.split() if w.isalpha() and len(w)>2]
W=lambda a,b:' '.join(random.sample(words,random.randint(a,b))); pop=list('⋆˚｡⊹₊⁺♡♥❀✿✧✦✩꩜𖦹𓏲𝄢𝄞♪♫☾☽☁꒰꒱ʚɞღᯓ༄ᰔ𐙚‧°⟡❥⤷')*3
F=['src','main.swift','README.md','docs','index.html','assets','lib','package.json','tests','config.yml','build.sh','img_01.png']
def run(n): return (random.choice(['',' ']) ).join(random.choice(pop if random.random()<.6 else deco) for _ in range(n))
def line():
    r=random.random()
    if r<.30: a=run(random.randint(1,4)); return f'{a} {W(1,3)} {a[::-1] if random.random()<.5 else run(random.randint(1,4))}'
    if r<.45: return run(random.randint(3,9))
    if r<.55: return ' | '.join(run(random.randint(2,5)) for _ in range(3))
    if r<.68: return f'{random.choice(deco)} {W(1,4)}'
    if r<.80: return random.choice(['├── ','└── ','│   ├── ','│   └── ','    └── ']) .lstrip()+random.choice(F)
    if r<.85: return random.choice(['╭','╰','┌','└','╔','╚'])+random.choice('─━═')*random.randint(2,5)+f' {W(1,2)} '+random.choice('─━═')*random.randint(2,5)+random.choice('╮╯┐┘╗╝')
    if r<.92: return f'{random.choice("ABxypq")} {random.choice("∈∉⊂⊆∪∩∧∨⊕⇔⇒∀∃≡")} {random.choice("BCyzqr")} {random.choice("∴∵⇒⇔")} {W(1,1)}'
    return f'{W(1,3)} {random.choice(deco)}{random.choice(["",str(random.randint(1,99))])}'
L=[('standard',line()) for _ in range(3500)]; json.dump(L,open('decor.json','w'),ensure_ascii=False); print(L[0][1],'|',L[5][1],'|',L[9][1])
