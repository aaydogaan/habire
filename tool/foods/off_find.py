"""Search helper: python -I off_find.py "regex;regex" [n]"""
import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); sys.stdout.reconfigure(encoding='utf8')
from off_lib import *
R=load(); n=int(sys.argv[2]) if len(sys.argv)>2 else 6
for q in sys.argv[1].split(';'):
    m=sorted([r for r in R if re.search(r'\b(?:'+q+')',r['f']+' ')],key=lambda r:-r['scan'])[:n]
    print('#',q,'; '.join(f"{r['code']} {r['b'][:9]}:{r['n'][:30]} {r['q'][:7]} {r['k']:.0f}/{r['p']:.0f}/{r['y']:.0f}/{r['h']:.0f}" for r in m))
