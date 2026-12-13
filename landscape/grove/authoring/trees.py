"""Variable whorls, anatomical taper, lower snags and ridged root collars.
All tree LODs use the same branch graph so branch silhouettes remain in place."""
from terrain import smooth
from assets import *
from math import cos,sin,sqrt
def tint(rgb,a=0.,l=1.):
    return np.array([*np.clip(np.asarray(rgb)*.5*l,.001,.999),float(a)])
def spray(mesh,p,d,span,index,light=1.,lod=0,bend=.36,curl=.1,tint_rgb=(1.,1.,1.),normal=UP):
    # A folded, curved leaf spray. It is attached at its petiole, never
    # billboarded. Coarser tessellation keeps all LODs on the same branch.
    nseg=3 if lod==0 else 2 if lod==1 else 1
    nstr=2 if lod==0 else 1
    u0,v0=(index%4)*.25,(index//4)*.25
    width=(.94 if index<4 else .95 if index<8 else .86 if index<10 else .96 if index<12 else .73)
    length=.945 if index<4 else .99
    side=normalize(span)
    tip=normalize(d)
    for j in range(nseg+1):
        a=j/nseg; b=4*a*(1-a)
        mid=p+d*a+UP*(b*bend)
        for i in range(nstr+1):
            s=i/nstr-.5
            n=normalize(normal+(.46-.13*a)*tip+side*s*.97-UP*a*.11)
            co=mid+span*s+UP*abs(s)*curl*(.25+.75*a)+side*(b*curl*.14)
            uv=(u0+.25*(.5+s*width),v0+.25*(.99-length*a))
            color=tint(tint_rgb,a,light*(.54+.51*a+.24*abs(s)))
            k=mesh.point(co,n,uv,color)
            if i and j:mesh.quad(k-nstr-2,k-nstr-1,k-1,k)
def tree(seed,lod,pine=False,open=False):
    rng=random.Random(seed)
    r=rng.uniform
    wood=Mesh('pine' if pine else 'bark')
    crown=Mesh('crown')
    height=r(21.4,25.5)
    rad=r(.38,.48)
    phase=r(0,tau)
    direction=along(r(0,tau))
    lean=r(-.056,.055)*direction
    def axis(y):
        h=max(0.,y)
        return UP*y+lean*h+(.05 if pine else .128)*smooth(0,3,h)*v(sin(h*.67+phase),0,cos(h*.42+phase*.63))
    def radius(y):
        return rad*(1.+.49*smooth(1.84,-.35,y))*(1.-.96*max(y/height,0.)**(1.03 if pine else 1.46))
    rings=[[-2.2,-.07,.25,.74,1.38,2.31,4.36,6.32,8.65,11.3,14.65,17.8,height*.91,height],
           [-2.2,.08,.98,2.31,6.32,11.3,height*.77,height],
           [-2.2,.3,3.2,10.,height],
           [-3.,height*.59,height]][lod]
    swept(wood,[axis(y) for y in rings],[radius(y) for y in rings],[14,9,6,4][lod],
        [tint((1.,.98,.93),smooth(4.67,.18,y),(.46+.57*smooth(-.1,1.29,y))*(1.-.24*smooth(8.,height,y))) for y in rings],
        uvscale=.94,seed=phase,flutes=[.151,.132,.10,.06][lod],shade=True)
    # The lower bole carries mostly shed limb scars. A few surviving
    # branches have a bowed axis, a thinner lateral fork and small leaves.
    details=random.Random(65181+seed)
    rr=details.uniform
    for j in range(rng.randint(6,12)):
        y=r(2.02,8.15); theta=phase+j*2.397+r(-.22,.22)
        direction=along(theta)
        side=along(theta+1.571)
        p=axis(y)
        radius0=radius(y)
        width=r(.051,.097)
        length=r(.22,.97)
        slope=r(.12,.73)
        warp=r(-.16,.32)
        ridge=r(.11,.61)
        splay=r(-.44,.38)
        snag=length>.83 and y>3.8
        up=UP*(slope*.63+.07)
        shoot=direction+up
        p0=p+direction*radius0*.53-UP*.12
        p1=p+direction*radius0*1.02
        p2=p1+shoot*(length*(.57 if snag else .25))+side*warp*.32
        p3=p2+shoot*(length*(.34 if snag else .061))+UP*ridge*.13+side*splay*.35
        if lod==0:
            if snag:
                p4=p3+direction*.32+UP*.18+side*splay*.62
                swept(wood,[p0,p1,p2,p3,p4],[width*1.58,width*1.07,width*.68,width*.32,.003],5,
                      [tint((.79,.75,.69)),tint((.9,.86,.79)),tint((.91,.88,.75)),tint((1.,.91,.79)),tint((1.5,1.38,1.25))],seed=phase+j)
                fork=p2+direction*.21-side*splay*.91+UP*ridge*.63
                swept(wood,[p2,(p2+fork)*.5+UP*.043,fork],[width*.39,width*.21,.005],3,
                      [tint((.81,.76,.68)),tint((.89,.84,.73)),tint((1.2,1.15,1.))],seed=theta)
            elif j%3!=1:
                # A short broken knot. Cap the end grain using a pinched ring.
                swept(wood,[p0,p1,p2,p2+shoot*.013],[width*1.87,width*1.22,width*.78,.002],5,
                      [tint((.92,.83,.75),.17),tint((.81,.78,.72),.14),tint((1.16,1.13,1.03)),tint((1.56,1.26,.99))],seed=phase+j,flutes=.19)
        elif lod==1 and snag:
            swept(wood,[p0,p2,p3],[width*1.38,width*.52,.008],3,[tint((.82,.77,.69))]*3,seed=phase+j)
        if snag or (j<3 and y>=4.7) or (j%3==0 and y>5.5):
            for k in range(4 if snag else 3):
                a=theta+(k-1.4)*.91+rr(-.33,.36)
                l=rr(.48,.94)
                tip=along(a)*l+UP*rr(-.16,.48)
                spread=along(a+1.571)*l*.87+UP*rr(-.34,.36)
                idx=details.randint(4,7) if pine else details.randint(8,9)
                if lod==0 or (lod==1 and (k==1 or snag)):
                    spray(crown,p2 if snag else p1,tip,spread,idx,.84,min(2,lod+1),.112,-.08,normal=UP+direction*.46)
    tips=random.Random(782+seed)
    tr=tips.uniform
    # Forked hardwood scaffold vs. clustered conifer whorls.
    if pine:
        whorls=10 if open else 7
        y0=r(3.9,5.7) if open else r(8.73,10.71)
        step=(height-y0)/whorls
        for j in range(whorls):
            a=j/whorls
            count=6 if j<whorls-2 else 4
            for i in range(count):
                theta=phase+j*1.42+i*tau/count+r(-.44,.44)
                ray=along(theta); side=along(theta+.5*pi)
                y=y0+j*step+r(-.46,.49)
                p=axis(y)
                reach=(1.-a**1.12*.89)*r(3.6,5.85)
                rise=reach*r(-.48,.18)+a*1.46
                p1=p+ray*reach*.37+side*r(-.26,.25)+UP*(rise*.7-.36)
                p2=p+ray*reach+UP*rise
                w=radius(y)*r(.13,.26)+.015
                spread=side*reach*r(.59,.99)+UP*r(-1.1,1.31)
                idx=rng.randint(4,7)
                light=r(.72,1.29)
                if lod==0 or (lod==1 and i%2==0):
                    swept(wood,[p,p1,p2],[w*1.42,w*.74,.012],4 if lod==0 else 3,[tint((.9,.83,.73))]*3,seed=theta)
                # Keep outline for rear and side views.
                if lod<2 or (lod==2 and i%2==0) or (lod==3 and i%3==0 and j%2==0):
                    scale=[.96,1.105,1.372,1.81][lod]
                    spray(crown,p,p2-p,spread*scale,idx,light,min(lod+1,2),-.33,.17,
                          tint_rgb=(.81,1.,1.02),normal=UP+ray*.24)
                if lod==0 and i%2==0:
                    spray(crown,p1,(p2-p1)*.94-UP*.36,UP*reach*.42+side*.47,idx,.95,1,-.36,.1,normal=UP+ray*.56)
                if i%2==1:
                    for k in (-1,1):
                        extension=(p2-p1)*tr(.25,.57)+side*k*reach*.31-UP*tr(.31,1.11)
                        width=side*reach*.34+UP*tr(-.61,.83)
                        if lod<=1:
                            spray(crown,p1+(p2-p1)*.42,extension,width,idx,1.08,2,-.23,.1,normal=UP+ray*.72)
        for k in range(3 if lod<3 else 2):
            b=along(phase+k*2.132)
            spray(crown,axis(height-2),b*.14+UP*2.77,along(phase+k*2.132+1.6)*2.17,4+k,.94,2,normal=UP+b*.57)
    else:
        n=10
        y0=r(7.4,9.4) if not open else r(4.28,6.3)
        for i in range(n):
            y=y0+(height-y0)*(i+.12)/n+r(-.42,.49)
            p=axis(y)
            theta=phase+i*2.398+r(-.66,.62)
            ray=along(theta); side=along(theta+.5*pi)
            reach=r(3.9,6.36)*(1.-.54*(i/n)**2)
            rise=r(1.2,3.9)
            p1=p+ray*reach*.36+side*r(-.63,.63)+UP*r(.83,1.87)
            p2=p+ray*reach*.72+side*r(-.62,.62)+UP*(rise*.91)
            p3=p+ray*reach+UP*rise
            w=radius(y)*r(.33,.53)
            if lod<2:
                swept(wood,[p,p1,p2,p3],[w*1.26,w*.81,w*.41,.027],5 if lod==0 else 3,
                    [tint((.86,.86,.79),.051),tint((1.,.93,.89)),tint((.83,.83,.76)),tint((.73,.71,.68))],seed=theta)
            elif lod==2:
                swept(wood,[p,p2],[w,.04],3,[tint((.71,.68,.69))]*2,seed=theta)
            # A second layer faces across the arm. It continues the
            # silhouette of the hanging leaves into the inner canopy.
            for k2 in range(2 if lod==3 else 1):
                u=theta+(.89 if k2 else 0.)
                thick=UP*(4.37+1.047*cos(i*2.09))+along(u+1.57)*(2.74*sin(i*3.9+.26))
                start=p+ray*reach*.19
                delta=along(u)*reach*(1.12 if k2==0 else .96)+UP*(rise+.61)
                spray(crown,start,delta,thick*(1.25 if lod==3 else 1.),(i+k2)%4,.81,1 if lod==0 else 2,
                      .21,-.29,normal=UP*.69+along(u)*.81)
            for k in range(5):
                a=theta+[0.,-.8,1.1,-1.65,2.][k]+r(-.39,.37)
                off=along(a);broad=along(a+.5*pi)
                size=r(2.6,4.2)
                dp=off*size*.91+UP*r(-.71,2.09)
                origin=[p2,p1,(p1+p2)*.5,p3,(p2+p3)*.5][k]
                spread=broad*size*r(.97,1.48)+UP*r(-2.36,2.42)
                idx=rng.randint(0,3)
                light=r(.78,1.25)
                if k<[5,4,3,0][lod]:
                    scale=[.966,1.046,1.27,1.91][lod]
                    spray(crown,origin,dp*scale,spread*scale,idx,light,(0 if k<2 and lod==0 else 1 if lod<2 else 2),.53,-.74,normal=UP+off*.36)
                # Irregular hanging tips and sparse terminal leaves soften
                # the clustered crown silhouette when seen from the road.
                if k in (0,1,3):
                    droop=UP*tr(-1.83,-.24)+broad*tr(-1.29,1.36)
                    sub=dp*tr(.21,.48)+droop
                    width=broad*tr(.73,1.63)+UP*tr(-.81,1.21)
                    idx2=tips.randint(0,3) if k else tips.randint(8,9)
                    if lod==0 or (lod==1 and k!=1):
                        spray(crown,origin+dp*.76,sub,width,idx2,light*.92,1 if lod==0 else 2,.17,-.19,normal=UP+off*.61)
                if lod==0 and k in (1,2):
                    swept(wood,[origin,origin+dp*.53],[.036,.008],3,[tint((.75,.74,.72))]*2,seed=phase+k)
        for k in range(3):
            a=phase+k*2.174
            spray(crown,axis(height-3.),along(a)*1.86+UP*4.,along(a+1.5)*4.46,k,.84,2,normal=UP+along(a)*.69)
    return [wood,crown]
def root(seed,lod):
    """One root with optional branching. It is instanced radially around a
    bole. X is distance from the axis, Y is relative to the sampled ground."""
    r=random.Random(seed).uniform
    m=Mesh('root')
    w=r(.138,.164)
    l=r(-.084,.09)
    s=r(-.106,.09)
    z=r(.72,.88)
    a=r(0,tau)
    p0=v(.028,z,0.)
    p1=v(.18,z*.69,l*.2)
    p2=v(.33,z*.29,l*.4)
    p3=v(.48,.074,l)
    p4=v(.66,.018,s)
    p5=v(.79,-.014,s*.72)
    p6=v(.92,-.079,s*.33)
    p7=v(1.,-.42,.0)
    if lod==0:
        swept(m,[p0,p1,p2,p3,p4,p5,p6,p7],[w*.88,w*1.17,w*1.16,w,w*.79,w*.51,w*.31,.012],6,
              [tint((.93,.94,.87),.9),tint((.89,.87,.79),.86),tint((.89,.89,.82),.88),tint((.79,.82,.73),1.),
               tint((.75,.76,.66),1.),tint((.68,.66,.57),.88),tint((.58,.54,.43),.81),tint((.42,.4,.32),.7)],seed=a,flutes=.136,shade=True)
        if s>-.082:
            swept(m,[p3,v(.62,.048,l+.108),v(.741,.025,l+.16),v(.83,-.23,l+.176)],[w*.56,w*.44,w*.29,.008],4,
                  [tint((.8,.83,.74),1.),tint((.79,.79,.68),.89),tint((.76,.72,.61),.83),tint((.51,.44,.31),.61)],seed=a,flutes=.13)
    elif lod==1:
        swept(m,[p0,p2,p3,p5,p7],[w,w*1.21,w,w*.56,.019],4,[tint((.92,.92,.86),.88),tint((.86,.87,.79),.91),
              tint((.81,.84,.75),1.),tint((.74,.77,.69),1.),tint((.45,.44,.39),.68)],seed=a,flutes=.15)
    else:
        swept(m,[p0,p3,p6],[w,w*1.12,w*.18],3,[tint((.89,.88,.84),.9),tint((.78,.81,.73),1.),tint((.52,.51,.42),.7)],seed=a)
    return m
def sapling(seed,lod,fir=False):
    rng=random.Random(seed);r=rng.uniform
    m=Mesh('shrub')
    stem=Mesh('shrub')
    swept(stem,[v(0,-.27,0),v(.01,.43,.019),v(-.02,.89 if fir else .68,.0)],
          [.042,.026,.009],4 if lod==0 else 3,[tint((.71,.43,.21),0.),tint((.69,.39,.25),.11),tint((.97,.62,.43),.24)],seed=seed%6)
    stem.uv=[(.125,.875)]*len(stem.uv)
    m.add(stem)
    for i in range(4 if fir else 3):
        a=i*2.391
        p=UP*(-.16+i*.36)
        k=4 if i<3 else 3
        for j in range(k):
            theta=a+j*tau/k+r(-.57,.57)
            dp=along(theta)*r(.68,1.02)*(1.-i*.192)+UP*(r(.13,.67)+i*.127)
            w=along(theta+pi*.5)*r(.64,1.14)+UP*r(-.57,.59)
            idx=rng.randint(4,7) if fir else rng.randint(8,9)
            intensity=r(.69,1.29)*(.66+.19*i)
            if lod<2 or j%2==0:spray(m,p,dp,w,idx,intensity,min(2,lod+1),.11,-.14,(1.,1.,.96),normal=UP+along(theta)*.41)
    for j in range(2):
        a=2.08*j
        spray(m,v(0,-.19,0),UP*1.06+along(a)*.23,along(a+1.57)*.86,4 if fir else 1,.93,2,normal=UP+along(a)*.68)
    return m
def tree_assets():
    packs={}
    for name,seed,pine,open in [('ash',69123,False,False),('beech',91132,False,False),('hemlock',67045,True,False),('fir',8101,True,True),('maple',1536,False,True)]:
        packs[name]=[tree(seed,i,pine,open) for i in range(4)]
    for i,seed in enumerate((93338,3131)):
        packs['root'+str(i)]=[root(seed,k) for k in range(3)]
    for i in range(2):packs['sap'+str(i)]=[sapling(417+i,k,i==1) for k in range(3)]
    return packs
