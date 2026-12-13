"""Build banked drainage, reflector strips, switchback and tunnel furniture.
One welded vertex/index stream per visible group, plus a separately breakable
gate. The original road, timing strips, launch positions and collision stay put.
"""
from mesh_workshop import *
from survey import Course,Banks
HARDWARE=5
def frame(yaw,pitch=0.):
 x=np.array([np.cos(yaw),0.,-np.sin(yaw)])
 z=np.array([np.sin(yaw)*np.cos(pitch),-np.sin(pitch),np.cos(yaw)*np.cos(pitch)])
 return np.stack([x,np.cross(z,x),z],axis=0)
def tag(c,k):return np.array([*c,float(k)/16.])
steel=(.24,.24,.22)
chrome=(.46,.477,.48)
iron=(.079,.081,.083)
paint=(.674,.69,.671)
orange=(.856,.237,.017)
slate=(.169,.154,.123)
black=(.041,.039,.036)
flat_uv=uv(*np.meshgrid([0.,1.],[1.,0.]))
def quad(b,p,a,h,c,kind=0,tex=flat_uv):
 corners=p+np.array([[-a+h,a+h],[-a-h,a-h]])*.5
 norm=unit(np.cross(a,h))
 b.add(corners,tex,tag(c,kind),norm)
def box(b,p,m,size,c,k=0):
 x,y,z=m*np.array(size)[:,None]
 for a,h,n in [(x,y,z),(z,x,y),(y,z,x)]:
  quad(b,p+.5*n,a,h,c,k)
  quad(b,p-.5*n,-a,h,c,k)
def tube(b,a,z,r,c,k=1,count=6,cap=False):
 d=unit(z-a)
 x=unit(np.cross(d,[0,1,0] if abs(d[1])<.96 else [1,0,0]))
 y=np.cross(d,x)
 th=np.linspace(0.,2*np.pi,count+1)
 edge=np.cos(th)[:,None]*x+np.sin(th)[:,None]*y
 points=np.stack([a+r*edge,z+r*edge])
 b.add(points,uv(*np.meshgrid(th/(2*np.pi),[0.,np.linalg.norm(z-a)])),tag(c,k),np.broadcast_to(edge,points.shape),flip=True)
 if cap:
  for p,n,sign in [(a,-d,1),(z,d,-1)]:
   poly=np.vstack([p,p+r*edge])
   seq=np.arange(1,count+1)
   idx=np.stack([np.zeros_like(seq),seq,seq+1],axis=1)
   b.add(poly,tint=tag(c,k),norm=n,idx=idx,flip=sign<0)
def plate(b,p,m,w,h,r,tex=0,col=paint):
 # Bent corners, metal hem, amber face on the inside of a bend.
 cuts=[]
 for i in range(4):
  t=np.linspace(i*np.pi*.5,(i+1)*np.pi*.5,4)
  corner=(i+.5)*np.pi*.5
  x=np.sign(np.cos(corner))*(w*.5-r)+r*np.cos(t)
  y=np.sign(np.sin(corner))*(h*.5-r)+r*np.sin(t)
  cuts.extend(np.stack([x,y],axis=-1))
 cuts=np.array([*cuts,cuts[0]])
 z=m[2]
 edge=cuts@m[:2]
 b.add(np.stack([p-.042*z+edge,p+edge]),tint=tag(steel,1),flip=True)
 pos=np.vstack([p,p+edge])
 uv0=np.vstack([[.5,.5],cuts/[w,h]+.5])
 seq=np.arange(1,len(cuts))
 idx=np.stack([np.zeros_like(seq),seq,seq+1],axis=1)
 b.add(pos,uv0,tag(col,tex),z,idx,True)
 b.add(pos-.042*z,uv0,tag(steel,1),-z,idx)
def chevron(b,t,bank,s,direction):
 side=-direction
 lane=side*7.98
 y=bank.at(s,lane)[1]
 base=t.pose(s,lane)
 base[1]=y
 if y-t.attr(s,2)>1.18 or y-t.attr(s,2)<-1.:return
 yaw=t.attr(s,5)-.28*side
 m=frame(yaw)
 x,y,z=m
 h=1.455
 tube(b,base-.34*y,base+(h+.262)*y,.049,steel,1,8,True)
 tube(b,base-.1*y,base+.183*y,.096,slate,0,8,True)
 for sign in [-1,1]:
  p=base+(h+.24*sign)*y+.065*z
  box(b,p,m,[.57,.056,.061],iron,1)
  tube(b,p-.092*z,p+.114*z,.022,chrome,1,6,True)
 plate(b,base+y*h+.127*z,m,.69,.874,.048,3 if direction>0 else 4)
def ditch(b,t,bank,lo,hi):
 # Concrete gutter and individual grate slats set into the downhill side.
 s=np.arange(lo,hi+.25,.5)
 profile=np.array([[6.782,.004],[6.845,.019],[6.887,.015],[6.946,-.053],[7.13,-.053],[7.207,.037],[7.24,.067],[7.32,.074],[7.37,-.139]])
 ss,u=np.meshgrid(s,profile[:,0],indexing='ij')
 v=profile[:,1]
 v=np.tile(v,(len(s),1))
 v+=.025*np.sin(ss*.185)*step(6.876,7.32,u)
 tuck=step(.0,2.5,np.minimum(ss-lo,hi-ss))
 v-=.19*(1.-tuck)
 q=t.pose(ss,u,v)
 tint=rgba(.29,.264,.233,6/16.)
 b.add(q,uv((u-6.78)*1.623,ss*.319),tint,flip=True)
 for sec in np.arange(lo+6.,hi-3,16):
  R=frame(t.attr(sec,5),t.attr(sec,4))
  center=t.pose(sec,7.05,up=.035)
  box(b,center-.054*R[1],R,[.421,.061,1.],black,0)
  for side in [-1,1]:box(b,center+side*.196*R[0],R,[.039,.041,1.],iron,1)
  for j in range(11):
   pt=center+.087*(j-5)*R[2]
   box(b,pt,R,[.368,.025,.041],iron,1)
def reflector(b,t,start,end):
 for s in np.arange(start+7,end-5.,12.):
  k=frame(t.attr(s,5)+.22,t.attr(s,4))
  x,y,z=k
  p=t.pose(s,-7.394,up=.675)
  box(b,p,k,[.042,.112,.15],iron,1)
  box(b,p+.022*x,k,[.022,.077,.09],orange,2)
  quad(b,p+.031*x+.08*z,x*.059,y*.085,orange,2)
  tube(b,p-.124*x,p+.04*x,.019,chrome,1,6,True)
def pass_route(t,bank):
 for idx,(lo,hi) in enumerate([(0,475),(1180,1580),(1580,1920),(1920,2420)]):
  group=Sector()
  b=group[HARDWARE]
  for a,z in [(94,244),(319,470),(1244,1394),(1544,1710),(1888,2052),(2150,2272)]:
   if lo<=a<hi:reflector(b,t,a,z)
  for a,z in [(43,142),(312,406),(1186,1282),(1320,1478),(1694,1830),(2272,2361)]:
   if lo<=a<hi:ditch(b,t,bank,a,z)
  # A few cues at the strongest changes of direction. Preserve long open
  # stretches and leave visual room before launch and split decisions.
  for s,d,count in [(82,1,3),(304,-1,3),(405,1,3),(1211,-1,3),(1461,1,2),(1705,-1,3),(1951,1,3),(2126,-1,2),(2303,-1,2)]:
   if lo<=s<hi:
    for i in range(count):chevron(b,t,bank,s+i*13.,d)
  group.write('pass'+str(idx))
def arch_curve(t,s,sign,radius,base=1.):
 theta=np.linspace(-np.pi*.5,np.pi*.5,42)
 origin=t.pose(s,0.,fork=True)
 m=frame(0. if sign==1 else np.pi,sign*t.attr(s,4))
 return origin+radius*np.sin(theta)[:,None]*m[0]+(base+(radius+1.89)*np.cos(theta))[:,None]*m[1],m
def gallery(t):
 inside=Sector()
 b=inside[HARDWARE]
 # Recessed concrete ribs and a shallow hard shoulder.
 for k,s in enumerate(range(1653,2159,22)):
  centre=t.pose(s,0.,fork=True)
  m=frame(0.,t.attr(s,4))
  x,y,z=m
  curve,_=arch_curve(t,s,1,4.667)
  ring,_=arch_curve(t,s,1,4.959)
  for outer,inner in [(ring+.156*z,curve+.156*z),(curve+.156*z,curve-.156*z),(curve-.156*z,ring-.156*z)]:
   b.add(np.stack([outer,inner]),tint=tag((.2,.209,.21),6))
  for side in [-1,1]:
   a=centre+x*4.66*side
   box(b,a+.5*y,m,[.4,1.5,.31],slate,6)
   # Retroreflective bands on low kerbs under the existing wall-mounted lamps.
   box(b,a-.338*x*side+.51*y,m,[.47,1.02,.45],iron,1)
   box(b,a-.34*x*side+.83*y,m,[.49,.164,.46],orange,2)
   if k%3==0:
    plate(b,centre+4.05*x*side+1.72*y+z*.208,m,.425,.62,.033,7 if side==1 else 8,orange)
 for side in [-1,1]:
  s=np.arange(1651.,2160.1,1.)
  profile=np.array([[4.06,-.14],[4.06,.136],[4.13,.186],[5.,.199],[5.,-.14]])
  ss,u=np.meshgrid(s,profile[:,0]*side,indexing='ij')
  b.add(t.pose(ss,u,profile[:,1],True),uv(u*1.3,ss*.26),tag((.186,.183,.169),6))
  for k in [1.28,1.49,3.98]:
   d=np.linspace(0,np.pi*2,7)
   u=4.64 if k<1.8 else 4.185
   ss,x=np.meshgrid(s[::2],side*(u+.056*np.cos(d)),indexing='ij')
   b.add(t.pose(ss,x,k+.056*np.sin(d),True),tint=tag(iron if k!=1.49 else (.512,.254,.086),1))
 inside.write('gallery')
 for sign,s in [(1,1650),(-1,2160)]:
  front=Sector()
  b=front[HARDWARE]
  p=t.pose(s,0.,fork=True)
  m=frame(0. if sign==1 else np.pi,sign*t.attr(s,4))
  x,y,z=m
  # Ring-course blocks, black shadow reveals and amber segmented headers.
  for r,w,offset,c,k in [(4.70,.5,1.136,iron,1),(5.20,.123,1.123,paint,6)]:
   for j in range(29):
    a0=np.pi*j/29.-np.pi*.5+.002
    a1=a0+np.pi/29.-.004
    th,rad=np.meshgrid(np.linspace(a0,a1,4),[r,r+w])
    pt=p+np.sin(th)[:,:,None]*rad[:,:,None]*x+(1.+np.cos(th)*(rad+1.92))[:,:,None]*y
    tone=(.54,.321,.072) if k==1 and j%2==0 else c
    b.add(pt+z*offset,tint=tag(tone,k),flip=True)
    b.add(np.stack([pt[0]+z*.76,pt[0]+z*offset]),tint=tag(c,k))
  for side in [-1,1]:
   pt=p+x*5.96*side+z*1.094
   box(b,pt+2.12*y,m,[.617,4.34,.164],iron,1)
   quad(b,pt+2.15*y+.094*z,.582*x,4.31*y,orange,7 if side==1 else 8)
   box(b,pt+4.48*y,m,[.615,.28,.292],iron,1)
   quad(b,pt+4.48*y+z*.154,x*.51,y*.167,(.92,.556,.159),2)
   for up in [1.,2.6,4.2]:
    for a in [-1,1]:
     corner=pt+up*y+x*a*.193
     tube(b,corner+.092*z,corner+.129*z,.029,steel,1,7,True)
  plate(b,p+8.462*y+z*1.168,m,4.61,.618,.04,9,slate)
  front.write('portal'+str(s))
 gate=Sector()
 b=gate[HARDWARE]
 s=1649.9
 p=t.pose(s,0.,fork=True)
 m=frame(0.,t.attr(s,4))
 x,y,z=m
 for sign in [-1,1]:
  for h in [1.2,4.4]:
   panel=p+2.31*x*sign+h*y+z*.401
   box(b,panel,m,[4.82,.334,.09],iron,1)
   quad(b,panel+.053*z,x*4.63,y*.28,orange,10)
   for j in [-2.15,-1.2,1.2,2.15]:
    pos=panel+x*j
    tube(b,pos+z*.056,pos+z*.091,.049,chrome,1,8,True)
 gate.write('shutters')
if __name__=='__main__':
 track=Course('alps')
 pass_route(track,Banks(track))
 gallery(track)
