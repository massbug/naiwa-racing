"""Two independently surveyed passenger lifts across the alpine race route.
Metres, right handed, Y up.  Bake with route_table.gd's NAIWA_SCANS files.
Static parts use the existing landmark stream. The hanger origin on each
moving carrier is the wheel contact, NOT the cabin centre.
"""
from furnish import frame, tube, box, quad, tag
from mesh_workshop import Sector, ROOT, DIR, np, xyz, uv, unit, math
from survey import Course
import json
import sys
sys.path.insert(0,str(ROOT/'landscape'/'grove'/'authoring'))
from terrain import Ground

SPORT=7
UP=np.array([0.,1.,0.])
CHARCOAL=(.025,.036,.043)
ORANGE=(1.,.115,.012)
STRIPE=(1.,.405,.025)
WHITE=(.91,.917,.844)
SILVER=(.46,.53,.59)
STEEL=(.164,.187,.207)
GLASS=(.032,.084,.132)
CEMENT=(.373,.368,.345)
# Station, yaw relative to road, car pitch (m), and (span, height) on
# each section. Keys are distances along the lift on a horizontal plane.
LINES=[
 (151.,.49,36.,[[-111.,-19.5],[-55.,1.2],[-18.,14.6],[19.,24.8],[40.,34.4]]),
 (1347.,-.52,40.,[[-89.,-44.5],[-58.,-12.8],[-18.,13.4],[16.,30.8],[37.,44.]])
]
SEPARATION=3.15

def cabin():
 sector=Sector()
 b=sector[SPORT]
 m=frame(0.)
 x,y,z=m
 # Die-formed aluminium shell. Superellipse sections keep flat sides,
 # rounded quarter posts and a deep sill for the orange livery.
 angle=np.linspace(0,math.tau,41)
 shape=lambda t: np.sign(t)*abs(t)**.55
 ring=xyz(1.53*shape(np.cos(angle)),0.,1.30*shape(np.sin(angle)))
 profile=[(-4.48,.74),(-4.405,.834),(-4.22,.90),(-4.145,.924),
          (-4.06,.931),(-3.47,.985),(-3.40,.991),(-3.34,1.),
          (-2.14,1.),(-2.01,.982),(-1.91,.965),(-1.78,.897),(-1.74,.799)]
 skin=[(CHARCOAL,1),(STEEL,1),(ORANGE,4),(STRIPE,4),(ORANGE,4),(WHITE,4),(CHARCOAL,1),
       (GLASS,3),(CHARCOAL,1),(ORANGE,4),(ORANGE,4),(WHITE,1)]
 for j,(color,k) in enumerate(skin):
  a,h=profile[j]; c,w=profile[j+1]
  points=np.stack((ring*h+y*a,ring*w+y*c))
  b.add(points,tint=tag(color,k),tex=uv(*np.meshgrid(angle/math.tau,[0.,1.])),flip=True)
 for height,span in [profile[0],profile[-1]]:
  box(b,y*height,m,(2.50*span,.074,2.25*span),CHARCOAL,1)
  face=y*height+ring*span
  b.add(np.stack((face,face*.001+y*height*.999)),tint=tag(CHARCOAL,1),norm=y*np.sign(height+2.5),flip=height<-3.)
 for side in [-1.,1.]:
  # Glazing bars, sliding doors, trim and a small illuminated sill.
  for offset in [-1.01,0.,1.01]:
   p=z*side*(1.305 if offset==0. else 1.262)+x*offset
   box(b,p-y*2.704,m,(.07,1.35,.073),CHARCOAL,1)
  for offset in [-.83,.83]:
   box(b,x*side*1.485+z*offset-y*2.72,m,(.072,1.34,.09),CHARCOAL,1)
  box(b,x*side*1.504-y*3.21,m,(.115,.064,1.72),STEEL,1)
  for off in [-1.,1.]:
   box(b,y*-3.74+x*off*.92+z*side*1.245,m,(.16,.072,.048),WHITE,2)
  # Side crest on the lower panel.
  quad(b,z*side*1.270-y*3.775,x*side*.834,y*.422,WHITE,10)
  tube(b,-y*1.68+x*side*.89,-y*1.265,.079,SILVER,1,8)
  box(b,-y*1.69+x*side*.935,m,(.235,.102,1.442),STEEL,1)
 # Swivel, offset arm and detachable grip. The rigid cabin hangs below
 # the sheave even when the rope has a significant local gradient.
 tube(b,-y*1.51,-y*.19,.125,STEEL,1,10)
 box(b,-y*1.305,m,(.71,.21,.38),CHARCOAL,1)
 box(b,-y*.119,m,(1.04,.209,.328),STEEL,1)
 for i in [-1,1]:
  tube(b,x*.376*i-z*.19,x*.376*i+z*.19,.135,CHARCOAL,1,8,True)
 sector.write('gondola')

def tower(b,top,m,difference):
 x,y,z=m
 base=top-y*difference
 box(b,base-1.1*y,m,[2.46,3.84,2.49],CEMENT,0)
 box(b,base+.83*y,m,[1.36,.213,1.35],STEEL,1)
 for i,(a,c) in enumerate(zip([.73, .41*difference, .73*difference],[.41*difference,.73*difference,difference-.84])):
  end=base+y*c
  tube(b,base+y*a,end,.533-.064*i,STEEL,1,12)
  tube(b,end-y*.101,end+y*.071,.645-.07*i,SILVER,1,12,True)
 # Ladder and hoops.
 for k in [-1.,1.]:
  p=base+z*.685+x*.227*k
  tube(b,p,p+y*(difference-.56),.031,SILVER,1)
 for h in np.arange(1.4,difference-.65,.457):
  p=base+y*h+z*.685
  tube(b,p-x*.242,p+x*.242,.022,SILVER,1,4)
 box(b,top-1.12*y,m,[.88,.71,7.74],STEEL,1)
 box(b,top-.703*y,m,[1.06,.175,7.93],SILVER,1)
 for side in [-1.,1.]:
  p=top+z*SEPARATION*side
  for mirror in [-1.,1.]:
   tube(b,top-y*3.36+x*.21*mirror,p-y*1.31+x*.21*mirror,.081,SILVER,1)
  box(b,p-y*.473,m,[3.96,.21,.594],STEEL,1)
  for offset in [-1.55,-1.01,-.38,.38,1.01,1.55]:
   centre=p-y*.248+x*offset
   tube(b,centre-.182*z,centre+.182*z,.25,CHARCOAL,1,10,True)
   tube(b,centre-.201*z,centre+.201*z,.129,SILVER,1,8,True)
  q=p+z*side*.77
  box(b,q-y*.89,m,[.765,.442,.25],ORANGE,4)
  box(b,q-y*.46,m,[.233,.419,.22],STRIPE,2)

def terminal(b,top,m,diff):
 x,y,z=m
 for i in [-1.,1.]:
  for j in [-1.,1.]:
   p=top+i*x*4.3+j*z*4.8
   box(b,p-(diff*.5+6.)*y,m,[1.07,diff+18.,1.05],CEMENT,0)
   tube(b,p-y*12.,top-x*4.3*i+j*z*4.8-y*4.74,.214,STEEL,1)
  box(b,top+z*i*5.15-y*2.4,m,[12.,5.6,.4],GLASS,3)
  for h in np.linspace(-5.94,5.94,9):
   box(b,top+x*h+z*i*5.36-y*2.4,m,[.158,5.67,.23],STEEL,1)
 box(b,top-5.56*y,m,[13.,.945,11.5],STEEL,1)
 box(b,top+.417*y,m,[14.3,1.12,11.9],ORANGE,4)
 box(b,top+1.12*y,m,[14.52,.28,12.2],SILVER,1)
 box(b,top-2.45*y,m,[4.9,5.4,10.43],CHARCOAL,1)
 box(b,top-5*y,m,[13.,.15,11.65],STRIPE,2)

def cables(t,g,index):
 s,skew,pitch,stops=LINES[index]
 m=frame(t.attr(s,5)+skew)
 x,y,z=m
 root=t.pose(s)
 sector=Sector()
 b=sector[SPORT]
 for j,(d,v) in enumerate(stops):
  p=root+d*x+v*y
  ground=g.project(p[None,:])[0]
  height=float(p[1]-ground[0])
  print('Support',index,j,'at',round(ground[1],1),round(ground[2],1),'height',round(height,2))
  assert ground[3]<.001 and height>5.8 and abs(ground[2])>13.5
  (terminal if j in [0,len(stops)-1] else tower)(b,p,m,height)
 sag=.00079
 for (a,h),(d,v) in zip(stops,stops[1:]):
  u=np.linspace(0.,1.,17)
  points=root+(a+(d-a)*u[:,None])*x+(h+(v-h)*u[:,None]-sag*(d-a)**2*(u*(1.-u))[:,None])*y
  for side in [-1.,1.]:
   centres=points+z*side*SEPARATION
   # Two orthogonal planes, slightly increased gauge at a distance.
   for normal in [y,z]:
    rope=centres[None,:,:]+normal[None,None,:]*np.array([-.037,.037])[:,None,None]
    b.add(rope,tint=tag(CHARCOAL,5),tex=uv(*np.meshgrid(u,[-1.,1.])),norm=normal)
   road=g.project(centres)
   delta=centres[:,1]-road[:,0]
   assert (delta[np.abs(road[:,2])<9.]>13.4).all()
 sector.write('haul'+str(index))
 return {'s':s,'origin':root.tolist(),'axis':x.tolist(),'stops':stops,'sep':SEPARATION,
         'sag':sag,'pitch':pitch}

if __name__=='__main__':
 track=Course('alps'); ground=Ground(False)
 cabin()
 lines=[cables(track,ground,j) for j in range(len(LINES))]
 (DIR/'lift_paths.json').write_text(json.dumps(lines,separators=(',',':'))+'\n')

