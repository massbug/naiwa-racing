"""Picea branch atlas. Four radial foliage volumes and a separate end leader.
The model uses their *side* and *upper* projections at crossing angles, keeping
sprays dense when looking out of the cockpit directly up into the crown.
The sampled needle texture is CC0, see CREDITS. No full-tree billboards."""
from foliage import *
from math import tau,sqrt
def bough(index,twigs,sz=768):
    rand=Random(index*8736+76201)
    r=rand.uniform
    a=np.zeros((sz,sz,4),np.uint8)
    def line(p,q,w,c=(63,47,31)):
        cv2.line(a,np.round(p).astype(int),np.round(q).astype(int),(*c,255),max(1,round(w*sz)),cv2.LINE_AA)
    def twig(p,d,h,tone,cold=0):
        shade=tone*r(.69,1.18)
        warm=r(-.15,.17)
        stamp(a,rand.choice(twigs),p,h*sz,d,r(.76,1.33),
            np.array((shade*(.84+warm),shade*(1.+cold*.03),shade*(1.18-warm+ cold*.19))))
    def ray(p,h,d,bend,n,thickness,light,hue):
        tip=sz*h/n
        for j in range(n):
            k=(j+r(0,1))/n
            q=p+vector(d+bend*(k-.5)*2+r(-.19,.19))*tip
            line(p,q,thickness*(1.-k*.84))
            L=h*(1.-.49*k)*r(.39,.58)
            tone=light*(.59+.48*k)
            sign=1.-2.*(j%2)
            delta=sign*r(.72,1.44)*(1.-.47*k)
            twig(p,d+delta+bend*(k-.5),L,tone,hue)
            twig(q,d-delta*.83+bend*(k-.5),L*r(.79,1.05),tone*1.07,hue)
            p=q
        twig(p,d+bend,h*.20,light*1.14,hue)
    def side(y,spread,begin,end,n,lum,mode='hanging'):
        # Projection of a drooping lateral branch. Ends curve toward the sun.
        length=end-begin
        delta=r(-.066,.061)*spread
        w=r(.052,.148)*spread
        def spine(t):
            return sz*np.array([begin+length*t,y+w*(t*2.-t*t)+delta*t-.085*spread*t**6])
        for i in range(12):line(spine(i/12.),spine((i+1)/12.),(.017-.013*i/12.)*spread)
        for j in range(n):
            t=(j+r(.02,.79))/n
            p=spine(t)
            ang=r(1.01,1.62)+r(.04,.51)*(1-t)
            h=(.26-.105*t)*spread
            if j%3!=0:
                d=r(2.53,3.05)-.54*t
                ray(p,h*r(.76,1.35),d,r(-.31,.6),7,.006*spread,lum*r(.83,1.16)*(.66+.5*t),1)
            ray(p,h*r(.42,.92),ang,r(-.54,.31),7,.005*spread,lum*r(.69,1.18)*(.84+.33*t),.5)
            if j%4!=1:
                d=r(-.32,1.11)+t*.92
                ray(spine(t*.91),h*r(.43,.77),d,r(-.28,.13),5,.006*spread,lum*r(.97,1.37),0)
        twig(spine(1.),1.17,.113*spread,lum*1.36)
    if index<4:
        side(.414,1.12,.045,.831,29,1.03)
    elif index<8:
        # A denser projection of branches from adjacent whorls. Used in
        # distant volumes and as the needle mass between the near branches.
        side(.577,.75,.072,r(.71,.83),24,.84)
        side(.34,.83,.011,r(.62,.82),26,1.09)
        side(.457,.68,.018,r(.67,.88),22,.92)
        side(.226,.61,.055,r(.59,.74),15,1.26)
    elif index<12:
        # Span from the petiole to the tip. Sixteen overlapping whorls.
        angle=r(-.17,.12)
        root=np.array([.5,.95])*sz
        head=root+vector(angle)*sz*.79
        line(root,head,.012)
        for j in range(18):
            k=(j+r(.03,.83))/18
            p=root+(head-root)*k
            for sign in (-1,1):
                d=angle+sign*r(.68,1.42)*(1.-.44*k)
                h=(.29-.182*k)*r(.74,1.23)
                ray(p,h,d,r(-.36,.36),10,.007,r(.83,1.29)*(.76+.33*k),.6)
            twig(p,angle+r(-.31,.32),r(.104,.191),r(.92,1.28))
        twig(head,angle,.121,1.27)
    else:
        # Top leader sprouts. These extend above the final lateral shoots.
        p=np.array([.5,.973])*sz
        q=np.array([.5,.102])*sz
        line(p,q,.021)
        for j in range(14):
            k=(j+r(.01,.79))/14
            for sign in (-1,1):
                h=(.329-.266*k)*r(.77,1.22)
                theta=sign*r(1.08,1.73)*(1.-.52*k)
                ray(p+(q-p)*k,h,theta,r(-.21,.16),8,.007,r(.79,1.37)*(.67+k*.51),.41)
        twig(q,.0,.081,1.31)
    fade=np.minimum(np.arange(sz),np.arange(sz)[::-1])
    clip=np.uint8(255.*np.clip((fade/sz-.021)/.028,0.,1.))
    a[:,:,3]=np.minimum(a[:,:,3],np.minimum(clip[:,None],clip[None,:]))
    out=cv2.resize(a,(512,512),interpolation=cv2.INTER_AREA)
    print(index,round((out[:,:,3]>105).mean(),3),np.round(out[:,:,:3][out[:,:,3]>101].mean(0),1))
    return out
def make():
    _,twigs=scans()
    atlas=np.zeros((2048,2048,4),np.uint8)
    for i in range(16):
        x=(i%4)*512; y=(i//4)*512
        atlas[y:y+512,x:x+512]=bough(i,twigs)
    out=OUT/'textures'/'spruce.webp'
    im=Image.fromarray(pad_alpha(atlas))
    im.save(out,quality=93,method=5,exact=True)
    print(out)
if __name__=='__main__':make()
