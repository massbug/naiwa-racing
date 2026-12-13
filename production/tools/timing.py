"""Trackside fittings, sized in metres to match the unchanged race triggers.
Run from the project root with the route_table.gd survey present.
"""
from furnish import frame,box,tube,tag,quad,iron,orange,steel,black,chrome,paint,HARDWARE
from mesh_workshop import *
from survey import Course,geometry
from PIL import Image,ImageDraw,ImageFont

STOPS=[(196,-3.22),(594,3.34),(1072,2.86),(1408,-3.4),(1908,3.34),(2240,-2.91)]
# The side metalwork is fitted to the original ramp edges, not to a single
# straight cube. This is important on the uphill side of a tight bend.
def launch(t,s,u):
 assembly=Sector()
 b=assembly[HARDWARE]
 def point(d,x,h=0.):
  return t.pose(s-11+d,u+x,.031+.13*d+h)
 def basis(d):
  x=unit(point(d,1.)-point(d,-1.))
  z=unit(point(d-.02,0.)-point(d+.02,0.))
  y=unit(np.cross(z,x))
  return np.stack([x,y,np.cross(x,y)])
 reference=point(*np.meshgrid(np.arange(12),[-1.91,1.91],indexing='ij')).reshape(-1,3)
 old=min([p for _,_,k,p,n,c,uv,idx,inst in geometry('alps') if k=='extra3' and len(p)==24 and uv[:,1].max()>.9],key=lambda p:np.linalg.norm(p.mean(0)-reference.mean(0)))
 error=np.max(np.linalg.norm(old-reference,axis=1))
 assert error<.002,(s,error)
 for side in [-1,1]:
  # Upper and lower steel extrusions with a returned lip, pressed ribs,
  # seams between rails and a narrow high-grip strip.
  channel=np.array([[1.78,.002],[1.78,.013],[1.8,.027],[1.923,.027],[1.943,.007],[1.943,-.084],[1.917,-.099],[1.90,-.099]])
  for i in range(len(channel)-1):
   xx=channel[i:i+2,0]
   yy=channel[i:i+2,1]
   ds,xx=np.meshgrid(np.arange(12),xx,indexing='ij')
   shape=point(ds,side*xx,yy[None,:])
   tex=uv(np.array([0.,1.]),ds/11.)
   k=11 if i==2 else 1
   col=orange if k==11 else steel if i in [1,3] else iron
   b.add(shape,tex,tag(col,k),flip=side<0)
  for d in np.linspace(.26,10.72,14):
   m=basis(d)
   p=point(d,side*1.875,.022)
   tube(b,p,p+.017*m[1],.021,steel,1,6,True)
  for j,d in enumerate([1.,3.,5.,7.,9.,10.86]):
   m=frame(t.attr(s+d-11.,5))
   x,y,z=m
   top=point(d,side*1.947,-.014)
   bottom=t.pose(s+d-11.,u+side*1.947,.027)
   height=top[1]-bottom[1]
   centre=(top+bottom)*.5
   box(b,centre,m,[.066,height,.12],iron,1)
   box(b,bottom,m,[.194,.051,.37],steel,1)
   box(b,top-.053*y,m,[.106,.084,.198],chrome,1)
   anchors=[bottom+.079*y,top-.047*y]
   for p in anchors:tube(b,p+side*.025*x,p+side*.066*x,.024,steel,1,6,True)
   if d>2.:
    v=point(d-1.87,side*1.932,-.111)
    tube(b,v,bottom+.061*y,.047,steel,1,6)
    box(b,top-.095*y+.083*z,m,[.084,.147,.054],black,1)
    quad(b,top-.095*y+.112*z,.057*x,.103*y,orange,2)
  d=np.arange(12.)
  z=t.pose(s-11+d,u+side*1.916,.024)
  b.add(np.stack([z,z+np.array([0.,.059,0.])]),tint=tag(iron,1),flip=side>0)
 # A pair of perforated cap plates. High-contrast paint remains inside
 # the usable deck width and does not conceal the landing horizon.
 for d in [.125,10.884]:
  m=basis(d)
  p=point(d,0.,.011)
  box(b,p,m,[3.57,.022,.207],steel,1)
  for i in range(-4,5):
   hz=p+.412*i*m[0]
   tube(b,hz,hz+.021*m[1],.026,iron,1,6,True)
 m=frame(t.attr(s,5))
 x,y,z=m
 for up in [.084,.61,1.405]:
  box(b,t.pose(s,u,up)-.034*z,m,[3.84,.084,.114],iron,1)
 for off in [-1.78,-.64,.64,1.78]:
  box(b,t.pose(s,u+off,.726)-.035*z,m,[.088,1.404,.11],steel,1)
 assembly.write('takeoff'+str(s))

PRINT=6
ink=(.021,.035,.044)
def banner(b,p,w,h,m,r,material,fold=.0,back=False,kind=0):
 x,y,z=m
 u,v=np.meshgrid(np.linspace(0.,1.,max(2,int(w*3)+1)),np.linspace(0.,1.,max(2,int(h*4)+1)))
 if back:x,z=-x,-z
 edge=(4.*u*(1.-u))*(4.*v*(1.-v))
 cloth=fold*(.11*edge+.026*np.sin(22.*u+3.*v)+.013*np.cos(78.*u-4.*v)+.017*np.sin(9.*v+29.*u))
 pos=p+(w*(u-.5))[...,None]*x+(h*(.5-v))[...,None]*y+(cloth+r)[...,None]*z
 # Wind weights are zero at the perimeter. UV remains local for thread seams.
 b.add(pos,uv(u,v),rgba(edge*fold,material/16.,kind/16.),flip=False)
def truss(b,a,z,r,u,v):
 d=z-a
 L=np.linalg.norm(d)
 axis=d/L
 for side in [-1,1]:
  for near in [-1,1]:
   span=r*(side*u+near*v)
   tube(b,a+span,z+span,.044,steel,1,8,True)
 n=int(L/.77)
 for i in range(n):
  l=a+d*(i/n)
  h=l+d/n
  sign=1. if i%2 else -1.
  for x,y in [(u,v),(v,u)]:
   for k in [-1,1]:
    offset=r*(x*k+y*sign)
    tube(b,l+offset,h+offset-2.*r*sign*y,.019,chrome,1,5)
    if i%4==0:tube(b,l+offset,l+offset-2.*r*sign*y,.026,iron,1,6)
def finish(t):
 group=Sector()
 b=group[HARDWARE]
 a=group[PRINT]
 m=frame(t.attr(2400.,5))
 x,y,z=m
 p=t.pose(2400.)
 tree=t.name=='pine'
 length=7.45
 floor=4.24
 # Two truss sections and rear tension rods. Scorer's camera heads stay
 # above the outside shoulders. The course centre has 4.2m of clearance.
 for side in [-1,1]:
  post=p+x*length*side
  truss(b,post-.47*y,post+(floor+1.88)*y,.267,x,z)
  box(b,post+.19*y,m,[.935,1.1,.946],ink)
  box(b,post+.755*y,m,[.915,.063,.919],orange)
  for j in range(2):
   pt=post+y*(1.79+j*1.44)
   box(b,pt,m,[.728,1.43,.646],ink)
   for back in (False,True):banner(a,pt,1.43,.716,np.stack([-y,x,z]),.333,4,back=back)
  head=post-x*side*.463+y*3.72
  box(b,head,m,[.33,.247,.26],steel,1)
  tube(b,head,head+.203*z,.103,black,1,10,True)
  tube(b,head+.198*z,head+.22*z,.067,orange,2,10,True)
  for up in (4.23,6.06):
   box(b,post+up*y,m,[.681,.099,.701],steel,1)
  for k in [-1,1]:
   # A narrow pair of guy wires lands outside the course.
   tube(b,post+5.83*y+z*.27*k,post-.52*y+5.9*z*k+1.17*side*x,.014,iron,1,4)
 # Walkway over the timing line.
 mid=p+(floor+.849)*y
 for h in [-.88,.88]:
  q=mid+y*h
  truss(b,q-length*x,q+length*x,.165,y,z)
 for j in range(17):
  knot=mid+x*14.2*(j/16.-.5)
  tube(b,knot-.87*y,knot+.87*y,.024,iron,1,5)
  for direction in [-1,1]:
   for sign in [-1,1]:
    lug=knot+.18*direction*z+sign*.838*y
    tube(b,lug,lug+z*direction*.101,.032,steel,1,6,True)
 for back in [True,False]:banner(a,mid,14.28,1.746,m,.215,0,.53,back)
 # Distance indicators are roadside boards. Offer the driver a clear
 # view through the forest without placing anything on the driving ribbon.
 for index,s in enumerate([2200.,2300.,2350.]):
  if tree and s==2200.:side=-1.
  else:side=1.
  u=side*(t.attr(s,7)+.719)
  q=t.pose(s,u)
  pivot=frame(t.attr(s,5)-side*.264)
  right,up,fore=pivot
  cross=q+y*1.49
  for d in [-.341,.341]:
   base=q+right*d
   tube(b,base-1.22*y,base+1.632*y,.036,steel,1,6,True)
  box(b,cross,pivot,[1.04,.53,.11],black)
  banner(a,cross,1.022,.512,pivot,.06,1+index)
 # Three low, tied fabric sheets along each exit apron. Follow the local
 # road metric including its slope at the finish of the alpine course.
 for side in [-1,1]:
  for j in range(4):
   s=2393.-j*5.
   s2=s+4.96
   here=t.pose(s,(t.attr(s,7)+.23)*side,.0)
   gone=t.pose(s2,(t.attr(s2,7)+.23)*side,.0)
   right=-unit(gone-here)*side
   into=unit(np.cross(right,y))
   m0=np.stack([right,np.cross(into,right),into])
   tube(b,here-.293*y,here+1.12*y,.026,steel,1,6,True)
   tube(b,gone-.293*y,gone+1.12*y,.026,steel,1,6,True)
   for y0 in [.1,1.035]:
    tube(b,here+y0*y,gone+y0*y,.022,iron,1,4)
   width=np.linalg.norm(gone-here)
   centre=(here+gone)*.5+.58*y
   banner(a,centre,width-.16,.862,m0,.053,5,.72,kind=1)
 group.write(t.name+'Finish')

if __name__=='__main__':
 t=Course('alps')
 for s,u in STOPS:launch(t,s,u)
 for course in ['alps','pine']:finish(Course(course))
