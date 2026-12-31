"""Logodan simge, yazı logosu ve H kabartma haritası üretir. python make.py <kaynak klasörü> <repo>"""
import sys
import numpy as np
from PIL import Image, ImageFilter, ImageDraw
from scipy import ndimage as nd
w,repo=sys.argv[1:3]
NAVY=np.array([3,12,53.])
def lum(im): return np.asarray(im.convert('L')).astype(float)
# --- yazı logosu: koyu harfler, açık zemin -> alfa maskesi
im=Image.open(w+'/word.png'); im=im.resize((im.width*3,im.height*3),Image.LANCZOS).filter(ImageFilter.GaussianBlur(2.2))
l=lum(im); a=np.clip((118-l)/34+.5,0,1)
lab,n=nd.label(a>.5); sz=nd.sum(a>.5,lab,range(1,n+1)); keep=np.isin(lab,[i+1 for i,s in enumerate(sz) if s>2500]); a*=nd.binary_dilation(keep,iterations=4)
ys,xs=np.where(a>.02); a=a[ys.min():ys.max()+1,xs.min():xs.max()+1]
out=np.zeros(a.shape+(4,),np.uint8); out[...,:3]=255; out[...,3]=(a*255).astype(np.uint8)
wm=Image.fromarray(out); wm=wm.resize((round(150*wm.width/wm.height),150),Image.LANCZOS); wm.save(repo+'/assets/brand/wordmark.png'); print('word',out.shape)
# --- H: R = kabarıklık, A = keskin maske
im=Image.open(w+'/h.png'); im=im.resize((im.width*5,im.height*5),Image.LANCZOS).filter(ImageFilter.GaussianBlur(4))
a=np.clip((130-lum(im))/40+.5,0,1); lab,n=nd.label(a>.5); sz=nd.sum(a>.5,lab,range(1,n+1)); a*=nd.binary_dilation(lab==1+int(np.argmax(sz)),iterations=5)
ys,xs=np.where(a>.02); a=a[ys.min():ys.max()+1,xs.min():xs.max()+1]
P=40; k=1000/max(a.shape); h=Image.fromarray((a*255).astype(np.uint8)).resize((int(a.shape[1]*k),int(a.shape[0]*k)),Image.LANCZOS)
c=Image.new('L',(1080,1080)); c.paste(h,((1080-h.width)//2,(1080-h.height)//2)); m=np.asarray(c)/255.
d=nd.distance_transform_edt(m>.5); R=150.; t=np.clip(d/R,0,1); prof=np.sqrt(1-(1-t)**2); prof=nd.gaussian_filter(prof,14)*1.0
prof/=prof.max()
hi=(prof*65535).astype(np.uint32)
o=np.zeros((1080,1080,4),np.uint8); o[...,0]=hi>>8; o[...,1]=hi&255; o[...,2]=(m*255).astype(np.uint8); o[...,3]=255
# 540 px yeterli; yüksek bayt ayrı tutulursa ara değerleme bozulur, o yüzden R'de 8 bit bulanık yükseklik
lo=np.asarray(Image.fromarray((prof*255).round().astype(np.uint8)).resize((540,540),Image.LANCZOS)); ma=np.asarray(Image.fromarray((m*255).astype(np.uint8)).resize((540,540),Image.LANCZOS))
gy,gx=np.gradient(nd.gaussian_filter(prof,3)); g=62.
nx=np.asarray(Image.fromarray(np.clip(127.5+gx*127.5*g,0,255).astype(np.uint8)).resize((540,540),Image.LANCZOS)); ny=np.asarray(Image.fromarray(np.clip(127.5+gy*127.5*g,0,255).astype(np.uint8)).resize((540,540),Image.LANCZOS))
o=np.dstack([nx,ny,ma,np.full((540,540),255,np.uint8)]).astype(np.uint8); Image.fromarray(o).save(repo+'/assets/brand/h_map.png')
al=np.zeros((540,540,4),np.uint8); al[...,:3]=255; al[...,3]=ma; Image.fromarray(al).save(repo+'/assets/brand/h.png')
Image.open(repo+'/assets/brand/h_map.png').convert('RGB').resize((150,150),Image.LANCZOS).convert('RGBA').save(repo+'/assets/brand/h_map_s.png')  # küçük H tırtıklanmasın
print('grad max',abs(gx).max()*g)
# --- uygulama simgesi: kare kesim, yuvarlak köşelerin dışı lacivert
src=np.asarray(Image.open(w+'/logo.png')).astype(float); L=src.mean(2)
H,W=L.shape; mid=L[H//2]; col=L[:,W//2]
x0=np.argmax(mid<70); x1=W-np.argmax(mid[::-1]<70); y0=np.argmax(col<70); y1=H-np.argmax(col[::-1]<70); print('kare',x0,x1,y0,y1)
pad=5; ic=Image.fromarray(src[y0+pad:y1-pad,x0+pad:x1-pad].astype(np.uint8)).resize((1024,1024),Image.LANCZOS)
mask=Image.new('L',(2048,2048)); ImageDraw.Draw(mask).rounded_rectangle((14,14,2033,2033),radius=400,fill=255); mask=mask.resize((1024,1024),Image.LANCZOS).filter(ImageFilter.GaussianBlur(5))
bg=Image.new('RGB',(1024,1024),(1,5,32)); bg.paste(ic,(0,0),mask); bg.save(repo+'/assets/brand/icon.png'); print('ok')
