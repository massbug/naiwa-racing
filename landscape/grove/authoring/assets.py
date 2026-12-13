"""Small immutable mesh library. GLTF input data are Y-up and right handed.
Triangle winding is reversed exactly once when writing Godot's ArrayMeshes."""
from terrain import OUT,ROOT,UP,normalize
from ph import model
from pathlib import Path
import math,random,struct,json,zlib
import numpy as np
import meshoptimizer as mo
from functools import lru_cache
import ctypes as ct
# The wheel only declares prototypes for meshopt_simplify. Give the two
# extension entry points explicit size_t and float types, including Apple ARM.
_uintp=ct.POINTER(ct.c_uint)
_floatp=ct.POINTER(ct.c_float)
_qty=ct.c_size_t
_lib=mo.simplifier.lib
_lib.meshopt_simplifyWithAttributes.argtypes=[_uintp,_uintp,_qty,_floatp,_qty,_qty,_floatp,_qty,_floatp,_qty,ct.POINTER(ct.c_ubyte),_qty,ct.c_float,ct.c_uint,_floatp]
_lib.meshopt_simplifyWithAttributes.restype=_qty
_lib.meshopt_simplifySloppy.argtypes=[_uintp,_uintp,_qty,_floatp,_qty,_qty,_qty,ct.c_float,_floatp]
_lib.meshopt_simplifySloppy.restype=_qty
pi=math.pi
tau=math.tau
def v(x=0.,y=0.,z=0.):return np.array((x,y,z),dtype=float)
def along(theta):return v(math.cos(theta),0,math.sin(theta))
def unit(a):
    a=np.asarray(a)
    return a/np.maximum(np.linalg.norm(a,axis=-1,keepdims=True),1e-7)
def basis(theta,up=UP):
    right=along(theta)
    back=normalize(np.cross(right,up))
    return np.stack([np.cross(up,back),up,back],axis=1)
def smooths(a,b,x):
    u=np.clip((x-a)/(b-a),0.,1.)
    return u*u*(3.-2.*u)
def package(path,header,bin):
    # Keep precision where it matters (world matrices). Share a single
    # compressed byte stream and a small plain JSON directory in one file.
    path.parent.mkdir(exist_ok=True,parents=True)
    h=json.dumps(header,separators=(',',':')).encode('ascii')
    b=b''.join(bin)
    x=zlib.compress(b,6)
    path.write_bytes(struct.pack('<II',len(h),len(b))+h+x)
    print(path.name,'header %.0fk raw %.0fk packed %.0fk'%(len(h)/1e3,len(b)/1e3,len(x)/1e3))
class Mesh:
    def __init__(self,material):
        self.mat=material
        self.p=[]; self.n=[]; self.uv=[]; self.c=[]; self.indices=[]
    def point(self,p,n,uv,c):
        i=len(self.p)
        self.p.append(p);self.n.append(n);self.uv.append(uv);self.c.append(c)
        return i
    def add(self,other):
        k=len(self.p)
        for key in ('p','n','uv','c'):getattr(self,key).extend(getattr(other,key))
        self.indices.extend(np.asarray(other.indices)+k)
    def quad(self,a,b,c,d):
        self.indices.extend([[a,b,c],[c,b,d]])
    def transform(self,basis,offset=v()):
        self.p=np.array(self.p)@basis.T+offset
        self.n=unit(np.array(self.n)@np.linalg.inv(basis))
        return self
    def compact(self,triangles,weight=.03):
        if triangles is None or triangles>=len(self.indices):return self
        pos=np.asarray(self.p,dtype=np.float32,order='C')
        idx=np.array(self.indices,dtype=np.uint32).ravel()
        attrs=np.asarray(np.hstack([self.n,self.uv]),dtype=np.float32,order='C')
        out=np.empty_like(idx)
        sz=mo.simplify_with_attributes(out,idx,pos,attrs,np.array([weight*.4]*3+[weight]*2,dtype=np.float32),target_index_count=triangles*3,target_error=1.)
        if sz>triangles*4.5:
            # Spread surviving triangles evenly where UV islands are too small
            # for legal collapses (the thinner pinnae on scanned ferns).
            sz2=mo.simplify_sloppy(out,idx,pos,target_index_count=triangles*3,target_error=1.)
            if sz2>0:sz=sz2
        ids,new_idx=np.unique(out[:sz],return_inverse=True)
        for key in ('p','n','uv','c'):setattr(self,key,np.asarray(getattr(self,key))[ids])
        self.indices=new_idx.reshape(-1,3)
        return self
    def save(self,bin):
        p=np.asarray(self.p,dtype='<f4')
        n=np.asarray(unit(self.n),dtype='<f4')
        uv=np.asarray(self.uv,dtype='<f4')
        c=np.asarray(self.c,dtype='<f4')
        idx=np.asarray(self.indices,dtype='<i4')[:,[0,2,1]]
        for a,elems in ((p,3),(n,3),(c,4),(uv,2)):
            assert a.shape==(len(p),elems) and np.isfinite(a).all(),(self.mat,a.shape)
        assert (idx>=0).all() and (idx<len(p)).all()
        assert c.min()>=0 and c.max()<=1.001,(self.mat,c.min(),c.max())
        assert (np.linalg.norm(n,axis=-1)>.9).all(),self.mat
        bin.extend(x.tobytes() for x in (p,n,c,uv,idx))
        return [self.mat,len(p),idx.size]
def make_pack(asset_table):
    parts={};bin=[]
    total=0
    for name,pair in asset_table.items():
        parts[name]=[]
        counts=[]
        for tier in pair:
            if isinstance(tier,Mesh):tier=[tier]
            parts[name].append([m.save(bin) for m in tier])
            count=sum(len(m.indices) for m in tier)
            counts.append(count);total+=count
        print('%-12s'%name,counts)
    print('triangles',total)
    package(OUT/'library.rte',parts,bin)
@lru_cache(None)
def _model(asset):
    path=model(asset)
    d=json.loads(path.read_text())
    raw=(path.parent/d['buffers'][0]['uri']).read_bytes()
    def get(i):
        a=d['accessors'][i];buf=d['bufferViews'][a['bufferView']]
        n={'SCALAR':1,'VEC2':2,'VEC3':3}[a['type']]
        t={5126:'<f4',5123:'<u2',5125:'<u4',5121:'u1'}[a['componentType']]
        b=buf.get('byteOffset',0)+a.get('byteOffset',0)
        return np.frombuffer(raw,dtype=t,offset=b,count=a['count']*n).reshape(-1,n).copy()
    obj=[]
    for mesh in d['meshes']:
        x=mesh['primitives'][0];attr=x['attributes']
        obj.append((get(attr['POSITION']),get(attr['NORMAL']),get(attr['TEXCOORD_0']),get(x['indices']).reshape(-1,3)))
    return obj
def scan(mat,asset,k,tri=None):
    m=Mesh(mat)
    m.p,m.n,m.uv,m.indices=[a.copy() for a in _model(asset)[k]]
    m.c=np.ones((len(m.p),4),dtype=np.float32)
    return m.compact(tri)
def swept(m,path,radii,sides,tints,uvscale=1.,seed=0.,flutes=.0,shade=False):
    """Tapered tube. Parallel transport keeps the UV seam on the reverse face
    of curved roots, including those that bend through the vertical axis."""
    pts=np.asarray(path); rs=np.asarray(radii)
    axis=unit(np.gradient(pts,axis=0))
    r0=v(1,0,0) if abs(axis[0,0])<.8 else v(0,0,1)
    dist=0
    first=len(m.p)
    for j,(p,y,rad,c) in enumerate(zip(pts,axis,rs,tints)):
        a=normalize(r0-y*np.dot(y,r0)); b=np.cross(y,a); r0=a
        if j:dist+=np.linalg.norm(p-pts[j-1])
        for i in range(sides+1):
            u=i/sides
            phi=u*tau+seed
            ring=a*math.cos(phi)+b*math.sin(phi)
            wave=1.+flutes*(.61*math.sin(phi*3+dist*.63+seed)+.4*math.sin(phi*5+dist*.24-seed)+.32*math.sin(7*phi-dist*.15+seed)+.24*math.cos(phi*2))
            co=p+ring*rad*wave
            color=c
            if shade:
                # Protect the hollows of the buttresses from diffuse skylight.
                color=np.array(c)*min(1.,max(.51,(wave-.48)*1.46))
                color[3]=c[3]
            id=m.point(co,ring,(u*max(.28,rs[0]*4.46)*uvscale+seed,-dist*uvscale*.48+seed),color)
            if i and j:m.quad(id-sides-2,id-sides-1,id-1,id)
    # Smooth the longitudinal normal across rings without crossing seams.
    grid=np.asarray(m.p[first:]).reshape(-1,sides+1,3)
    nd=np.gradient(grid,axis=0)
    around=.5*(np.roll(grid[:,:-1],-1,axis=1)-np.roll(grid[:,:-1],1,axis=1))
    ns=unit(np.cross(around,nd[:,:-1]))
    m.n[first:]=np.concatenate([ns,ns[:,:1]],axis=1).reshape(-1,3).tolist()
