"""Offline mesh tools for native route scenery. Coordinates in metres.
Little-endian streams: [mesh count], [shader id, vertex/element counts],
position (float3), normal (float3), colour (float4), UV and element arrays.
"""
import struct,zlib,math
from pathlib import Path
import numpy as np
from survey import ROOT
DIR=ROOT/'landscape'/'features'
DIR.mkdir(exist_ok=True)
def sat(x):return np.clip(x,0.,1.)
def step(a,b,x):
 t=sat((x-a)/(b-a))
 return t*t*(3-2*t)
def unit(v):return v/np.maximum(1.e-8,np.linalg.norm(v,axis=-1,keepdims=True))
def xyz(x,y,z):return np.stack(np.broadcast_arrays(x,y,z),axis=-1)
def uv(x,y):return np.stack(np.broadcast_arrays(x,y),axis=-1)
def rgba(r,g,b,a=1.):return np.stack(np.broadcast_arrays(r,g,b,a),axis=-1)
def lattice(x,y,shift=0):
 # Deterministic hashed value noise, including negative coordinates.
 x,y=np.broadcast_arrays(x,y)
 i,j=np.floor(x),np.floor(y)
 u=step(0,1,x-i);v=step(0,1,y-j)
 def seed(a,b):
  t=np.sin(a*127.1+b*311.7+shift*39.13)*43758.5453
  return (t-np.floor(t))*2-1
 return (1-v)*((1-u)*seed(i,j)+u*seed(i+1,j))+v*((1-u)*seed(i,j+1)+u*seed(i+1,j+1))
def fbm(x,y,layers=4,falloff=.51):
 h=.61*lattice(x,y);w=.61
 for j in range(1,layers):
  x,y=1.829*x+1.022*y,-1.022*x+1.829*y
  w*=falloff
  h=h+w*lattice(x,y,32*j)
 return h
def nrm(p,tri):
 # Godot front faces use clockwise ordering.
 t=p[tri]; v=np.cross(t[:,2]-t[:,0],t[:,1]-t[:,0])
 out=np.zeros_like(p)
 for i in range(3):np.add.at(out,tri[:,i],v)
 return unit(out)
def grid(width,height):
 a=np.arange((height-1)*width).reshape(-1,width)[:,:-1].ravel()
 t=np.stack([a,a+1,a+width,a+width,a+1,a+width+1],axis=1)
 return t.reshape(-1,3)
class Batch:
 def __init__(self):self.p=[];self.n=[];self.tint=[];self.uv=[];self.index=[];self.count=0
 def add(self,pos,tex=(0.,0.),tint=(1.,1.,1.,1.),norm=None,idx=None,flip=False,flat=False):
  if idx is None:idx=grid(pos.shape[1],pos.shape[0])
  if flip:idx=idx[:,::-1]
  p=np.asarray(pos).reshape(-1,3)
  c=np.broadcast_to(tint,(*pos.shape[:-1],4)).reshape(-1,4)
  t=np.broadcast_to(tex,(*pos.shape[:-1],2)).reshape(-1,2)
  if flat:
   p=p[idx.ravel()]; c=c[idx.ravel()]; t=t[idx.ravel()]
   idx=np.arange(len(p)).reshape(-1,3)
  n=nrm(p,idx) if norm is None else np.broadcast_to(norm,pos.shape).reshape(-1,3)
  assert len(p)==len(n)==len(c)==len(t)
  self.p.append(p);self.n.append(n);self.tint.append(c);self.uv.append(t)
  self.index.append(idx+self.count);self.count+=len(p)
 def data(self,kind):
  p=np.concatenate(self.p).astype('<f')
  n=np.concatenate(self.n).astype('<f')
  c=sat(np.concatenate(self.tint)).astype("<f")
  t=np.concatenate(self.uv).astype('<f')
  i=np.concatenate(self.index).astype('<i4')
  assert np.isfinite(p).all() and np.isfinite(n).all() and np.isfinite(t).all() and i.max()<len(p)
  return struct.pack('<3I',kind,len(p),i.size)+p.tobytes()+n.tobytes()+c.tobytes()+t.tobytes()+i.tobytes()
class Sector(dict):
 def __missing__(self,k):
  self[k]=Batch()
  return self[k]
 def write(self,label):
  meshes=[b.data(k) for k,b in self.items() if b.count]
  raw=struct.pack('<I',len(meshes))+b''.join(meshes)
  coded=zlib.compress(raw,6)
  out=DIR/(label+'.rte')
  out.write_bytes(struct.pack('<I',len(raw))+coded)
  print('%-18s %3d draws, %6d verts, %4d KiB'%(label,len(meshes),sum(b.count for b in self.values()),len(coded)//1024))
def boulder(batch,xyz0,span,yaw,seed,tint=.78,wet=0.,moss=.45,large=False):
 rng=np.random.default_rng(int(seed))
 # Bevelled limestone fractures. The cap is more eroded than the base.
 na=12 if large else 7
 nv=8 if large else 4
 a,z=np.meshgrid(np.linspace(0,2*np.pi,na+1),np.linspace(-1.559,1.559,nv+1))
 def facet(t,k=.65):return np.sign(t)*np.power(np.abs(t),k)
 u=facet(np.cos(z)*np.cos(a));v=facet(np.sin(z));w=facet(np.cos(z)*np.sin(a))
 f=1+fbm(u+seed+v*.33,w+seed*.173-v*.493,3)*.36
 u,v,w=u*f,v*f,w*f
 u+=v*rng.uniform(-.33,.33)
 v=np.minimum(v,.79+.06*u+rng.uniform(-.24,.34)*w)
 v+=.084*lattice(u*5,w*7)
 x,y,z=u*span[0],v*span[1],w*span[2]
 p=xyz(x*np.cos(yaw)+z*np.sin(yaw),y,-x*np.sin(yaw)+z*np.cos(yaw))+xyz0
 fade=sat(.71+v*.35+lattice(u,w)*.13)
 batch.add(p,uv(u,w),rgba(tint*fade,wet,moss,.8),flip=False)

def crag(batch,centre,half,yaw,slab,seed,wet,herbs,large=True):
 """Chip a core against oblique fracture planes. Include a buried foot that
 stays below the supporting surface even after the exposed lip is rounded."""
 rng=np.random.default_rng(int(seed))
 # Sample an equal-area cube map. Each intersection lies inside all planes.
 a=np.linspace(-1.,1.,8 if large else 4)
 q,w=np.meshgrid(a,a)
 verts=[]
 for k in range(3):
  for sign in [-1,1]:
   D=np.roll(xyz(np.ones_like(q)*sign,q*sign,-w),k,axis=-1)
   verts.append(unit(D))
 dirs=np.array(verts)
 count=rng.integers(9,15)
 planes=unit(rng.normal(0,1,(count,3))*np.array([1.,1.35,.91]))
 wall=np.concatenate([np.eye(3),-np.eye(3),planes],axis=0)
 dist=np.concatenate([rng.uniform(.81,1.08,6),rng.uniform(.85,1.23,count)])
 t=np.max((dirs.reshape(-1,3)@wall.T)/dist,axis=-1).reshape(dirs.shape[:-1])
 m=dirs/t[...,None]
 a,b,c=m.transpose(3,0,1,2)
 var=fbm(a*1.42+b*.53+seed,b*2.65+c*1.95,4)
 m*=1.+(.143*var)[...,None]
 a,b,c=m.transpose(3,0,1,2)
 x,y,z=a*half[0],b*half[1],c*half[2]
 x=x+rng.uniform(-.22,.22)*y
 y+=slab*z
 y-=np.maximum(0.,-b)*half[1]*.48
 p=xyz(x*np.cos(yaw)+z*np.sin(yaw),y,-x*np.sin(yaw)+z*np.cos(yaw))+centre
 tint=sat(.81+.173*b+.24*var+.05*lattice(c*2.,b*2.1))
 cc=rgba(tint,wet,herbs,.61)
 for i in range(6):
  batch.add(p[i],uv(a[i],b[i]),cc[i])
