"""Logonun H'sini ve yazı logosunu pürüzsüz vektör yola çevirir. python vector.py <h.png,word.png klasörü> <repo>"""
import sys, numpy as np
from PIL import Image
from scipy import ndimage as nd
w,repo=sys.argv[1:3]
def field(path,k,blur,thr=125.):
    im=Image.open(path).convert('L'); im=im.resize((im.width*k,im.height*k),Image.BICUBIC)
    a=nd.gaussian_filter(np.asarray(im).astype(float),blur); f=thr-a   # >0 harfin içi
    lab,n=nd.label(f>0); sz=nd.sum(f>0,lab,range(1,n+1)); big=[i+1 for i,s in enumerate(sz) if s>60*k*k and not any(e in(0,) for e in ())]
    edge=set(lab[0])|set(lab[-1])|set(lab[:,0])|set(lab[:,-1]); keep=np.isin(lab,[b for b in big if b not in edge])
    m=nd.binary_dilation(keep,iterations=3*k); return np.where(m,f,-40.)
def contours(f):
    """Marching squares: kenar noktaları doğrusal ara değerle, alt piksel hassasiyetinde."""
    H,W=f.shape; s=f>0; nxt={}
    def pt(a,b): # iki komşu hücre köşesi arasındaki sıfır
        (y0,x0),(y1,x1)=a,b; v0,v1=f[a],f[b]; t=v0/(v0-v1); return (x0+(x1-x0)*t,y0+(y1-y0)*t)
    c=(s[:-1,:-1]*8+s[:-1,1:]*4+s[1:,1:]*2+s[1:,:-1]*1).astype(int); segs={}
    ys,xs=np.where((c>0)&(c<15))
    T={1:[('L','B')],2:[('B','R')],3:[('L','R')],4:[('R','T')],5:[('L','T'),('R','B')],6:[('B','T')],7:[('L','T')],8:[('T','L')],9:[('T','B')],10:[('T','R'),('B','L')],11:[('T','R')],12:[('R','L')],13:[('R','B')],14:[('B','L')]}
    pos={}
    for y,x in zip(ys,xs):
        E={'T':('h',y,x),'B':('h',y+1,x),'L':('v',y,x),'R':('v',y,x+1)}
        P={'T':((y,x),(y,x+1)),'B':((y+1,x),(y+1,x+1)),'L':((y,x),(y+1,x)),'R':((y,x+1),(y+1,x+1))}
        for a,b in T[c[y,x]]:
            nxt.setdefault(E[a],[]).append(E[b]); pos[E[a]]=pt(*P[a]); pos[E[b]]=pt(*P[b])
    out=[]
    while nxt:
        k0=next(iter(nxt)); cur=k0; loop=[]
        while cur in nxt:
            l=nxt[cur]; n=l.pop(); 
            if not l: del nxt[cur]
            loop.append(pos[cur]); cur=n
            if cur==k0: break
        if len(loop)>40: out.append(np.array(loop))
    return out
def smooth(p,sig,step):
    d=np.r_[0,np.cumsum(np.hypot(*np.diff(np.vstack([p,p[:1]]),axis=0).T))]; L=d[-1]; n=int(L); t=np.linspace(0,L,n,endpoint=False)
    q=np.c_[np.interp(t,d,np.r_[p[:,0],p[0,0]]),np.interp(t,d,np.r_[p[:,1],p[0,1]])]
    q=nd.gaussian_filter1d(q,sig,axis=0,mode='wrap'); m=max(12,int(L/step)); i=np.linspace(0,n,m,endpoint=False).astype(int); return q[i]
def emit(name,loops,box,size):
    x0,y0,k=box; r=[]
    for p in loops:
        p=(p-[x0,y0])*k; n=len(p); s=f'  p.moveTo({p[0][0]:.2f}, {p[0][1]:.2f});\n'
        for i in range(n): # Catmull-Rom -> kübik Bezier
            a,b,c,d=p[i-1],p[i],p[(i+1)%n],p[(i+2)%n]; u=b+(c-a)/6; v=c-(d-b)/6
            s+=f'  p.cubicTo({u[0]:.2f}, {u[1]:.2f}, {v[0]:.2f}, {v[1]:.2f}, {c[0]:.2f}, {c[1]:.2f});\n'
        r.append(s+'  p.close();\n')
    return f'/// {size[0]:.0f} x {size[1]:.0f} birimlik kutuda.\nPath {name}() {{\n  final p = Path()..fillType = PathFillType.evenOdd;\n'+''.join(r)+'  return p;\n}\n'
k=6; f=field(w+'/h.png',k,k*1.1); H=max(contours(f),key=len); H=smooth(H,k*3.2,k*7.5)
lo,hi=H.min(0),H.max(0); span=(hi-lo).max(); sc=925/span; box=(lo[0]-(1000/sc-(hi-lo)[0])/2,lo[1]-(1000/sc-(hi-lo)[1])/2,sc)
src='// Otomatik üretildi: tool/brand/vector.py\nimport \'dart:ui\';\n\n'+emit('logoH',[H],box,(1000,1000))
f=field(w+'/word.png',k,k*.7); W=[smooth(c,k*1.2,k*3.2) for c in contours(f)]
al=np.vstack(W); lo2,hi2=al.min(0),al.max(0); s2=100/(hi2-lo2)[1]; ww=(hi2-lo2)[0]*s2
src+='\n'+emit('wordmark',W,(lo2[0],lo2[1],s2),(ww,100))+f'const wordmarkWidth = {ww:.2f}; // yükseklik 100 iken\n'
open(repo+'/lib/ui/logo_paths.dart','w',encoding='utf8').write(src)
print('H nokta',len(H),'yazı',[len(c) for c in W],round(ww,1))
# yüzey eğimi: maske dışına taşırılmış, kenarda karışma yok
from PIL import ImageDraw
P=[tuple(q) for q in (smooth(max(contours(field(w+'/h.png',k,k*1.1)),key=len),k*3.2,2)-[box[0],box[1]])*sc]
S=1200; im=Image.new('L',(S,S)); ImageDraw.Draw(im).polygon([(x*S/1000,y*S/1000) for x,y in P],fill=255); m=np.asarray(im)>127
d=nd.distance_transform_edt(m); t=np.clip(d/(S*.139),0,1); prof=nd.gaussian_filter(np.sqrt(1-(1-t)**2),S*.0145); prof/=prof.max()
gy,gx=np.gradient(nd.gaussian_filter(prof,3)); g=62*S/1080
idx=nd.distance_transform_edt(~nd.binary_erosion(m,iterations=2),return_distances=False,return_indices=True); gx=nd.gaussian_filter(gx[tuple(idx)],4); gy=nd.gaussian_filter(gy[tuple(idx)],4)
o=lambda a:np.clip(127.5+a*127.5*g,0,255).round().astype(np.uint8); px=Image.fromarray(np.dstack([o(gx),o(gy),np.zeros((S,S),np.uint8)]))
px.resize((600,600),Image.LANCZOS).convert('RGBA').save(repo+'/assets/brand/h_map.png'); px.resize((150,150),Image.LANCZOS).convert('RGBA').save(repo+'/assets/brand/h_map_s.png')
