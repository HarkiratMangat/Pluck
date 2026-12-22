"""Step 1. Collects short sentences in many languages from Wikipedia, slowly, into corpus/. Text is CC BY-SA 4.0 and is not shipped."""
import os,time,json,urllib.request,urllib.parse,concurrent.futures as cf,re,random
L='en fr de es pl cs tr vi ro it pt nl sv hu zh ja ko ru uk bg sr el ar fa ur he hi mr th ta te pa bn gu ka hy'.split()
def get(l,k):
    u=f'https://{l}.wikipedia.org/w/api.php?'+urllib.parse.urlencode(dict(action='query',format='json',generator='random',grnnamespace=0,grnlimit=20,prop='extracts',explaintext=1,exintro=1,exlimit=20))
    try: d=json.load(urllib.request.urlopen(urllib.request.Request(u,headers={'User-Agent':'pluck-teach/1.0 (https://github.com/HarkiratMangat/Pluck)'}),timeout=20))
    except Exception as e: time.sleep(8); return []
    return [p.get('extract','') for p in d.get('query',{}).get('pages',{}).values()]
def one(l):
    t=[]
    for k in range(14 if l in('en','vi') else 7): t+=get(l,k); time.sleep(1.1)
    out=[]
    for x in t:
        for par in x.split('\n'):
            par=re.sub(r'\s+',' ',par).strip()
            if len(par)<12: continue
            step=22 if l in('zh','ja') else 46
            if l in('zh','ja','th'): out+=[par[i:i+step] for i in range(0,len(par)-6,step)][:8]
            else:
                w=par.split(' '); cur=''
                for a in w:
                    if len(cur)+len(a)>random.randint(20,60): out.append(cur); cur=a
                    else: cur=(cur+' '+a).strip()
                if len(cur)>8: out.append(cur)
    random.shuffle(out); out=[o for o in out if 5<len(o)<80][:900 if l in('en','vi') else 420]
    json.dump(out,open(f'corpus/{l}.json','w'),ensure_ascii=False); return l,len(out)
random.seed(4); os.makedirs('corpus',exist_ok=True)
for l in L:
    if not os.path.exists(f'corpus/{l}.json') or len(json.load(open(f'corpus/{l}.json')))<200: print(one(l),flush=True)
