"""Load filtered OFF rows with sane nutrition. Fibre is separate on Turkish labels (carbs = available carbs)."""
import csv,os,re,sys
csv.field_size_limit(10**8)
H=os.path.dirname(os.path.abspath(__file__))
T=str.maketrans('ıİşŞçÇğĞöÖüÜâÂîÎûÛéêñèÉà','iIsScCgGoOuUaAiIuUeeneEa')
def fold(s): return re.sub(r'\s+',' ',re.sub(r'[^a-z0-9%.]+',' ',s.translate(T).lower())).strip()
def fl(x):
    try: return float(x)
    except: return None
def load():
    out=[]
    for r in csv.DictReader(open(os.path.join(H,'raw/off/turkey.tsv'),encoding='utf8'),delimiter='\t',quoting=csv.QUOTE_NONE):
        k,p,y,h=(fl(r[c]) for c in('energy-kcal_100g','proteins_100g','fat_100g','carbohydrates_100g'))
        if k is None and fl(r['energy_100g']): k=fl(r['energy_100g'])/4.184
        if None in (k,p,y,h) or not r['product_name']: continue
        fib=fl(r['fiber_100g']) or 0; alc=fl(r['alcohol_100g']) or 0
        if min(k,p,y,h)<0 or k>902 or p+y+h>102: continue
        e=4*p+9*y+4*h+2*fib
        if abs(k-e)>max(12,.15*k) and not alc: continue
        out.append(dict(code=r['code'],n=r['product_name'],b=r['brands'],q=r['quantity'],ss=r['serving_size'],k=k,p=p,y=y,h=h,scan=int(fl(r['unique_scans_n']) or 0),f=fold(r['brands']+' '+r['product_name']),cat=r['categories_tags']))
    return out
