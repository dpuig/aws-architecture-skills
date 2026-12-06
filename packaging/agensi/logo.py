# Agensi listing logo. Usage: python3 packaging/agensi/logo.py packaging/agensi/logo.png
# Requires Pillow. Shield over nested Region / AZ / subnet boxes, with a check.
from PIL import Image, ImageDraw, ImageFont
import sys
S=2048; out=sys.argv[1]
img=Image.new("RGB",(S,S),"#0F172A"); d=ImageDraw.Draw(img)
# subtle grid
for i in range(0,S,128): d.line([(i,0),(i,S)],fill="#16213A",width=4); d.line([(0,i),(S,i)],fill="#16213A",width=4)
cx,cy=S//2,int(S*0.44)
# shield
w,h=760,880; top=cy-h//2
pts=[(cx-w//2,top+80),(cx,top),(cx+w//2,top+80),(cx+w//2,top+h*0.48),(cx,top+h),(cx-w//2,top+h*0.48)]
d.polygon(pts,fill="#1E293B",outline="#38BDF8",width=36)
# three nested boxes = region / AZ / subnet
for k,(m,c) in enumerate([(190,"#38BDF8"),(130,"#22C55E"),(72,"#F8FAFC")]):
    d.rounded_rectangle([cx-m,cy-m-20,cx+m,cy+m-20],radius=24,outline=c,width=26)
# check mark inside
d.line([(cx-36,cy-18),(cx-6,cy+14),(cx+42,cy-48)],fill="#22C55E",width=28,joint="curve")
# First bold font found wins. Fail rather than fall back to PIL's bitmap
# default, which renders the label at a few pixels and looks like a valid logo.
FONTS=["/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf",
       "/System/Library/Fonts/Supplemental/Arial Bold.ttf",
       "C:/Windows/Fonts/arialbd.ttf"]
f=None
for p in FONTS:
    try: f=ImageFont.truetype(p,190); break
    except OSError: pass
if f is None: sys.exit("logo.py: no bold font found; add one to FONTS")
t="ZT · ZD"; tw=d.textlength(t,font=f); d.text((cx-tw/2,int(S*0.80)),t,font=f,fill="#F8FAFC")
img.resize((512,512),Image.LANCZOS).save(out)
