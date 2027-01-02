"""Learns to tell the languages of code apart, and writes Sources/PluckCore/Forms/LanguageTable.swift.
languages.py folder: fetches open source projects into that folder (230 MB) and counts which signs and words each language uses.
It learns from some projects and is tried on others, so that it can't just know them by heart. None of their code ends up in Pluck, only how often
a sign is used. The same signs are looked for in Language.swift: change both or neither."""
import collections, json, math, os, random, re, subprocess, sys, tarfile, textwrap
LEARN = ['psf/requests', 'pallets/flask', 'expressjs/express', 'mrdoob/stats.js', 'jashkenas/underscore', 'colinhacks/zod', 'vuejs/pinia', 'Alamofire/Alamofire', 'vapor/vapor', 'google/gson', 'square/retrofit', 'square/okio', 'InsertKoinIO/koin', 'redis/redis', 'jqlang/jq', 'fmtlib/fmt', 'catchorg/Catch2', 'JamesNK/Newtonsoft.Json', 'DapperLib/Dapper', 'gin-gonic/gin', 'spf13/cobra', 'BurntSushi/ripgrep', 'serde-rs/serde', 'sinatra/sinatra', 'jekyll/jekyll', 'guzzle/guzzle', 'slimphp/Slim', 'nvm-sh/nvm', 'acmesh-official/acme.sh', 'jOOQ/sakila', 'theory/pgtap', 'h5bp/html5-boilerplate', 'animate-css/animate.css', 'mdn/beginner-html-site-styled', 'necolas/normalize.css']
TEST = ['tornadoweb/tornado', 'axios/axios', 'immerjs/immer', 'onevcat/Kingfisher', 'junit-team/junit4', 'square/moshi', 'libuv/libuv', 'gabime/spdlog', 'serilog/serilog', 'gorilla/mux', 'sharkdp/bat', 'rack/rack', 'Seldaek/monolog', 'pyenv/pyenv', 'datacharmer/test_db', 'mdn/learning-area']
ROOT = os.path.abspath(sys.argv[1]); os.makedirs(ROOT, exist_ok=True); random.seed(7)
for r in LEARN + TEST:
    f = f"{ROOT}/{r.replace('/', '_')}.tgz"
    if not os.path.exists(f): subprocess.run(['curl', '-sfL', '-o', f, f'https://codeload.github.com/{r}/tar.gz/HEAD'], check=True)
EXT={'py':'Python','js':'JavaScript','mjs':'JavaScript','jsx':'JavaScript','ts':'TypeScript','tsx':'TypeScript','swift':'Swift','java':'Java','kt':'Kotlin','c':'C','cpp':'C++','cc':'C++','hpp':'C++','cs':'C#','go':'Go','rs':'Rust','rb':'Ruby','php':'PHP','sh':'Shell','bash':'Shell','sql':'SQL','html':'HTML','htm':'HTML','css':'CSS','json':'JSON','yml':'YAML','yaml':'YAML','md':'Text','rst':'Text','txt':'Text','markdown':'Text'}
CPP={'fmtlib_fmt','catchorg_Catch2','gabime_spdlog'}
def files(kind):
    for r in LEARN if kind=='learn' else TEST:
        n=r.replace('/','_'); t=tarfile.open(f'{ROOT}/{n}.tgz')
        per=collections.Counter()
        ms=[m for m in t if m.isfile() and 200<m.size<300000]; random.shuffle(ms)
        for m in ms:
            e=m.name.rsplit('.',1)[-1].lower(); lang=EXT.get(e)
            if e=='h' : lang='C++' if n in CPP else 'C' if n in('redis_redis','jqlang_jq','libuv_libuv') else None
            if not lang or per[lang]>=(25 if lang=='Text' else 160) or '.min.' in m.name or re.search(r'(vendor|third[-_]party|node_modules|deps|/dist/|fixtures|\.d\.ts|package-lock|locale)',m.name): continue
            try: s=t.extractfile(m).read().decode('utf8')
            except Exception: continue
            if lang=='Text': s=re.sub(r'(?ms)^```.*?^```|^    .*?$|<[^>]+>','',s); s='\n'.join(w for l in s.split('\n') for w in (textwrap.wrap(l,78) or ['']))
            if max(map(len,s.split('\n')))>600: continue
            per[lang]+=1; yield lang,n,s
TOK=re.compile(r'''[A-Za-z_][A-Za-z_0-9]*|//|/\*|<!--|</|/>|=>|->|::|:=|===|!==|==|!=|&&|\|\||\?\.|\?\?|\.\.\.|\.\.|<-|\+=|-=|--|\+\+|[^\sA-Za-z_0-9]''')
STR=re.compile(r'"(?:[^"\\\n]|\\.)*"|\'(?:[^\'\\\n]|\\.)*\'|`[^`\n]*`')
def tokens(s):
    out=set()
    for line in s.split('\n'):
        line=line.strip()
        if not line: continue
        # A comment is prose: only how it begins counts.
        bare=STR.sub(lambda m:m.group()[0]*2,line)
        c=re.match(r'(//|/\*|\*|#(?!\w|!|\[)|--|<!--)',bare)
        if c: out.add('^'+c.group(1)); continue
        t=TOK.findall(bare)
        if not t: continue
        out.add('^'+t[0]); out.add('$'+t[-1])
        for a in t: out.add(a)
        for a,b in zip(t,t[1:]):
            if not(a[0].isalnum() and b[0].isalnum()) or len(t)<12: out.add(a+' '+b)
    return out
def snippets(s,n,k):
    L=[l.rstrip() for l in s.split('\n')]; r=[]
    for _ in range(k*4):
        if len(L)<n+2 or len(r)>=k: break
        i=random.randrange(0,len(L)-n); part=L[i:i+n]; code=[l for l in part if l.strip() and not re.match(r'\s*(//|/\*|\*|#(?!\w|!|\[)|--|<!--|"""|\'\'\')',l)]
        if len(code)>=max(2,n*0.6): r.append('\n'.join(part))
    return r
tr = list(files('learn')); te = list(files('test')); K = 800
L=sorted({l for l,_,_ in tr}); by=collections.defaultdict(list)
for l,r,s in tr: by[l].append((r,s))
cnt={l:collections.Counter() for l in L}; repos=collections.defaultdict(set); num={}
for l in L:
    fs=by[l]; random.shuffle(fs); sn=[]
    per=max(2,2600//len(fs))
    for r,s in fs[:400]:
        for n in (3,5,8,12):
            for x in snippets(s,n,max(1,per//4)): sn.append((r,tokens(x)))
    random.shuffle(sn); sn=sn[:2600]; num[l]=len(sn)
    for r,t in sn:
        for a in t: cnt[l][a]+=1; repos[a].add((l,r))
# Only what more than one project uses, or the names of one project would count as the language.
many={a for a,x in repos.items() if max(collections.Counter(l for l,_ in x).values())>1}
P={l:{a:(cnt[l][a]+.3)/(num[l]+.6) for a in many} for l in L}
def H(q): return 0 if q<=0 or q>=1 else -q*math.log(q)-(1-q)*math.log(1-q)
def info(a): p=[P[l][a] for l in L]; return H(sum(p)/len(p))-sum(map(H,p))/len(p)
V=sorted(many,key=info,reverse=True)[:K]; VS=set(V)
W={l:{a:math.log(P[l][a])-math.log(1-P[l][a]) for a in V} for l in L}; B={l:sum(math.log(1-P[l][a]) for a in V) for l in L}
def score(x,quant=None):
    t=tokens(x)&VS; return sorted(((sum(W[l][a] for a in t)+B[l]*len(t)**0/1,l) for l in L),reverse=True),len(t)
random.seed(3); test=[]
for n in (3,5,10,20):
    c=collections.Counter()
    for l,r,s in te:
        for x in snippets(s,n,2):
            if c[l]<120: c[l]+=1; test.append((n,l,x))
step=0.13; rows=[]; base=dict(B)
for a in V:
    lo=min(W[l][a] for l in L); q=[min(88,round((W[l][a]-lo)/step)) for l in L]
    rows.append((a,''.join(chr(36+x) if 36+x!=92 else '#' for x in q)))
out='''/// What tells languages apart: each sign or word, and how much it speaks for each of them. Written by scripts/languages.py, which counted them in open
/// source projects. The first line of numbers is what each language starts with.
enum LanguageTable {
    static let names = [%s]
    static let start: [Float] = [%s]
    static let step: Float = %s
    /// A letter for each language, from $ upwards, in the order of `names`, and then the sign. # stands for a backslash.
    static let signs = #"""
%s
"""#
}
'''%(', '.join(f'"{l}"' for l in L),', '.join(f'{base[l]-max(base.values()):.1f}' for l in L),step,'\n'.join(w+a for a,w in rows))
open(os.path.join(os.path.dirname(os.path.abspath(__file__)),'../Sources/PluckCore/Forms/LanguageTable.swift'),'w').write(out); print(len(out),'bytes',len(rows),'signs',L)
json.dump([{'lines':m,'lang':l,'text':x} for m,l,x in test],open(ROOT+'/test.json','w')); print('To try it: PluckBench --languages '+ROOT+'/test.json')
