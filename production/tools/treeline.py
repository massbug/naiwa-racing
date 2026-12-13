"""Reproject distant, volumetric conifers onto each terrain LOD. Each stand
has a deterministic thinning order for the two economical quality settings."""
import struct,zlib,numpy as np
from pathlib import Path
from survey import ROOT,Alps
from scipy.ndimage import maximum_filter,gaussian_filter
from mesh_workshop import step
dest=ROOT/'landscape'/'alpine'
def world_uv(x,z,r):
 def inv(k,a,p):return .5+p/(k+np.sqrt(k*k+4*a*abs(p)))
 return np.rint((r-1)*inv(1420,8110,x)).astype(int),np.rint((r-1)*inv(3280,7780,z+1400)).astype(int)
def grow():
 rng=np.random.default_rng(8475693)
 canopy=np.fromfile('stand.u8','u1').reshape(4097,4097).astype('f')/255.
 sun=np.fromfile('radiance.rgb','u1').reshape(4097,4097,3)[:,:,1].astype('f')/255.
 sun=gaussian_filter(sun**2.2*1.65,1.03)
 vis=np.fromfile('priority.u8','u1').reshape(2049,2049).astype('f')/255.
 vis=maximum_filter(vis,5)
 path=np.fromfile('alps.f32','<f').reshape(-1,8)[::-1]
 z,x=np.mgrid[-4840:1980:6.81,-2470:2470:6.81]
 z=z.ravel()+rng.uniform(-3.29,3.29,z.size)
 x=x.ravel()+rng.uniform(-3.32,3.32,x.size)
 cx=np.interp(z,path[:,3],path[:,1])
 radius=np.hypot(x-cx,np.maximum(abs(z+1485)-1280,0.))
 ix,iz=world_uv(x,z,4097)
 lx,lz=world_uv(x,z,2049)
 exposed=vis[lz,lx]
 density=canopy[iz,ix]
 # In the valley the close grove and the uphill rock cut take precedence.
 slope=step(206.,351.,radius)*step(2090.,1280.,radius)
 chance=.71*density**1.47*slope*(.126+.874*step(.31,.62,exposed))
 chance*=.21+.79*step(1360.,411.,radius)
 chosen=rng.random(x.size)<chance
 x,z,ix,iz,radius=[a[chosen] for a in (x,z,ix,iz,radius)]
 a=Alps(768);b=Alps(384)
 H=a.sample(x,z);h=b.sample(x,z)
 t=rng.uniform(-np.pi,np.pi,len(x))
 # Snowline reduces height and breaks the edge of the stands.
 broad=.9+.19*np.sin(x*.061+np.sin(z*.019)*1.83)*np.cos(z*.057)
 size=rng.uniform(10.5,24.7,len(x))*broad*(.86+.29*step(119.,-110.,H))
 width=size*rng.uniform(.136,.243,len(x))
 width*=1.+.34*step(458.,1167.,radius)
 shade=np.clip(np.sqrt(sun[iz,ix]/.082),.41,1.51)
 shade*=rng.uniform(.78,1.23,len(x))
 tint=rng.uniform(.84,1.16,len(x))
 left=np.cos(t)*width;right=np.sin(t)*width
 buffers=np.zeros((len(x),17),'<f4')
 buffers[:,[0,2,3,5,7,8,10,11]]=np.stack([left,-right,x,size,H-.052*size,right,left,z],axis=1)
 buffers[:,12:]=np.stack([shade*tint,shade,shade/tint,rng.uniform(-1.,1.,len(x)),h-.052*size],axis=1)
 keys=np.floor((z+5140)/674).astype(int)*16+np.floor((x+2600)/722).astype(int)
 cells=[]
 for k in np.unique(keys):
  items=buffers[keys==k]
  rng.shuffle(items,axis=0)
  cells.append(struct.pack('<I',len(items))+items.tobytes())
 body=b''.join(cells)
 payload=struct.pack('<4sII',b'PINE',len(cells),len(body))+zlib.compress(body,5)
 (dest/'treeline.rte').write_bytes(payload)
 print('Valley forest',len(buffers),'conifers in',len(cells),'cells',len(payload),'bytes. Median height',np.median(size))
if __name__=='__main__':grow()
