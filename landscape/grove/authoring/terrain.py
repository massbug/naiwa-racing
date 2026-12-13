"""Read the delivered track triangles, in road (s,u) space and world (x,y,z).
Ground points and slopes are interpolated on individual triangles. Sampling a
formula again would float rocks above the bank in tight turns and by bridges."""
from pathlib import Path
import numpy as np, json,zlib,math
OUT=Path(__file__).resolve().parents[1]
PROJECT=OUT.parents[1]
ROOT=PROJECT
IN=PROJECT/'landscape/routes'
UP=np.array([0.,1.,0.])
def normalize(x):
    return x/max(1e-9,math.sqrt(sum(v*v for v in x)))
def smooth(a,b,x):
    t=max(0.,min(1.,(x-a)/(b-a)))
    return t*t*(3-2*t)
def _meshes(course):
    for key,bytes_,rows in json.loads((IN/'atlas.json').read_text())[course]:
        body=zlib.decompress((IN/(course+'_'+str(key)+'.rte')).read_bytes())
        assert len(body)==bytes_
        p=0
        for kind,tex,v,i,j,k,l in rows:
            if kind in ['earth','road','mud'] and not l:
                pos=np.frombuffer(body,dtype='<f4',count=v*3,offset=p).reshape((v,3))
                uv=np.frombuffer(body,dtype='<f4',count=v*2,offset=p+v*40).reshape((v,2))
                idx=np.frombuffer(body,dtype='<u4',count=i,offset=p+v*48).reshape((-1,3))
                yield kind,pos.copy(),uv.copy(),idx.copy()
            p+=v*48+i*4+j*64
        assert p==len(body)
class Ground:
    def __init__(self,forest):
        self.forest=forest
        self.name='pine' if forest else 'alps'
        self.step=1 if forest else 2
        self.base=-120 if forest else -200
        self.end=2520 if forest else 2600
        pieces={}
        for kind,xyz,uv,idx in _meshes(self.name):
            if kind=='earth' and len(xyz)!=1173:continue
            rows,cols={'earth':(51,23),'road':(51,12),'mud':(61,43)}[kind]
            assert len(xyz)==rows*cols
            key=round(uv[0,1]*{'earth':10.,'road':12.,'mud':3.58}[kind])
            xyz=xyz.reshape(rows,cols,3).astype(np.float64)
            u=uv[:,0].reshape(rows,cols).astype(np.float64)
            if kind=='earth':u*=9
            elif kind=='mud':u*=3.27
            elif kind=='road':u=(u-.5)*13.8
            if kind=='earth':
                if u[0,0]<0:u,xyz=u[:,:-1],xyz[:,:-1,:]
                else:u,xyz=u[:,1:],xyz[:,1:,:]
            pieces.setdefault(key,[]).append((u[0,0],u,xyz))
        us=[];ps=[]
        for k in sorted(pieces):
            spec=sorted(pieces[k],key=lambda p:p[0])
            tail=slice(None) if k==max(pieces) else slice(None,-1)
            us.append(np.hstack([v[1][tail] for v in spec]))
            ps.append(np.hstack([v[2][tail] for v in spec]))
        self.u=np.concatenate(us)
        self.p=np.concatenate(ps)
        assert self.u.shape[0]==(self.end-self.base)//self.step+1
        assert (np.diff(self.u,axis=1)>0).all()
        self.half=self.u[:,28] if forest else np.full(len(self.u),6.9)
        self.zero=self.p[:,21] if forest else (self.p[:,27]+self.p[:,28])/2
        assert np.abs(self.u[:,21] if forest else (self.u[:,27]+self.u[:,28])/2).max()<.001
        # Exact face normals and centreline tangent lengths.
        lr=self.p[:,1:]-self.p[:,:-1]
        ds=self.p[1:]-self.p[:-1]
        n=np.stack([np.cross(lr[:-1],ds[:,:-1]),np.cross(lr[1:],ds[:,1:])])
        self.normals=n/np.maximum(1.e-9,np.linalg.norm(n,axis=-1,keepdims=True))
        self.delta=np.concatenate((np.diff(self.zero,axis=0),[self.zero[-1]-self.zero[-2]]))
    def cell(self,s):
        x=(s-self.base)/self.step
        i=max(0,min(int(x),len(self.u)-2))
        return i,max(0.,min(1.,x-i))
    def width(self,s):
        i,t=self.cell(s)
        return self.half[i]+(self.half[i+1]-self.half[i])*t
    def sample(self,s,u):
        i,b=self.cell(s)
        j=max(0,min(self.u.shape[1]-2,int(self.u[i].searchsorted(u))-1))
        # Keep the same fractional distance from the road edge in both rows,
        # even where the grid changes width by a decimetre per metre.
        left=self.u[i,j]*(1.-b)+self.u[i+1,j]*b
        right=self.u[i,j+1]*(1.-b)+self.u[i+1,j+1]*b
        while u<left and j>0:
            j-=1;right=left;left=self.u[i,j]*(1.-b)+self.u[i+1,j]*b
        while u>right and j<self.u.shape[1]-2:
            j+=1;left=right;right=self.u[i,j+1]*(1.-b)+self.u[i+1,j+1]*b
        a=max(0.,min(1.,(u-left)/(right-left)))
        if a+b>1:
            return self.p[i+1,j+1]*(a+b-1)+self.p[i+1,j]*(1.-a)+self.p[i,j+1]*(1.-b),self.normals[1,i,j].copy()
        return self.p[i,j]*(1.-a-b)+self.p[i,j+1]*a+self.p[i+1,j]*b,self.normals[0,i,j].copy()
    def project(self,points):
        """Inverse map world positions back onto the original triangles.

        Search by planar distance. Where two banks overlap, prefer the one
        whose interpolated elevation is closest to the supplied position.
        Returns world Y and the two track coordinates used for contact maps.
        """
        if not hasattr(self,'_centres'):
            from scipy.spatial import cKDTree
            track=np.broadcast_to((np.arange(len(self.u))*self.step+self.base)[:,None],self.u.shape)
            p=np.concatenate([self.p,track[:,:,None],self.u[:,:,None]],axis=-1)
            a=p[:-1,:-1]; b=p[:-1,1:]; c=p[1:,:-1];d=p[1:,1:]
            self._base=np.stack((a,d)).reshape(-1,5)
            self._ab=np.stack((b-a,c-d)).reshape(-1,5)
            self._ac=np.stack((c-a,b-d)).reshape(-1,5)
            centroid=self._base+(self._ab+self._ac)*(1./3.)
            self._centres=cKDTree(centroid[:,[0,2]])
            det=self._ab[:,0]*self._ac[:,2]-self._ac[:,0]*self._ab[:,2]
            self._inv=np.divide(1.,det,out=np.zeros_like(det),where=np.abs(det)>1.e-9)
        result=np.empty((len(points),4))
        for start in range(0,len(points),4096):
            test=points[start:start+4096]
            _,idx=self._centres.query(test[:,[0,2]],k=28)
            base=self._base[idx]
            ab=self._ab[idx];ac=self._ac[idx]
            dx=test[:,0:1]-base[:,:,0]
            dz=test[:,2:3]-base[:,:,2]
            i=(dx*ac[:,:,2]-dz*ac[:,:,0])*self._inv[idx]
            j=(ab[:,:,0]*dz-ab[:,:,2]*dx)*self._inv[idx]
            y=base[:,:,1]+ab[:,:,1]*i+ac[:,:,1]*j
            delta=-np.minimum(np.minimum(np.minimum(i,j),1.-i-j),0.)
            score=delta*120.+np.abs(y-test[:,1:2])+(self._inv[idx]==0)*1000.
            idx1=(np.arange(len(test)),score.argmin(1))
            pt=base[idx1]+ab[idx1]*i[idx1][:,None]+ac[idx1]*j[idx1][:,None]
            result[start:start+len(test),:3]=pt[:,[1,3,4]]
            result[start:start+len(test),3]=delta[idx1]
        return result
    def clear(self,s,u,r=0.,rock=False):
        if self.forest and 1045.-r<s<1059.+r and u>8.72-r:return False
        if not self.forest:
            if u>8.75-r and (355.-r<s<369.+r or 1431.-r<s<1451.+r):return False
            if u>8.78 and rock and (325.<s<395. or 1408.<s<1468.):return False
            if u>0. and 1520-r<s<2280+r:
                if 1640+r<s<2170-r:
                    point=self.sample(s,u)[0]
                    return abs(point[0]-23.763)>14+r and u>=7.73+r
                return False
            if s>2395-r and s<2403+r and abs(u)<10.2+r:return False
            return abs(u)>=(7.345 if rock else 7.76)+r
        if s>2395-r and s<2403+r and abs(u)<10.2+r:return False
        for a,b in ((302,336),(1028,1074),(1806,1845)):
            if a-1-r<s<b+1+r and abs(u)<self.width(s)+2.1+r:return False
        return True
