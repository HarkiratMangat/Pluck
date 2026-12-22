"""Step 5. Teaches the last layer new letters and symbols, leaving every other letter as published, and trains the script
detector. Takes about a minute.

    train.py <features>[,<more>] <crops>[,<more>] <published dict.txt> [epochs]

decor.txt in the working folder lists decorative symbols. PENALTY (default 3) is how clearly they have to win: without it
they turn up in place of ordinary letters. The shipped models use 2.
"""
import torch,numpy as np,json,sys,time,unicodedata,math
out,name,dic=sys.argv[1:4]; EP=int(sys.argv[4]) if len(sys.argv)>4 else 14
torch.manual_seed(0); torch.set_num_threads(5)
h=np.load(f'{sys.argv[1].split(",")[0]}-head.npz'); W=torch.tensor(h['W']).float(); b=torch.tensor(h['b']).float()   # D x C
chars=['']+open(dic).read().split('\n')+[' ']; assert len(chars)==W.shape[1],(len(chars),W.shape)
parts=name.split(','); outs=out.split(','); out=outs[0]
idx=sum((json.load(open(q+'.json')) for q in parts),[]); F=np.concatenate([np.load(f'{q}-F.npy') for q in outs]); T=np.concatenate([np.load(f'{q}-T.npy') for q in outs]); O=np.concatenate([[0],np.cumsum(T)[:-1]])
FOLD={'µ':'μ'} if 'µ' not in chars else {}
VI=''.join(chr(c) for c in range(0x1EA0,0x1EFA)); SYM='⌘⌥⇧⌃⎋⌫⌦⏎↩⇥⇤⇪✓✔✗✘☐☑☒★☆●○◆■□▲▼•→←↑↓↔⇒↗₹₩₿€£¥₽₺₫†‡§¶©®™°±×÷≤≥≠≈∞√∑∫∂∆πΩ²³½¼¾‹›µ'
import os
if os.path.exists('decor.txt'): SYM=SYM+''.join(c for c in open('decor.txt').read() if c not in SYM)
new=[c for c in VI+SYM if c not in chars]; allc=chars+new; I={c:i for i,c in enumerate(allc)}
tune=sorted({I[c] for c in VI+SYM}); print('new',len(new),'tuned',len(tune))
def label(t):
    t=unicodedata.normalize('NFC',t); r=[]
    for c in t:
        c=FOLD.get(c,c)
        if c not in I: return None
        r.append(I[c])
    return r
std=[i for i,(k,t,_,_) in enumerate(idx) if k=='standard' and (l:=label(t)) and len(l)*1.0+sum(a==b for a,b in zip(l,l[1:]))<=T[i]]
rng=np.random.default_rng(0); rng.shuffle(std); nval=max(200,len(std)//12); val,tr=std[:nval],std[nval:]
# Classes that can matter here: blank, everything in the labels, and what the untouched head already says on these lines.
use={0,len(chars)-1}|set(tune)
for i in std: use|=set(label(idx[i][1]))
for i in std[:2500]:
    f=torch.tensor(np.array(F[O[i]:O[i]+T[i]])).float(); use|=set((f@W+b).topk(4,1).indices.flatten().tolist())
use=sorted(use); pos={c:k for k,c in enumerate(use)}; print('classes',len(use),'train',len(tr),'val',len(val))
nW=torch.zeros(W.shape[0],len(allc)); nW[:,:W.shape[1]]=W; nb=torch.full((len(allc),),float(b.median())-3); nb[:len(b)]=b
letters=[I[c] for c in 'aeiou']; 
for c in new:   # start a new letter from the plain one it is built on
    base=unicodedata.normalize('NFD',c)[0]; cand=unicodedata.normalize('NFC',''.join(unicodedata.normalize('NFD',c)[:2]))
    s=cand if cand in chars else base if base in chars else None
    if s: nW[:,I[c]]=W[:,I[s]]; nb[I[c]]=b[I[s]]-1.5
A=nW[:,use]; B=nb[use]; tp=torch.tensor([pos[c] for c in tune]); w=torch.nn.Parameter(A[:,tp].clone()); bb=torch.nn.Parameter(B[tp].clone()); w0,b0=w.detach().clone(),bb.detach().clone()
def batch(ids):
    m=max(T[i] for i in ids); X=torch.zeros(len(ids),m,W.shape[0])
    for k,i in enumerate(ids): X[k,:T[i]]=torch.tensor(np.array(F[O[i]:O[i]+T[i]])).float()
    L=[[pos[c] for c in label(idx[i][1])] for i in ids]; return X,L
def logits(X): 
    Z=X@A+B; return Z.index_copy(2,tp,X@w+bb)
def evaluate(ids,base=False):
    from rapidfuzz.distance import Levenshtein as Lv
    d=l=0; sd=sl=0; bad=[]
    with torch.no_grad():
        for s in range(0,len(ids),64):
            q=ids[s:s+64]; X,L=batch(q); Z=X@A+B if base else logits(X)
            if base: Z[:,:,[pos[I[c]] for c in new]]=-1e9
            a=Z.argmax(2)
            for k,i in enumerate(q):
                r=a[k,:T[i]].tolist(); p=[c for j,c in enumerate(r) if c!=0 and (j==0 or r[j-1]!=c)]
                e=Lv.distance(p,L[k]); d+=e; l+=len(L[k])
                hot=any(c in tune for c in label(idx[i][1])); 
                if not hot: sd+=e; sl+=len(L[k])
                if e and not base: bad.append((idx[i][1],''.join(allc[use[c]] for c in p)))
    return 100*d/l,100*sd/max(sl,1),bad
print('before: all %.2f%%  plain lines %.2f%%'%evaluate(val,True)[:2])
opt=torch.optim.Adam([{'params':[w],'lr':0.004},{'params':[bb],'lr':0.02}]); ctc=torch.nn.CTCLoss(blank=0,zero_infinity=True); N=EP*(len(tr)//48); step=0; t0=time.time()
for ep in range(EP):
    order=sorted(tr,key=lambda i:T[i]+rng.integers(0,12)); bs=[order[k:k+48] for k in range(0,len(order)-47,48)]; rng.shuffle(bs)
    for q in bs:
        for g,lr in zip(opt.param_groups,(0.004,0.02)): g['lr']=lr*0.5*(1+math.cos(math.pi*step/N))
        X,L=batch(list(q)); Z=logits(X).log_softmax(2).transpose(0,1)
        loss=ctc(Z,torch.tensor(sum(L,[])),torch.tensor([T[i] for i in q]),torch.tensor([len(x) for x in L]))
        loss=loss+2e-3*((w-w0)**2).sum(0).mean(); opt.zero_grad(); loss.backward(); opt.step(); step+=1
    if ep%3==2 or ep==EP-1: a,p,bad=evaluate(val); print(f'epoch {ep+1} loss {loss.item():.3f} val {a:.2f}% plain {p:.2f}%  {time.time()-t0:.0f}s',flush=True)
for x in bad[:14]: print('  ',x)
fW=nW.clone(); fb=nb.clone(); fW[:,tune]=w.detach(); fb[tune]=bb.detach()
# Decorations have to win clearly, or they turn up in place of ordinary letters.
PENALTY=float(os.environ.get('PENALTY','3')); rare=[I[c] for c in (open('decor.txt').read() if os.path.exists('decor.txt') else '') if c in I]+[I[c] for c in '☑☒☐↗' if c in I]; fb[rare]-=PENALTY
# Which script is a line in? One linear layer on the average of the features.
kinds=['standard']+sorted({k for k,*_ in idx}-{'standard'}); K={k:i for i,k in enumerate(kinds)}
M=torch.stack([torch.tensor(np.array(F[o:o+t])).float().mean(0) for o,t in zip(O,T)]); y=torch.tensor([K[k] for k,*_ in idx]); p=torch.randperm(len(y)); v=p[:len(p)//8]; r=p[len(p)//8:]
mu,sd=M[r].mean(0),M[r].std(0)+1e-3; Mn=(M-mu)/sd; cw=torch.nn.Linear(M.shape[1],len(kinds)); o2=torch.optim.AdamW(cw.parameters(),lr=0.01,weight_decay=0.05)
for e in range(400):
    l=torch.nn.functional.cross_entropy(cw(Mn[r]),y[r],label_smoothing=0.02); o2.zero_grad(); l.backward(); o2.step()
with torch.no_grad():
    P=cw(Mn[v]).softmax(1); a=P.argmax(1); print('script accuracy %.2f%%'%(100*(a==y[v]).float().mean()),'standard taken for another: %.2f%%'%(100*((a!=0)&(P.max(1).values>.6)&(y[v]==0)).float().sum()/(y[v]==0).sum()))
    for i in range(len(kinds)): 
        s=y[v]==i; miss=[(kinds[j],int(((a==j)&s).sum())) for j in range(len(kinds)) if j!=i and ((a==j)&s).sum()]; print('  ',kinds[i],int(s.sum()),miss,end=';')
    CW=(cw.weight/sd).T; Cb=cw.bias-(cw.weight*(mu/sd)).sum(1)
np.savez(f'{out}-new.npz',W=fW.numpy(),b=fb.numpy(),SW=CW.numpy(),Sb=Cb.numpy()); json.dump(dict(chars=allc[1:-1-len(new)] ,new=new,kinds=kinds),open(f'{out}-new.json','w'),ensure_ascii=False)
