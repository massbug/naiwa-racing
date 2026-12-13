"""Read-only course survey. Good for certifying scenery clearances, projecting
dirt and recovering the exact surface stored in the original route tiles.
Requires numpy. Refresh *.f32 tables with route_table.gd when the track changes.
"""
from pathlib import Path
import os,json,struct,zlib
import numpy as np
ROOT=Path(__file__).resolve().parents[2]
R=ROOT/'landscape'/'routes'
CACHE=Path(os.environ.get("NAIWA_SCANS",ROOT.parent/'naiwa-production/assets'))
atlas=json.load(open(R/'atlas.json'))
def geometry(course,selected=()):
 for number,size,surfaces in atlas[course]:
  data=zlib.decompress((R/(course+'_'+str(number)+'.rte')).read_bytes())
  assert size==len(data)
  off=0
  for kind,img,n,m,instances,gate,flag in surfaces:
   pos=np.frombuffer(data,'<f',n*3,off).reshape(-1,3)
   normal=np.frombuffer(data,'<f',n*3,off+n*12).reshape(-1,3)
   color=np.frombuffer(data,'<f',n*4,off+n*24).reshape(-1,4)
   uv=np.frombuffer(data,'<f',n*2,off+n*40).reshape(-1,2)
   index=np.frombuffer(data,'<i4',m,off+n*48).reshape(-1,3)
   off+=n*48+m*4
   buffer=np.frombuffer(data,'<f',instances*16,off).reshape(-1,16)
   off+=instances*64
   if not selected or kind in selected:
    yield number,kind,img,pos,normal,color,uv,index,buffer
  assert off==len(data)
class Course:
 def __init__(self,name):
  self.name=name
  self.samples=np.fromfile(CACHE/(name+'.f32'),'<f').reshape(-1,8)
  self.index=self.samples[:,0]
 def attr(self,s,k):
  return np.interp(s,self.index,self.samples[:,k])
 def pose(self,s,u=0.,up=0.,fork=False):
  if not isinstance(fork,(bool,np.bool_)):raise TypeError("fork must be boolean, heights use up=")
  s,u,up=np.broadcast_arrays(s,u,up)
  a=self.attr(s,5)
  x=self.attr(s,1)+u*np.cos(a)
  if fork:x=self.attr(1590.,1)+5.+u
  return np.stack([x,self.attr(s,2)+up,self.attr(s,3)-(0. if fork else u*np.sin(a))],axis=-1)
 def banks(self):
  for n,k,file,p,norm,c,uv,idx,b in geometry(self.name,['earth' if self.name=='alps' else 'mud']):
   u,s=(uv*np.array([9,10] if self.name=='alps' else [3.27,3.58])).T
   yield n,s,u,p,norm,idx
class Alps:
 """Query the actual exported triangles, including the border between tiles."""
 def __init__(self,grid=768):
  raw=(ROOT/'landscape/alpine'/('ridge%d.rte'%grid)).read_bytes()
  magic,n,size=struct.unpack('<4sII',raw[:12])
  data=zlib.decompress(raw[12:])
  assert len(data)==size and magic==b'NTR2' and n==64
  self.tiles=[]
  self.lookups={}
  k=0
  for index in range(n):
   nv,ni=struct.unpack_from('<II',data,k)
   k+=8
   pts=np.frombuffer(data,dtype='<f4',count=nv*3,offset=k).reshape(-1,3)
   k+=12*nv
   tri=np.frombuffer(data,dtype='<i4',count=ni,offset=k).reshape(-1,3)
   k+=4*ni
   low=pts.min(axis=0)
   high=pts.max(axis=0)
   self.tiles.append((pts,tri,low,high))
  assert k==len(data)
 def seams(self):
  for i,(pts,_,lo,hi) in enumerate(self.tiles):
   for axis,delta in ((0,1),(2,8)):
    if delta==1 and i%8==7 or delta==8 and i>=56:continue
    adjacent=self.tiles[i+delta][0]
    border=pts[pts[:,axis]==hi[axis]]
    other=adjacent[adjacent[:,axis]==hi[axis]]
    assert len(border)>1 and np.array_equal(border,other),(i,axis)
 def sample(self,x,z):
  from scipy.spatial import Delaunay
  x,z=np.broadcast_arrays(x,z)
  height=np.full(x.shape,np.nan)
  for i,(v,indices,lo,hi) in enumerate(self.tiles):
   use=(x>=lo[0])&(x<=hi[0])&(z>=lo[2])&(z<=hi[2])
   if not np.any(use):continue
   if i not in self.lookups:
    self.lookups[i]=Delaunay(v[:,[0,2]])
   t=self.lookups[i]
   assert np.array_equal(t.simplices,indices),'Use the same SciPy as the terrain triangulation'
   q=np.stack([x[use],z[use]],axis=1)
   face=t.find_simplex(q)
   assert np.all(face>=0)
   basis=t.transform[face]
   local=np.einsum('ijk,ik->ij',basis[:,:2],q-basis[:,2])
   w=np.column_stack((local,1.-np.sum(local,axis=1)))
   height[use]=np.sum(v[indices[face],1]*w,axis=1)
  assert np.all(np.isfinite(height))
  return height
def validate():
 t=Course('alps')
 for n in [768,384]:
  h=Alps(n)
  h.seams()
  for fork in [False,True]:
   length=np.arange(1590,2220.01,.5) if fork else np.arange(0.,2400.01,.5)
   x,y,z=t.pose(length[:,None],np.arange(-4.8,4.81,.4) if fork else np.arange(-7.5,7.51,.5),fork=fork).T
   delta=y-h.sample(x,z)
   print('Terrain clearance',n,'bypass' if fork else 'pass',round(delta.min(),2),'m at',length[np.argmin(np.min(delta,axis=0))],'samples',delta.size)
   assert delta.min()>2.0
if __name__=='__main__':validate()

class Banks:
 """Barycentric interpolation on the triangles used by the race surface."""
 def __init__(self,course):
  self.t=course
  self.grids={}
  for n,s,u,p,normal,ids in course.banks():
   cols=23 if course.name=='alps' else 43
   if len(s)%cols:continue
   off=-1 if u.max()<0 else 1
   if course.name=='pine':off=0
   for j in range(0,len(s),cols):
    self.grids[round(s[j]),off]=(u[j:j+cols].copy(),p[j:j+cols].copy())
  self.step=2 if course.name=='alps' else 1
 def at(self,s,u):
  s,u=float(s),float(u)
  k=int(s//self.step)*self.step
  side=(-1 if u<0 else 1) if self.t.name=='alps' else 0
  if (k,side) not in self.grids or (k+self.step,side) not in self.grids:
   return self.t.pose(s,u)
  a,p=self.grids[k,side]
  b,q=self.grids[k+self.step,side]
  t=(s-k)/self.step
  x=a+(b-a)*t
  j=np.searchsorted(x,u,side='right').clip(1,len(a)-1)-1
  r=np.clip((u-x[j])/(x[j+1]-x[j]),0.,1.)
  if t+r<1:return p[j]*(1-r-t)+p[j+1]*r+q[j]*t
  return q[j+1]*(t+r-1)+q[j]*(1-r)+p[j+1]*(1-t)
 def y(self,s,u):
  s,u=np.broadcast_arrays(s,u)
  return np.array([self.at(a,b)[1] for a,b in zip(s.flat,u.flat)]).reshape(s.shape)
