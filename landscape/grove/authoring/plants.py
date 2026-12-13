from trees import *
def meadow(seed,lod):
    """Bell flowers and silver alpine daisy heads. Bent stems carry a few
    pairs of entire leaves and a cupped corolla, all modelled in the round."""
    rng=random.Random(seed)
    r=rng.uniform
    m=Mesh('grass')
    for i in range([5,4,3][lod]):
        a=i*2.4+r(-.37,.33)
        d=along(a)
        root=d*r(.02,.14)-UP*.047
        h=r(.31,.61)
        end=root+UP*h+d*r(.031,.14)+along(a+1.57)*r(-.09,.09)
        span=along(a+1.57)*r(.0036,.0061)
        axis=normalize(UP+along(a)*r(.31,.85))
        b=normalize(np.cross(axis,span))
        c=normalize(np.cross(axis,b))
        tone=r(.82,1.08)
        bright=r(.51,.89)
        size=r(.028,.048)
        cup=r(.0064,.017)
        # A narrow crossed stem. The higher density tier adds a second axis.
        for width in [span,along(a)*.0044][:2 if lod==0 else 1]:
            col=tint((.09,.15,.04),0.,.81)
            tip=tint((.28,.43,.09),1.,1.0)
            j=m.point(root-width,UP,(0,0),col)
            m.point(root+width,UP,(0,0),col)
            m.point(end-width*.38,UP,(0,0),tip)
            m.point(end+width*.38,UP,(0,0),tip)
            m.quad(j,j+1,j+2,j+3)
        for k in range([4,2,1][lod]):
            q=k*.14+.25
            origin=root+(end-root)*q
            ray=along(a+k*2.19)
            width=along(a+k*2.19+1.57)*.014
            center=origin+ray*.048+UP*.036
            normal=normalize(UP+ray*.57)
            base=tint((.21,.41,.095),q*q,.84)
            j=m.point(origin,normal,(0,0),base)
            m.point(center-width,normal,(0,0),base)
            m.point(center+width,normal,(0,0),base)
            m.point(origin+ray*.098+UP*.053,normal,(0,0),tint((.33,.48,.11),q*q,1.))
            m.quad(j,j+1,j+2,j+3)
        core=tint((1.61,.94,.07),1.,.94)
        j=m.point(end,axis,(0,0),core)
        n=[7,6,5][lod]
        for k in range(n):
            r0=tau*k/n
            ray=b*cos(r0)+c*sin(r0)
            w=(-b*sin(r0)+c*cos(r0))*size*([.41,.48,.57][lod])
            normal=normalize(axis-ray*.36)
            top=end+ray*size+UP*cup
            base=tint((1.73,1.54,1.81),1.,tone)
            inner=tint((1.21,1.06,1.0),1.,bright)
            first=m.point(top-w,normal,(0,0),base)
            m.point(top+w,normal,(0,0),base)
            if lod==0:
                k=m.point(end+ray*size*.27,normal,(0,0),inner)
                m.indices.append([k,first,first+1])
                m.indices.append([j,k,first+1])
                m.indices.append([j,first,k])
            else:m.indices.append([j,first,first+1])
    return m
