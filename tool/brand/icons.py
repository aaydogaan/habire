import glob,sys
from PIL import Image
r=sys.argv[1]; m=Image.open(r+'/assets/brand/icon.png').convert('RGB')
for f in glob.glob(r+'/ios/Runner/Assets.xcassets/AppIcon.appiconset/*.png')+glob.glob(r+'/web/icons/*.png')+[r+'/web/favicon.png']:
    s=Image.open(f).size; m.resize(s,Image.LANCZOS).save(f)
m.save(r+'/windows/runner/resources/app_icon.ico',sizes=[(16,16),(32,32),(48,48),(256,256)])
