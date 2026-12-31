"""Checks out.json; with --publish moves it to assets/foods.json when clean. Exit code 1 on any error. Run: python -I validate.py"""
import json,os,re,sys
sys.stdout.reconfigure(encoding='utf8'); H=os.path.dirname(os.path.abspath(__file__))
D=json.load(open(f'{H}/out.json',encoding='utf8')); F=D['foods']; E=[]
O={}
for l in open(f'{H}/origins.tsv',encoding='utf8'):
    a=l.rstrip('\n').split('\t'); O[a[0]]=(a[2]=='1',a[3])
CATS='kahvalti corba et tavuk balik sebze bakliyat pilav hamur salata fastfood meyve kuruyemis sut tatli atistirmalik icecek sos malzeme marka'.split()
R={'adet':(1,650),'dilim':(2,300),'kaşık':(3,45),'tatlı kaşığı':(1,15),'çay kaşığı':(0.5,8),'kepçe':(80,150),'tabak':(80,400),'kase':(10,400),'porsiyon':(10,500),'bardak':(8,500),'fincan':(30,250),'kutu':(50,500),'şişe':(200,500),'paket':(10,500),'avuç':(10,80),'top':(40,70),'kare':(4,160),'şiş':(20,150),'duble':(40,100),'kadeh':(80,200),'ölçek':(20,40),'salkım':(80,300)}
T=str.maketrans('ıİşŞçÇğĞöÖüÜâÂîÎûÛéÉè','iissccggoouuaaiiuueee')
fold=lambda s:re.sub(r'\s+',' ',re.sub(r'[^a-z0-9]+',' ',s.translate(T).lower())).strip()
ids={}; al={}; names={}
if D.get('version')!=1: E.append('version')
for f in F:
    i=f.get('id')
    if set(f)!=set('id n a c k p y h u t s'.split()): E.append(f'{i} fields'); continue
    if i in ids: E.append(f'dup id {i}')
    ids[i]=f
    if not re.fullmatch(r'[a-z0-9]+(-[a-z0-9]+)*',i): E.append(f'bad id {i}')
    if f['n'] in names: E.append(f'dup name {f["n"]}')
    names[f['n']]=1
    if f['c'] not in CATS: E.append(f'{i} cat {f["c"]}')
    if f['s'] not in('usda','recipe','off') or f['t'] not in(0,1): E.append(f'{i} s/t')
    if f['a'][0]!=fold(f['n']): E.append(f'{i} folded name missing: {fold(f["n"])}')
    for a in f['a']:
        if a!=fold(a) or not a: E.append(f'{i} alias not folded: {a!r}')
        if a in al: E.append(f'alias clash {a}: {i} / {al[a]}')
        al[a]=i
    k,p,y,h=(f[x] for x in 'kpyh')
    if not(0<=k<=902 and min(p,y,h)>=0 and p+y+h<=101.5): E.append(f'{i} macro range {k} {p} {y} {h}')
    e=4*p+9*y+4*h
    if abs(k-e)>max(25,.2*k) and not O[i][0]: E.append(f'{i} energy k={k} calc={e:.0f} p{p} y{y} h{h} [{O[i][1][:60]}]')
    if not 1<=len(f['u'])<=4: E.append(f'{i} units count')
    if len({u for u,_ in f['u']})!=len(f['u']): E.append(f'{i} duplicate unit')
    for u,g in f['u']:
        if u not in R or not R[u][0]<=g<=R[u][1]: E.append(f'{i} unit {u} {g}')
for i in O:
    if O[i][0] and i in ids:
        f=ids[i]; e=4*f['p']+9*f['y']+4*f['h']
        if abs(f['k']-e)<=max(25,.2*f['k']): print('note: exception flag not needed:',i)
# treat flags
YES='baklava kola cips sutlu-cikolata lokum sutlac kunefe dondurma gofret nutella limonata gazoz halley pasta kek biskuvi jelibon'.split()
NO='yumurta ekmek ayran pilav kornison elma sut yogurt tavuk mercimek su cay ceviz muz hurma kola-zero soda peynir raki'.split()
for t,w in((YES,1),(NO,0)):
    for x in t:
        j=al.get(x.replace('-',' '))
        if not j: E.append(f'treat probe unresolved {x}')
        elif ids[j]['t']!=w: E.append(f'treat flag {x} -> {j}')
for f in F:
    if f['c'] in('tatli',) and not f['t']: print('note: dessert without treat flag:',f['n'])
T=[t.strip() for l in open(f'{H}/terms.txt',encoding='utf8') for t in l.split(',') if t.strip()]
miss=[t for t in T if t not in al]
if len(set(T))<250: E.append('term list too short')
if miss: E.append('unresolved everyday terms: '+', '.join(miss))

# Spot check: general-knowledge kcal range per 100 g/ml for well-known foods (not copied from any table)
SPOT="""yumurta 140 160;ekmek 250 285;simit 280 330;beyaz peynir 210 310;kasar 310 380;siyah zeytin 200 370;bal 295 330;tereyagi 710 760;sucuk 350 470;menemen 80 140
mercimek corbasi 45 80;ezogelin 45 80;kofte 210 290;adana kebap 230 310;doner 200 290;lahmacun 190 260;iskender 170 240;tavuk gogsu 150 175;somon 180 230;hamsi 210 290
pilav 150 200;bulgur pilavi 115 165;makarna 140 170;manti 130 210;kuru fasulye 90 140;nohut 100 160;karniyarik 110 180;yaprak sarma 160 220;su boregi 230 300;cacik 30 65
baklava 400 480;sutlac 110 150;kunefe 320 400;lokum 320 390;cips 500 560;sutlu cikolata 520 570;ayran 25 45;yogurt 55 75;sut 58 68;kola 38 45
raki 220 260;bira 38 48;muz 85 95;elma 48 65;karpuz 26 34;ceviz 640 700;findik 600 660;zeytinyagi 880 900;patates kizartmasi 270 330;humus 180 260;kornison tursu 8 25;pizza 240 290;cay 0 2;protein tozu 350 420"""
for x in re.split(r'[;\n]',SPOT):
    m=re.match(r'(.+) (\d+) (\d+)$',x)
    if m[1] not in al: E.append('spot unresolved '+m[1]); continue
    f=ids[al[m[1]]]
    if not int(m[2])<=f['k']<=int(m[3]): E.append(f'spot {m[1]} -> {f["n"]} {f["k"]} expected {m[2]}-{m[3]}')
from collections import Counter
print(len(F),'foods',len(al),'aliases',len(set(T)),'terms'); print(dict(Counter(f['c'] for f in F))); print(dict(Counter(f['s'] for f in F)))
if E: print(len(E),'ERRORS'); print('\n'.join(E)); sys.exit(1)
print('OK')
if '--publish' in sys.argv: os.replace(f'{H}/out.json',f'{H}/../../assets/foods.json'); print('published')
