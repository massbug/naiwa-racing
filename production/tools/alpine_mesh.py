"""View-weighted triangulation for the entire pass at two independent budgets.

For each slice of the relief, reserve samples on visible crests and spend fewer
vertices on reverse slopes and hidden valleys. The priorities are computed for
both directions of every azimuth along the road. A common boundary mask makes
adjacent tiles watertight. No runtime tessellation or camera-specific mesh swaps.
"""
from pathlib import Path
import json,sys,zlib,struct
import numpy as np,cv2
from scipy.spatial import Delaunay
from scipy.ndimage import maximum_filter,uniform_filter
from concurrent.futures import ThreadPoolExecutor
from mesh_workshop import ROOT
from massif import shape
dest=ROOT/'landscape'/'alpine'
def measure(n):
 r=(n-1)//2+1
 x,z=shape(r)
 h=np.fromfile('elevation.f32','<f4').reshape(n,n)[::2,::2].copy()
 vis=np.fromfile('priority.u8','u1').reshape(r,r).astype('f')/255.
 path=np.fromfile('alps.f32','<f4').reshape(-1,8)[::-1]
 cx=np.interp(z,path[:,3],path[:,1]).astype('f')
 d=np.hypot(abs(x[None,:]-cx[:,None]),np.maximum(np.maximum(z[:,None]+164.,-2690.-z[:,None]),0.))
 # Estimate screen-space error by evaluating the original high-resolution
 # surface against a hierarchy of increasingly coarse bilinear predictions.
 priority=np.zeros_like(h)
 y,xidx=np.mgrid[0:r,0:r].astype('i')
 reach=.76*vis+.24*maximum_filter(vis,size=5)
 shoulder=np.clip((290.-d)/150.,0.,1.)
 # A conservative apron under the track also covers the tunnel cut.
 near=np.maximum(shoulder,.34+.66*reach)
 for step in [1,2,4,8]:
  a=h[::step,::step]
  b=a[::2,::2]
  q=(np.arange(a.shape[0],dtype='f')*.5)
  qx,qz=np.meshgrid(q,q)
  estimate=cv2.remap(b,qx,qz,cv2.INTER_LINEAR)
  error=abs(a-estimate)
  error=.53*error+.34*maximum_filter(error,size=3)+.13*uniform_filter(error,size=3)
  v=reach[::step,::step]
  dist=d[::step,::step]
  score=((.52*step+error)/(dist+216.))*(.113+2.04*v**3)
  score+=.0072*(step/4.)**1.67*shoulder[::step,::step]
  priority[::step,::step]=np.maximum(priority[::step,::step],score)
 is_edge=(y%256==0)|(xidx%256==0)
 priority[::16,::16]=100.
 # Keep a regular boundary at 8 pixels even where a neighbour is hidden.
 priority[is_edge&((y%8==0)&(xidx%8==0))]=100.
 return priority,h,x,z
def build(n=4097):
 assert n==4097
 priority,h,x,z=measure(n)
 for label,budget in [(768,505000),(384,164000)]:
  limit=np.partition(priority.ravel(),-budget)[-budget]
  mask=priority>=limit
  def sector(t):
   row,col=divmod(t,8)
   y1,x1=row*256,col*256
   j,i=np.nonzero(mask[y1:y1+257,x1:x1+257])
   j+=y1
   i+=x1
   coords=np.stack([x[i],h[j,i],z[j]],axis=1).astype('<f4')
   triang=Delaunay(coords[:,[0,2]])
   indices=triang.simplices.astype('<i4')
   points=coords[indices]
   u=points[:,1]-points[:,0]
   v=points[:,2]-points[:,0]
   assert np.all(u[:,0]*v[:,2]-u[:,2]*v[:,0]>0.)
   assert len(np.unique(indices))==len(coords)
   body=struct.pack('<II',len(coords),indices.size)+coords.tobytes()+indices.tobytes()
   return body,len(coords),len(indices)
  with ThreadPoolExecutor(3) as pool:tiles=list(pool.map(sector,range(64)))
  raw=b''.join(q[0] for q in tiles)
  content=struct.pack('<4sII',b'NTR2',len(tiles),len(raw))+zlib.compress(raw,4)
  (dest/('ridge%d.rte'%label)).write_bytes(content)
  print('Terrain',label,sum(t[1] for t in tiles),'vertices',sum(t[2] for t in tiles),'triangles',len(content),'bytes',flush=True)
if __name__=='__main__':build()
