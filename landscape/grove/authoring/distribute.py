"""Deterministic stand ecology and terrain-conforming placements without runtime
scatter. The contact term is local to the rooted patch; sunlight stays dynamic."""
from assets import *
from terrain import Ground,smooth
from corridor import align
from easement import easement,TREES
from math import sin,cos
from PIL import Image
from collections import defaultdict,Counter
CELL=24
W,H=768,16384
class Population:
    def __init__(self,wood):
        self.g=Ground(wood)
        self.wood=wood
        self.data=defaultdict(lambda:defaultdict(list))
        self.cover=np.ones((H,W),np.float32)
        self.trees=[]
        self.roots=[]
        self.occupied={}
        self.tally=Counter()
    def shadow(self,s,u,radius,strength,aspect=1.):
        if radius<.035 or abs(u)>31.7:return
        x=(u/64+.5)*W-.5;y=(s+128.)/2688.*H-.5
        rx=max(.71,radius*W/64.);ry=max(.73,aspect*radius*H/2688.)
        x0=max(0,int(x-1.9*rx));x1=min(W,int(x+1.9*rx)+1)
        y0=max(0,int(y-1.9*ry));y1=min(H,int(y+1.9*ry)+1)
        if y0>=y1 or x0>=x1:return
        d=((np.arange(x0,x1)-x)/rx)**2+(((np.arange(y0,y1)-y)/ry)**2)[:,None]
        self.cover[y0:y1,x0:x1]*=1-strength*np.exp(-1.41*d)
    def add(self,s,name,category,p,scale,theta,color,up=UP,custom=()):
        # Direct column formulas for this hot path. Godot stores transforms
        # by rows in MultiMesh.buffer, followed by RGBA multiplier.
        x,y,z=up
        xx=cos(theta);xz=sin(theta)
        bx=-xz*y;by=xz*x-xx*z;bz=xx*y
        l=1./max(1.e-9,math.sqrt(bx*bx+by*by+bz*bz))
        bx*=l;by*=l;bz*=l
        sx,sy,sz=scale
        row=[(y*bz-z*by)*sx,x*sy,bx*sz,p[0],
             (z*bx-x*bz)*sx,y*sy,by*sz,p[1],
             (x*by-y*bx)*sx,z*sy,bz*sz,p[2],
             *color,1.,*custom]
        self.data[int(math.floor(s/CELL))][(category,name)].append(row)
        self.tally[category]+=1
    def broad(self,s):
        return self.wood or (443<s<1194)
    def open(self,s,side):
        # Small, irregular breaks in the crowns. In the clearings the floor
        # switches to tall grass, more low scrub and small yellow flowers.
        val=.49+.22*sin(.038*s+side*.49)+.21*cos(.137*s-side*.48)+.12*sin(.29*s+.8*side)
        return smooth(.48,.97,val)
    def alpine(self,lo,hi):
        # In the high pass the sunlit eastern bank is steeper. The open
        # western rim is deliberately patchy so the valley remains visible.
        for k in range(lo,hi,24):
            for side in (-1,1):
                rng=random.Random(80042*k+436*side+21761)
                r=rng.uniform
                for count,near,far,cat in [(8,4.3,12.,'spruce'),(24,12.,29.,'scrub'),(40,29.,78.,'timber')]:
                    for i in range(count):
                        s=k+r(.01,23.99)
                        d=r(near,far)
                        if 496.<s<1141. and d<23.:continue
                        if s<-78.:continue
                        if s<3. and d<11.:continue
                        if side>0 and (1513.<s<1682. or 2118.<s<2282.):continue
                        if side>0 and (321.<s<397. or 1403.<s<1470.):
                            if d<34. or rng.random()<.81:continue
                        if side<0 and 90.<s<394. and d<12.9:continue
                        u=(self.g.width(s)+d)*side
                        if not self.g.clear(s,u,.78):continue
                        blue=.5+.21*sin(.029*s+.52*side)+.22*sin(.103*s-d*.08)+.15*cos(.161*s+side+d*.052)
                        mixed=.56+.28*cos(.163*s+.49*d+side)+.17*cos(.094*s-.34*d)
                        abundance=smooth(.05,.82,blue*.71+mixed*.29)
                        val=.88 if side>0 else .52
                        if s<74.:val=1.09 if side>0 else .67
                        if side>0 and 1660.<s<2166.:val*=.53
                        if side<0 and 9.<s<46. and d<17.:val*=.36
                        if side>0 and d>50.:val*=.52
                        if side<0 and d>26.:val*=1.51
                        if rng.random()>val*(.13+.85*abundance):continue
                        p,n=self.g.sample(s,u)
                        if n[1]<.44:continue
                        xy=(int(p[0]//4),int(p[2]//4))
                        size=r(.41,1.12)*(.84+.21*abundance)
                        size=min(size,d*.199)
                        height=size*r(.74,1.31)
                        h0=self.g.zero[self.g.cell(s)[0],1]
                        if side<0 and h0-p[1]<9. and d>9. and s>82.:height*=.74
                        if side<0 and -12.<s<69.:height*=.85
                        if side>0 and 66.<s<333.:height*=.87
                        if side<0 and s>85. and h0-p[1]<-.4:continue
                        if n[1]<.6:height*=.77
                        if d>35.:height*=.82
                        if 320.<s<511.:height*=.92
                        if side>0 and 1660.<s<2166.:height*=.67
                        clear=True
                        radius=.31*size
                        sep=(1.16+1.81*size)
                        for x in range(xy[0]-1,xy[0]+2):
                            for z in range(xy[1]-1,xy[1]+2):
                                for tx,tz,rr in self.occupied.get((x,z),()):
                                    if (p[0]-tx)**2+(p[2]-tz)**2<sep*sep:clear=False
                        if not clear:continue
                        self.occupied.setdefault(xy,[]).append((p[0],p[2],radius))
                        cold=r(-.15,.23)
                        light=r(.76,1.28)*(.89+.14*cos(.034*s+.6*side))
                        up=normalize(UP+v(r(-.044,.044),0,r(-.029,.031)))
                        self.add(s,'spruce',cat,p-UP*.057,(size,height,size*r(.88,1.12)),r(0,tau),
                            (light*(1.+cold),light,light*(1.-cold*.93)),up)
                        self.shadow(s,u,size*.91,.65)
                        self.shadow(s,u,size*2.5,.27)
    def tree(self,s,side,d,cat,rng):
        r=rng.uniform
        wooded=self.broad(s)
        opening=self.open(s,side)
        if wooded and rng.random()<opening*(.65 if cat!='back' else .27):return
        if not self.wood:
            if not wooded:return
            factor=smooth(424.,532.,s)*(1.-smooth(1108.,1215.,s))
            if rng.random()>factor*(.74 if cat=='back' else .96):return
        if cat=='mast':
            radius=r(.29,.61) if rng.random()>.23 else r(.68,.85)
            d=max(d,1.54*radius+.34)
        elif cat=='stand':radius=r(.24,.52)
        else:radius=r(.117,.39)
        skirt=d>30.
        if skirt:
            # Keep the outer canopy on the delivered bank, where its root
            # can be verified. The last 11 m receive a second, shorter tier.
            d=18.68+.482*(d-31.)
        u=side*(self.g.width(s)+d)
        if not self.g.clear(s,u,radius*1.6):return
        p,n=self.g.sample(s,u)
        if n[1]<.51 and cat!='back':return
        if n[1]<.24:return
        px=int(p[0]//4);pz=int(p[2]//4)
        min_spacing=2.86 if cat=='mast' else (1.74 if cat=='stand' else 1.27)
        for i in range(px-1,px+2):
            for j in range(pz-1,pz+2):
                for tx,tz,rr in self.occupied.get((i,j),()):
                    if (p[0]-tx)**2+(p[2]-tz)**2<max(min_spacing,(rr+radius)*2.04)**2:return
        self.occupied.setdefault((px,pz),[]).append((p[0],p[2],radius))
        variant=rng.random()
        blend=.47+.25*sin(s*.031+side*.77)+.18*cos(s*.098)
        if cat=='mast':
            name='hemlock' if variant<blend*.68 else rng.choice(['ash','beech'])
        elif cat=='stand':
            name=('hemlock' if d<7.5 else 'fir') if variant<blend else ('ash' if d<7.5 else 'maple')
        else:name='fir' if variant<blend else 'maple'
        if not self.wood:
            edge=smooth(460.,586.,s)*(1.-smooth(1076.,1188.,s))
            if name=='hemlock' or name=='fir' or rng.random()>.67*edge:
                name='silver' if d<7.82 else 'spruce'
        size=radius/.424
        height=r(.85,1.23) if cat=='mast' else r(.65,1.33)
        if skirt:height*=.86
        if d<6.7 and wooded:
            i,_=self.g.cell(s)
            h0=self.g.zero[i,1]-p[1]
            raising=any(-34.<s-j<89. for j in ([158,390,629,886,1164,1412,1652,1918,2224] if self.wood else [594,1072]))
            height=max(height,(h0+(9.18 if raising else 6.5))/8.25)
        if not self.wood:
            if name=='spruce':height=min(height,1.02)
            if name=='silver':height=min(height,1.51)
        # Colour varies locally within each stand and across sun-facing banks.
        angle=r(0,tau)
        exposure=r(.75,1.29)
        warmth=r(-.096,.18)
        base=normalize(UP+v(r(-.069,.069),0,r(-.069,.069)))
        self.add(s,name,cat,p,(size,height,size*r(.9,1.14)),angle,
                 (exposure*(1+warmth),exposure,exposure*(1-warmth*.86)),base)
        if cat!='back':
            self.shadow(s,u,radius*1.62,.73)
            if cat=='mast' or (cat=='stand' and d<7.6):
                # Preserve the placement sequence independent of root detail.
                rng.choice((0,1))
                rr=random.Random(int(s*4351+u*711))
                count=rr.randint(6,9)
                for i in range(count):
                    theta=angle+i*tau/count+rr.uniform(-.25,.25)
                    length=rr.uniform(1.21,1.77)*size
                    width=rr.uniform(.85,1.29)*size
                    h=min(size,1.32)*rr.uniform(.83,1.27)
                    self.roots.append((s,u,p,theta,length,h,width,exposure,rr.randrange(2)))
                self.shadow(s,u,radius*2.58,.22)
        self.trees.append((s,u,radius))
    def fit_roots(self):
        # Each of the 4 local height offsets is measured at a point along the
        # root's own axis. A single tangent frame fails at bank crests and
        # produces airborne tips. Reject any singular projections near a fold.
        if not self.roots:return
        pts=[]
        u=np.array([.25,.5,.75,1.])[:,None]
        for s,centre,p,theta,length,h,width,exposure,variant in self.roots:
            pts.append(p+u*(along(theta)*length))
        projected=self.g.project(np.array(pts).reshape(-1,3)).reshape(-1,4,4)
        count=0
        for i,(s,centre,p,theta,length,h,width,exposure,variant) in enumerate(self.roots):
            proj=projected[i]
            heights=proj[:,0]
            dist=np.abs(np.diff(np.r_[p[1],heights]))
            if proj[:,3].max()>.25 or dist.max()>.6*length or not np.isfinite(heights).all():continue
            if np.abs(proj[1:,2]).min()<(self.g.width(s)-.12 if self.wood else 7.58):continue
            if abs(proj[0,1]-s)>length+.51:continue
            self.add(s,'root'+str(variant),'collar',p-UP*.027,(length,h,width),theta,
                     (exposure*.98,exposure*.98,exposure*.97),UP,(heights-p[1])/h)
            for j,(y,x,d,_) in enumerate(proj[1:]):
                self.shadow(x,d,width*(.251-j*.063),.35-.071*j)
            count+=1
        print('roots projected',count,'of',len(self.roots))
    def rock(self,s,side,d,w,category,rng):
        r=rng.uniform
        edge=self.g.width(s)
        u=side*(edge+d)
        if not self.g.clear(s,u,w*.54,rock=True):return
        if not self.wood and d<w*.71+.81:return
        if self.wood and d<w*.56-.14 and w>.19:return
        p,n=self.g.sample(s,u)
        if n[1]<.46:return
        index=rng.randrange(5) if category!='gravel' else rng.randrange(2)
        h=r(.63,1.36) if category!='gravel' else r(.45,1.19)
        if category=='talus':h*=1.38
        slope=normalize(n+UP*(r(.04,.42) if d>.65 else 0.))
        col=r(.63,1.09) if self.broad(s) else r(.71,1.26)
        wash=r(-.08,.11)
        self.add(s,'rock'+str(index),category,p-UP*w*(.109 if category=='talus' else .063),(w,w*h,w*r(.76,1.22)),r(0,tau),
                 (col*(1.+wash),col,col*(1.-wash)),slope)
        self.shadow(s,u,max(.051,w*.521),.64 if w>.23 else .48,r(.81,1.06))
    def fern(self,s,side,d,w,rng):
        r=rng.uniform
        u=side*(self.g.width(s)+d)
        if not self.g.clear(s,u,w*.24):return
        p,n=self.g.sample(s,u)
        if n[1]<.45:return
        shade=r(.78,1.29)
        color=r(-.12,.22)
        mix=rng.random()
        i=0 if mix<.47 else 1
        if i==1:w*=1.46
        self.add(s,'fern'+str(i),'fern',p-n*.012,(w,r(.93,1.32)*w,w*r(.81,1.14)),r(0,tau),
                 (shade*(1.+color),shade,shade*(1.-color*.82)),normalize(n*.71+UP*.29))
        self.shadow(s,u,w*(.36 if i==0 else .21),.44)
    def shrub(self,s,side,d,height,rng):
        r=rng.uniform
        u=side*(self.g.width(s)+d)
        if not self.g.clear(s,u,height*.6) or d<height*.95+.28:return
        p,n=self.g.sample(s,u)
        if n[1]<.33:return
        shade=r(.51,.97)
        name='sap0' if rng.random()<(.66 if self.broad(s) else .49) else 'sap1'
        self.add(s,name,'sap',p-UP*.08,(height*.83,height,height*.93),r(0,tau),
                 (shade*r(.88,1.27),shade,shade*r(.87,1.11)),normalize(.17*n+UP*.83))
        self.shadow(s,u,height*.36,.39)
    def weeds(self,s,side,d,w,flower,rng):
        r=rng.uniform
        u=side*(self.g.width(s)+d)
        if not self.g.clear(s,u,.06,rock=True):return
        if not self.wood and abs(u)<7.36+.36*w:return
        p,n=self.g.sample(s,u)
        if n[1]<.55:return
        if flower:
            c=r(.89,1.38)
            self.add(s,'flower'+str(rng.randrange(2)),'flower',p-UP*.01,(w,w*r(1.1,1.61),w),r(0,tau),
                     (c,c*r(.9,1.12),c*r(.79,1.06)),normalize(n*.67+UP*.33))
            self.shadow(s,u,w*.14,.31)
        else:
            cold=self.broad(s)
            grass=(.29,.43,.26) if cold else (.74,.68,.41)
            angle=r(0,tau)
            tone=r(.67,1.33)*(.94+.17*cos(.28*s+2.79*d))
            self.add(s,'grass','grass',p,(w,w*r(.58,1.14),w),angle,
                     [v*tone for v in grass],normalize(n*.57+UP*.43))
            self.shadow(s,u,w*.22,.27)
    def litter(self,s,side,d,rng):
        r=rng.uniform
        u=side*(self.g.width(s)+d)
        if not self.g.clear(s,u,.22):return
        p,n=self.g.sample(s,u)
        if n[1]<.61:return
        w=r(.47,.91)
        tone=r(.45,1.12)
        self.add(s,'litter','litter',p-UP*.006,(w,w,w),r(0,tau),
                 (tone*r(.96,1.33),tone,tone*r(.7,1.01)),n)
        self.shadow(s,u,.17*w,.18)
    def debris(self,s,side,d,rng):
        r=rng.uniform
        u=side*(self.g.width(s)+d)
        if not self.g.clear(s,u,.87):return
        p,n=self.g.sample(s,u)
        if n[1]<.76:return
        stump=d>1.35 and rng.random()<.47
        w=r(.93,1.74)
        name='stump' if stump else 'log'
        if d<.64*w and not stump:return
        tint=r(.89,1.29)
        self.add(s,name,'remains',p-n*(.072 if stump else .065),(w,w*r(.95,1.67),w),r(0,tau),
                 (tint,tint,tint*.95),n)
        if stump:self.shadow(s,u,.49*w,.51)
    def ground_logs(self):
        # A bent branch can rise away from a slope even when its centre
        # touches. Fit its lower envelope in eight cross sections and bake
        # the occlusion of the supporting spans into the contact map.
        stands=[group[('remains','log')] for group in self.data.values() if ('remains','log') in group]
        if not stands:return
        logs=[entry for group in stands for entry in group]
        m=scan('dry','dry_branches_medium_01',2)
        samples=[]
        for z in np.linspace(-.55,.53,8):
            points=m.p[np.abs(m.p[:,2]-z)<.068]
            if not len(points):continue
            samples.append(points[points[:,1].argmin()].copy())
        test=np.array(samples); test=np.column_stack((test,np.ones(len(test))))
        mat=np.array(logs)[:,:12].reshape(-1,3,4)
        world=test@mat.transpose(0,2,1)
        ground=self.g.project(world.reshape(-1,3)).reshape(len(logs),len(test),4)
        for i,row in enumerate(logs):
            delta=world[i,:,1]-ground[i,:,0]
            correction=np.polyfit(test[:,2],delta,1)[0]
            correction=min(.56,max(-.56,correction))
            residual=delta-test[:,2]*correction
            sink=np.quantile(residual,.64)+.013
            row[6]-=correction
            row[7]-=sink
            for off,probe in zip(residual-sink,ground[i]):
                y,s,u,_=probe
                self.shadow(s,u,.141,.41*(1.-smooth(-.01,.117,off)))
    def blooms(self,lo,hi):
        # Small colonies, especially near the two wet meadow cuts.
        for k in range(lo,hi,24):
            for side in (-1,1):
                rng=random.Random(3586*k+16811*side+5824)
                r=rng.uniform
                meadow=not self.broad(k+12)
                wet=(319.<k<398. or 1381.<k<1483.) and not self.wood
                count=rng.randint(5,11) if meadow else rng.randint(1,4)
                if wet:count+=5
                for patch in range(count):
                    start=k+r(1.,23.)
                    off=r(1.14,3.48) if not self.wood else r(.54,1.74)
                    height=r(.67,1.47) if meadow else r(.42,.84)
                    if not meadow and rng.random()<.45:continue
                    palette=rng.choice([(.42,.47,1.14),(.98,1.03,.91),(.89,.47,1.09),(.96,.83,.56)])
                    for j in range(rng.randint(3,8)):
                        s=start+r(-1.36,1.36);d=off+r(-.57,.48)
                        u=side*(self.g.width(s)+d)
                        if d<.28 or not self.g.clear(s,u,.23,rock=True):continue
                        p,n=self.g.sample(s,u)
                        if n[1]<.61:continue
                        exposure=r(.72,1.26)
                        w=r(.66,1.39)*height
                        self.add(s,'meadow','meadow',p-UP*.016,(w,w,w),r(0,tau),[x*exposure for x in palette],normalize(n*.37+UP*.63))
                        self.shadow(s,u,w*.126,.19)
    def populate(self,lo,hi):
        if not self.wood:self.alpine(lo,hi)
        self.blooms(lo,hi)
        for cat,n,near,far in [('mast',7,.68,3.54),('stand',13,3.68,11.1),('back',34,10.5,28.9),('back',18,31.,53.)]:
            for k in range(lo,hi,24):
                for side in (-1,1):
                    rng=random.Random(6841*k+1103*side+n*738)
                    r=rng.uniform
                    for i in range(n):
                        s=k+r(.002,23.998)
                        if near>30 and not self.wood:continue
                        self.tree(s,side,r(near,far),cat,rng)
        for k in range(lo,hi,24):
            for side in (-1,1):
                rng=random.Random(13726*k+251*side+15671)
                r=rng.uniform
                forest=self.broad(k+12)
                opening=self.open(k+12,side)
                if forest:
                    for i in range(5):
                        s=k+r(0,24);d=r(1.3,6.8)
                        if not self.wood and side<0 and d>3.1:continue
                        if rng.random()<.38:continue
                        w=min(1.6*d,r(1.47,4.59))
                        self.rock(s,side,d,w,'talus',rng)
                        for j in range(rng.randint(1,4)):
                            self.rock(s+r(-w*.61,w*.61),side,d+r(-w*.58,w*.31),w*r(.22,.41),'rock',rng)
                    for j in range(17):
                        s=k+r(0,24);d=r(.12,2.47)
                        self.rock(s,side,d,min((d+.14)*1.47,r(.16,1.36)),'rock',rng)
                    for j in range(43):
                        s=k+r(0,24)
                        self.rock(s,side,r(-.74,.65),r(.048,.195),'gravel',rng)
                    for j in range(3):
                        self.debris(k+r(0,24),side,r(.92,4.11),rng)
                    for j in range(17):
                        s=k+r(0,24);d=r(.47,4.3)
                        w=r(.91,2.37)*min(1.,d*.81+.19)
                        for i in range(rng.randint(1,4)):
                            s1=s+r(-1.23,1.23);d1=d+r(-.66,.55)
                            if d1<.26:continue
                            self.fern(s1,side,d1,min(w*r(.63,1.3),1.74*d1+.32),rng)
                    for j in range(39):
                        self.litter(k+r(0,24),side,r(-.8,.93),rng)
                else:
                    for j in range(5):
                        s=k+r(0,24)
                        self.rock(s,side,r(1.,7.),r(.37,2.17),'rock',rng)
                for j in range(34 if forest else 14):
                    s=k+r(0,24)
                    if not forest and s< -58.:continue
                    d=1.5+rng.random()**1.2*(15.6 if forest else 17.5)
                    h=min(d*.79,r(.94,4.36) if forest else r(.53,2.41))
                    self.shrub(s,side,d,h,rng)
                # Meadows grow in tufts along the shoulder; individual grass
                # blades and flower heads point in different directions.
                for j in range(27 if forest else 74):
                    s=k+r(0,24)
                    d=r(.07,.23)+rng.random()**1.57*(2.16 if forest else 5.9)
                    clear=smooth(-.83,.64,.43*sin(.59*s+side+d)+.51*cos(.16*s-side*2.-d*.92))
                    if rng.random()>clear*.82+.28:continue
                    h=r(.58,1.35)*(.82 if forest else 1.)*min(1.,.43+d*.9)
                    flower=rng.random()<(opening*.27+.08 if forest else .15+.1*opening)
                    for i in range(rng.randint(2,6)):
                        s1=s+r(-.84,.84);d1=d+r(-.33,.32)
                        if d1<-.09:continue
                        self.weeds(s1,side,d1,h*r(.66,1.47),flower and i%2==0,rng)
    def save(self):
        align(self)
        self.fit_roots()
        self.ground_logs()
        header={};raw=[]
        for k in sorted(self.data):
            current=self.data[k]
            entries=[]
            for (cat,name),arr in sorted(current.items()):
                if not self.wood and cat in TREES:
                    arr=np.asarray(arr,dtype='<f4')
                    arr=arr[~easement(arr[:,[3,7,11]])]
                    if not len(arr):continue
                entries.append([cat,name,len(arr)])
                raw.append(np.asarray(arr,dtype='<f4').tobytes())
            header[str(k)]=entries
        print(self.g.name,'count',sum(self.tally.values()),dict(self.tally))
        order='trail' if self.wood else 'pass'
        package(OUT/(order+'.rte'),header,raw)
        mask=np.clip(self.cover*255,27,255).astype('uint8')
        Image.fromarray(mask).save(OUT/(order+'_ao.png'))
