"""Reseat the older isolated polyhedra as scanned schist. Populate the fork
and exposed cut above the tunnel on the real upper envelope of both surfaces.
All projections and exclusion zones are in world metres, including the fork."""
from collections import defaultdict, Counter
import json,sys
from mesh_workshop import *
from survey import Course,geometry
from benches import RANGES,patch
from scipy.spatial import cKDTree
T=Course('alps')
home=ROOT/'landscape'/'grove'
rng=np.random.default_rng(604561)
r=rng.uniform

class Shell:
 def __init__(self):
  tris=[];models=[]
  for a,b in RANGES:
   _,p,_,_,_,_,i,_=patch(a,b)
   tris.append(p.reshape(-1,3)[i])
  for n,k,img,p,norm,color,tex,i,b in geometry('alps',['arch','earth','stone']):
   if k=='stone':
    models.append((len(p),b.copy()))
   elif k=='arch':tris.append(p[i])
   elif len(p)==1173:
    if tex[0,0]>0 and any(lo<=round(tex[0,1]*10)<hi for lo,hi in RANGES):continue
    tris.append(p[i])
  ab=np.concatenate(tris)
  a=ab[:,0]
  b=ab[:,1]-a
  c=ab[:,2]-a
  normals=np.cross(c,b)
  mask=np.abs(normals[:,1])>1.e-6
  self.o,self.b,self.c,self.n=a[mask],b[mask],c[mask],unit(normals[mask]*np.sign(normals[mask,1:2]))
  self.inv=1./(self.b[:,0]*self.c[:,2]-self.c[:,0]*self.b[:,2])
  self.tree=cKDTree(ab[mask][:,:,[0,2]].mean(1))
  self.models=models
  self.road=cKDTree(T.pose(np.arange(-100.,2600.,.5))[:,[0,2]])
  self.cut=cKDTree(T.pose(np.arange(1590.,2220.25,.5),fork=True)[:,[0,2]])
 def highest(self,q):
  out=[]
  for i in range(0,len(q),1024):
   t=q[i:i+1024]
   k=self.tree.query(t,k=48)[1]
   o=self.o[k];a=self.b[k];b=self.c[k]
   dx=t[:,:1]-o[:,:,0];dz=t[:,1:2]-o[:,:,2]
   u=(dx*b[:,:,2]-dz*b[:,:,0])*self.inv[k]
   v=(-dx*a[:,:,2]+dz*a[:,:,0])*self.inv[k]
   y=o[:,:,1]+u*a[:,:,1]+v*b[:,:,1]
   y[(u<-.0001)|(v<-.0001)|(u+v>1.0001)]=-1e5
   pick=(np.arange(len(y)),y.argmax(1))
   out.append(np.c_[t[:,0],y[pick],t[:,1],self.n[k[pick]]])
  return np.concatenate(out)
 def survey(self,q):
  grid=self.highest(q)
  d,i=self.road.query(q)
  road=-100.+i*.5
  g,j=self.cut.query(q)
  fork=1590.+j*.5
  access=(q[:,0]>T.attr(road,1))
  return grid[:,:3],grid[:,3:],d,g,road,fork,access
cells=defaultdict(lambda:defaultdict(list))
stats=Counter()
def scatter(s,cat,mesh,p,size,color,up=None,angle=None):
 if angle is None:angle=r(0.,np.pi*2.)
 if up is None:up=np.array([0.,1.,0.])
 bx=np.array([np.cos(angle),0.,np.sin(angle)])
 bz=unit(np.cross(bx,up))
 bx=np.cross(up,bz)
 mat=np.column_stack([np.stack([bx,up,bz],1)*np.asarray(size),p])
 assert np.linalg.det(mat[:,:3])>0.
 cells[int(np.floor(s/24.))][cat,mesh].append([*mat.ravel(),*color,1.])
 stats[cat]+=1

def stone(s,p,n,width,big=False):
 color=r(.64,.97)
 warmth=r(-.08,.13)
 name='rock'+str(rng.integers(0,5 if big or width>.42 else 2))
 up=unit(n+np.array([.0,1.16 if big else .45,.0]))
 h=width*r(.71,1.48) if big else width*r(.68,1.20)
 group='slab' if big else ('rock' if width>.3 else 'gravel')
 scatter(s,group,name,p-[0.,width*(.093 if big else .08),.0],(width,h,width*r(.77,1.14)),color*np.array([1.+warmth,1.,1.-warmth]),up)
def naturalize(shell):
 for n,data in shell.models:
  xy=data[:,[3,11]]
  pos,norm,d,g,road,fork,a=shell.survey(xy)
  size=np.linalg.norm(data[:,:3],axis=1)*r(1.19,1.91,len(data))
  w=np.minimum(size,np.minimum(d-7.39,g-5.76)*1.16)
  allowed=(pos[:,1]>-1000.)&(w>.045)&(road>-98)&(road<2490.)
  allowed&=~(a&((abs(road-362.)<19.)|(abs(road-1441.)<18.)))
  allowed&=~((g<10.)&((abs(fork-1650.)<12.)|(abs(fork-2160.)<12.)))
  allowed&=(norm[:,1]>.325)
  for j in np.flatnonzero(allowed):
   stone(road[j],pos[j],norm[j],w[j],n==540 and w[j]>1.2)

def claims(shell):
 cliff=Sector()
 for lo,hi,sign in [(1514.,1749.,1),(2085.,2295.,-1)]:
  # s follows the main course. On a tight bend the extra road can be
  # several dozen metres away at the same s, so distance tests must be 3D.
  s=r(lo,hi,10500)
  u=7.38+86.*rng.random(len(s))**2.38
  xyz0=T.pose(s,u)
  cloud=xyz0[:,[0,2]]
  extra=r(1650.,1770.,4000) if sign>0 else r(2040.,2160.,4000)
  ridge=T.pose(extra,r(-26.,94.,len(extra)),fork=True)
  pos,norm,d,g,road,fork,a=shell.survey(np.concatenate([cloud,ridge[:,[0,2]]]))
  x,y,z=pos.T; nx,ny,nz=norm.T
  near=np.minimum(d-7.39,g-5.15)
  m=(y>-1000.)&(near>.03)&a&(road<hi)&(road>lo)
  m&=~((g<10.5)&(abs(fork-(1650. if sign>0 else 2160.))<6.))
  pillar=(fork-1650. if sign>0 else 2160.-fork)
  ha=T.attr(road,2)
  m&=y>ha-8.
  noise=fbm(x*.071-1.4,z*.074,4)
  waste=fbm(x*.268,z*.26,3)
  wood=step(-.43,.43,noise+.42*waste)
  remote=(pillar>6.)&(y>T.attr(fork,2)+8.)
  spacious=np.where(pillar<-6.,g>10.,(g>12.)|remote)
  m&=~((abs(x-23.763)<5.91)&(pillar>-61.)&(pillar<2.))
  crags=m&((ny<.57)|(remote&(ny<.69)))&(near>=4.5)&(rng.random(len(y))<.16)
  occupied=[]
  for j in np.flatnonzero(crags):
   h=min(near[j]*.57,r(1.8,6.6))
   if pillar[j]<3.3 and g[j]<11.:continue
   if occupied and np.min(np.linalg.norm(np.array(occupied)-pos[j],axis=1))<h*1.21:continue
   # Fold the dark slabs into the bed, with a dipped cap instead of pyramids.
   occupied.append(pos[j])
   size=h*np.array([r(.56,.93),r(.66,1.5),r(.88,1.51)])
   if min(d[j]-size.max()-8.,g[j]-size.max()-6.)<0:continue
   crag(cliff[0],pos[j]-[0.,.29*size[1],0.],size,r(-1.1,.86),r(.07,.26),int(j)+553,.10,r(.06,.45),h>5.6)
  canopy=m&(ny>.53)&(near>3.8)&spacious&(rng.random(len(y))<.227*wood)
  keys=set()
  for j in np.flatnonzero(canopy):
   cell=(int(x[j]/4.),int(z[j]/4.))
   if cell in keys:continue
   keys.add(cell)
   h=min(r(.29,1.03),near[j]*.148)
   w=h*r(.77,1.34)
   shade=r(.56,1.01)
   scatter(road[j],'spruce' if near[j]<16. else 'timber','spruce',pos[j]-[0.,.092,0.],(w,h,w),shade*np.array([r(.91,1.12),1.,r(.84,1.02)]),unit([r(-.06,.04),1.,r(-.04,.04)]))
  bank=m&(ny>.41)&(near<25.)
  stones=bank&(waste<.023)&(rng.random(len(y))<.16)
  for j in np.flatnonzero(stones):
   w=min(r(.13,1.3)*max(.14,min(near[j]*.28,1.)),near[j]*.9)
   stone(road[j],pos[j],norm[j],w)
  saplings=bank&(near>1.72)&(ny>.58)&(noise+waste*.46>.167)&(rng.random(len(y))<.13)
  for j in np.flatnonzero(saplings):
   scale=r(.45,1.45)
   scatter(road[j],'sap','sap'+str(j%2),pos[j]-[0.,.08,0.],(scale,scale,scale),r(.54,.94)*np.array([r(.92,1.3),1.,.94]))
  herbs=bank&(ny>.51)&(near<9.3)&(waste+noise*.48>-.145)
  for j in np.flatnonzero(herbs):
   v=r(.56,1.28)
   up=unit(norm[j]+[0.,1.62,0.])
   if j%17==0:
    scatter(road[j],'flower','flower'+str(j%2),pos[j]-.008*up,(v,v,v),[1.,.93,.87],up)
   else:
    scatter(road[j],'grass','grass',pos[j]-.011*up,(v,v*r(.56,1.15),v),r(.61,1.26)*np.array([.72,.68,.42]),up)
   # A remote camera can see the eastern shoulder long after the nearest
   # marker disappears. Use the meadow tuft mesh to ease that transition.
   if j%13==0:scatter(road[j],'meadow','meadow',pos[j]-.017*up,(v,v,v),[.82,.77,.56],up)
 cliff.write('rockcuts')

def write():
 body=bytearray()
 look={}
 for k in sorted(cells):
  look[k]=[]
  for (name,key),values in sorted(cells[k].items()):
   arr=np.asarray(values,dtype='<f')
   look[k].append([name,key,len(arr)])
   assert np.isfinite(arr).all() and arr.shape[1]==16
   body.extend(arr.tobytes())
 meta=json.dumps(look,separators=(',',':')).encode()
 print('attached',sum(stats.values()),dict(stats),'bytes',len(body))
 (home/'apron.rte').write_bytes(struct.pack('<II',len(meta),len(body))+meta+zlib.compress(body,6))
if __name__=='__main__':
 shell=Shell()
 naturalize(shell);claims(shell);write()
