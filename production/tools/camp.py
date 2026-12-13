"""The visible runout beyond the two timing lines. All geometry is placed
outside the playable interval. The length of the measured route is unchanged."""
from furnish import frame,box,tube,quad,plate,tag,HARDWARE,iron,steel,paint,orange,black,chrome
from mesh_workshop import *
from survey import Course,Banks
from timing import banner,PRINT
rng=np.random.default_rng(472917)
oak=(.179,.086,.046)
eaves=(.118,.046,.021)
fir=(.069,.112,.108)
linen=(.638,.571,.461)
sash=(.42,.117,.046)
glass=(.046,.127,.18)
concrete=(.262,.256,.236)

def chalet(b,base,yaw,w,d,stories,plaster,roof,basement=1.8):
 m=frame(yaw)
 x,y,z=m
 def at(a,h,l):return base+x*a+y*h+z*l
 height=2.79*stories
 # Substantial masonry plinth on the valley side supporting the timber floors.
 box(b,at(0,.13-basement*.5,0),m,[w+.23,basement+.3,d+.23],concrete,6)
 box(b,at(0,1.493,0),m,[w,2.63,d],plaster)
 if stories>1:box(b,at(0,2.73+(height-2.74)*.5,0),m,[w,height-2.68,d],oak)
 for j in range(1,stories):
  box(b,at(0,j*2.79-.058,0),m,[w+.47,.218,d+.37],eaves)
  for i in range(1,13):
   a=.19*i+j*2.79
   col=tuple(np.array(oak)*rng.uniform(.77,1.15))
   quad(b,at(0,a,.5*d+.014),x*w,y*.168,col)
 # Gables, overhanging sheet roof, rafters, seams and gutter.
 rise=w*.294
 for side in (1,-1):
  corners=np.array([at(-.5*w,height,side*d*.5),at(0,height+rise,side*d*.5),at(.5*w,height,side*d*.5)])
  b.add(corners,tint=tag(eaves,0),norm=z*side,idx=np.array([[0,1,2]]),flip=side<0)
  if side==1:
   dormer=at(0.,height+.35*rise,d*.5)
   for radius,offset,c in ((.148,.057,oak),(.103,.087,linen),(.086,.11,glass)):
    r=min(4.84,rise)
    tube(b,dormer,dormer+offset*z,radius*r,c,1 if c==glass else 0,14,True)
   for v in [x,y]:
    beam=np.stack([v,np.cross(z,v),z])
    box(b,dormer+.147*z,beam,[.19*min(4.84,rise),.071,.086],linen)
   for j in [-1,1]:
    off=d*.5+.079
    for a in np.arange(1.38,.5*w-.317,1.02):
     H=max(.23,rise-.588*a)
     box(b,at(j*a,height+.484*H,off),m,[.15,H,.112],oak)
   box(b,at(0,height+.047,d*.5+.076),m,[w+.23,.148,.147],eaves)
  slope=side*.59
  cross=unit(x-y*slope)
  up=np.cross(z,cross)
  plane=np.stack((cross,up,z))
  depth=d+1.63
  span=(w*.5+.88)*np.hypot(1,.59)
  peak=at(0,height+rise+.087,0)
  low=peak+cross*span*side
  box(b,(low+peak)*.5,plane,[span+.105,.163,depth],roof,1)
  box(b,low-.09*y,m,[.13,.23,depth+.02],iron,1)
  for q in np.arange(-.5*depth,.5*depth+.04,.71):
   tube(b,low+q*z+.083*up,peak+q*z+.083*up,.024,iron,1,4)
  for face in (1,-1):
   box(b,(low+peak)*.5-.07*up+face*depth*.5*z,plane,[span+.06,.241,.134],eaves)
  for end in (-1,1):box(b,at((.5*w-.16)*side,height*.5,(.5*d+.01)*end),m,[.162,height,.13],eaves)
 tube(b,at(-.272*w,height+rise*.24,-.264*d),at(-.272*w,height+rise+.717,-.264*d),.23,steel,1,8,True)
 box(b,at(-.272*w,height+rise+.803,-.264*d),m,[.66,.105,.71],iron)
 # Deep frames, differentiated shutters, balcony balusters and rail caps.
 bays=max(3,int(w/2.66))
 for floor in range(stories):
  if floor==1:
   rail=at(0,2.94,d*.5+.95)
   box(b,rail-.131*y-.49*z,m,[w-.45,.168,1.15],oak)
   box(b,rail+.732*y,m,[w-.39,.112,.131],eaves)
   for a in np.arange(-.5*w+.37,.5*w-.25,.271):
    box(b,rail+.31*y+a*x,m,[.104,.829,.108],oak)
  for col in range(bays):
   u=(col+.5-bays/2)*w/bays
   door=floor==0 and col==bays//2
   W,H=(1.658,2.318) if door else (1.144,1.212)
   p=at(u,2.61+2.79*floor-H*.5,d*.5+.029)
   box(b,p,m,[W+.24,H+.206,.11],eaves)
   pane=glass if (col+floor)%3 else (.162,.212,.214)
   quad(b,p+.059*z,x*W,y*H,pane,1)
   box(b,p+.097*z,m,[.078,H,.074],linen)
   box(b,p+.103*z+(.33 if door else .096)*y,m,[W,.081,.074],linen)
   box(b,p+.109*z-y*(H*.5+.07),m,[W+.31,.094,.263],linen)
   if not door:
    for sign in [-1,1]:box(b,p+sign*.884*x+.03*z,m,[.41,H+.013,.083],sash if floor else fir)
 for i in (-1,1):
  for j in np.arange(0.,d-1,2.37):
   side=at(i*(w*.5+.022),1.681,j-.37*d)
   quad(b,side,-i*z*1.44,y*1.57,eaves)
   quad(b,side+x*i*.034,-i*z*1.26,y*1.34,glass,1)
   box(b,side+x*i*.092,m,[.066,1.4,.074],linen)

def tent(b,p,angle,w,col):
 m=frame(angle)
 x,y,z=m
 for direction in range(4):
  edge=frame(angle+direction*np.pi*.5)
  a,up,n=edge
  corner=p+2.21*up+w*.5*n
  box(b,corner,edge,[w,.281,.043],col)
  points=np.array([corner-a*w*.5,corner+a*w*.5,p+3.43*y])
  b.add(points,tint=tag(col,0),norm=unit(n+1.68*y),idx=np.array([[0,2,1]]))
  rod=p+w*.489*(n+a)
  tube(b,rod-.429*y,rod+2.346*y,.044,steel,1,6)
  box(b,rod+.08*y,m,[.291,.37,.27],black)
  if direction==2:quad(b,corner-1.18*y,a*w,y*2.1,tuple(np.array(col)*.36))
 box(b,p+.762*y,m,[w*.71,.087,.74],paint)
 for i in (-1,1):
  box(b,p+.376*y+x*i*w*.277,m,[.253,.77,.68],iron)
  box(b,p+.934*y+x*i*.723,m,[.78,.45,.426],black)

def rail(b,t,s0,u0,s1,u1):
 count=int(np.ceil((s1-s0)/3.3))
 front=None
 for u,s in zip(np.linspace(u0,u1,count+1),np.linspace(s0,s1,count+1)):
  node=t.pose(s,u)
  x,y,z=frame(t.attr(s,5))
  box(b,node+.203*y,frame(t.attr(s,5)),[.153,1.43,.134],iron,1)
  if front is not None:
   d=node-front
   a=unit(d)
   f=unit(np.cross(a,y))
   pivot=np.stack([a,np.cross(f,a),f])
   depth=np.linalg.norm(d)+.06
   box(b,(front+node)*.5+.679*y,pivot,[depth,.365,.073],steel,1)
   box(b,(front+node)*.5+.819*y,pivot,[depth,.083,.132],chrome,1)
  front=node

def water_barrier(b,base,m,color,bright):
 x,y,z=m
 # One continuous injection-moulded profile, with a rounded toe and four
 # chamfered corners. The foot intersects the local grade under both ends.
 profile=[(-.114,.427,.798),(.064,.434,.791),(.132,.425,.777),(.185,.417,.782),(.264,.421,.783),(.327,.381,.78),(.597,.246,.753),(.691,.227,.744),(.736,.239,.737),(.884,.239,.737),(.94,.199,.704),(.951,.164,.663)]
 def ring(h,w,d):
  cut=min(.093,w*.6)
  rect=np.array([[-w+cut,d],[w-cut,d],[w,d-cut],[w,-d+cut],[w-cut,-d],[-w+cut,-d],[-w,-d+cut],[-w,d-cut],[-w+cut,d]])
  return base+rect[:,0,None]*x+rect[:,1,None]*z+h*y
 sides=np.array([ring(*v) for v in profile])
 for j,(lower,upper) in enumerate(zip(sides,sides[1:])):
  col=tuple(np.array(color)*(.31 if j==0 else (.714 if j in (1,6,7) else 1.)))
  b.add(np.stack([lower,upper]),tint=tag(col,0),flat=True)
 quad(b,base+.951*y,x*.335,-z*1.447,color)
 for off in [-.51,.51]:
  tube(b,base+.95*y+off*z,base+.983*y+off*z,.082,black if off>0 else color,1,8,True)
 for sign in [-1.,1.]:
  for k in range(-2,3):
   at=base+(k*.279)*z+.806*y+x*.237*sign
   box(b,at,m,[.019,.123,.078],tuple(np.array(color)*.654))
  p=base+z*sign*.757+.704*y
  quad(b,p,x*.355*sign,y*.158,black)
  quad(b,p+.006*sign*z,x*.305*sign,y*.111,paint if bright else orange,2)
  for k in [-.135,.135]:
   p=base+x*k+.116*y+.78*sign*z
   box(b,p,m,[.151,.103,.029],black)
 # Two recessed moulding ribs and side reflectors anchor the scale.
 for q in [-1.,1.]:
  for u in [-.465,0.,.465]:
   fit=np.stack([unit(x+.496*y*q),unit(y-.496*x*q),z])
   box(b,base+.448*y+.328*x*q+u*z,fit,[.032,.256,.059],tuple(np.array(color)*.677))

def make(key):
 pine=key=='pine'
 t=Course(key);bank=Banks(t)
 group=Sector();b=group[HARDWARE]
 m=frame(t.attr(2400.,5))
 x,y,z=m; yaw=t.attr(2400.,5)
 # Everything ahead is outside the drivable course. Leave a clear view
 # through the timing gantry and the actual photo-finish camera.
 if not pine:
  chalet(b,t.pose(2516.,-3.9,.07),yaw+.119,15.94,11.66,3,linen,fir,8.7)
  chalet(b,t.pose(2541.,5.07,.42),yaw-.252,11.42,10.72,3,(.591,.38,.204),(.246,.041,.022))
  chalet(b,t.pose(2479.,10.9,.53),yaw-.591,7.68,7.71,2,(.527,.492,.433),fir,1.95)
  chalet(b,t.pose(2576.,-18.,-3.03),yaw+.28,19.,13.1,4,(.524,.409,.291),fir,13.)
  tent(b,t.pose(2452.,-5.,.046),yaw+.051,3.723,(.738,.671,.52))
  tent(b,t.pose(2460.,-5.,.046),yaw+.051,3.723,(.096,.141,.163))
  rail(b,t,2403.,-6.84,2472.,-6.84)
  rail(b,t,2403.,6.89,2452.,6.89)
  rail(b,t,2472.,-6.87,2501.,-4.69)
  # Utility lighting, with a cantilevered luminaire and shielded top.
  for i,s in enumerate([2446.,2471.,2497.]):
   foot=t.pose(s,-6.973)
   pole=foot+6.72*y
   tube(b,foot-y,pole,.116,steel,1,8)
   tube(b,pole-.49*y,pole+2.17*x,.061,steel,1,7)
   box(b,pole+2.37*x,m,[1.019,.284,.583],iron,1)
   box(b,pole+2.37*x-.157*y,m,[.931,.052,.458],(.489,.527,.489),2)
  for k,s in enumerate(np.arange(2411.,2490.,6.91)):
   a=t.pose(s,0.,.019)
   d=t.pose(s+2.891,.0,.019)
   quad(b,(a+d)*.5,x*.14,d-a,(.364,.383,.372),0)
 else:
  chalet(b,t.pose(2482.,-1.79),yaw+.284,10.98,7.912,2,oak,fir,2.)
  tent(b,t.pose(2433.,4.61),yaw-.29,3.72,(.582,.17,.046))
  tent(b,t.pose(2440.,4.44),yaw-.29,3.72,(.584,.536,.466))
 for side in [-1,1]:
  for j in range(5):
   at=t.pose(2413.67+j*6.74,side*(5.931-j*.409))
   water_barrier(b,at,m,orange if j%2==0 else paint,j%2==0)
  for j in range(2):
   at=t.pose(2416.+j*11.13,side*6.31)
   pole=at+5.86*y
   tube(b,at-.319*y,pole,.063,steel,1,7)
   tube(b,pole,pole-side*1.169*x,.022,iron,1)
   banner(group[PRINT],pole-.56*side*x-1.81*y,3.51,1.,np.stack([-y,x,z]),.034,4,.65)
 if pine:posts=3
 else:posts=5
 for j in range(posts):
  p=t.pose(2464. if pine else 2497.,(j-(posts-1)/2)*1.5-1.,.0)
  box(b,p+.629*y,m,[1.476,1.53,.923],concrete,6)
  plate(b,p+1.302*y+.555*z,m,.83,.834,.05,3)
 group.write(key+'Base')
 # Root stems in the actual shoulder and fold their feet into the cut.
 plants=[]
 for s in np.arange(2446. if pine else 2451.,2516. if pine else 2597.,3.72):
  for side in [-1,1]:
   for k in range(4):
    if rng.random()<.34:continue
    u=side*(9.2+k*5.29+rng.uniform(-.61,2.35))
    if not pine and ((u<0 and 2500<s<2528 and u>-16.) or (u>0 and s<2494 and u<17.) or (s>2521 and u<0 and u>-25.)):continue
    if pine and u<0 and 2468<s<2497:continue
    if not pine and s<2500 and u>17.:continue
    p=bank.at(s+rng.uniform(-1.28,1.28),u)
    q=frame(rng.uniform(-np.pi,np.pi)).T
    scale=rng.uniform(.47,.89) if not pine else rng.uniform(.39,.673)
    transform=np.column_stack((q*scale,p-.211*y)).ravel()
    tone=rng.uniform(.61,1.01)
    plants.append(np.r_[transform,tone,tone,tone,1.])
 trees=np.array(plants,'<f4')
 (DIR/(key+'Stand.rte')).write_bytes(trees.tobytes())
 print(key,len(trees),trees.shape)
if __name__=='__main__':
 for key in ('alps','pine'):make(key)
