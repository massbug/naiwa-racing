"""Batch the original race graphics into one mipmapped vector atlas.
The outlines come from the same hand-drawn display type as the menus.
No dependency on system fonts or a particular SVG text rasterizer.
"""
from pathlib import Path
import re
from fontTools.ttLib import TTFont
from fontTools.pens.svgPathPen import SVGPathPen
ROOT=Path(__file__).resolve().parents[2]
ORANGE='#ff581d'
DARK='#121e28'
WARM='#ff9e43'
ICE='#eef7ed'
lines=['<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">']
font=TTFont(ROOT/'ui/ApexDisplay.ttf')

def text(label,x,y,w,h,fill=ICE):
 f=font
 letters=f.getGlyphSet()
 names=[f.getBestCmap()[ord(ch)] for ch in label]
 adv=[letters[n].width+23 for n in names]
 scale=w/sum(adv)
 cap=f['head'].unitsPerEm*.735
 lines.append(f'<g fill="{fill}" transform="translate({x} {y+h}) scale({scale} {-h/cap})">')
 a=0
 for name,dx in zip(names,adv):
  p=SVGPathPen(letters)
  letters[name].draw(p)
  lines.append(f'<path transform="translate({a} 0)" d="{p.getCommands()}"/>')
  a+=dx
 lines.append('</g>')

def crest(x,y,height,mono=False):
 lines.append(f'<g transform="translate({x} {y}) scale({height/238.})">')
 for fill,path in re.findall(r'fill="(.*?)" d="(.*?)"',(ROOT/'ui/crest.svg').read_text()):
  color=DARK if mono and fill!='#fffdf7' else fill
  lines.append(f'<path fill="{color}" d="{path}"/>')
 lines.append('</g>')

def rect(x,y,w,h,color):
 lines.append(f'<rect x="{x}" y="{y}" width="{w}" height="{h}" fill="{color}"/>')

def slash(x,y,w,h,color,skew=.35):
 d=skew*h
 lines.append(f'<path fill="{color}" d="M{x} {y} h{w} l{-d} {h} h{-w} Z"/>')

for i,(ink,bg,highlight) in enumerate([(ICE,DARK,ORANGE),(DARK,ORANGE,ICE)]):
 x=i*256
 rect(x,0,256,1024,bg)
 lines.append(f'<g transform="translate({x} 1024) rotate(-90)">')
 for k in range(3): slash(74+k*37,5,20,247,highlight if k==2 else ink,.24)
 text('NAIWA',182,64,445,119,ink)
 text('RACING',252,198,373,28,highlight)
 crest(714,37,178,i==1)
 lines.append('</g>')
rect(512,0,512,256,DARK)
crest(613,19,218)
rect(512,256,512,256,ORANGE)
for i in range(3):
 slash(590+i*39,258,23,252,ICE if i==2 else DARK,.273)
text('NAIWA',675,324,328,85,DARK)
text('RACING',745,433,245,31,ICE)
rect(512,512,512,256,DARK)
crest(524,602,92)
text('RACING',684,584,319,80,ICE)
for i in range(3): slash(723+i*85,699,66,60,ORANGE if i<2 else WARM,.75)
rect(512,768,512,256,ORANGE)
for j in range(4):
 for i in range(5):
  if (i+j)%2==0:rect(538+58*i,776+60*j,58,60,DARK)
for i in range(2): slash(916+66*i,776,37,242,ICE,.29)
lines.append('</svg>')
(ROOT/'landscape/features/printed/raceprint.svg').write_text('\n'.join(lines)+'\n')

