"""Bake kilometre furniture, wind flags and the original tunnel light rig.
All horizontal offsets start at the surveyed track edge; preserve the
powder lane, gallery decision triangle, bridge timbers and jump approach.
"""
from lifts import (Course, Ground, Sector, SPORT, frame, box, tag, tube, quad, UP,
                   ORANGE, CHARCOAL, SILVER, STEEL, WHITE, STRIPE, np, uv, unit)
import math
import json
from mesh_workshop import DIR

ALPS=[
 # chainage, side (0 for both) and fabric (black=0, orange=1).
 (7,0,1),(27,0,0),(49,0,1),(68,1,0),(103,1,1),(138,-1,0),
 (169,0,1),(184,0,0),(221,1,1),(329,1,0),(407,0,0),(432,0,1),
 (464,-1,0),(572,0,1),(650,1,0),(779,0,0),(884,-1,1),
 (1031,-1,0),(1059,0,1),(1170,0,0),(1191,0,1),(1222,0,0),
 (1267,-1,1),(1314,1,0),(1362,0,1),(1391,0,0),(1479,1,1),
 (1536,0,0),(1555,0,1),(1623,-1,0),(1671,-1,1),(1777,0,0),
 (1822,-1,1),(1887,0,1),(2007,1,0),(2103,0,1),(2141,-1,0),
 (2208,-1,1),(2230,0,0),(2318,0,0),(2348,0,1),(2367,0,0),(2384,0,1)]
PINES=[
 (6,0,1),(26,0,0),(47,0,1),(121,1,0),(146,0,1),
 (289,0,0),(345,0,1),(378,0,0),(532,1,0),(612,0,1),
 (781,-1,0),(858,0,0),(875,0,1),(1017,0,1),(1083,0,0),
 (1149,0,1),(1298,-1,0),(1357,1,0),(1399,0,1),(1514,-1,0),
 (1636,0,1),(1794,0,1),(1857,0,0),(1907,0,1),(2091,1,0),
 (2193,0,0),(2213,0,1),(2336,0,1),(2355,0,0),(2376,0,1)]
# Short runs of tall retroreflective snow poles and low timing boards.
ALP_STAKES=[(72,152,-1),(125,235,1),(247,336,1),(376,455,1),
 (538,623,0),(701,756,-1),(937,1018,1),(1067,1154,0),
 (1199,1319,-1),(1307,1427,1),(1443,1567,-1),(1650,1774,-1),
 (1846,1962,0),(2030,2146,1),(2171,2292,-1)]
PINE_STAKES=[(67,162,0),(271,311,1),(333,394,0),(483,527,-1),(552,633,0),
 (716,753,-1),(817,887,0),(962,1032,1),(1079,1164,0),(1280,1341,-1),
 (1350,1415,0),(1493,1534,1),(1618,1665,0),(1766,1813,-1),
 (1853,1925,0),(2056,2147,-1),(2155,2226,0),(2310,2362,1)]
ALP_WALLS=[(10,3,0),(40,2,0),(93,4,-1),(157,5,1),(226,3,1),(422,4,-1),
 (565,4,-1),(815,3,1),(1036,4,-1),(1209,5,1),(1274,4,-1),(1375,4,-1),
 (1492,4,-1),(1557,3,1),(1731,3,-1),(1870,5,1),(2066,3,-1),
 (2244,4,1),(2320,4,-1),(2351,5,0)]
PINE_WALLS=[(8,4,0),(31,2,0),(131,3,-1),(286,3,1),(355,4,-1),(603,4,1),
 (860,3,1),(1011,3,-1),(1134,3,-1),(1385,4,1),(1788,3,1),(1891,3,-1),
 (2201,3,1),(2340,4,0),(2361,5,0)]

def flare(b,p,m,side,style,height):
 x,y,z=m
 # Fibreglass mast, low-impact base and an outward-curving top spar.
 foot=.77
 tube(b,p-.69*y,p+y*height,.048,CHARCOAL,1,7,True)
 tube(b,p-.32*y,p+y*.44,.127,STEEL,1,7,True)
 for offset in [.31,.58]:
  tube(b,p+y*offset,p+y*(offset+.082),.069,STRIPE,14)
 u,v=np.meshgrid(np.linspace(0.,1.,6),np.linspace(0.,1.,15))
 w=(height-foot)*.264
 scale=(.68+.32*v)*(1.-.064*np.cos(v*math.pi*2.))
 # The left and right flags have different sewn edges. Both read
 # right-side-up to the approaching driver.
 fabric=p+(u*w*scale+.038)[:,:,None]*x*side+(v*(height-foot)+foot-.56*u**3*v**4)[:,:,None]*y
 fabric+=z*(u*(.16*np.sin(v*6.3)+.085*np.cos(v*13.)+.23))[:,:,None]
 tex=uv(u if side>0 else 1.-u,v)
 b.add(fabric,tex,tag(WHITE,6+style*2+int(side<0)),norm=z,flip=side>0)
 for i in range(5):
  tube(b,fabric[-1,i],fabric[-1,i+1],.028,CHARCOAL,1,5)

def stake(b,p,m,forest):
 x,y,z=m
 k=.88 if forest else 1.12
 box(b,p+y*(k*.5-.29),m,(.116,k+.62,.115),CHARCOAL,0)
 box(b,p+y*(k-.147),m,(.131,.39,.13),ORANGE,4)
 quad(b,p+y*(k-.1)+z*.066,x*.112,y*.15,WHITE,14)
 quad(b,p+y*(k-.236)+z*.067,x*.114,y*.082,STRIPE,14)
 if not forest:
  tube(b,p+y*k,p+y*(k+.663),.029,ORANGE,4,5)
  tube(b,p+y*(k+.596),p+y*(k+.723),.041,WHITE,14,5)

def foot(t,g,s,side,reach):
 u=side*(t.attr(s,7)+reach)
 assert not (t.name=='alps' and side<0 and 244.<s<396.)
 p,normal=g.sample(s,u)
 ground=t.attr(s,2)
 # Keep high-side boots at the surface and sink low-side anchor rods
 # through loose scree, including the shallow deposit below a crash rail.
 dy=p[1]-ground
 if abs(dy)>1.38 or abs(normal[1])<.17:return None
 return p

def panel(b,t,g,first,side,i,forest):
 # Tensioned fabric in 4 metre sections. Read heights at both ends
 # to match the falling verge. The small end posts share the incline.
 length=3.9
 s=first+i*length
 reach=.68 if forest else 1.03
 a=foot(t,g,s,side,reach)
 z=foot(t,g,s+length,side,reach)
 if a is None or z is None or abs((z-a)[1])>2.42:return
 y=UP
 height=.78 if forest else 1.023
 for p in [a,z]:
  tube(b,p-y*.66,p+y*(height+.15),.046,CHARCOAL,1,6)
  tube(b,p+y*(height+.07),p+y*(height+.17),.055,ORANGE,4,5)
 right=unit(a-z)*side
 centre=(a+z)*.5
 outward=unit(np.cross(right,y))
 for h in [.08,height+.08]:
  tube(b,a+y*h,z+y*h,.037,STEEL,1,6)
 kind=[11,12,13,12][i%4]
 u,v=np.meshgrid(np.linspace(0.,1.,13),np.linspace(0.,1.,4))
 curve=outward*(np.sin(u*math.pi)*np.sin(v*math.pi)*.089+.018*np.cos(u*6.*math.pi)+.044)[:,:,None]
 cloth=centre+(u-.5)[:,:,None]*(a-z)*side+(.08+v*height)[:,:,None]*y+curve
 b.add(cloth,tex=uv(u,v),tint=tag(WHITE,kind),norm=outward,flip=True)

def signage(forest):
 t=Course('pine' if forest else 'alps')
 g=Ground(forest)
 flags=PINES if forest else ALPS
 markers=PINE_STAKES if forest else ALP_STAKES
 panels=PINE_WALLS if forest else ALP_WALLS
 buckets=[Sector() for _ in range(8 if forest else 6)]
 width=2400.0/len(buckets)
 positions=[]
 def batch(s):
  return buckets[int(s//width)][SPORT]
 for s,which,style in flags:
  for side in [which] if which else [-1,1]:
   p=foot(t,g,s,side,.64 if forest else .94)
   if p is None:continue
   m=frame(t.attr(s,5)+side*.29)
   h=4.68 if forest and 60<s<2310 else 5.98
   flare(batch(s),p,m,side,style,h)
   positions.append([s,round(side*(float(t.attr(s,7))+(.64 if forest else .94)),3)])
 for start,end,which in markers:
  for s in np.arange(start,end,11.5 if forest else 15.):
   for side in [which] if which else [-1,1]:
    if min(abs(k-s) for k,d,_ in flags if d in (0,side))<2.1:continue
    if any(k-1<s<k+3.9*n+1 and d in [0,side] for k,n,d in panels):continue
    if s>1590 and s<1655 and side==1:continue
    p=foot(t,g,s,side,.455 if forest else .769)
    if p is not None:stake(batch(s),p,frame(t.attr(s,5)-side*.27),forest)
 for s,n,which in panels:
  for side in [which] if which else [-1,1]:
   for i in range(n):
    panel(batch(s),t,g,s,side,i,forest)
 for i,b in enumerate(buckets):b.write(('trailFlags' if forest else 'passFlags')+str(i))
 print('Flags',t.name,len(positions))
 return positions

def gallery():
 t=Course('alps')
 sector=Sector()
 b=sector[SPORT]
 amber=(1.,.193,.012)
 cool=(.228,.663,1.)
 for j in range(23):
  s=1653.+22.*j
  # Guide lamps are inset into the existing narrow shoulder, never
  # inside the 3.95 m wheel corridor.
  c=amber if j%4 in [0,1] else cool
  for k in range(3):
   mid=s+4.+7.*k
   m=frame(0.,t.attr(mid,4))
   x,y,z=m
   for side in [-1,1]:
    p=t.pose(mid,side*4.17,up=.257,fork=True)
    box(b,p,m,[.196,.117,2.73],CHARCOAL,1)
    box(b,p+.004*y-side*x*.076,m,[.072,.074,2.48],c,15)
    quad(b,p+1.37*z,x*.172,y*.1,c,14)
  # A matching pair of service conduits and a distinct gate every four
  # bays give forward motion a steady cadence, without blinking lights.
  for side in [-1.,1.]:
   for k in range(2):
    p=t.pose(s+k*11,3.943*side,4.11,True)
    end=t.pose(s+k*11+11.,3.943*side,4.11,True)
    tube(b,p,end,.114,STEEL,1,7)
    if j%4!=3:tube(b,p+(end-p)*.065-UP*.058,end+(p-end)*.065-UP*.058,.082,c,2,6)
  if j%4==1:
   p=t.pose(s,0.,fork=True)
   m=frame(0,t.attr(s,4))
   x,y,z=m
   theta=np.linspace(-1.46,1.46,38)[:,None]
   ring=p+x*4.475*np.sin(theta)+y*(1.+6.39*np.cos(theta))
   for k in range(len(ring)-1):
    tube(b,ring[k],ring[k+1],.139,CHARCOAL,1,6)
    tube(b,ring[k]+z*.115,ring[k+1]+z*.115,.071,amber if j%8==1 else cool,15,6)
 sector.write('beacons')

if __name__=='__main__':
 guides=[signage(False),signage(True)]
 (DIR/'wind.json').write_text(json.dumps(guides,separators=(',',':'))+'\n')
 gallery()

