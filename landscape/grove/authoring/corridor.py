"""Fit the planted trees to the driving corridor. All visible foliage
levels are checked ahead of take-off and for the full landing interval."""
import numpy as np
from scipy.spatial import cKDTree
from audit import library
from math import sin,cos
from collections import Counter

def envelope(g):
    samples=g.base+np.arange(len(g.zero))*g.step
    lips=[158,390,629,886,1164,1412,1652,1918,2224] if g.forest else [196,594,1072,1408,1908,2240]
    h=np.zeros_like(samples,dtype=float)
    for lip in lips:
        d=samples-lip
        q=np.clip(np.minimum((d+27.)/32.,(89.-d)/41.),0.,1.)
        h=np.maximum(h,q*q*(3.-2.*q))
    return 4.93+h*(4.03 if g.forest else 5.17)
def align(pop):
    g=pop.g
    meshes=library()
    road=cKDTree(g.zero[:,[0,2]])
    widths=g.half+(-.14 if g.forest else .461)
    clearance=g.zero[:,1]+envelope(g)
    by_kind={}
    for batches in pop.data.values():
        for (cat,key),rows in batches.items():
            if cat in ('mast','stand','spruce','scrub','timber','back'):
                by_kind.setdefault(key,[]).extend(rows)
    changes=Counter()
    for key,rows in by_kind.items():
        # A 19 m centreline band includes even the widest ash limbs.
        arrays=np.asarray(rows)[:,:12].reshape(-1,3,4)
        ids=np.flatnonzero(road.query(arrays[:,[0,2],3])[0]<19.2)
        if not len(ids):continue
        verts=np.vstack([xyz for lod in meshes[key][:3] for name,xyz in lod]).astype(np.float64)
        # Quantization only removes the duplicate vertices along UV seams.
        keep=np.unique(verts.round(4),return_index=True,axis=0)[1]
        verts=verts[keep]
        def requirement(transforms):
            world=verts@transforms[:,:,:3].transpose(0,2,1)+transforms[:,:,3][:,None,:]
            d,ix=road.query(world[:,:,[0,2]])
            mask=(d<widths[ix])&(world[:,:,1]>g.zero[ix,1]-.37)
            dy=np.where(mask,clearance[ix]-world[:,:,1],0.)
            return np.max(dy/np.maximum(.046,verts[:,1]),axis=1)
        for k in range(0,len(ids),25):
            selected=ids[k:k+25]
            extra=requirement(arrays[selected])
            for index,dh in zip(selected,extra):
                if dh<1.e-6:continue
                old=arrays[index].copy()
                best=old.copy()
                # Try a different azimuth first if raising the bough would
                # make the tree visibly thinner than its neighbours.
                if dh>.23:
                    attempts=[]
                    for factor in (1.,.87,.71):
                        for angle in (.4,-.55,1.1,-1.3,1.72,-2.02,2.56,-2.91):
                            c,s=cos(angle),sin(angle)
                            r=np.array([[c,0,s],[0,1,0],[-s,0,c]])
                            tr=old.copy()
                            tr[:,:3]=r@old[:,:3]@np.diag([factor,1.,factor])
                            attempts.append(tr)
                    steps=requirement(np.array(attempts))
                    score=steps+np.repeat([0.,.18,.39],8)+np.tile(np.arange(8),3)*.003
                    j=score.argmin()
                    if score[j]<dh:
                        dh=steps[j];best=attempts[j].copy()
                        changes['rotated']+=1
                if dh>.55:
                    # An extremely low limb should end near the bank. Preserve
                    # the bole height and cut the crown's horizontal reach.
                    for x in range(7):
                        if dh<.45:break
                        best[:,[0,2]]*=.91
                        dh=requirement(best[None,:])[0]
                if dh>.00001:
                    if dh>1.:print('check',key,dh,old[:,3])
                    best[1,1]+=min(.84,dh+.021)
                    changes['lifted']+=1
                rows[index][:12]=best.reshape(-1).tolist()
    print('corridor',dict(changes),flush=True)
    if not g.forest: sun_windows(pop,meshes)

def sun_windows(pop,meshes):
    """Leave two openings in the western canopy for the alpine starting
    straight and the following curve. Fit only the crowns that actually
    intersect the solar rays above the seats. Match stage.gd's key light.
    The shadows use ordinary geometry, including in free play and replays.
    """
    import cv2
    g=pop.g
    sun=np.array([-.86,-.37])/.77
    def silhouette(points):
        xz=points[:,[0,2]]-points[:,1:2]*sun
        return cv2.convexHull(xz.astype(np.float32))
    windows=[]
    for a,b,lanes in [(0.,20.,[-5.,-2.5,0.,2.5,5.]),(76.,112.,[0.])]:
        for lane in lanes:
            points=np.array([g.sample(s,lane+du)[0]+[0.,h,0.]
                for s in np.arange(a,b+.1,.5)
                for du in (-.59,.59) for h in (1.01,2.16)])
            windows.append(silhouette(points))
    # Include all shadow-casting LODs and all the needles' outer vertices.
    verts=np.vstack([xyz for lod in meshes['spruce'][:3] for name,xyz in lod])
    verts=verts[np.unique(verts.round(4),axis=0,return_index=True)[1]]
    changes=0
    for cell,batches in pop.data.items():
        if cell<0 or cell>4: continue
        for (cat,key),rows in batches.items():
            if key!='spruce': continue
            for row in rows:
                tr=np.array(row[:12]).reshape(3,4)
                p=tr[:,3]
                if p[0]>4. or p[0]<-55.: continue
                def clear(q):
                    # Younger spruces keep a slightly broader aspect ratio.
                    axes=tr[:,:3]*np.array([q**.63,q,q**.63])
                    crown=silhouette(verts@axes.T+p)
                    return all(cv2.intersectConvexConvex(crown,w)[0]<.00001 for w in windows)
                if clear(1.): continue
                lo,hi=.1,1.
                assert clear(lo)
                for _ in range(9):
                    mid=.5*(lo+hi)
                    if clear(mid):lo=mid
                    else:hi=mid
                q=lo*.962
                tr[:,:3]*=np.array([q**.63,q,q**.63])
                row[:12]=tr.reshape(-1).tolist()
                changes+=1
    print('alpine openings',changes,flush=True)
