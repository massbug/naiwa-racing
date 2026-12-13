"""Fabric artwork for the in-engine finish structures. No external branding."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont
import re
ROOT=Path(__file__).resolve().parents[2]
D=ROOT/'landscape/features/printed'
D.mkdir(exist_ok=True)
F=ROOT/'ui'/'Rally800.ttf'
PAPER='#f3f2e6'
DARK='#122026'
FADE='#314149'
HEAT='#fa6b29'
SOFT='#ecb285'
canvas=Image.new('RGB',(4096,1024),DARK)
pen=ImageDraw.Draw(canvas)
def type_at(text,pt,height,ink=PAPER,angle=.15,tracking=0,width=None):
 font=ImageFont.truetype(str(F),360)
 lines=[]
 for ch in text:lines.append((ch,font.getlength(ch)))
 a=Image.new('L',(int(sum(l for ch,l in lines)+tracking*len(lines)+320),620))
 w=ImageDraw.Draw(a)
 x=125
 for ch,off in lines:
  w.text((x,462),ch,font=font,fill=255,anchor='ls')
  x+=off+tracking
 a=a.crop(a.getbbox())
 h=height
 bw=width or int(a.width*height/a.height)
 a=a.resize((bw,h),Image.Resampling.LANCZOS)
 a=a.transform((bw+int(angle*h),h),Image.Transform.AFFINE,(1,angle,-angle*h,0,1,0),Image.Resampling.BICUBIC)
 canvas.paste(ink,(int(pt[0]-a.width*.5),int(pt[1]-h*.5),int(pt[0]-a.width*.5)+a.width,int(pt[1]-h*.5)+h),a)
def stripe(x,y,width,h,ink,slope=.23):
 pen.polygon([(x,y),(x+width,y),(x+width-slope*h,y+h),(x-slope*h,y+h)],fill=ink)
def crest(x,y,sc):
 # The same mountain emblem used on the game's UI.
 for col,paths in re.findall('fill="(.*?)" d="(.*?)"',(ROOT/'ui/crest.svg').read_text()):
  for path in re.findall('M([^Z]+)Z',paths):
   p=[float(v) for v in path.split()]
   pen.polygon([(x+sc*(u-170),y+sc*(v-119)) for u,v in zip(p[::2],p[1::2])],fill=col)
for side in [0,1]:
 for i in range(6):
  for j in range(4):
   if (i+j)%2==0:continue
   x=128*i+308+2700*side+(.23*(2-j)*128)
   stripe(x,128*j,128,128,PAPER if ((5-i) if side else i)<=2 else '#dce0d4')
 for i in range(3):
  x=[1238,1354,1424][i]+side*1600
  stripe(x,0,[94,44,24][i],511,[HEAT,SOFT,PAPER][i])
pen.rectangle((0,0,4095,9),HEAT)
pen.rectangle((0,502,4095,511),HEAT)
crest(165,250,.71)
crest(3930,250,.71)
type_at('FINISH',(1912,251),218,PAPER,angle=.227,tracking=16,width=781)
type_at('终点',(2515,252),156,HEAT,width=276)
canvas.crop((0,0,4096,512)).save(D/'finish.png',optimize=True)
# Vertical mesh fence and small team flag panels from the second sheet.
for n,s in enumerate(('200','100','50')):
 a=n*1024
 pen.rectangle((a+12,528,a+1011,1007),PAPER,width=9,outline=DARK)
 stripe(a+93,537,69,462,HEAT,.124)
 type_at(s,(a+532,764),292,DARK,width=672 if n<2 else 472)
pen.rectangle((3072,512,4095,1023),HEAT)
for i in range(3):stripe(3287+i*92,512,66,511,DARK)
for i in range(2):stripe(3588+i*52,512,36,511,PAPER)
crest(3849,763,1.12)
canvas.crop((0,512,4096,1024)).save(D/'boards.png',optimize=True)
canvas=Image.new('RGB',(2048,384),DARK)
pen=ImageDraw.Draw(canvas)
crest(309,177,.95)
type_at('奶团飞车',(1050,186),193,width=963,angle=.17)
for i in range(3):stripe(1722+i*102,0,74,383,[HEAT,PAPER,SOFT][i])
canvas.save(D/'fence.png',optimize=True)
