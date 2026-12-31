"""Compact USDA lookup: raw/usda/*.csv -> raw/usda/compact.tsv  (src,fdc_id,desc,kcal,p,f,c,fiber,alcohol,water)"""
import csv,os
H=os.path.dirname(os.path.abspath(__file__)); R=os.path.join(H,'raw','usda')
N={'sr_legacy':dict(k='1008',p='1003',y='1004',h='1005',fib='1079',alc='1018',w='1051'),
   'survey':dict(k='208',p='203',y='204',h='205',fib='291',alc='221',w='255'),
   'foundation':dict(k='1008',p='1003',y='1004',h='1005',fib='1079',alc='1018',w='1051')}
with open(os.path.join(R,'compact.tsv'),'w',encoding='utf8',newline='\n') as o:
    for d,n in N.items():
        want={'sr_legacy':'sr_legacy_food','survey':'survey_fndds_food','foundation':'foundation_food'}[d]
        fd={r['fdc_id']:r['description'] for r in csv.DictReader(open(f'{R}/{d}/food.csv',encoding='utf8')) if r['data_type']==want}
        inv={v:k for k,v in n.items()}; inv.update({'2048':'k2','2047':'k3'}) if d=='foundation' else None
        v={}
        for r in csv.DictReader(open(f'{R}/{d}/food_nutrient.csv',encoding='utf8')):
            if r['fdc_id'] in fd and r['nutrient_id'] in inv: v.setdefault(r['fdc_id'],{})[inv[r['nutrient_id']]]=float(r['amount'] or 0)
        for i,x in v.items():
            k=x.get('k',x.get('k2',x.get('k3')))
            if k is None or 'p' not in x or 'y' not in x: continue
            o.write('\t'.join([d,i,fd[i].replace('\t',' ')]+[str(x.get(q,0) if q!='k' else k) for q in ('k','p','y','h','fib','alc','w')])+'\n')
        print(d,len(v))
