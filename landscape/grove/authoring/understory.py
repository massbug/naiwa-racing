"""Close vegetation and forest floor kit. Contact gradients are in linear color."""
from trees import *
from conifer import spruce_assets
from plants import meadow
from scipy.sparse import coo_matrix
from scipy.sparse.csgraph import connected_components
from scipy.spatial import cKDTree
def fern(index,lod):
    x=scan('swordfern','fern_02',index)
    a=x.indices
    g=coo_matrix((np.ones(a.size),(a.ravel(),np.roll(a,1,axis=1).ravel())),shape=(len(x.p),len(x.p)))
    n,groups=connected_components(g,directed=False)
    rng=random.Random(178+index);r=rng.uniform
    m=Mesh('swordfern')
    # Retessellate each blade separately so the distant LOD never collapses
    # to a crossed plant billboard or jumps into a neighbouring UV island.
    for i in range(n):
        select=groups==i
        pos=x.p[select];norm=x.n[select];uv=x.uv[select]
        a0,a1=uv.min(0),uv.max(0)
        delta=a1-a0
        if delta.min()<1.e-5:continue
        vertices=(uv-a0)/delta
        tint_rgb=(r(.78,1.47),r(.92,1.35),r(.76,.99))
        if lod==2 and index<2 and i%3==0:continue
        if lod==3 and i%2==0:continue
        h=[6,4,2,1][lod]
        width=[2,1,1,1][lod]
        coords=np.asarray([(p/width,1-q/h) for q in range(h+1) for p in range(width+1)])
        dist,idx=cKDTree(vertices).query(coords,k=3)
        inv=np.maximum(1e-5,dist)**(-1.73)
        inv=inv/inv.sum(axis=1,keepdims=True)
        sample=(pos[idx]*inv[:,:,None]).sum(axis=1)
        nn=(norm[idx]*inv[:,:,None]).sum(axis=1)
        for k,(xy,c,no) in enumerate(zip(coords,sample,nn)):
            t=1.-xy[1]
            color=tint(tint_rgb,t,.34+.73*smooth(.0,.86,t))
            normal=normalize(no+UP*.48)
            id=m.point(c,normal,a0+delta*xy,color)
            if k%(width+1)!=0 and k>width:m.quad(id-width-2,id-width-1,id-1,id)
    return m
def flower(index,lod):
    m=scan('celandine','celandine_01',index,[365,156,88][lod])
    if index==4:m.transform(np.diag([1.35,1.33,1.35]))
    m.n=unit(m.n+UP*.59)
    u=smooths(.01,.134,m.p[:,1])
    m.c[:,:3]=(.59+.66*u[:,None])*.5
    m.c[:,3]=u
    return m
def rock(index,lod):
    m=scan('schist','rock_moss_set_02',index,[726,168,54,24][lod])
    p=m.p
    minp,maxp=p.min(0),p.max(0)
    mids=(maxp+minp)*.5
    mids[1]=np.percentile(p[:,1],25.)
    m.p=(p-mids)/max((maxp-minp)[0],(maxp-minp)[2])
    h=m.p[:,1]
    l=.42+.66*smooths(-.03,.195,h)
    m.c[:,:3]=np.clip(l[:,None]*.5,0,1)
    m.c[:,3]=smooths(.0,.29,h)*smooths(-.24,.81,m.n[:,1])
    return m
def debris(index,lod):
    stump=index==0
    m=scan('stump' if stump else 'dry','tree_stump_01' if stump else 'dry_branches_medium_01',0 if stump else 2,[2280,548,254][lod] if stump else [559,235,92][lod])
    h=m.p[:,1]
    m.c[:,:3]=(.36+.76*smooths(-.027,.19 if stump else .09,h[:,None]))*.5
    m.c[:,3]=smooths(.07,.23,h)
    return m
def grass(seed,lod):
    rng=random.Random(seed);r=rng.uniform
    m=Mesh('grass')
    count=[39,22,13][lod]
    for i in range(count):
        a=i*2.398+r(-.62,.62)
        b=along(a)
        side=along(a+pi*.5)
        off=r(.028,.26)
        p=b*off-UP*.067
        h=r(.14,.453)*(1.-off*.89);w=r(.0051,.012)
        reach=r(.047,.233)
        hue=r(.69,1.35)
        col=np.array([(.32+.13*hue)*hue,.53*hue,.22*hue])
        normal=normalize(b*.46+UP)
        pl=p-w*side;pr=p+w*side
        tip=p+b*reach+UP*h+side*r(-.07,.07)
        base=tint(col,0.,.11)
        id=m.point(pl,normal,(0,1),base);m.point(pr,normal,(1,1),base)
        if lod==0 or (lod==1 and i%3==0):
            mid=p+UP*h*.74+b*reach*.27
            m.point(mid-w*.79*side,normal,(0,.42),tint(col,.43,.78))
            m.point(mid+w*.79*side,normal,(1,.42),tint(col,.43,.78))
            m.quad(id,id+1,id+2,id+3)
            id+=2
        m.point(tip,normalize(b*.21+UP),(0,.0),tint(col,1.,1.27))
        m.indices.append([id,id+1,id+2])
    return m
def litter(seed,lod):
    rng=random.Random(seed)
    r=rng.uniform
    m=Mesh('litter')
    for i in range(4 if lod==0 else 3):
        p=along(i*2.298)*r(.012,.19)+UP*.006
        a=r(0,tau)
        leaf=along(a)*r(.107,.205)+UP*r(.0,.014)
        w=along(a+1.57)*r(.114,.198)
        color=rng.choice([(1.45,.53,.16),(1.13,.81,.27),(.93,.42,.29),(.87,.73,.46),(1.,.87,.56)])
        spray(m,p,leaf,w,rng.randint(12,15),r(.48,1.16),1 if lod==0 else 2,.013,.013,color)
    return m
def kit():
    out=tree_assets()
    out.update(spruce_assets())
    for i,j in enumerate((0,2)):
        out['fern'+str(i)]=[fern(j,k) for k in range(4)]
        out['flower'+str(i)]=[flower(i,k) for k in range(3)]
    for i,j in enumerate((0,2,4,5,6)):out['rock'+str(i)]=[rock(j,k) for k in range(4)]
    out['stump']=[debris(0,k) for k in range(3)]
    out['log']=[debris(1,k) for k in range(3)]
    out['meadow']=[meadow(30302,k) for k in range(3)]
    out['grass']=[grass(777,k) for k in range(3)]
    out['litter']=[litter(934,k) for k in range(2)]
    return out
if __name__=='__main__':make_pack(kit())
