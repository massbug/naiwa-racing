"""Build a coverage-padded crown atlas from real Poly Haven leaf and fir scans.
Every leafy spray grows from the same petiole UV anchor on our branching meshes.
Images here are material data, not in-game screenshots."""
from terrain import ROOT,OUT
from ph import image
import numpy as np,cv2,os
from random import Random
from math import pi,cos,sin
from PIL import Image
from functools import lru_cache
cv2.setNumThreads(2)
def picture(asset,key,res='2k'):
    if 'alpha' in key.lower():
        return cv2.imread(str(image(asset,key,res,"png")),cv2.IMREAD_GRAYSCALE)
    return cv2.cvtColor(cv2.imread(str(image(asset,key,res,"jpg"))),cv2.COLOR_BGR2RGB)
def scan_alpha(asset,name,size=1024):
    alpha=picture(asset,'Alpha','1k' if asset!='fern_02' else '2k')
    color=picture(asset,'Diffuse','1k' if asset!='fern_02' else '2k')
    src=np.dstack([color,alpha])
    if size!=alpha.shape[0]:src=cv2.resize(src,(size,size),interpolation=cv2.INTER_AREA)
    return src
def layer(asset,prefix):
    return np.dstack([picture(asset,prefix+'diff'),picture(asset,prefix+'alpha')])
def vector(a):return np.array([sin(a),-cos(a)])
def prepare(img,coords,root,tip,scale):
    poly=np.round(np.array(coords)*scale).astype(np.int32)
    x,y,w,h=cv2.boundingRect(poly)
    mask=cv2.fillPoly(np.zeros((h,w),np.uint8),[poly-(x,y)],255)
    tile=img[y:y+h,x:x+w].copy()
    tile[:,:,3]=np.minimum(mask,tile[:,:,3])
    _,labs,stats,_=cv2.connectedComponentsWithStats((tile[:,:,3]>44).astype("uint8"))
    top=1+np.argmax(stats[1:,-1])
    selected=cv2.dilate((labs==top).astype("uint8"),np.ones((3,3),np.uint8))
    tile[:,:,3][selected==0]=0
    root=np.array(root,dtype=float)*scale-(x,y)
    forward=np.array(tip,dtype=float)*scale-(x,y)-root
    length=np.linalg.norm(forward)
    up=forward/length
    right=np.array([-up[1],up[0]])
    return tile,root,right,up,length
def scans():
    l=layer('tree_small_02','leaves_')
    f=layer('fir_tree_01','twig_')
    a=l.shape[0]/800.
    b=f.shape[0]/500.
    # Coordinates enclose the UV islands, excluding the texture bake margin.
    leaves=[
      prepare(l,[(563,220),(568,173),(638,128),(665,133),(670,183),(638,235),(584,236),(560,231)],(565,228),(651,137),a),
      prepare(l,[(569,427),(569,388),(627,374),(673,399),(661,448),(595,454),(573,432)],(571,429),(663,404),a),
      prepare(l,[(563,328),(574,303),(599,277),(664,272),(683,298),(658,347),(599,353),(569,338)],(570,331),(677,290),a),
      prepare(l,[(555,110),(542,89),(554,56),(564,35),(600,31),(606,84),(584,113),(550,135),(549,124)],(552,132),(588,38),a)]
    twigs=[
      prepare(f,[(135,161),(126,102),(82,85),(101,33),(130,51),(128,16),(161,12),(168,66),(208,56),(225,96),(170,121),(163,171)],(154,154),(145,25),b),
      prepare(f,[(382,184),(316,129),(320,68),(394,102),(397,5),(430,9),(438,92),(478,57),(483,126),(423,145),(415,193)],(404,183),(415,23),b),
      prepare(f,[(216,390),(205,344),(145,311),(150,263),(176,261),(179,215),(223,219),(228,186),(256,199),(257,238),(300,245),(310,259),(326,259),(276,335),(255,396)],(240,387),(249,201),b),
      prepare(f,[(304,308),(360,335),(343,239),(365,232),(385,256),(407,216),(443,223),(407,350),(472,294),(488,332),(414,388),(403,419),(373,415),(365,384),(314,370)],(394,413),(419,230),b)]
    return leaves,twigs
def stamp(base,scan,p,length,angle,wide,tint):
    img,src,right,up,y=scan
    # Transform the original sampled veins and serrated margins onto a spring.
    d=vector(angle);r=np.array([-d[1],d[0]])
    mat=(np.outer(d,up)+np.outer(r,right)*wide)*(length/y)
    trans=p-mat@src
    corners=np.asarray([[0.,0.],[img.shape[1],0.],[0.,img.shape[0]],[img.shape[1],img.shape[0]]])
    c=corners@mat.T+trans
    x0,y0=np.maximum(0,c.min(0).astype(int)-1)
    x1,y1=np.minimum(base.shape[0],c.max(0).astype(int)+2)
    if x1<=x0 or y1<=y0:return
    m=np.column_stack([mat,trans-(x0,y0)])
    fg=cv2.warpAffine(img,m,(x1-x0,y1-y0),flags=cv2.INTER_LINEAR)
    pixels=base[y0:y1,x0:x1]
    w=fg[:,:,3:4].astype('float32')/255
    rgb=fg[:,:,:3]*np.array(tint,'float32')
    pixels[:,:,:3]=np.minimum(255,pixels[:,:,:3]*(1.-w)+rgb*w)
    np.maximum(pixels[:,:,3],fg[:,:,3],out=pixels[:,:,3])
def branch(index,leaves,twigs,size=1024):
    random=Random(0x82679+index*327)
    rnd=random.uniform
    out=np.zeros((size,size,4),np.uint8)
    root=np.array([.5,.978])*size
    def stem(pts,width,col):
        for a,b in zip(pts,pts[1:]):
            cv2.line(out,np.int32(np.round(a)),np.int32(np.round(b)),(*col,255),width,cv2.LINE_AA)
    def shoot(p,dir,length,width,level,n=13):
        bend=rnd(-.3,.3)
        pts=[p]
        for i in range(n):pts.append(pts[-1]+vector(dir+bend*(2*i/n-1)+rnd(-.11,.11))*length/n)
        for i in range(n):
            w=max(1,round(width*(1-i/n)))
            stem(pts[i:i+2],w,(82,73,43))
        if level==0:
            for i,p in enumerate(pts[1:]):
                side=(-1 if i%2 else 1)
                next=dir+rnd(.69,1.53)*side*(1.-i*.036) if i<n-1 else dir
                h=length*(rnd(.198,.302) if index<4 else rnd(.139,.256))
                tint=rnd(.8,1.22)*(.82+i/n*.36)
                hue=rnd(-.16,.2)
                stamp(out,random.choice(leaves),p,h,next,side*rnd(.5,1.12),[tint*(1.+hue),tint*.98,tint*(.85-hue*.6)])
        else:
            for i,p in enumerate(pts[1:]):
                side=(-1 if i%2 else 1)
                j=i/(n-1)
                theta=dir+side*rnd(.55,1.26)*(1.-j*.48) if i<n-1 else dir
                extent=length*rnd(.27,.46)*(1.17-j*.6)
                shoot(p,theta,extent,max(2,width//3),level-1,random.randint(7,12))
    if index<4: # mixed broadleaf sprays
        a=rnd(-.14,.14)
        shoot(root,a,.636*size,12,1,13)
        for side in [1,-1]:
            shoot(root+vector(a)*.18*size,rnd(.32,.57)*side,size*rnd(.38,.52),9,1,10)
            shoot(root+vector(a)*.04*size,rnd(.95,1.13)*side,size*rnd(.244,.344),8,1,9)
            shoot(root+vector(a)*.072*size,rnd(.61,.94)*side,size*rnd(.263,.403),8,1,8)
    elif index<8: # evergreen boughs with successive whorls, tips turn sunward
        stem([root,root+vector(0)*size*.83],7,(98,83,55))
        for j in range(16):
            for sign in (-1,1):
                turn=sign*rnd(.59,1.51)*(1.-j/26)
                p=root+np.array([rnd(-.007,.007),-(j+.5)*.0465])*size
                h=(.369-.0131*j)*rnd(.8,1.18)
                shade=rnd(.65,1.06)*(.83+.031*j)
                stamp(out,twigs[(j+index)%4],p,size*h,turn,sign*rnd(.87,1.22),[shade,shade*1.09,shade*1.11])
        stamp(out,twigs[index-4],root+vector(0)*.696*size,size*.246,.0,.9,[1.03,1.1,1.04])
    elif index<10:
        for sign in (-1,1):
            shoot(root,.41*sign,size*.652,11,0,12)
        shoot(root,rnd(-.08,.08),size*.746,8,0,9)
    elif index<12:
        stamp(out,twigs[index-8],root,size*.909,0,1.,[1.,1.,1.])
    else:
        stamp(out,leaves[index-12],root,size*.904,0,1.,[1.29,1.16,1.16])
    # Remove neighbouring islands at all mip levels by leaving a margin.
    out[:10,:,3]=0;out[-10:,:,3]=0;out[:,:10,3]=0;out[:,-10:,3]=0
    a=out[:,:,3]
    y,x=np.where(a>110)
    print('atlas',index,'bounds',x.min(),y.min(),x.max(),y.max(),'coverage',round(float((a>110).mean()),3))
    return cv2.resize(out,(size//2,size//2),interpolation=cv2.INTER_AREA)
def pad_alpha(im):
    alpha=im[:,:,3]
    mask=alpha>90
    color=im[:,:,:3].copy()
    for i in range(6):
        col=cv2.dilate(color, np.ones((3,3),np.uint8))
        color[~mask]=col[~mask]
        mask=cv2.dilate(mask.astype(np.uint8),np.ones((3,3),np.uint8))!=0
    return np.dstack([color,alpha])
def bake():
    leaves,twigs=scans()
    atlas=np.zeros((2048,2048,4),np.uint8)
    for idx in range(16):
        x,y=idx%4,idx//4
        atlas[y*512:(y+1)*512,x*512:(x+1)*512]=branch(idx,leaves,twigs)
    output=OUT/'textures'
    output.mkdir(exist_ok=True)
    def save(name,rgba):
        im=Image.fromarray(pad_alpha(rgba))
        im.save(output/(name+'.webp'),quality=94,method=5,exact=True)
    save('sprays',atlas)
    save('swordfern',scan_alpha('fern_02','fern',1024))
    save('celandine',scan_alpha('celandine_01','flower',768))
    for source,dest,sz,res in [('rock_moss_set_02','schist',2048,'2k'),('tree_stump_01','stump',1024,'2k'),('pine_tree_01','pine',1024,'2k'),('dry_branches_medium_01','dry',768,'1k'),('mossy_rock','lichen',768,'1k')]:
        for role,suffix in [('Diffuse',''),('nor_gl','_n')]:
            if source=='pine_tree_01':role='bark_diff' if role=='Diffuse' else 'bark_nor_gl'
            x=picture(source,role,res)
            if source in ('rock_moss_set_02','tree_stump_01') and role=='Diffuse':
                ao=picture(source,'arm',res)[:,:,0:1].astype('float32')/255
                x=(x*(.55+.45*ao)).astype('uint8')
            if sz!=x.shape[0]:x=cv2.resize(x,(sz,sz),interpolation=cv2.INTER_AREA)
            Image.fromarray(x).save(output/(dest+suffix+'.jpg'),quality=94,subsampling=0)
if __name__=='__main__':bake()
