"""Rebuild the uphill road cut. Retain all shoulder vertices near the track.
Extend the far rim into the DEM, grow broken stands and bake a sparse table
of height corrections for existing trees that occupied the old hillside.
No edits to the playable road, tunnel geometry, vegetation source or facade.
"""
from mesh_workshop import *
from survey import geometry,Course,Alps
from scipy.ndimage import gaussian_filter1d, gaussian_filter
from scipy.spatial import cKDTree
from scipy.interpolate import interp1d
import json, sys
sys.path.insert(0,str(ROOT/'landscape'/'grove'/'authoring'))
from easement import easement
import hashlib

OUT=ROOT/'landscape/alpine'
T=Course('alps')
GROVE=ROOT/'landscape/grove/pass.rte'
RANGES=[(0,1600),(2200,2500)]
tile={}
for key,k,tex,p,n,c,t,idx,b in geometry('alps',['earth']):
 if len(p)==1173 and t[0,0]>0:
  tile[int(round(t[0,1]*10))]=(key,p.reshape(51,23,3),n.reshape(51,23,3),c.reshape(51,23,4),t.reshape(51,23,2))
D=Alps(768);small=Alps(384)
def patch(lo,hi):
 starts=np.arange(lo,hi,100)
 def joined(k):return np.concatenate([tile[i][k][:-1] for i in starts]+[tile[starts[-1]][k][-1:]])
 base,normal,color,tex=map(joined,(1,2,3,4))
 u0=tex[0,:,0].astype(float)*9
 # Subdivide the steep section; use fewer samples behind the crest.
 samples=np.sort(np.r_[u0,[(a+b)*.5 for a,b in zip(u0[11:-1],u0[12:])],np.arange(27.12,63.1,2.419),137.,152.,173.,195.,224.])
 samples=np.array([x for x in samples if min(abs(x-u0))<1e-5 or min(abs(x-u0))>.47])
 du=np.diff(samples)
 samples=np.delete(samples,np.where((du<.51)&(abs(samples[1:,None]-u0).min(1)>.00001))[0]+1)
 def inter(a):return interp1d(u0,a.astype('d'),axis=1,bounds_error=False,fill_value="extrapolate")(samples)
 xyz0=inter(base)
 col=sat(inter(color))
 coords=inter(tex)
 U,S=(coords*np.array([9,10])).transpose(2,0,1)
 X,H,Z=xyz0.transpose(2,0,1)
 H=H.copy()
 road=T.attr(S,2)
 outer=samples>u0[-1]
 # Taper at the portal and preserve the end rows of the old surface.
 blend=step(lo,lo+61,S)*step(hi,hi-86,S)
 if lo==0:blend*=step(1524.,1465.,S)
 else:blend*=step(2227.,2307.,S)
 mouth=step(62.,22.,np.minimum(abs(S-362),abs(S-1441)))
 old_h=base[:,:,1]-road[:,:1]
 crest=gaussian_filter1d(old_h[:,12:19].max(1),9)[:,None]
 foot=gaussian_filter1d(old_h[:,11],4)[:,None]
 sep=gaussian_filter1d(old_h[:,14],2)[:,None]
 wash=fbm(X*.021,Z*.017,6)
 vein=fbm(X*.073+wash*.5,Z*.036-wash*.53,5)
 line=fbm(X*.118+vein*.87,Z*.164+wash*.61,5)
 furrow=(1.-abs(vein))**5
 steep=step(10.,39.,crest)
 # An eroded spur, split by contiguous seams. Terrain follows the ridge
 # across several track bends instead of being a row of isolated cones.
 ridge=crest*.92+8.9+7.*steep+6.4*wash
 ledge=step(21.,56.+9.*wash+5.*vein,U)
 rise=foot+(U-21.)*np.clip((sep-foot)/10.9,.34,1.36)
 relief=rise*(1.-ledge)+ridge*ledge
 relief+=step(25.,79.,U)*(11.*wash+6.*vein+.268*(U-43.))
 relief+=step(19.,34.,U)*(3.9*vein+2.16*line-3.37*furrow)
 walls=step(21.+9.*mouth,40.+11.*mouth,U)*blend
 upper=road+relief
 top=H*(1-walls)+upper*walls
 far0=D.sample(X,Z);far1=small.sample(X,Z)
 skirt=step(81.+12.*wash,204.,U)*blend
 top=top*(1.-skirt)+(np.minimum(far0,far1)-16.)*skirt
 top[:,outer]-=(1.-blend[:,outer])*np.maximum(.0,U[:,outer]-127.)*.82
 xyz0[:,:,1]=top
 # Keep the road-facing half of the imported terrain absolutely fixed.
 assert np.max(np.abs(top[:,samples<20.8]-H[:,samples<20.8]))<1.e-6
 w=len(samples)
 indices=grid(w,len(base))[:,::-1]
 normals=nrm(xyz0.reshape(-1,3),indices).reshape(xyz0.shape)
 l=step(16.,25.,U)*blend
 nor=unit(inter(normal)*(1.-l[:,:,None])+l[:,:,None]*normals)
 # A stable ambient visibility term. Sun visibility is estimated from
 # the negative-X horizon; cast shadows still handle actors and foliage.
 nearby=np.maximum(0,gaussian_filter(top,(3.,1.5))-top)
 hollows=np.maximum(0,gaussian_filter(top,(9.,3.))-top)
 natural=.91+.14*line+.19*wash-.061*nearby-.032*hollows
 col[:,:,3]=1.-l*(1.-np.clip(natural,.41,1.))
 col[:,:,:3]=col[:,:,:3]*(1.-l[:,:,None])+np.array([.371,.408,.334])[None,None,:]*l[:,:,None]
 return starts,xyz0,nor,col,coords,samples,indices,blend

def surface_at(points,normals,triangle,query):
 # Project in xz and retain barycentric coordinates on the *actual* mesh.
 p=points.reshape(-1,3)
 h=p[triangle][:,:,[0,2]]
 b=cKDTree(h.mean(1))
 centres=b.query(query,k=23)[1]
 v=h[centres]
 a=v[:,:,0]
 r=v[:,:,1]-a;s=v[:,:,2]-a
 q=query[:,None,:]-a
 det=lambda x,y:x[...,0]*y[...,1]-x[...,1]*y[...,0]
 den=det(r,s)
 u=det(q,s)/den;w=det(r,q)/den
 m=(u>=-1.e-5)&(w>=-1.e-5)&(u+w<=1.00001)
 ok=m.any(1)
 k=m.argmax(1)
 i=np.arange(len(k))
 idx=triangle[centres[i,k]]
 weights=np.stack([1.-u[i,k]-w[i,k],u[i,k],w[i,k]],1)[:,:,None]
 pos=(p[idx]*weights).sum(1)
 norm=unit((normals.reshape(-1,3)[idx]*weights).sum(1))
 return ok,pos,norm

def grove():
 with GROVE.open('rb') as f:
  n,size=struct.unpack('<II',f.read(8));meta=json.loads(f.read(n));raw=zlib.decompress(f.read())
 assert len(raw)==size
 rows=[]
 offset=0
 for cell,items in meta.items():
  for cat,m,count in items:
   st=80 if cat=='collar' else 64
   if cat in ['spruce','scrub','timber']:
    data=np.frombuffer(raw,'<f4',count=count*(st//4),offset=offset).reshape(count,-1)
    for j,(x,y,z) in enumerate(data[:,[3,7,11]]):
     rows.append((offset+j*st+28,x,y,z,float(cell)*24+12))
   offset+=count*st
 assert offset==size
 return raw,np.array(rows)

def apply():
 src,old=grove()
 offsets={};sectors=[]
 trees_all=0;rocks_all=0
 for lo,hi in RANGES:
  starts,points,nor,col,tex,samples,indices,blend=patch(lo,hi)
  base=old[(old[:,-1]>=lo-12)&(old[:,-1]<=hi+12)]
  good,pos,n=surface_at(points,nor,indices,base[:,[1,3]])
  s=base[:,4]
  mask=good&(np.abs(pos[:,1]-base[:,2]-.057)>.017)&(pos[:,0]>T.attr(s,1)+12.)
  # The former stand already had the roots buried by 57 mm. Only move
  # trunks on the upper cut. Preserve planted rocks and close vegetation.
  for row,at in zip(base[mask],pos[mask]):
   offsets[int(row[0])]=at[1]-.073
  rng=np.random.default_rng(432032+lo)
  count=(hi-lo)*4
  s=rng.uniform(lo+1.,hi-1.,count)
  u=rng.uniform(26.,161.,count)
  j=(s-lo)*.5
  iu=np.searchsorted(samples,u)-1
  ia=j.astype('i')
  # Interpolating a triangle also interpolates its true xz location.
  a=((u-samples[iu])/(samples[iu+1]-samples[iu]))[:,None]
  b=(j-ia)[:,None]
  def point(d):
   return np.where(a+b<1.,d[ia,iu]*(1.-a-b)+d[ia,iu+1]*a+d[ia+1,iu]*b,d[ia+1,iu+1]*(a+b-1.)+d[ia,iu+1]*(1.-b)+d[ia+1,iu]*(1.-a))
  at=point(points)
  grade=unit(point(nor))
  xyzs=at[:,[0,2]]
  x,y,z=at.T
  flanks=blend[ia,iu]
  group=fbm(x*.024+4.71,z*.022,4)
  chance=step(.26,.82,grade[:,1])*(.087+.89*step(-.39,.48,group+.33*fbm(x*.059,z*.054,3)))
  d=np.maximum(D.sample(x,z),small.sample(x,z))
  exposed=(flanks>.91)&(d<y-1.6)&(u<134.)&(s<1511 if lo==0 else s>2250.)
  ids=np.flatnonzero(exposed&(rng.random(count)<chance))
  reserved=easement(at)
  taken=set()
  cells={}
  for j in ids:
   key=(int(x[j]//4),int(z[j]//4))
   if key in taken:continue
   taken.add(key)
   t=(s[j]//100)*100
   scale=rng.uniform(.31,.88)*(.86+.31*sat((grade[j,1]-.4)*2.))
   size=scale*rng.uniform(.68,1.21)
   yaw=rng.uniform(-np.pi,np.pi);a,b=np.cos(yaw),np.sin(yaw)
   light=rng.uniform(.58,1.13)
   warm=rng.uniform(.85,1.19)
   matrix=[a*size,0.,-b*size,x[j],0.,scale,0.,y[j]-.177,b*size,0.,a*size,z[j],.59*light*warm,.61*light,.59*light/warm,1.]
   if not reserved[j]:cells.setdefault(int(t),[]).append(matrix)
  if len(ids):
   nbd=cKDTree(xyzs[ids]).query(points[:,:,[0,2]].reshape(-1,2))[0].reshape(blend.shape)
   col[:,:,3]*=1.-np.exp(-(nbd/4.9)**2)*.34
  rock_mask=exposed&(u<74.)&(grade[:,1]<.77)&(rng.random(count)<.33)
  # Join the old runway-side normals, shade rock with the native cliff shader.
  for sec in starts:
   start=int((sec-lo)*.5)
   target=slice(start,start+51)
   woods=np.asarray(cells.get(sec,[]),dtype='<f')
   ridges=Batch()
   for j in np.flatnonzero(rock_mask&(s>=sec)&(s<sec+100)):
    h=rng.uniform(1.43,4.93)
    span=np.array([h*rng.uniform(.47,1.05),h*rng.uniform(1.2,2.8),h*rng.uniform(.78,1.6)])
    crag(ridges,at[j]-np.array([0.,span[1]*.38,.0]),span,T.attr(s[j],5)+rng.uniform(-.3,.3),.29,int(j)+554468,.05,.28,False)
    rocks_all+=1
   trees_all+=len(woods)
   mesh=Batch()
   mesh.add(points[target],tex[target],col[target],nor[target],flip=True)
   data=struct.pack('<iiII',tile[sec][0],int(sec),int(ridges.count>0),len(woods))+mesh.data(0)
   if ridges.count:data+=ridges.data(1)
   sectors.append(data+woods.tobytes())
 body=struct.pack('<3I',len(sectors),len(offsets),len(src))+hashlib.sha256(src).digest()[:12]+b''.join(struct.pack('<If',idx,h) for idx,h in sorted(offsets.items()))+b''.join(sectors)
 blob=zlib.compress(body,6)
 (OUT/'benches.rte').write_bytes(struct.pack('<I',len(body))+blob)
 print('sectors',len(sectors),'new crowns',trees_all,'outcrops',rocks_all,'height corrections',len(offsets),'raw',len(body),'deflated',len(blob))
if __name__=='__main__':apply()
