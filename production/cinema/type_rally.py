"""Typeset the seven supers and the title over Godot's unmodified 16:9 picture.
Uses the game's own crest, Noto font sources (OFL) and the custom digit face.
"""
from functools import lru_cache
from io import BytesIO
from PIL import Image,ImageDraw,ImageFont,ImageFilter
from fontTools.ttLib import TTFont
import numpy as np
import cv2
from edit import ROOT,TITLES,N
UI=ROOT/'ui'
INK='#fffdf6'
GOLD='#ff8b49'
FOG='#e0e6e3'
@lru_cache(None)
def ttf(weight):
 if weight==0:return (UI/'ApexDisplay.ttf').read_bytes()
 if weight==800:return (UI/'Rally800.ttf').read_bytes()
 w=UI/'authoring/fonts'/('noto-sans-sc-chinese-simplified-%d-normal.woff'%weight)
 f=TTFont(w)
 f.flavor=None
 out=BytesIO()
 f.save(out)
 return out.getvalue()
@lru_cache(None)
def face(size,weight=900):
 return ImageFont.truetype(BytesIO(ttf(weight)),size)
def letters(im,x,y,s,px,color=INK,track=0,weight=900,italic=0.,center=False):
 f=face(px,weight)
 w=sum(f.getlength(c) for c in s)+track*(len(s)-1)
 tile=Image.new('RGBA',(round(w+px*2),px*2))
 pen=px
 d=ImageDraw.Draw(tile)
 for c in s:
  d.text((round(pen),px*1.31),c,color,font=f,anchor='ls')
  pen+=f.getlength(c)+track
 if italic:tile=tile.transform(tile.size,Image.Transform.AFFINE,(1,italic,-italic*px,0,1,0),Image.Resampling.BICUBIC)
 im.alpha_composite(tile,(round(x-px-(w/2 if center else 0)),round(y-1.31*px)))
 return round(w)
def crest(im,x,y,w):
 # Native polygons in crest.svg, rasterized at 4x for the title.
 factor=4
 k=w/340*factor
 tile=Image.new('RGBA',(w*factor,round(238*k)))
 draw=ImageDraw.Draw(tile)
 for color,points in [
   (INK,[0,207,132,33,168,82,222,0,339,190,229,90,154,165,130,128,42,207]),
   (GOLD,[153,238,303,85,339,138,240,238]),(GOLD,[32,238,122,127,147,159,94,238]),
   (GOLD,[110,238,231,106,261,102,142,238])]:
  draw.polygon([round(k*a) for a in points],fill=color)
 im.alpha_composite(tile.resize((w,round(238*k/4)),Image.Resampling.LANCZOS),(x,y))
def slash(im,x,y,color=GOLD,w=10,h=24):
 ImageDraw.Draw(im).polygon(((x,y),(x+w,y),(x+w+int(h*.47),y-h),(x+int(h*.47),y-h)),color)
def pack(im,shadow=.45):
 if shadow:
  a=im.getchannel('A').filter(ImageFilter.GaussianBlur(8))
  layer=Image.new('RGBA',im.size,(5,14,23,0))
  layer.putalpha(a.point(lambda z:round(z*shadow)))
  tmp=Image.new('RGBA',im.size)
  tmp.alpha_composite(layer,(2,5))
  tmp.alpha_composite(im)
  im=tmp
 a=np.array(im)
 return np.ascontiguousarray(a[:,:,2::-1]),a[:,:,3].astype(np.float32)/255.
def smooth(p):
 t=min(1.,max(0.,p))
 return t*t*(3.-2.*t)
def ease(t):return 1.-(1.-smooth(min(1.,t)))**2
@lru_cache(12)
def card(key):
 code,name,what,*height=TITLES[key]
 track=bool(height)
 canvas=Image.new('RGBA',(726,362))
 d=ImageDraw.Draw(canvas)
 x=67
 # ID strip, wordmark and vehicle model are one unit with aligned baselines.
 slash(canvas,x+6,68,GOLD,10,26)
 slash(canvas,x+23,68,GOLD,5,26)
 if track:
  letters(canvas,x+53,67,code,28,GOLD,2,0)
  letters(canvas,x+116,66,'/   STAGE',24,INK,3,800)
  letters(canvas,x,199,name,102,INK,3,900,.137)
  letters(canvas,x+1,266,what,34,INK,2,0)
  d.line((x+184,239,x+184,269),fill=GOLD,width=3)
  letters(canvas,x+211,265,'落差',27,FOG,4,500)
  letters(canvas,x+292,266,height[0],34,INK,2,0)
 else:
  letters(canvas,x+52,68,code,30,GOLD,2,0)
  letters(canvas,x+120,67,'/   05',23,INK,1,0)
  letters(canvas,x-9,218,name,138,INK,0,900,.147)
  d.line((x,277,x+42,277),fill=GOLD,width=4)
  letters(canvas,x+64,290,what,38,INK,4,500)
 return pack(canvas,.58)
@lru_cache(None)
def word():
 logo=Image.new('RGBA',(1100,344))
 d=ImageDraw.Draw(logo)
 crest(logo,124,73,178)
 letters(logo,323,200,'奶蛙飞车',157,INK,1,900,.16)
 letters(logo,550,274,'NAIWA RACING',39,GOLD,11,0,center=True)
 for i in [1,-1]:d.line((550+i*215,259,550+i*360,259),fill='#fffdf7b0',width=2)
 return pack(logo,.6)
@lru_cache(None)
def epilogue():
 im=Image.new('RGBA',(690,100))
 x=345
 for k in [-1,1]:
  ImageDraw.Draw(im).line((x+k*210,46,x+k*125,46),fill='#fffdf7b0',width=2)
  slash(im,x+k*235-10,58,GOLD,8,23)
 letters(im,x,63,'下山见',42,INK,30,900,.11,True)
 return pack(im,.58)
@lru_cache(3)
def shade(style):
 if style=='card':
  y,x=np.mgrid[:1080,:1060]
  a=np.clip(1.-x/1060,0,1)
  mask=.71*a**1.31*np.exp(-((y-632.)/654.)**2)
 elif style=='crown':
  mask=.65*(1.+np.cos(np.linspace(0,np.pi,507)))[:,None]*.5
  mask=np.repeat(mask,1920,axis=1)
 else:
  mask=np.linspace(.0,.69,207)[:,None]**1.04
  mask=np.repeat(mask,1920,axis=1)
 bgr=np.full(mask.shape+(3,),(30,20,11),np.uint8)
 return bgr,mask.astype('f')
def blend(im,layer,x,y,mix=1.):
 if mix<=0:return
 color,alpha=layer
 h,w=alpha.shape
 roi=im[y:y+h,x:x+w]
 a=alpha*mix
 cv2.blendLinear(roi,color,1.-a,a,dst=roi)
def lettering(im,key,j,n,f):
 if key in TITLES:
  track=key in ('spring','peaks')
  t=j-(12 if track else 3)
  p=ease(t/(32 if track else 18))
  q=smooth((n-j-2)/(23 if track else 12))
  if p*q:
   blend(im,shade('card'),0,0,p*q)
   x=round(106-84*(1.-p)+31*(1.-q))
   y=494 if track else 422
   blend(im,card(key),x,y,p*q)
 if key=='home':
  p=ease((j-15.)/38.)
  q=ease((j-114.)/46.)
  blend(im,shade('crown'),0,0,p)
  blend(im,word(),410,round(56+24*(1.-p)),p)
  blend(im,shade('road'),0,873,q)
  blend(im,epilogue(),615,round(888+12*(1.-q)),q)
 # Fade solely at the film's entrance and exit.
 mult=min(smooth(f/27.),smooth((N-1-f)/46.))
 if mult<1.:cv2.convertScaleAbs(im,dst=im,alpha=mult)
 return im
