"""Stream the official OFF bulk CSV (gz) on stdin, keep only products sold in Turkey.
curl -sSL https://static.openfoodfacts.org/data/en.openfoodfacts.org.products.csv.gz | python -I off_filter.py raw/off/turkey.tsv"""
import sys, gzip, csv, io
csv.field_size_limit(10**8)
KEEP=['code','product_name','brands','quantity','serving_size','serving_quantity','categories_tags','countries_tags','unique_scans_n','completeness',
'energy-kcal_100g','energy_100g','fat_100g','carbohydrates_100g','proteins_100g','fiber_100g','sugars_100g','alcohol_100g']
f=io.TextIOWrapper(gzip.GzipFile(fileobj=sys.stdin.buffer),encoding='utf8',errors='replace',newline='')
head=f.readline().rstrip('\n').split('\t'); ix=[head.index(k) if k in head else -1 for k in KEEP]
ci=head.index('countries_tags'); n=m=0
with open(sys.argv[1],'w',encoding='utf8',newline='\n') as o:
    o.write('\t'.join(KEEP)+'\n')
    try:
        for line in f:
            n+=1
            r=line.rstrip('\n').split('\t')
            if len(r)<=ci: continue
            c=r[ci]
            if 'en:turkey' in c or 'rkiye' in c or r[0].lstrip('0').startswith(('868','869')):
                m+=1; o.write('\t'.join(r[i] if 0<=i<len(r) else '' for i in ix)+'\n')
            if n%500000==0: print(n,m,flush=True)
    except EOFError as e: print('TRUNCATED',e)
print('done',n,m)
