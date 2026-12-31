import sys,os; sys.path.insert(0,os.path.dirname(os.path.abspath(__file__))); sys.stdout.reconfigure(encoding='utf8')
from off_lib import *
R=load(); seen=set()
B=dict(x.rsplit(':',1) for x in sys.argv[1].split(','))
for b,n in B.items():
    m=[r for r in R if (' '+b+' ') in ' '+fold(r['b'].replace(',',' '))+' ' or (not r['b'] and r['f'].startswith(b+' '))]
    m.sort(key=lambda r:-r['scan']); c=0
    print('#',b,len(m))
    for r in m:
        nm=fold(r['n'])
        if nm in seen or len(nm)<4 or not re.match('[a-z0-9]',nm): continue
        seen.add(nm); c+=1
        if c>int(n): break
        print(r['code'],r['n'][:36],r['q'][:8],round(r['k']),*(round(r[x],1) for x in 'pyh'),sep='|')
