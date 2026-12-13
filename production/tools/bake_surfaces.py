"""Author track-space surface control textures and a CPU contact field.
Requires numpy and opencv. Input scans are CC0. No imagery from a game is used.
Use NAIWA_SCANS for a local cache of the files listed in the material ledger.
"""
from pathlib import Path
import os,cv2,numpy as np,shutil
from math import pi
ROOT=Path(__file__).resolve().parents[2]
SURF=ROOT/'landscape'/'materials'
SRC=Path(os.environ.get('NAIWA_SCANS',ROOT.parent/'naiwa-production'/'assets'))
SURF.mkdir(parents=True,exist_ok=True)
RNG=np.random.default_rng(7409)
cv2.setNumThreads(4)
def sat(x):return np.minimum(np.maximum(x,0.),1.)
def smooth(a,b,x):
 x=sat((x-a)/(b-a))
 return x*x*(3-2*x)
def periodic(w,h,hz,hz_v=None):
 """Cubic interpolation of a lattice on a torus."""
 nx=int(hz)
 ny=int(hz_v or hz*h/w)
 u,v=np.meshgrid(np.arange(w,dtype='f')*(nx/w),np.arange(h,dtype='f')*(ny/h))
 p=RNG.random((ny,nx),dtype='f')
 return cv2.remap(p,u,v,cv2.INTER_CUBIC,borderMode=cv2.BORDER_WRAP)
def field(w,h,freq,steps,gain=.5):
 acc=np.zeros((h,w),'f')
 norm=0.
 for i in range(steps):
  a=gain**i
  acc+=periodic(w,h,freq*2**i)*a
  norm+=a
 return sat(acc/norm)
def write(n,arr):
 dst=SURF/(n+'.png')
 assert cv2.imwrite(str(dst),np.uint8(255*sat(arr)+.5)[:,:,::-1],[cv2.IMWRITE_PNG_COMPRESSION,4])
def scans():
 # Preserve photographed albedo. Pack OpenGL tangent xy and linear height.
 for name,file,size in [('loam','forest_ground_06',2),('silt','muddy_tracks',2),('litter','mud_forest',2),('road','asphalt_04',2),('repair','road_damaged',2),('outcrop','rock_face_04',2),('talus','aerial_rocks_01',2),('grit','gravel_ground_01',1),('brook','river_small_rocks',1),('larch','wood_planks_grey',1)]:
  def read(key):return SRC/(file+'_'+key+'_'+str(size)+'k.jpg')
  shutil.copyfile(read('diff'),SURF/(name+'.jpg'))
  n=cv2.imread(str(read('nor_gl')),1)
  d=cv2.imread(str(read('disp')),0)
  if n.shape[:2]!=d.shape:d=cv2.resize(d,(n.shape[1],n.shape[0]))
  n[:,:,0]=d
  if name=='grit':n[:,:,1:]=np.uint8(np.clip((n[:,:,1:].astype('f')-184)*1.35+128,0,255))
  # Lossless for joint channels, compressed to GPU blocks on import.
  cv2.imwrite(str(SURF/(name+'_nh.png')),n,[cv2.IMWRITE_PNG_COMPRESSION,2])
 for k in ['monks_forest','kloofendal_38d_partly_cloudy_puresky']:shutil.copyfile(SRC/(k+'.hdr'),SURF/(k+'.hdr'))
def concrete():
 dest=SURF.parent/'masonry'
 dest.mkdir(exist_ok=True)
 for name,file in [('pour','concrete_slab_wall'),('lichen','concrete_moss')]:
  def get(k):return SRC/(file+'_'+k+'_1k.jpg')
  shutil.copyfile(get('diff'),dest/(name+'.jpg'))
  img=cv2.imread(str(get('nor_gl')))
  img[:,:,0]=cv2.imread(str(get('disp')),0)
  cv2.imwrite(str(dest/(name+'_nh.png')),img)
def trail():
 w,h=512,8192
 u=(np.arange(w,dtype='f')[None,:]+.5)/w-.5
 v=(np.arange(h,dtype='f')[:,None]+.5)/h
 x=u*12.8
 y=v*204.8
 broad=field(w,h,4,6,.53)
 small=field(w,h,28,4,.63)
 speckle=periodic(w,h,217)
 q=field(w,h,3,5)
 # Successive passes don't trace the exact same line.
 lane=x+.21*np.sin(2*pi*v*7)+.15*np.sin(2*pi*v*11)+.07*(small-.5)+.18*(q-.5)
 dist=np.abs(np.abs(lane)-(.817+.05*np.sin(2*pi*v*8)))
 cutter=np.abs(np.abs(lane+.36*np.cos(2*pi*v*5)+.15)-.78)
 grooves=np.maximum(smooth(.48,.023,dist),.64*smooth(.35,.06,cutter))
 run=smooth(.62,.055,dist)
 bead=np.maximum(0,1-np.abs(dist-.24)*14)
 rim=bead*(.53+.47*small)
 # The pinched, offset zig-zag impressions are left by older tread blocks.
 teeth=1-smooth(.11,.21,np.abs(np.mod(y*7.5+np.abs(dist)*3+.37*speckle+.25*np.sin(y*1.933),1.)-.5))
 tread=teeth*smooth(.161,.095,dist)*smooth(.32,.76,q)
 basin=np.zeros_like(broad)
 for j in range(63):
  gx=RNG.choice([-1,1])*RNG.uniform(.4,1.95)
  gy=RNG.uniform(3,202)
  sy=RNG.uniform(.45,2.75)
  sx=RNG.uniform(.25,.98)
  if j%7==2: sx*=1.86
  lo,maxi=int((gy-sy)*40),min(h,int((gy+sy)*40+1))
  dy=(y[lo:maxi]-gy)/sy
  r2=((x-gx+.19*dy)/sx)**2+dy**2
  basin[lo:maxi]=np.maximum(basin[lo:maxi],(1-r2)*RNG.uniform(.54,1.07))
 lake=basin+1.1*(broad-.5)+.48*(small-.5)+.21*(speckle-.5)+.24*grooves
 water=smooth(.49,.76,lake)
 moisture=sat(.31+1.32*(q-.47)+.61*basin+.42*grooves+.42*(broad-.6)+water*.36)
 rut=sat(.54-.28*grooves+.21*rim-.08*run-.12*tread+.72*(small-.5)+.19*(speckle-.5)+.35*(broad-.5))
 profile=rut+(np.minimum(.38,rut+.055)-rut)*water
 # R depression, G standing water including soft shoreline, B shoulder dampness.
 write('watershed',np.stack([profile,water,moisture],axis=-1))
 sample=cv2.resize(water,(256,4096),interpolation=cv2.INTER_AREA)
 (SURF/'contact.rte').write_bytes(np.uint8(sat(sample)*255+.5).tobytes())
 print('Trail wet fraction',np.mean(water[:,160:352]>.55))
def breakup():
 w=1024
 write('weather',np.stack((field(w,w,6,6,.62),field(w,w,13,5,.54),field(w,w,26,5,.68)),axis=-1))
def road():
 w,h=768,8192
 # 1 texel = 2 cm at the reference scale
 f=field(w,h,7,6,.55)
 l=field(w,h,32,4,.73)
 y=(np.arange(h,dtype='f')[:,None]+.5)/h
 x=(np.arange(w,dtype='f')[None,:]+.5)/w-.5
 patch=np.zeros((h,w),'f')
 repair=np.zeros_like(patch)
 tar=np.zeros_like(patch)
 brake=np.zeros_like(patch)
 def fracture(x0,y0,x1,y1,wide,level=0):
  d=np.hypot(x1-x0,y1-y0)
  if d<4:
   cv2.line(tar,(round(x0),round(y0)),(round(x1),round(y1)),wide,1 if wide<.68 else 2,cv2.LINE_AA)
   return
  k=RNG.normal(0,.135)
  a=.5*(x0+x1)+k*(y1-y0)
  b=.5*(y0+y1)-k*(x1-x0)
  fracture(x0,y0,a,b,wide*RNG.uniform(.91,1.04),level+1)
  fracture(a,b,x1,y1,wide,level+1)
  if d>21 and level<5 and RNG.random()<.19:
   fracture(a,b,a+.37*(y1-y0),b-.29*(x1-x0),wide*.56,level+1)
 for j in range(65):
  xx,yy=RNG.uniform(46,w-46),RNG.uniform(140,h-140)
  sx,sy=RNG.uniform(9,62),RNG.uniform(12,129)
  if j%9==0: sx=RNG.uniform(52,146)
  angle=RNG.uniform(-12,12)
  pts=cv2.boxPoints(((xx,yy),(sx*2,sy*2),angle)).astype('i')
  val=RNG.uniform(.4,.99)
  if j%3:
   cv2.fillConvexPoly(patch,pts,val)
   cv2.polylines(repair,[pts],True,RNG.uniform(.39,.9),RNG.integers(1,4).item())
  else: cv2.ellipse(patch,(int(xx),int(yy)),(int(sx),int(sy)),angle,0,360,val)
  if j%2:fracture(xx,yy,xx+RNG.uniform(-170,185),yy+RNG.uniform(-300,385),RNG.uniform(.46,.95))
 for j in range(8):
  k=RNG.uniform(390,h-390)
  a=RNG.uniform(-4.6,4.6)
  amp=RNG.uniform(-.5,.5)
  m=RNG.uniform(.025,.12)
  width=RNG.uniform(.09,.19)
  ys=y*h-k
  ds=(x*15.36-a)+.02*ys*m+amp*np.sin(.014*ys)
  marks=smooth(width,.25*width,np.abs(np.abs(ds)-.8+.089*(l-.5)))
  brake=np.maximum(brake,marks*smooth(340.,64.,np.abs(ys))*(.41+f*.4)*(.32+.8*l))
 v,u=np.indices((h,w),dtype='f')
 uv=(u+(l-.5)*5.9+(f-.5)*13.1,v+6.3*(l-.5)+9.7*(f-.5))
 patch=cv2.remap(patch,*uv,cv2.INTER_LINEAR,borderMode=cv2.BORDER_WRAP)*(.68+.48*l)
 repair=cv2.remap(repair,*uv,cv2.INTER_LINEAR,borderMode=cv2.BORDER_WRAP)
 tar=np.maximum(tar,repair)
 tar=cv2.GaussianBlur(tar,(3,3),.55)
 tar*=smooth(0,.012,y)*smooth(1,.988,y)
 write('resurfaced',np.stack((patch,tar,brake),axis=-1))
if __name__=='__main__':
 import sys
 for key in sys.argv[1:] or ['scans','concrete','breakup','trail','road']:globals()[key]()
