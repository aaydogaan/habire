"""Build assets/foods.json from direct.txt (USDA / OFF entries), recipes.txt (ingredient recipes), ingredients.txt.
Run: python -I usda.py ; python -I build.py ; python -I validate.py --publish   (validates out.json, then atomically replaces assets/foods.json)"""
import csv,json,os,re,sys
H=os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0,H); sys.stdout.reconfigure(encoding='utf8')
from off_lib import load,fold as _f
def fold(s): return re.sub(r'[^a-z0-9]+',' ',_f(s)).strip()
U={}
for l in open(f'{H}/raw/usda/compact.tsv',encoding='utf8'):
    a=l.rstrip('\n').split('\t'); U.setdefault(a[1],(a[2],[float(x) for x in a[3:7]],float(a[7])))
O=load(); OB={r['code']:r for r in O}
errs=[]
def medoid(q):
    q=q.replace('/','|')
    inc=[w for w in q.split() if w[0]!='-']; exc=[w[1:] for w in q.split() if w[0]=='-']
    m=[r for r in O if all(re.search(w,r['f']) for w in inc) and not any(re.search(w,r['f']) for w in exc)]
    if len(m)<3: raise KeyError(f'OFF pool too small ({len(m)}): {q}')
    from statistics import median
    md={c:median(r[c] for r in m) for c in 'kpyh'}
    b=min(m,key=lambda r:abs(r['k']-md['k'])/9+abs(r['p']-md['p'])+abs(r['y']-md['y'])+abs(r['h']-md['h']))
    return [b[c] for c in 'kpyh'],f"OFF medoid of {len(m)}: {b['code']} {b['n']}"
def spec(s):
    s=s.strip()
    if s.startswith('o?'): return (*medoid(s[2:]),'off')
    if s[0]=='o': r=OB[s[1:]]; return [r[c] for c in 'kpyh'],f"OFF {r['code']} {r['b']} {r['n']}",'off'
    if s[0] in 's~': d=U[s[1:]]; return d[1],f"FDC {s[1:]} {d[0]}"+(' [PROXY]' if s[0]=='~' else ''),'usda'
    raise KeyError(s)
ING={}
for l in open(f'{H}/ingredients.txt',encoding='utf8'):
    l=l.strip()
    if not l or l[0]=='#': continue
    k,v=l.split('=',1)
    try: ING[k]=spec(v)
    except KeyError as e: errs.append(f'ingredient {k}: {e}')
def recipe(s):
    body,w=s.split('>'); t=[0]*4; raw=0
    for part in body.split(','):
        k,g=part.split(); g=float(g); raw+=g
        v=ING[k][0]; t=[a+b*g/100 for a,b in zip(t,v)]
    w=w.strip(); W=raw*float(w[1:]) if w[0]=='x' else float(w)
    if W>raw*1.02: errs.append(f'yield above raw mass: {s}')
    return [100*x/W for x in t],W
UN={'a':'adet','d':'dilim','k':'kaşık','tk':'tatlı kaşığı','ck':'çay kaşığı','kp':'kepçe','t':'tabak','ks':'kase','p':'porsiyon','b':'bardak','f':'fincan','ku':'kutu','si':'şişe','pk':'paket','av':'avuç','top':'top','kr':'kare','ss':'şiş','dbl':'duble','kad':'kadeh','olc':'ölçek','slk':'salkım'}
SUF=[('corbasi','corba'),('koftesi','kofte'),('tursusu','tursu'),('boregi','borek'),('salatasi','salata'),('kebabi','kebap'),('kebabi','kebab'),('tatlisi','tatli'),('pilavi','pilav'),('dolmasi','dolma'),('sarmasi','sarma'),('kizartmasi','kizartma'),('ezmesi','ezme'),('peyniri','peynir'),('ekmegi','ekmek'),('suyu','su'),('receli','recel'),('yahnisi','yahni'),('kavurmasi','kavurma'),('musakkasi','musakka'),('haslamasi','haslama'),('tavasi','tava'),('izgarasi','izgara'),('dondurmasi','dondurma'),('keki','kek'),('kurabiyesi','kurabiye'),('pidesi','pide'),('yemegi','yemek'),('sosu','sos'),('cayi','cay'),('sutu','sut'),('yagi','yag'),('graten','garten'),('helvasi','helva'),('mantisi','manti'),('cipsi','cips'),('makarnasi','makarna'),('graniti','granit'),('muhallebisi','muhallebi'),('baklavasi','baklava'),('durumu','durum'),('doneri','doner'),('burgeri','burger')]
DROP={l.strip() for l in open(f'{H}/drop.txt',encoding='utf8') if l[0]!='#'}
F=[]; CL={}; rec_out=[]
def read(fn):
    cat=None
    for n,l in enumerate(open(f'{H}/{fn}',encoding='utf8'),1):
        l=l.strip()
        if not l or l[0]=='#': continue
        if l[0]=='@': cat=l[1:]; continue
        p=[x.strip() for x in l.split('|')]
        if len(p) not in (4,5): errs.append(f'{fn}:{n} fields: {l}'); continue
        yield fn,n,cat,p+['']*(5-len(p))
for fn,n,cat,(name,al,sp,un,fl) in list(read('direct.txt'))+list(read('recipes.txt'))+list(read('ekler.txt'))+list(read('ekmekarasi.txt'))+list(read('marka.txt')):
    try:
        if '>' in sp: v,W=recipe(sp); src='recipe'; o=f'yield {W:.0f} g: {sp}'
        else: v,o,src=spec(sp)
    except (KeyError,ValueError) as e: errs.append(f'{fn}:{n} {name}: {e!r}'); continue
    units=[]
    for u in un.split():
        m=re.fullmatch(r'([a-z]+?)(\d+)',u)
        if not m or m[1] not in UN: errs.append(f'{fn}:{n} unit {u}'); continue
        units.append([UN[m[1]],int(m[2])])
    i=fold(name).replace(' ','-'); al=[fold(a) for a in al.split(',') if a.strip()]
    v=[max(0,x) for x in v]
    f=dict(id=i,n=name,a=list(dict.fromkeys([fold(name)]+al)),c=cat,k=round(v[0]),p=round(v[1],1),y=round(v[2],1),h=round(v[3],1),u=units,t=int('t' in fl),s=src)
    f['_o']=o; f['_x']='x' in fl; F.append(f)
    for a in f['a']:
        if a in CL: errs.append(f'alias clash "{a}": {name} / {CL[a]}')
        else: CL[a]=name
BY={f['n']:f for f in F}
for l in open(f'{H}/typos.txt',encoding='utf8'):
    if '=' not in l or l[0]=='#': continue
    c,ts=l.strip().split('=',1)
    if c not in CL: errs.append(f'typo target missing: {c}'); continue
    for t in map(fold,ts.split(',')):
        if t not in CL: CL[t]=CL[c]; BY[CL[c]]['a'].append(t)
        elif CL[t]!=CL[c]: errs.append(f'typo "{t}" already belongs to {CL[t]}')
for f in F:
    for a in f['a']:
        if a in DROP: errs.append(f'dropped alias still used: {a} ({f["n"]})')
for f in F:   # soft aliases: dropped silently when already taken
    ext=[]
    for a in f['a']:
        for x,y in SUF:
            if re.search(x+r'\b',a): ext.append(re.sub(x+r'\b',y,a))
        if ' ' in a and len(a)<=22: ext.append(a.replace(' ',''))
    for e in ext:
        if e not in CL and e not in DROP and len(e)>2: CL[e]=f['n']; f['a'].append(e)
if errs: print(len(errs),'ERRORS'); print('\n'.join(errs[:80])); sys.exit(1)
with open(f'{H}/out.json','w',encoding='utf8',newline='\n') as o:
    o.write('{"version":1,"foods":[\n'+',\n'.join(json.dumps({k:v for k,v in f.items() if k[0]!='_'},ensure_ascii=False,separators=(',',':')) for f in F)+'\n]}\n')
with open(f'{H}/origins.tsv','w',encoding='utf8',newline='\n') as o:
    for f in F: o.write('\t'.join([f['id'],f['s'],str(int(f['_x'])),f['_o']])+'\n')
from collections import Counter
print(len(F),Counter(f['c'] for f in F),Counter(f['s'] for f in F),'proxy',sum('PROXY' in f['_o'] for f in F),'aliases',len(CL))
