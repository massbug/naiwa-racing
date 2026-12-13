"""Survey the actual driving ribbon. Include mip-filtered vertex displacement,
camber, take-off lips and the crown of the plank decks. No changes to physics."""
from survey import ROOT,Course,geometry
from PIL import Image
import numpy as np
from scipy.ndimage import map_coordinates
t=Course('pine')
out=ROOT/'landscape'/'materials'
bed=np.asarray(Image.open(out/'watershed.png'))[:,:,0]/255.
def relief(u,s,b):
 uv=np.stack([s+.87*np.sin(.082*s),u+.31*np.sin(s*.049)+.226*np.cos(s*.132)])*40.
 def mip(n):
  m=bed.reshape(8192//n,n,512//n,n).mean((1,3))
  q=uv/n-.5
  return map_coordinates(m,q,order=1,mode='grid-wrap')
 x=np.clip((2.*b-.65)/.38,0.,1.)
 return (.55*mip(4)+.45*mip(8)-.53)*.064*(1.-x*x*(3.-2*x))
rows={}
blocks=[]
for key,k,img,p,n,c,tex,idx,b in geometry('pine',['mud','solid']):
 if img=='extra12' and len(b):
  s0={360:302,1080:1028,1860:1806}[key]
  ss=np.arange(len(b))*.5+s0+.25
  blocks.append((s0,np.round(b[:,7]+.5*b[:,5]-t.attr(ss,2),4)))
 if k!='mud':continue
 uv=tex.reshape(-1,43,2)[:,14:29,:].astype('d')*np.array([3.27,3.58])
 u,s=uv.transpose(2,0,1);s=np.rint(s)
 d=p[:,1].reshape(-1,43)[:,14:29]-t.attr(s,2)+relief(u,s,c[:,2].reshape(-1,43)[:,14:29])
 assert np.max(abs(u[:,7]))<.01
 assert np.max(abs(u-u[:,-1:]*np.linspace(-1,1,15)[None,:]))<.001
 for j in range(len(s)):
  station=int(s[j,0])
  rows[station]=np.r_[u[j,-1],d[j]]
for start,l in blocks:
 print('deck',start,'height',round(float(l.min()),3),round(float(l.max()),3))
 for j in range(len(l)//2+1):
  rows[start+j][1:]=l[min(2*j,len(l)-1)]
table=np.array([rows[i] for i in range(-10,2421)])
print('mapped',table.shape,table[:,0].min(),table[:,0].max(),table[:,1:].min(),table[:,1:].max())
assert table[:,1:].min()>-.21
data=np.round(table*1000.).astype('<i2')
(out/'ride.rte').write_bytes(data.tobytes())
