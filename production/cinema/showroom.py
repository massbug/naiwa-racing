"""'Lookout' / 山口. Archived loading and driver-selection stem.
32 bars @ 120, F# minor / A major. Original notes and physical/spectral
synthesis only. No sample download or model. Run with a scratch WAV path.
Keep exports outside ui/. Current soundtrack edits live in ui/authoring/mixtape.py.
"""
from pathlib import Path
from functools import lru_cache
import sys
import numpy as np
import scipy.signal as sig
from scipy.io import wavfile
rng=np.random.default_rng(443492)
rate=48000
length=64*rate
tail=6*rate
def lane():return np.zeros((length+tail,2),np.float32)
pulse,floor,drums,pads,pick,theme,air=[lane() for _ in range(7)]
duck=np.ones(len(pulse),np.float32)
sin,exp,pi=np.sin,np.exp,np.pi
def t(d):return np.arange(round(d*rate))/rate
def norm(y):return y/(np.abs(y).max()+1e-12)
def noise(x):return rng.standard_normal(len(x))
def edge(x,k):return np.clip(x/k,0.,1.)
def env(x,a,d,r):return edge(x,a)*edge(x[::-1],r)*exp(-d*x)
def freq(key):return 440*2.**((key-69)/12)
def filt(y,hp=0,lp=0,order=2):
    if hp:y=sig.sosfilt(sig.butter(order,hp,fs=rate,output='sos',btype='highpass'),y,axis=0)
    if lp:y=sig.sosfilt(sig.butter(order,lp,fs=rate,output='sos',btype='lowpass'),y,axis=0)
    return y
def put(bus,pos,y,level=1.,pan=0.):
    j=int(round(pos*rate))%length
    if y.ndim==1:
        bus[j:j+len(y),0]+=y*level*(1-pan)**.5
        bus[j:j+len(y),1]+=y*level*(1+pan)**.5
    else:bus[j:j+len(y)]+=level*y
@lru_cache(None)
def plank(note,muted=False):
    # Two fractional tunings, bridge displacement and damped higher modes.
    x=t(.68 if muted else 2.53);w=2*pi*freq(note)
    y=np.zeros_like(x)
    for k in range(1,16):
        if w*k>2*pi*15100:break
        p=w*k*np.sqrt(1.+k*k*.000013)
        c=(np.sin(.18*pi*k)*np.cos(.048*k*pi))/(k**1.14)
        phi=.002*noise([0])[0]
        rate1=2.0+(.24*k)**1.88+(8 if muted else 0)
        cycle=x+p**0*.000043*(1-exp(-49*x))
        y+=c*(sin(p*cycle+phi)+.46*sin(1.00194*p*cycle-phi))*exp(-x*rate1)
    y+=.07*norm(filt(noise(x),1500,7200))*exp(-x*135)
    return norm(filt(y,100,5000 if muted else 11000))*edge(x,.0018)*edge(x[::-1],.21)
@lru_cache(None)
def ray(note):
    x=t(3.1);f=2*pi*freq(note);y=x*0.
    # Short bell shimmer over a warmer, slowly beating fundamental.
    for h,g,d in [(1,.75,2.36),(1.0025,.37,2.12),(2,.24,3.64),(3.006,.13,3.18),(4.928,.13,8.7),(6.165,.073,12.),(9.15,.036,13.)]:
        y+=sin(f*h*x+g*sin(x*16)*exp(-x*6))*g*exp(-x*d)
    return norm(y)*edge(x,.003)*edge(x[::-1],.18)
@lru_cache(None)
def spread(note,side):
    x=t(3.47);base=freq(note);w=2*pi*base
    y=x*0
    for h in [1,2,3,4,5,7]:
        q=rng.uniform(0,2*pi)
        omega=h*(1.+side*.0026)*w
        # Crossover from a narrow wave into the stereo halo
        y+=h**-1.42*(sin(omega*x+q+.25*sin(2*x+q))+.68*sin(omega*.9971*x+.6-q))
    return norm(filt(y,95,3100))*edge(x,.28)*edge(x[::-1],1.74)
@lru_cache(None)
def bass(note,span):
    x=t(span); w=2*pi*freq(note)
    p=w*x+.11*(1.-exp(-x*68))
    body=sin(p)+.47*sin(2*p+.42)+.17*sin(3*p)*exp(-x*7)+.053*sin(6*p+.49)*exp(-x*14)
    return norm(filt(np.tanh(body*1.56),29,650))*env(x,.008,.79,min(.11,.31*span))
@lru_cache(None)
def kick():
    x=t(.49)
    sweep=2*pi*(50*x+74*.041*(1-exp(-x/.041))+206*.0065*(1-exp(-x/.0065)))
    y=sin(sweep)*exp(-x*12.1)+.3*sin(2*sweep)*exp(-42*x)
    y+=.36*norm(filt(noise(x),1300,7500))*exp(-x*260)
    return norm(np.tanh(y*1.9))*edge(x,.0005)*edge(x[::-1],.038)
def beat(pos,v):
    put(pulse,pos,kick(),v)
    j=round(pos*rate); x=t(.42)
    dip=1.-.48*v*edge(x,.003)*exp(-x*9.6)*edge(x[::-1],.08)
    duck[j:j+len(x)]=np.minimum(duck[j:j+len(x)],dip)
def snare(pos,g):
    x=t(.45)
    crack=(sin(2*pi*(181*x+.54*(1.-exp(-48*x))))+.33*sin(2*pi*332*x))*exp(-x*24)
    crack+=.57*norm(filt(noise(x),150,2000))*exp(-15*x)
    for j in range(4):
        v=np.maximum(0,x-j*.008)
        crack+=(1.6 if j!=3 else .96)*norm(filt(noise(x),850,10800))*edge(v,.0007)*exp(-(86 if j<3 else 13)*v)
    put(drums,pos,norm(np.tanh(crack))*edge(x,.0007)*edge(x[::-1],.03),g,.035)
def brush(pos,v,pan,wide=0):
    x=t(.48 if wide else .15)
    f=filt(noise(x),6330,14500)
    f+=.085*sum(sin(h*x*2*pi) for h in (5349,6183,7796,8375,10409))
    put(drums,pos,norm(f)*env(x,.003 if wide else .0007,12 if wide else 45,.031),v,pan)
def wash(pos,g,wide):
    x=t(wide)
    for side in [-.77,.77]:
        v=filt(noise(x),3700,13040)
        put(air,pos,norm(v)*env(x,.008,7./wide,.08),g,side)
def swell(pos,g,wide):
    x=t(wide)
    for k in [-1,1]:
        v=norm(filt(noise(x),200,4400))*np.sin(.5*pi*x/wide)**3
        put(air,pos-wide,v*edge(x[::-1],.048),g,k*.58)
# Opening tone over a broad mountain-air sweep. A lighter answer follows.
wash(0,.17,2.6)
for i,m in enumerate([54,61,68,73,78]):put(theme,[0,.024,.073,.38,.75][i],ray(m),[.14,.164,.14,.217,.13][i],-.16+.095*i)
# Fingering in sixths; an independent counterline carries the four-note
# motif from the '下山见' edit, transposed into a softer register.
progression={
 'f':(30,[45,52,56,61,66],[54,61,68,69]),
 'd':(26,[45,50,54,61,64],[50,57,61,64]),
 'a':(33,[45,49,52,59,64],[52,57,61,71]),
 'e':(28,[44,52,56,59,64],[52,56,59,66]),
 'b':(35,[47,50,54,61,66],[54,59,62,69]),
 'c':(37,[44,49,52,59,64],[52,56,61,64])}
form='fdaefdae'+'fdaefdae'+'dabedace'+'fdaefdbe'
assert len(form)==32
lead=[
 [(0,73), (5,76), (7,73), (10,69), (13,71)],
 [(0,73), (5,78), (8,76), (10,73), (12,69)],
 [(0,73), (6,69), (8,71), (10,73), (12,76)],
 [(0,71), (6,68), (8,66), (10,64), (14,68)],
]
for b,k in enumerate(form):
    s=2*b;r,voicing,arp=progression[k];full=8<=b<16 or 24<=b<30
    bright=(4<=b<16 or 20<=b<30)
    density=1 if full else .73 if bright else .45
    for j,m in enumerate(voicing):
        for side in (-1,1):put(pads,s+.012*j,spread(m,side),.098 if not full else .081,side*.83)
    grid=[(0,0),(3,1),(6,2),(8,3),(11,1),(14,2)]
    if b%4==3:grid=[(0,1),(3,2),(6,3),(10,1),(12,2)]
    if b in [0,16,31]:grid=grid[:3]
    if b!=31:
        for i,(slot,j) in enumerate(grid):
            pos=s+slot*.125+rng.uniform(.0,.008)
            put(pick,pos,plank(arp[j],bright and i%2==0),(.14 if j<2 else .112)*rng.uniform(.74,1.08),-.26+.145*j)
            if bright and slot in [0,6,8]:
                put(pick,pos+.014,plank(arp[j]+12),.048,.52)
    if b in range(8,16) or b in range(24,28):
        for n,m in lead[b%4]:
            put(theme,s+n*.125,ray(m),.135 if n!=0 else .17,.05)
            put(theme,s+n*.125+.008,plank(m-12),.087,-.19)
    elif b%4 in (1,3) and b<31:
        for j,n in enumerate([2,7,10]):
            put(theme,s+n*.125,ray(arp[[1,2,3][j]]+12),.097 if b>3 else .108,.22-j*.17)
    if full:bs=[(0,4,0),(6,2,12),(8,3,0),(11,2,0),(14,2,7 if b%2 else 12)]
    elif bright:bs=[(0,6,0),(7,1,12),(9,4,0),(14,2,12)]
    else:bs=[(0,12,0)]
    for n,span,octave in bs:put(floor,s+n*.125,bass(r+octave,span*.125),.37 if octave==0 else .236)
    if b in [7,15,23,29]:
        swell(s+2,.185,1.62)
        wash((s+2)%64,.145,2.)
    if b in (0,1,16,31):
        if b in (0,16):beat(s,.78)
        continue
    kicks=[0,3,8,11] if full else [0,6,10] if bright else [0,10]
    if b%2==1 and full:kicks=[0,6,8,11,14]
    if b in (7,15,23,29):kicks=[0,3,8]
    for n in kicks:beat(s+n*.125,(.925 if n in [0,8] else .735)*(.83+.17*density))
    for n in [4,12]:
        snare(s+n*.125+rng.uniform(.002,.008),.51*density)
        if full:snare(s+n*.125-.022,.102)
    if b%4==3 and b<30:
        for i,n in enumerate([13,14,15]):snare(s+n*.125,.071+.046*i)
    for n in range(16):
        if not bright and n%4!=2:continue
        if n%2==1 and (not full or n%8 not in (3,7)):continue
        off=.009 if n%2 else .001
        brush(s+.125*n+off+rng.uniform(0,.004),[.101,.046,.155,.072][n%4]*density,
              [-.42,.38,.19,-.62][n%4],int(n in [6,14] and full))
dry=pick+theme
reflex=dry.copy()
for n in range(1,7):
    k=round(rate*.375*n)
    reflex[k:,n%2]+=filt(dry[:-k,1-n%2],330,5250)*.279*.59**(n-1)
def room(x,rt,level):
    mono=x.mean(axis=1)
    for ch in range(2):
        a=t(rt);ir=noise(a)*exp(-6.91*a/rt)*edge(a,.044+ch*.008)
        ir/=np.linalg.norm(ir)
        for j,g in [(12,.24),(31,.36),(48,.27),(81,.21)]:
            ir[round(rate*(.001*j+rng.uniform(.0,.009)))]+=g
        ir=filt(ir,276,6600)
        x[:,ch]+=level*sig.oaconvolve(mono,ir)[:len(x)]
room(reflex,3.23,.64)
room(pads,3.15,.36)
room(drums,.74,.21)
mix=pulse+drums+air+(floor+1.08*pads+1.17*reflex)*duck[:,None]
mix[:tail]+=mix[length:]
mix=mix[:length]
mix=filt(mix,30,19800)
mix=np.tanh(mix*1.18)
mix*=.82/np.max(np.abs(mix))
# Quiet the exact restart edge but preserve the valley tail over bar one.
x=t(.004)
mix[-len(x):]*=edge(x[::-1],.004)[:,None]
mix[:len(x)]*=edge(x,.004)[:,None]
print('32 bars • dBFS rms', np.round(10*np.log10(np.mean(mix.reshape(32,-1)**2,axis=1)),1))
wavfile.write(str(Path(sys.argv[1])),rate,np.rint(mix*32767).astype('<i2'))
