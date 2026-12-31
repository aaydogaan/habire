import sys
from PIL import Image
src,board,out=sys.argv[1:4]
im=Image.open(src).convert('RGB'); 
im.crop((340,330,915,910)).save(out+'/logo.png')
b=Image.open(board).convert('RGB'); print(b.size)
W=b.size[0]/1536
b.crop([int(v*W) for v in (640,165,1345,400)]).save(out+'/word.png')
b.crop([int(v*W) for v in (690,578,1025,862)]).save(out+'/h.png')
