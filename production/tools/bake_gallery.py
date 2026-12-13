"""Project six linear-bracketed engine captures into a sky-radiance texture."""
from pathlib import Path
import numpy as np,cv2,sys
from mesh_workshop import xyz,unit,ROOT
w,h=1280,640
a,v=np.meshgrid(((np.arange(w)+.5)/w-.5)*np.pi*2,(.5-(np.arange(h)+.5)/h)*np.pi)
ray=xyz(np.sin(a)*np.cos(v),np.sin(v),-np.cos(a)*np.cos(v))
out=np.zeros((h,w,3),'f')
for k,d in enumerate([[1.,0.,0.],[-1.,0.,0.],[0.,1.,0.],[0.,-1.,0.],[0.,0.,1.],[0.,0.,-1.]]):
 up=[0.,0.,-1.] if abs(d[1]) else [0.,1.,0.]
 right=np.cross(d,up)
 img=cv2.imread(str(Path(sys.argv[1])/('face%d.png'%k)),cv2.IMREAD_COLOR)
 a=img.astype('f')/255.
 lin=np.where(a<.04045,a/12.92,((a+.055)/1.055)**2.4)*8.
 depth=ray@d
 hit=depth>=np.amax(abs(ray),axis=-1)-1.e-7
 u=(.5+.5*(ray[hit]@right)/depth[hit])*img.shape[1]-.5
 t=(.5-.5*(ray[hit]@up)/depth[hit])*img.shape[0]-.5
 x=u.astype('f').reshape(-1,1);y=t.astype('f').reshape(-1,1)
 # OpenCV remap has a 32767 pixel axis limit.
 idx=np.nonzero(hit)
 for start in range(0,len(x),30000):
  stop=start+30000
  out[idx[0][start:stop],idx[1][start:stop]]=cv2.remap(lin,x[start:stop],y[start:stop],cv2.INTER_LINEAR,borderMode=cv2.BORDER_REPLICATE)[:,0]
out=cv2.resize(out,(640,320),interpolation=cv2.INTER_AREA)
cv2.imwrite(str(ROOT/'landscape/alpine/tunnel.hdr'),out)
print('Linear range',out.min(),out.mean(),out.max())
