import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from off_lib import *; from statistics import median as md
R=load(); M=int(sys.argv[1])
for q in sys.stdin.read().split('\n'):
    if not q.strip(): continue
    inc=[w for w in q.split() if w[0]!='-']; exc=[w[1:] for w in q.split() if w[0]=='-']
    m=[r for r in R if all(re.search(w,r['f']) for w in inc) and not any(re.search(w,r['f']) for w in exc)]
    if not m: print('##',q,'NONE'); continue
    print('##',q,len(m),'med',*[round(md(r[c] for r in m),1) for c in 'kpyh'])
    for r in sorted(m,key=lambda r:-r['scan'])[:M]: print('  ',r['code'],(r['b'][:14]+'|'+r['n'][:44]+'|'+r['q'][:12]),round(r['k']),r['p'],r['y'],r['h'],r['scan'])
