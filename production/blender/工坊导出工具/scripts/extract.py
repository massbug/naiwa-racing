"""Run through Blender 5.1 on the supplied .blend. No dependency on the old project."""
from pathlib import Path
import os,json,bpy,math
from mathutils import Vector as V
import numpy as np
here=Path(__file__).resolve().parents[1]
directory=Path(os.environ.get('WORKSHOP_OUT',str(here/'build')));directory.mkdir(exist_ok=True,parents=True)
B=np.float32([[1.,0.,0.],[0.,0.,1.],[0.,-1.,0.]])
B4=np.eye(4,dtype=np.float32);B4[:3,:3]=B
def local_xform(o):
    # Parenting with Keep Transform inserts an inverse-parent matrix.
    if o.matrix_parent_inverse.is_identity:return o.matrix_basis
    return o.matrix_parent_inverse @ o.matrix_basis
def array(items,name,k,kind=np.float32):
    data=np.empty((len(items),k),kind)
    items.foreach_get(name,data.ravel())
    return data
def skin(o,order):
    joints=np.zeros((len(o.data.vertices),4),np.int32)
    weights=np.zeros_like(joints,np.float32)
    remap=[order.index(q.name) if q.name in order else -1 for q in o.vertex_groups]
    for j,v in enumerate(o.data.vertices):
        links=sorted([(a.weight,remap[a.group])for a in v.groups if a.weight>0 and remap[a.group]!=-1],reverse=True)
        if not links:links=[(1.,0)]
        for k,(w,idx) in enumerate(links[:4]):joints[j,k]=idx;weights[j,k]=w
    weights/=np.maximum(weights.sum(1)[:,None],.00001)
    return joints,weights
def vectors(p,n,t):
    xform=np.float32(t)
    rotation=xform[:3,:3]
    offset=xform[:3,3]
    out=p@rotation.T+offset
    orientation=n@np.linalg.inv(rotation)
    orientation/=np.maximum(np.linalg.norm(orientation,axis=1,keepdims=True),1.e-6)
    return np.ascontiguousarray(out@B.T),np.ascontiguousarray(orientation@B.T)
# Transfer smooth skin normals at the edges of every lid and lip in every
# morph pose. This avoids a circular seam around the eye in grazing sunlight.
from mathutils.kdtree import KDTree
field=None
def head_field(o):
    m=o.data
    transform=local_xform(o)
    if transform.is_identity:
        p=array(m.vertices,'co',3)@B.T
        n=array(m.vertex_normals,'vector',3)@B.T
    else:
        p,n=vectors(array(m.vertices,'co',3),array(m.vertex_normals,'vector',3),transform)
    tree=KDTree(len(p))
    for j,v in enumerate(p.tolist()):tree.insert(v,j)
    tree.balance()
    return tree,n
def blend_border(pts,n,uv,role):
    if role not in ('Lids','Mouth') or field is None:return
    tree,normals=field
    for k in range(len(pts)):
        margin=uv[k,1]
        if role=="Lids":w=max((margin-.053)/.421,(abs(uv[k,0])-.921)/.097)
        elif margin>.0:w=.667+.33*max(.0,(margin-.621)/.239) if margin>.622 else .0
        else:w=.517+.481*max(.0,(-margin-.621)/.232) if margin<-.622 else .0
        if w<=0.:continue
        w=min(1.,w);w=w*w*(3.-2*w)
        adjacent=tree.find_n(pts[k],7)
        nearest=sum((normals[idx]/(.006+distance)**2 for _,idx,distance in adjacent))
        nearest/=max(1.e-5,np.linalg.norm(nearest))
        n[k]=n[k]*(1.-w)+w*nearest
        n[k]/=max(1.e-5,np.linalg.norm(n[k]))
def surface(o,order):
    m=o.data;m.calc_loop_triangles()
    extra=[q.name for q in o.modifiers if q.type!='ARMATURE' and q.show_render]
    if extra:raise ValueError(f"{o.name} 仍有未应用的修改器 {extra}，请在导出副本中应用。")
    if not len(m.loop_triangles):raise ValueError(f"{o.name} 不含三角面。")
    transform=local_xform(o)
    if abs(transform.determinant())<1.e-10:raise ValueError(f"{o.name} 的缩放为零。")
    vtx_idx=array(m.loops,'vertex_index',1,np.int32).ravel()
    p=array(m.vertices,'co',3)
    t=array(m.loop_triangles,'loops',3,np.int32)
    if m.uv_layers.active:
        uv=array(m.uv_layers.active.data,'uv',2)
        uv[:,1]=1.-uv[:,1]
    else:uv=np.zeros((len(m.loops),2),np.float32)
    game_keys=[q for q in m.shape_keys.key_blocks[1:] if not q.name.startswith('Preview ')] if m.shape_keys else []
    if game_keys or o.get('skeleton',False):ln=array(m.vertex_normals,'vector',3)[vtx_idx]
    else:ln=array(m.corner_normals,'vector',3)
    mask=np.concatenate([vtx_idx[:,None],np.round(uv*1.e5).astype('i4'),np.round(ln*5000).astype('i4')],1)
    color_attrib=m.color_attributes.get('Tint')
    if color_attrib and color_attrib.domain=='CORNER':
        corners=array(color_attrib.data,'color',4)[:,:3]
        mask=np.concatenate([mask,np.round(corners*65535).astype('i4')],axis=1)
    _,keep,idx=np.unique(np.ascontiguousarray(mask).view('V'+str(mask.shape[1]*4)),return_index=True,return_inverse=True)
    idx=idx.ravel()
    src=vtx_idx[keep].ravel()
    if color_attrib is None:
        color=np.tile(np.float32(m.materials[0].diffuse_color[:3]),(len(src),1))
    else:
        color=array(color_attrib.data,'color',4)[src if color_attrib.domain=='POINT' else keep,:3]
    base_pos,base_norm=vectors(p[src],ln[keep],transform)
    if o.get('salvage') in ('Front','Rear'):
        x,y,z=base_pos.T
        mask=(np.abs(z)>1.192)&(np.hypot(x,y-.838)<.188)
        base_norm[mask]=np.array([.0,.0,1.],np.float32)*np.sign(z[mask,None])
    blend_border(base_pos,base_norm,uv[keep],o.get('role'))
    wind=[0,1,2] if transform.determinant()<0. else [0,2,1]
    out={'p':base_pos,'n':base_norm,'uv':uv[keep],'color':color,'t':idx[t[:,wind]].astype(np.uint32)}
    if o.get('skeleton',False):
        a,b=skin(o,order);out['joints']=a[src];out['weights']=b[src]
    if game_keys:
        for key in game_keys:
            raw=array(key.data,'co',3);normal=np.array(key.normals_vertex_get(),np.float32).reshape(-1,3)
            out['morphed_'+key.name],out['normal_'+key.name]=vectors(raw[src],normal[src],transform)
            blend_border(out['morphed_'+key.name],out['normal_'+key.name],uv[keep],o.get('role'))
    return out
def objects(o,order):
    merged={}
    centers={}
    for child in sorted(o.children,key=lambda x:x.name):
        if child.type!='MESH' or child.get('skip'):continue
        if len(child.data.materials)!=1 or not child.data.materials[0]:
            raise ValueError(f"{child.name} 需要一个工坊材质。请先按材质拆分物体。")
        key=child.data.materials[0].get('finish')
        if not key:raise ValueError(f"{child.name} 的材质缺少 finish 属性。")
        role=child.get('role',key.capitalize())
        if child.get('fragment'):centers[role]=(B@np.float32(local_xform(child).translation)).tolist()
        hidden=bool(child.get('hidden'))
        cast=bool(child.get('shadow',True))
        if key in ('cornea','lips','iris','lids','glass','led','dial','needle','stitch'):cast=False
        k=(key,role,hidden,cast)
        merged.setdefault(k,[]).append(surface(child,order))
    for (key,role,hidden,cast),geos in merged.items():
        rec={'finish':key,'name':role,'hidden':hidden,'shadow':cast}
        if role in centers:rec['offset']=centers[role]
        if any(row.keys()!=geos[0].keys() for row in geos[1:]):
            raise ValueError(f"{o.name} 的 {role} 组存在不同的形态键或骨架属性。")
        base=0
        for src in geos:
            src['t']+=base;base+=len(src['p'])
        rec['shapes']=[s[len('morphed_'):] for s in geos[0] if s.startswith('morphed_')]
        rec['arrays']={}
        for name in geos[0]:
            ct='g%d'%len(bundle)
            rec['arrays'][name]=ct
            bundle[ct]=np.ascontiguousarray(np.concatenate([s[name] for s in geos]))
        yield rec
def node(o,order=None):
    global field
    key=o['node'];is_root=key.startswith(('Chassis','Dash','Salvage'))
    tm=np.eye(4,dtype=np.float32) if is_root else B4@np.asarray(local_xform(o),np.float32)@B4.T
    out={'name':key,'xform':tm.tolist(),'meta':json.loads(o.get('meta','{}')),'hidden':bool(o.get('hidden'))}
    if key=='Rider':
        field=head_field(next(p for p in o.children if p.get('role')=='Driver'))
        order=json.loads(o['order'])
        joints=[]
        for k in order:
            bone=o.data.bones[k]
            parent=order.index(bone.parent.name) if bone.parent else -1
            delta=bone.head_local-(bone.parent.head_local if bone.parent else V((0,0,0)))
            joints.append({'name':k,'parent':parent,'rest':(B@np.float32(delta)).tolist()})
        out['joints']=joints
        out['meta']['hip']=o.get('hip',0.)
    out['parts']=list(objects(o,order))
    out['children']=[node(p,order) for p in sorted(o.children,key=lambda q:q.name) if p.get('node') and not p.get('skip')]
    if key=='Rider':
        for part in out['children']:
            if part['name']=='FacePivot':
                tm=np.array(part['xform'],np.float32)
                tm[:3,3]-=B@np.float32(o.data.bones['Head'].head_local)
                part['xform']=tm.tolist()
    return out
# Activate each view layer before seeking the rest frame. A file saved with
# the studio armatures or the dismantled view posed must still export at rest.
for scene in bpy.data.scenes:
    bpy.context.window.scene=scene
    scene.frame_set(1)
    bpy.context.view_layer.update()
selection=tuple(int(n) for n in os.environ.get('CARS','0,1,2,3,4').split(','))
kinds=tuple(os.environ.get('MODELS','Chassis,Dash').split(','))
targets=[o for o in bpy.data.objects if o.get('idx',-1) in selection and o.get('node','').startswith(kinds)]
assert len(targets)==len(selection)*len(kinds),(selection,targets)
for obj in targets:
    bundle={}
    record=node(obj)
    name=record['name']
    (directory/(name+'.json')).write_text(json.dumps(record,ensure_ascii=False,separators=(',',':')))
    np.savez(directory/(name+'.npz'),**bundle)
    print(name,len(bundle),'data streams')
maps=directory/'maps';maps.mkdir(exist_ok=True)
required={'oak','oak_n','steel','steel_n','canvas','leather','mist','pennant','dial'}
for img in bpy.data.images:
    key=img.get('workshop_map','')
    if not key:continue
    assert key in required,('Unexpected or duplicate workshop image',key)
    assert img.packed_file,('Pack the texture in Blender first',img.name)
    payload=bytes(img.packed_file.data)
    assert payload.startswith(bytes.fromhex('89504e470d0a1a0a')),('Expected lossless PNG',key)
    (maps/(key+'.png')).write_bytes(payload)
    required.remove(key)
assert not required,('Missing packed PNGs',sorted(required))
print('Prepared raw meshes for',len(targets),'models')
