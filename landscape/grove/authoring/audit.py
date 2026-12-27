"""Validate terrain support and portal/road clearance from the binary runtime
data, independently of the placement generator."""
from pathlib import Path
import math,struct,zlib,json
from collections import defaultdict
import numpy as np
from terrain import Ground,OUT
from easement import TREES,easement
from scipy.spatial import cKDTree

def unpack(name):
    data=(OUT/(name+'.rte')).read_bytes()
    h,n=struct.unpack('<II',data[:8])
    b=zlib.decompress(data[8+h:])
    assert len(b)==n
    return json.loads(data[8:8+h]),b
def library():
    src,b=unpack('library')
    parts={}; p=0
    for name,meshes in src.items():
        parts[name]=[]
        for detail in meshes:
            body=[]
            for mat,n,ni in detail:
                pos=np.frombuffer(b,'<f4',n*3,p).reshape(-1,3)
                body.append((mat,pos))
                p+=n*48+ni*4
            parts[name].append(body)
    assert p==len(b)
    return parts
def groups(name):
    src,b=unpack(name)
    grouped=defaultdict(list);p=0
    for i,cell in src.items():
        for cat,key,n in cell:
            stride=20 if cat=='collar' else 16
            x=np.frombuffer(b,'<f4',n*stride,p).reshape(n,stride)
            grouped[(cat,key)].append(x)
            p+=n*stride*4
    assert p==len(b)
    return {k:np.concatenate(v) for k,v in grouped.items()}
def audit(name):
    tr=Ground(name=='trail')
    meshes=library()
    cells=groups(name)
    near=cKDTree(tr.zero[:,[0,2]])
    trunks={'mast','stand','back','spruce','scrub','timber'}
    print(name,sum(len(v) for v in cells.values()),'instances')
    violations=[]
    for (cat,key),samples in cells.items():
        pos=samples[:,:12].reshape(-1,3,4)
        p=pos[:,:,3].astype(np.float64)
        axes=pos[:,:,:3]
        assert np.isfinite(samples).all()
        assert np.all(np.linalg.det(axes)>0.)
        g=tr.project(p)
        y=p[:,1]-g[:,0]
        bad_origin=(y>.021)&(g[:,3]<.01)
        if cat in ('log','remains'):bad_origin[:]=False
        if np.any(bad_origin):
            print('origin',cat,key,bad_origin.sum(), np.max(y))
            violations.append('origin')
        if name=='pass':
            if cat in TREES and easement(p).any():violations.append('lift')
            portal=(p[:,2]<-1750.61)&(p[:,2]>-2293.45)&(np.abs(p[:,0]-23.7629)<5.8)
            if np.any(portal):
                print('portal',cat,key,portal.sum())
                violations.append('portal')
            nearrail=np.abs(g[:,2])<(7.25 if cat not in trunks else 7.54)
            if nearrail.any():
                print('guard',cat,key,nearrail.sum(),g[nearrail][:3].round(2).tolist())
                violations.append('guard')
        if cat=='collar':
            height=axes[:,1,1]
            correction=samples[:,16:]
            h=p[:,None,1]+correction*height[:,None]
            points=p[:,None,:]+axes[:,:,0][:,None,:]*np.arange(1.,5.)[None,:,None]*.25
            points[:,:,1]=h
            probes=tr.project(points.reshape(-1,3)).reshape(len(p),4,4)
            err=np.abs(h+.027-probes[:,:,0])
            if np.any(err>.015):
                print('root',cat,key,(err>.015).sum(),'max',err.max())
                violations.append('root')
        if cat in trunks:
            # Densely sample actual canopy vertices in the near corridor.
            tracks=near.query(p[:,[0,2]])[0]
            mask=tracks<17.
            upos=p[mask]
            if not len(upos):continue
            local=np.vstack([v for mat,v in meshes[key][0]])
            hits=0;worst=9.;offenders=[]
            for start in range(0,len(upos),22):
                pts=upos[start:start+22]
                verts=(local@axes[mask][start:start+22].transpose(0,2,1))+pts[:,None,:]
                d,ids=near.query(verts[:,:,[0,2]],k=1)
                width=tr.half[ids]
                alt=verts[:,:,1]-tr.zero[ids,1]
                s=ids*tr.step+tr.base
                hazard=(d<width-.32)&(alt<4.7)&(alt>-.12)
                count=hazard.any(1)
                if count.any():
                    hits+=int(count.sum())
                    clearance=(d-width)
                    worst=min(worst,clearance[hazard].min())
                    offenders.extend([(float(pt[0]),float(pt[2])) for pt in pts[count]])
            if hits:
                print('corridor',cat,key,hits,'min margin',round(worst,2),'eg',np.round(offenders[:4],1).tolist())
                violations.append('corridor')
        if cat in ('gravel','rock','talus','remains'):
            # Use support samples from the rounded body's lower hemisphere.
            index=3 if cat=='gravel' else 0
            local=meshes[key][index][0][1]
            samples=local[np.argsort(local[:,1])[:7]]
            points=(samples@axes.transpose(0,2,1))+p[:,None,:]
            proj=tr.project(points.reshape(-1,3)).reshape(len(points),len(samples),-1)
            delta=(points[:,:,1]-proj[:,:,0]).min(1)
            for j in np.flatnonzero(delta>.013):
                # A wide sloping stump can rest on a buttress away from its
                # lowest vertices. Verify the entire mesh before flagging it.
                all_points=local@axes[j].T+p[j]
                delta[j]=np.min(all_points[:,1]-tr.project(all_points)[:,0])
            if np.any(delta>.013):
                print('unsupported',cat,key,int((delta>.013).sum()),round(delta.max(),3))
                violations.append('support')
    print('results',name,len(violations),sorted(set(violations)))
    if violations:raise RuntimeError('Placement validation failed on '+name)
if __name__=='__main__':
    audit('trail');audit('pass')
