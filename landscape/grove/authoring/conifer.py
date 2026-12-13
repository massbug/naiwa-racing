"""High pass Norway spruce. A drooping lateral spray and its radial fan are
attached to anatomical whorls. The core retains multiple radial directions
even at 300 m; no camera-facing planes or unlit silhouettes."""
from trees import *
def needles(m,p,to,span,j,light,near=False,up=UP):
    # Non-planar near needles. Side sections use the same local coordinates
    # as the horizontal fan, including branch bending at the first fork.
    angle=normalize(to)
    nseg=2 if near else 1
    nstr=1
    for i in range(nseg+1):
        a=i/nseg
        shift=UP*(-.16*4.*a*(1.-a))
        for k in range(nstr+1):
            off=k/nstr-.5
            if j<8:
                uv=v(.026+.942*a,.5-off*.889,0)
                normal=normalize(angle*.71+UP*(.53+.67*off))
                exposure=(.39+.61*a)*(.93+.36*off)
            else:
                uv=v(.5+off*.84,.968-a*.949,0)
                normal=normalize(up+angle*.65+normalize(span)*off*.72)
                exposure=(.48+.58*a)
            t=tint((.94,1.,1.22),a,.99*light*exposure)
            offset=normalize(span)*math.sin(a*pi)*.11
            pos=p+to*(a-.024)+shift+offset+span*off
            id=m.point(pos,normal,((j%4+uv[0])*.25,(j//4+uv[1])*.25),t)
            if i and k:m.quad(id-3,id-2,id-1,id)
def spruce(seed,lod,tall=False):
    rng=random.Random(seed)
    r=rng.uniform
    wood=Mesh('pine'); canopy=Mesh('spruce')
    H=22.2
    h0=9.56 if tall else 2.59
    R=3.53 if tall else 3.76
    phase=r(0,tau)
    def axis(h):
        return UP*h+along(phase)*.021*h+along(phase+1.57)*sin(h*.44+phase)*.061
    def rad(h):
        return .31*(1.-.94*max(h/H,0.))*(1.+.61*smooth(1.08,-.45,h))
    rings=[[-2.8,-.18,.53,1.46,3.1,6.,9.7,13.1,17.4,20.,H],
           [-2.8,.16,1.6,5.,10.,16.,H],[-2.8,.61,7.,H],[-2.8,4.,H],[-2.8,H]][lod]
    swept(wood,[axis(y) for y in rings],[rad(y) for y in rings],[10,7,5,4,3][lod],
          [tint((1.,1.,1.),.38*smooth(2.1,0.,y),.69-.28*smooth(2.,6.,y)) for y in rings],seed=phase,flutes=.12)
    # Higher LODs add more branch stations. Phase is seeded per station, so
    # the dominant shoots at every fourth station remain stable in all LODs.
    for station in range(18):
        if tall and station%4==0 and lod<1:continue
        q=station/18.
        if lod==4 and station not in (1,6,10,14):continue
        if lod==3 and station%3!=1:continue
        if lod==2 and station%2==0:continue
        if lod==1 and station%4==0:continue
        y=h0+(H-h0-.66)*q
        rng.seed(seed+station*345)
        main=phase+station*2.402+r(-.39,.43)
        for j in range(8):
            a=main+j*tau/8+r(-.29,.23)
            p=axis(y+r(-.45,.59))
            ray=along(a);side=along(a+pi*.5)
            l=R*(1.-.904*q**1.5)*r(.71,1.19)
            dip=r(-.51,-.01)*l+.57*q
            b=side*r(-.26,.36)
            delta=ray*l+UP*dip+b
            thick=(.48*l+.98)*r(.84,1.19)
            width=l*r(.64,.93)
            flutter=r(-.89,.94)
            tone=r(.83,1.22)*(.88+.39*q)
            side_idx=rng.randrange(4)
            top_idx=rng.randrange(8,12)
            if lod==4 and j not in [0,3,5,7]:continue
            if lod==3 and j%2==1:continue
            if lod==2 and j%2==1:continue
            if lod==1 and j%3==1:continue
            if lod==0:
                swept(wood,[p,p+delta*.48-UP*.16,p+delta*.91],[.071,.043,.009],3,
                      [tint((.48,.51,.46)),tint((.69,.71,.67)),tint((.71,.69,.67))],seed=main+j)
            if lod==0 or (lod==1 and j%2==0) or (lod==2 and station%4==1):
                span=(side*width+UP*flutter*1.42)
                needles(canopy,p,delta*1.05,span*(1.+.28*lod),top_idx,tone,lod==0,UP+ray*.3)
            span=UP*max(thick*(1.+lod*.29),[0.,1.89,3.58,5.43,8.2][lod])+side*flutter*1.44
            idx=side_idx+(4 if lod>=2 else 0)
            factor=[1.,1.09,1.17,1.25,1.28][lod]
            if lod<2 and station%3==2 and j%2==1:idx+=4
            needles(canopy,p,delta*factor,span,idx,tone,lod==0)
    for i in range(3 if lod<=3 else 2):
        a=phase+i*1.99
        h=[3.44,4.13,4.85,5.38,6.72][lod]
        needles(canopy,axis(H-h*.89),UP*h+along(a)*.21,along(a+1.51)*h*.65,12+i,1.42,lod<=1,along(a)+UP*.17)
    return [wood,canopy]
def spruce_assets():
    return {'spruce':[spruce(6011,lod) for lod in range(5)],'silver':[spruce(5517,lod,True) for lod in range(4)]}
