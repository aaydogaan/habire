cd "D:/Habire App/tool/foods/raw/usda"
while IFS= read -r q; do [ -z "$q" ] && continue; echo "## $q"; awk -F'\t' -v q="$q" 'BEGIN{n=split(tolower(q),a," ")}{d=tolower($3);ok=1;for(i=1;i<=n;i++)if(index(d,a[i])==0)ok=0;if(ok)print substr($1,1,2),$2,substr($3,1,120),"|"$4,$5,$6,$7}' compact.tsv | awk '{print length($0),$0}' | sort -n | cut -d' ' -f2- | head -${M:-4}; done
