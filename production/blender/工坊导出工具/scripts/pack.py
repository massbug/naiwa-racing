"""Bake self-occlusion and screen-space LOD, then pack an intermediate for Godot."""
import numpy as np,json,os,time
from pathlib import Path
import meshoptimizer as mo
import ctypes as ct
# meshoptimizer wheels before 0.3 omit ctypes signatures for the attribute variant.
mo.simplifier.lib.meshopt_simplifyWithAttributes.argtypes=[ct.c_void_p,ct.c_void_p,ct.c_size_t,ct.c_void_p,ct.c_size_t,ct.c_size_t,ct.c_void_p,ct.c_size_t,ct.c_void_p,ct.c_size_t,ct.c_void_p,ct.c_size_t,ct.c_float,ct.c_uint,ct.c_void_p]
mo.simplifier.lib.meshopt_simplifyWithAttributes.restype=ct.c_size_t
from embreex.rtcore_scene import EmbreeScene
from embreex.mesh_construction import TriangleMesh
from math import pi,sqrt
top=Path(__file__).resolve().parents[1]
root=Path(os.environ.get('WORKSHOP_OUT',str(top/'build')))
selection=[int(s) for s in os.environ.get('CARS','1').split(',')]
samples=int(os.environ.get('RAYS','48'))
def tr(node,parent,x,hidden=False):
    trans=parent@np.asarray(node['xform'],np.float32)
    v=trans.copy()
    hidden=hidden or node['hidden']
    if node['name']=='Rider':
        v=v.copy()
        v[:3,3]+=np.array([node['joints'][k]['rest'] for k in (0,1,2)]).sum(0)
    for rec in node['parts']:
        attrs={name:np.ascontiguousarray(x[k]) for name,k in rec['arrays'].items()}
        yield rec,attrs,trans,hidden or rec['hidden']
    for n in node['children']:yield from tr(n,v,x,hidden)
def geometry(pts,faces):
    scene=EmbreeScene()
    mesh=TriangleMesh(scene,np.ascontiguousarray(pts,dtype='f4'),np.ascontiguousarray(faces,dtype='i4'))
    return scene,mesh
def ao(scene,p,n,dist=.37,offset=.0011,samp=32):
    if not samp:return np.ones(len(p),np.float32)
    starts=np.ascontiguousarray(p+n*offset,np.float32)
    n=np.ascontiguousarray(n,np.float32)
    y=np.cross(n,np.float32([0.,1.,0.]));m=np.abs(n[:,1])>.965
    y[m]=np.cross(n[m],np.float32([0.,0.,1.]))
    y/=np.maximum(np.linalg.norm(y,axis=1,keepdims=True),1.e-6)
    x=np.cross(y,n)
    theta=np.arange(samp,dtype=np.float32)*2.39996323
    h=np.sqrt((np.arange(samp,dtype=np.float32)+.5)/samp)
    cs=np.cos(theta)*h;sn=np.sin(theta)*h;w=np.sqrt(1.-h*h)
    obscurance=np.zeros(len(n),np.float32)
    for j in range(samp):
        directions=x*cs[j]+y*sn[j]+n*w[j]
        lengths=scene.run(starts,np.ascontiguousarray(directions,'f4'),dists=dist,query='DISTANCE')
        score=1.-np.minimum(1.,lengths/dist)
        obscurance+=score*score
    return np.clip(1.-obscurance/samp,0.,1.)
def smooth_light(visibility,t,n,rounds=1):
    # Smooth within the same surface, with split normals protecting hard edges.
    iii=t.ravel();jjj=t[:,[1,2,0]].ravel()
    w=np.maximum(0.,(n[iii]*n[jjj]).sum(1))**3
    support=np.maximum(np.bincount(iii,weights=w,minlength=len(n)),.001)
    for _ in range(rounds):
        sm=np.bincount(iii,weights=visibility[jjj]*w,minlength=len(n))/support
        visibility=np.where(support>.01,visibility*.45+sm*.55,visibility)
    return visibility.astype('f4')
def cache(t,v_count):
    t=np.ascontiguousarray(t.ravel(),dtype='u4')
    out=np.empty_like(t);mo.optimize_vertex_cache(out,t,vertex_count=v_count)
    return out
def reduce(data,role,high):
    # A meshoptimizer simplification is stored as a Godot ArrayMesh index LOD.
    t=data['t'];count=len(t);p=data['p'];n=data['n']
    if count<284*3 or role in ('Cornea','Iris','Mouth','Lids','FlagFX','Crystal'):return {}
    color=data['color'][:,:3]
    attrib=np.ascontiguousarray(np.concatenate((n,color),axis=1),np.float32)
    coeff=np.float32([.011,.011,.011,.026,.026,.026])
    out=np.empty_like(t);k=count
    result={}
    # Approximate one-pixel thresholds at 900p. Steering details survive cockpit
    # and telephoto shots. Distant tyres and fasteners simplify aggressively.
    specs=[(.004,.45,.004),(.010,.185,.010),(.023,.072,.03),(.047,.036,.08)]
    if role=='Driver':specs=[(.003,.41,.004),(.008,.157,.013),(.017,.063,.04),(.045,.018,.08)]
    for threshold,frac,error in specs:
        ti=max(3*24,int(count*frac)//3*3)
        m=mo.simplify_with_attributes(out,t,p,attrib,coeff,target_index_count=ti,target_error=error)
        if threshold>.018 and m>ti*2.8:
            alt=np.empty_like(t)
            m2=mo.simplify_sloppy(alt,t,p,target_index_count=ti,target_error=error)
            if m2>60 and m2<m:
                m=m2;out[:m]=alt[:m]
        if m>0 and m<k*.865:
            result[str(threshold)]=cache(out[:m],len(p));k=m
    return result
def write(f,a):
    start=f.tell()
    assert np.isfinite(a).all()
    a.tofile(f)
    return [start,f.tell()-start]
def main(name):
    record=json.loads((root/(name+'.json')).read_text())
    source=np.load(root/(name+'.npz'))
    rows=list(tr(record,np.eye(4,dtype='f4'),source))
    geo=[];indices=[];offset=0;inside=name.startswith('Dash')
    for rec,attrs,xform,hidden in rows:
        points=np.ascontiguousarray(attrs['p']@xform[:3,:3].T+xform[:3,3])
        normal=attrs['n']@np.linalg.inv(xform[:3,:3]);normal/=np.maximum(1.e-5,np.linalg.norm(normal,axis=1,keepdims=True))
        attrs['rest']=points;attrs['shade']=normal
        if hidden or rec['finish'] in ('iris','cornea','glass','lips','lids'):continue
        geo.append(points);indices.append(attrs['t']+offset);offset+=len(points)
    scene,geom=geometry(np.concatenate(geo),np.concatenate(indices))
    f=(root/(name+'.bin')).open('wb')
    total=[0]*5
    for rec,data,xform,hidden in rows:
        key=rec['finish'];role=rec['name']
        p=data.pop('rest');n=data.pop('shade')
        pts=data['p'];ind=data['t']
        if key in ('iris','cornea','glass','lips','lids','needle','dial','led','flag') or hidden:
            sky=np.ones(len(p),dtype='f4')
        elif key in ('skin','fur','paw'):
            # Deforming skin needs body-only visibility so the helm never
            # casts a fixed shadow on a detached racer's chest or face.
            own,obj=geometry(p,ind)
            sky=ao(own,p,n,.067 if inside else .378,.0008 if inside else .002,samples)
            sky=smooth_light(sky,ind,n,3)
        else:
            sky=ao(scene,p,n,.093 if inside else .358,.00072 if inside else .0015,samples)
            sky=smooth_light(sky,ind,n,1)
        color=data['color']
        data['color']=np.concatenate([np.sqrt(np.clip(color,0.,1.)),sky[:,None]],1).astype('f4')
        data['uv2']=np.ascontiguousarray(np.stack([p[:,1],p[:,2]],-1),np.float32)
        if key=='skin':
            # Skinned meshes report a deformed VERTEX position to the GPU.
            # Carry the missing rest X in UV; Y and Z already live in UV2.
            data['uv'][:,0]=p[:,0]
        if key=='balloon':
            # Preserve per-ball radius in secondary UV so volume-preserving
            # squash and stretch can use the exact centre of every pressure cell.
            for phase in np.unique(data['uv'][:,1]):
                mask=data['uv'][:,1]==phase
                a=p[mask,1]
                data['uv2'][mask,1]=a-(min(a)+max(a))*.5
        if 'offset' in rec:
            data['p']-=np.asarray(rec['offset'],dtype='f4')
        data['t']=cache(ind,len(pts))
        lod={} if inside else reduce(data,role,False)
        count=len(data['t'])//3
        total[0]+=count
        for j,threshold in enumerate([.004,.010,.023,.047]):
            active=[len(value)//3 for x,value in lod.items() if float(x)<=threshold]
            total[j+1]+=min(active) if active else count
        rec['arrays']={k:write(f,v) for k,v in data.items()}
        rec['lod']={k:write(f,v) for k,v in lod.items()}
        print(f'{role:15} {key:12} pts {len(p):6} faces {count:6} AO {sky.mean():.2f} LOD {[len(v)//3 for v in lod.values()]}')
    f.close()
    (root/(name+'.packed.json')).write_text(json.dumps(record,separators=(',',':')))
    print('Packed',name,'draws',len(rows),'triangles',total,'time',round(time.time()-start,3))
if __name__=='__main__':
    for idx in selection:
        for kind in os.environ.get('MODELS','Chassis,Dash').split(','):
            start=time.time();main(kind+str(idx))
