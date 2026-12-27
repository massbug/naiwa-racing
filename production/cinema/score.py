"""Naiwa Racing | Summit cut, 120 bpm, 48 bars.
A new arrangement of this project's procedural theme. No external recordings.
Run from an empty output folder. The stereo master is tuned.wav at 48 kHz.
"""
import numpy as np
from scipy import signal as sp
from scipy.io.wavfile import write
import time,os
from functools import lru_cache
st=time.time()
sr=48000
samples=96*sr
rng=np.random.default_rng(912736)
sin,exp,tau=np.sin,np.exp,2*np.pi
R=range
def filt(x,hi=0,lo=0,q=2):
    if hi:x=sp.sosfilt(sp.butter(q,hi,fs=sr,btype='highpass',output='sos'),x,axis=0)
    if lo:x=sp.sosfilt(sp.butter(q,lo,fs=sr,btype='lowpass',output='sos'),x,axis=0)
    return x
def band(x,hz,Q=3):return sp.lfilter(*sp.iirpeak(hz,Q,fs=sr),x)
def clock(d):return np.arange(round(sr*d))/sr
def norm(x):return x/(np.max(np.abs(x))+1.e-10)
def noise(t):return rng.standard_normal(len(t))
def tone(p):return 440*2**((p-69.)/12.)
def ramp(t,d):return np.clip(t/d,0.,1.)
def fall(t,d):return ramp(t[::-1],d)
def saw(x):
    return ((x+.5)%1.-.5)*2
def blend(x,amount):return np.tanh(x*amount)/np.tanh(amount)
def bus():return np.zeros((samples,2),np.float32)
kick,kit,met,bass,bed,chug,keys,lead=[bus() for i in R(8)]
duck=np.ones(samples,np.float32)
def put(dst,s,x,g=1,p=0):
    j=round(sr*s)
    n=min(samples-j,len(x))
    if n<=0:return
    k=max(-j,0)
    a=x[k:n]
    if a.ndim==1:
        dst[j+k:j+n,0]+=a*g*np.sqrt(1-p)
        dst[j+k:j+n,1]+=a*g*np.sqrt(1+p)
    else:dst[j+k:j+n]+=a*g

@lru_cache(None)
def makeKick():
    t=clock(.48)
    osc=sin(tau*(49*t + 91*.028*(1-exp(-t/.028))+210*.005*(1-exp(-t/.005))))
    body=osc*exp(-t*11.5)
    atk=norm(filt(noise(t),2300,9000))*exp(-t*335.)
    return norm(np.tanh(2.1*body+.97*atk+.33*sin(tau*174*t)*exp(-t*72))*ramp(t,.0004)*fall(t,.055))
def K(s,v=1):
    put(kick,s,makeKick(),.93*v)
    if s>=0:
        t=clock(.31);i=round(s*sr)
        dip=1-(.54*v)*np.exp(-9*t)*ramp(t,.002)*fall(t,.04)
        duck[i:i+len(t)]=np.minimum(duck[i:i+len(t)],dip[:len(duck)-i])
@lru_cache(None)
def snare(i):
    t=clock(.59); n=noise(t)
    ring=sin(tau*((185+i*3)*t+1.81*(1-exp(-t/.012))))+.37*sin(tau*(341*t+.89*(1-exp(-t/.02))))
    snap=norm(filt(n,1050,11200));clap=norm(filt(noise(t),590,3700))
    wave=1.18*ring*exp(-t*17)+1.94*snap*exp(-t*11)+.57*clap*exp(-t*8)+1.1*clap*exp(-t*37)*(1+sin(tau*73*t))
    wave+=.47*norm(band(n,824,8))*exp(-t*14)
    return norm(filt(np.tanh(wave*1.32)*fall(t,.06)*ramp(t,.00055),118))
def S(s,v=1):
    put(kit,s,snare(rng.integers(0,5)),.765*v,rng.uniform(-.04,.04))
@lru_cache(None)
def hat(op,i):
    t=clock(.48 if op else .115)
    raw=noise(t)*.65
    for f in (4813,5701,8924,9526,10216,11393):raw+=.11*sin(tau*(f+20*i)*t)
    return norm(filt(raw,6350,14500)*exp(-t*(11 if op else 48+i*5))*fall(t,.018)*ramp(t,.00037))
def H(s,v=1,o=False):
    put(met,s,hat(o,rng.integers(0,5)),(.26 if o else .22)*v,(.23 if o else -.24)+rng.uniform(-.14,.14))
@lru_cache(None)
def crash(i):
    t=clock(3.1);n=noise(t)
    x=filt(n,5260,14850)
    for f in [1259,2063,2511,3156,4635,7159,9455]:
        x+=band(n,f+i*14,Q=26)*.94
    return norm(x*(exp(-t*1.9)+.7*exp(-t*18))*ramp(t,.002)*fall(t,.27))
def cym(s,g=1):
    for j in R(2):put(met,s+j*.011,crash(j),.344*g,(-.48,.48)[j])
def rev(s,d=1,g=1):
    # Crescendo from two reversed cymbal tails.
    for j in R(2):
        t=clock(d)
        x=crash(j)[:len(t)][::-1].copy()
        x=x[:len(t)]*ramp(t,d)**.6*fall(t,.025)
        put(met,s-d,x,.485*g,(-.64,.64)[j])
def tom(s,i,v):
    t=clock(.61)
    hz=[165,123,92,69][i]
    x=(sin(tau*(hz*t+1.84*(1-exp(-t/.027))))+.33*sin(tau*(1.71*hz*t+.67*(1-exp(-t/.012)))))*exp(-t*10)
    x+=.51*noise(t)*exp(-t*55)+.17*norm(band(noise(t),hz*6,1.6))*exp(-t*12)
    put(kit,s,np.tanh(1.9*x)*ramp(t,.001)*fall(t,.051),.56*v,(i-1.5)*.33)
def fill(s,v=1):
    for k,i in [(0,0),(1,0),(2,1),(3,2),(3.5,3)]:tom(s+k*.125,i,.91*v if k!=1 else .65*v)

def perc(b,ks,ss,hh,dyn=1.,opens=(),ghosts=()):
    s=b*2
    for k in ks:K(s+k*.125,dyn*(1 if k%4==0 else .88))
    for k in ss:S(s+k*.125+.006,dyn)
    for k in ghosts:S(s+k*.125+.01,.34*dyn)
    for k in hh:
        op=k in opens
        H(s+k*.125+rng.uniform(-.004,.005),(.67 if k%2==0 else .38)*rng.uniform(.79,1.13)*dyn*(1.19 if op else 1),op)

# Suspense, the line-up and negative space for the starting lights.
for k in (0,2,4,5,6,6.75,7.5):K(k,.68 if k<6 else .79)
for j in R(8):tom(6+j*.1875,3-j//3,.17+j*.067)
cym(.01,.48)
for b in R(4,9):
    perc(b,[0,3,6,11,14] if b<8 else [0,3,6,8],[8] if b<8 else [4], R(0,15,2),.95,[2,10])
    if b%2==0:S(2*b,.47)
    cym(2*b,.83 if b==4 else .55)
fill(17.47)
for b in R(10,18):
    ks=[[0,4,8,11,14],[0,3,6,8,12],[0,4,7,10,12,14],[0,3,6,8,11]][(b-10)%4]
    perc(b,ks,[4,12],R(16),1.,[2,6,10,14],(15,) if b%2==0 else (7,10.5))
    if b in (13,17):fill(2*b+1.5,.81)
for b in R(18,26):
    j=b%4
    ks=[[0,3,6,10,13],[0,6,9,11,14],[0,3,7,10,11,14],[0,3,6,10]][j]
    perc(b,ks,[4,12],R(16),.88,[6,10,15],[3,7,10,14.5] if j%2==0 else [6,8,15])
    if b==25:
        for k in R(10):S(51+k*.0625,.25+.062*k)
for b in R(26,38):
    j=(b-26)%4
    ks=[[0,3,6,8,11,14],[0,3,6,10,12,13],[0,3,6,8,10,11,14],[0,2,4,6,8,11]][j]
    if b in (29,37):ks=[0,3,6,8]
    stop=b in (29,33,37)
    perc(b,ks,[4] if stop else [4,12],R(0,9 if stop else 16,1 if b>=30 else 2),1,[2,10,14],[7] if b%2 else [7,11])
    if stop:
        if b==33:fill(b*2+1.14)
        else:S(2*b+1,.86);cym(2*b+1,.45)
    elif j==1:tom(b*2+1.75,3,.53)
for b in R(38,42):
    if b<40:perc(b,[0,6,10],[8],R(0,16,2),.63)
    else:perc(b,[0,4,8,12],[4,12],R(16),.83,[2,10])
for j in R(18):S(82+j*.085,.18+j*.038)
fill(83.48)
for b in R(42,45):perc(b,[0,4,7,10,12,14],[4,12],R(16),1,[2,6,10,14],[7])
fill(89.43)
K(90);S(90.008,.9);tom(90,3,1)
for s in (20,28,36,44,52,60,68,76,84,88,90):cym(s,1.11)
for s,d,g in [(8,1.8,1.4),(18,.57,.59),(20,.69,.65),(28,.63,.65),(36,1.45,.93),(44,.75,.77),(52,2.3,1.24),(60,.57,.77),(68,1.16,.94),(76,.64,.79),(84,2.,1.3),(90,1.36,1.23)]:rev(s,d,g)
print('drums',time.time()-st,flush=True)
@lru_cache(500)
def note(voice,m,d):
    h=tone(m)
    if voice=='bass':
        t=clock(d+.073)
        w=h*t+.022*(1-exp(-t*220))
        sub=sin(tau*w)+.21*sin(tau*2*w)
        mid=filt(blend(.37*sin(tau*w)+.45*saw(2*w)+.21*saw(2.013*w+.132)+.28*saw(3.993*w),2.65),118,1280)
        x=filt(.9*sub+.63*mid,25,1450)
        return (.79+.19*exp(-t*38))*np.tanh(x*1.26)*ramp(t,.004)*fall(t,.071)**2
    if voice in ('amp','mute'):
        mute=voice=='mute'
        d2=.069 if mute else .152
        t=clock(d+d2)
        stereo=[]
        for j in (-1,1):
            used=0.
            for r,a,p in [(1.,.81,.09),(1.499,.62,.04),(2.,.39,-.06)]:
                w=t*r*h*(1+j*.0028)+.068*j*sin(t*23+2*r)+.137*(1.-exp(-t*98))+p
                x=sin(tau*(w+.061*sin(tau*w*3)*exp(-t*6)))+.37*sin(tau*w*2)+.32*sin(tau*w*3)
                x+=.2*sin(tau*5.015*w+.04)*exp(-t*6)
                used+=a*x
            used+=.39*noise(t)*exp(-t*69.)
            raw=filt(used,83,4110)
            dist=np.tanh((raw*3.2+.06)*(exp(-t*8)*.87+.68 if mute else 1.03))
            cab=filt(dist,101,4300,3)
            cab=cab+.43*band(cab,148,1)-.51*band(cab,520,1.1)+.29*band(cab,1430,1.45)
            if mute:cab=filt(cab,111,2250)
            stereo.append(cab)
        env=ramp(t,.002)*fall(t,d2)**1.45
        if mute:env=env*exp(-t*6.4)
        else:env=env*(.68+.32*exp(-t*4))
        return np.stack(stereo,axis=1)*env[:,None]
    if voice in ('pad','horn'):
        horn=voice=='horn'
        t=clock(d+(.24 if horn else .77))
        w=h*t+.064*sin(29*t)*ramp(t,.38)
        stereo=[]
        for j in [-1,1]:
            osc=np.zeros_like(t)
            for mul in [.991,.997,1.006,1.011]:
                v=w*(mul+j*.002)+rng.random()
                osc+=.28*saw(v)
            osc+=.33*sin(tau*w)+.16*sin(tau*w*.5)
            if horn:
                y=filt(osc,114,1710)+.3*band(osc,890,1.)
                env=ramp(t,.049)*fall(t,.23)**1.4*(.74+.49*exp(-t*5.3))
            else:
                y=filt(osc,146,2060)+.27*band(osc,410,1.61)
                env=ramp(t,.155)*fall(t,.75)**1.3
            stereo.append(y*env)
        return np.stack(stereo,axis=1)
    if voice in ('glass','mallet'):
        glass=voice=='glass'
        t=clock(d+(1.48 if glass else .37))
        w=tau*h*t
        y=sin(w+.39*sin(w*1.998)*exp(-3.5*t))
        y+=.47*sin(w*2.003)*exp(-2.18*t)+.13*sin(w*3.004)*exp(-t*14)
        y+=.27*sin(w*3.997+.16*sin(w*3))*exp(-t*7)+.18*sin(w*6.957)*exp(-t*25.)
        y+=.061*noise(t)*exp(-t*106)
        return filt(y,76,6810)*ramp(t,.003)*exp(-t*(1.65 if glass else 6.61))*fall(t,1.41 if glass else .355)**1.25
    if voice in ('hook','synth'):
        hard=voice=='hook'
        t=clock(d+.109)
        w=h*t+.092*sin(tau*5.74*t)*ramp(t,.215)**2-.068*(1.-exp(-t*79.))
        x=.43*sin(tau*w+.28*sin(tau*w)*exp(-t*6))
        x+=.24*sin(tau*w*2.003)+.11*sin(tau*w*2.998)*exp(-t*4)
        x+=.42*saw(.9954*w+.251)+.37*saw(1.0032*w+.13)+.24*saw(w*2.017+.102)
        x+=.218*saw(w*.498)
        x=blend(x,1.11 if hard else .81)
        low=filt(x,164,1890 if hard else 1090)
        high=filt(x,1073,5320)
        y=low+high*(.35+.53*exp(-t*8) if hard else .55*exp(-t*11))
        return y*ramp(t,.012 if hard else .005)*fall(t,.106)**2*(.75+.38*exp(-t*(5.1 if hard else 16)))
def add(dst,s,v,m,d,g,p=0):
    put(dst,s,note(v,m,d),g,p)

# Harmonic bass roots and wide voicings. A major / F# minor.
P={
'f':(30,[45,49,56,57,61,68]),
'd':(26,[45,50,54,57,61,66]),
'a':(33,[45,49,52,59,61,64]),
'e':(28,[44,47,52,56,59,64]),
'c':(25,[44,47,53,56,61,65]),
'b':(35,[47,50,54,57,62,66]),
'x':(30,[45,49,52,56,61,66])}
form="xfff"+"fdaec"+"."+"fdaefdae"+"defadebc"+"ffd" +"c"+"fedc"+"fdec"+"ffbc"+"def"+"f"
assert len(form)==46,len(form)
for b,z in enumerate(form):
    if z=='.':continue
    s=2*b;r,p=P[z];groot=r+12 if r not in [25,26,28] else r+12
    pad=.276 if b<4 else .182 if b<9 else .22 if b<18 else .242 if b<26 else .149 if b<38 else .245
    length=1.22 if b in (8,29,33,37,41) else (3.9 if b==45 else 1.82)
    for i,m in enumerate(p[:5]):
        add(bed,s+i*.009,'pad',m,length,pad*[.83,.66,.76,.95,.91][i])
    if b<4:
        add(bass,s,'bass',r,1.88,.35+b*.064)
        # gradually brighten the pulsing ostinato
        for j in R(8):
            n=[54,61,69,68,61,57,73,71][j]
            add(keys,s+j*.25,'synth',n,.16,.038+.006*(8*b+j),.32*(-1)**j)
        if b==0 or b==2:
            for i,m in enumerate([73,69,71,73,80]):
                add(keys,s+.48+[0,.75,1.,1.5,2.76][i],'glass',m,.67,.17-.03*i,(i-2)*.28)
    elif b<9:
        for j,l in [(0,2.65),(3,2.45),(6,3.56),(11,2.22),(14,1.58)]:
            if b==8 and j>=11:break
            add(chug,s+.125*j,'amp' if j in (0,6) else 'mute',groot,.125*l,.275 if j==0 else .219)
            add(bass,s+j*.125,'bass',r if j!=11 else r+12,.123*l,.569)
        for m in p[:5]:
            add(keys,s,'horn',m,.719,.303)
        add(lead,s+.01,'glass',p[3]+12,.438,.207)
        add(lead,s+.378,'glass',p[4]+12,.315,.151,.2)
    elif b<18 or 42<=b<45:
        # pumping distorted octave bass with a syncopated high response
        for j,l,shift in [(0,2,0),(2,1,12),(3,2,0),(5,1,0),(6,2,0),(8,2,0),(10,1,12),(11,2,0),(13,1,12),(14,2,0)]:
            add(bass,s+j*.125,'bass',r+shift,l*.119,.53 if shift==0 else .341)
        for j,l in [(0,4.4),(6,1.45),(8,2.2),(11,2.1),(14,1.3)]:
            add(chug,s+j*.125,'amp' if l>2 else 'mute',groot,l*.125,.222 if b<18 else .25)
        for i,m in enumerate(p[1:]):
            add(bed,s,'horn',m,1.34,.136)
    elif b<26:
        # airy broken chords in the trees
        for j,l,shift in [(0,3,0),(3,3,0),(6,4,0),(10,2,12),(12,2,0),(14,2,7)]:
            add(bass,s+j*.125,'bass',r+shift,.118*l,.521 if shift==0 else .335)
        for j in R(16):
            i=[1,3,2,4,1,3,4,5,0,2,3,4,2,5,3,4][j]
            add(keys,s+.125*j,'mallet',p[i]+(12 if j%4==0 else 0),.128,.108 if j%4 else .17,.56*sin(j*.93))
        for j in [2,6,10,14]:
            for m in p[1:4]:
                add(keys,s+j*.125,'synth',m+12,.125,.072,.39*(-1)**(m%2))
        if b in (18,22):add(chug,s,'amp',groot,1.22,.121)
    elif b<38:
        # palm-muted power chords and short orchestral accents
        stop=b in (29,33,37)
        j=(b-26)%4
        riff=([0,2,3,5,6,8,10,11,13,14] if j==0 else [0,2,3,5,6,7,8,9,10,12,13,15] if j==1 else [0,3,4,5,6,8,9,10,11,14] if j==2 else [0,3,6,8])
        for i,k in enumerate(riff):
            offset=0 if k<=8 or j==2 else [-2,0,3,0,0][(k-9)%5]
            long=k in [0,3,6,8,11,14] and (i==len(riff)-1 or riff[i+1]>k+1)
            d=.208 if long else .109
            if stop and k==8:d=.36
            add(bass,s+k*.125,'bass',r+offset,d,.566 if long else .491)
            add(chug,s+k*.125,'amp' if long else 'mute',groot+offset,d-.018,.318 if long else .263)
        for k in ([0,6,8] if stop else [0,6,11]):
            for m in p[1:5]:
                add(keys,s+k*.125,'horn',m,.176,.241)
        for k in R(10 if stop else 16):
            m=p[[1,2,4,1,3,4,2,3][k%8]]+12
            add(keys,s+k*.125,'synth',m,.073,.092 if k%4 else .122,.42*sin(k))
    elif b<42:
        for i in R(8):
            add(bass,s+i*.25,'bass',r+(12 if i in [3,6] else 0),.206,.378+.036*(b-38))
            add(keys,s+i*.25,'mallet',p[[1,3,4,2,1,2,5,4][i]]+12,.141,.162,.47*(-1)**i)
    else:
        add(bass,s,'bass',30,2.56,.624)
        add(chug,s,'amp',42,1.81,.304)
        for m in p[:5]:
            add(keys,s,'horn',m,1.52,.265)
        for n,m in enumerate([73,69,71,73,80,78]):
            add(lead,s+[0,.75,1.,1.5,2.25,2.5][n],'glass',m,1.13,[.2,.14,.14,.125,.131,.175][n],.35*sin(n*2))
print('chords',time.time()-st,flush=True)
# Hook: a four-note syncopation answered in the next bar.
A=[(0,73,3.76),(5,76,1.78),(7,73,1.78),(10,69,2.17),(13,71,2.57)]
B=[(0,73,3.73),(5,78,2.16),(8,76,1.84),(10,73,1.73),(12,69,3.51)]
C=[(0,73,5.37),(6,69,1.5),(8,71,1.5),(10,73,1.48),(12,76,3.45)]
D=[(0,71,4.7),(6,68,1.66),(8,66,1.75),(10,64,2.6),(14,68,1.5)]
E=[(0,78,4.77),(6,76,1.66),(8,73,4.1),(13,71,1.6)]
F=[(0,71,4.89),(6,68,1.65),(8,71,2.73),(11,73,1.6)]
def sing(b,phrase,g=.385,voice='hook',layer=.099,up=0):
    s=b*2
    for j,m,l in phrase:
        d=l*.125
        add(lead,s+j*.125,voice,m+up,d,g*(.89 if l<2 else 1))
        if layer>.001:
            add(lead,s+j*.125+.007,'hook',m-12+up,d,layer,-.11)
            add(keys,s+j*.125+.004,'glass',m+up,d*.55,.36*layer,.21)
for i,phrase in enumerate([A,B,C,D,A,B,E,F]):
    sing(10+i,phrase,.325 if i<4 else .355,layer=.109)
# Climbing forest motif, clean, bright bell layer and syncopated answer.
for i,phrase in enumerate([
    [(0,69,5.),(6,73,3.),(10,76,4.)],
    [(0,80,4.),(5,78,1.9),(8,76,5.)],
    [(0,73,3.8),(4,69,1.7),(6,73,2.4),(10,78,3.8)],
    [(0,76,5.),(6,73,4.),(12,71,3.)],
    [(0,69,4.),(6,73,3.),(10,76,4.)],
    [(0,80,4.),(5,78,1.9),(8,76,4.1),(13,73,2.3)],
    [(0,71,4.),(6,74,2.),(9,78,5.)],
    [(0,77,3.72),(4,80,1.9),(6,83,2.)]]):
    sing(18+i,phrase,.246,'glass',.054)
    sing(18+i,phrase,.155,'synth',0,-12)
# Battle refrain. Keep the first four bars clear for impacts.
for i,p in enumerate([
    [(0,61,2.13),(3,61,2.21),(6,64,1.8),(8,66,3.63)],
    [(0,61,2.15),(3,61,2.17),(6,64,1.8),(10,69,3.)],
    [(0,62,2.15),(3,62,2.17),(6,66,1.79),(8,69,4.1)],
    [(0,68,2.19),(3,65,2.16),(6,61,1.78),(8,65,2.19)]]):
    sing(26+i,p,.212,'synth',.058)
for i,p in enumerate([
 A,[(0,71,5.8),(6,68,2.6),(10,64,4.)],[(0,69,5.38),(6,71,2.7),(10,73,4.)],
 [(0,68,2.6),(3,71,2.5),(6,73,1.72),(8,77,2.78)],
 E,B,[(0,71,4.),(6,76,2.),(8,80,2.),(11,78,2.1),(14,76,1.77)],
 [(0,77,2.68),(3,80,2.44),(6,83,1.79),(8,85,2.67)]]):
    sing(30+i,p,.279,'hook',.116)
for i,p in enumerate([A,B,[(0,71,4.1),(6,74,2.75),(10,78,5.25)],[(0,77,5.),(6,80,1.9),(8,83,2.67)]]):
    sing(38+i,p,.242+i*.026,'synth',.077,0 if i>=2 else -12)
for i,p in enumerate([A,[(0,71,4.8),(6,76,1.7),(8,80,5.11),(14,76,1.64)],E,[(0,78,9.1)]]):
    sing(42+i,p,.377,'hook',.158)
# The three-note figure answers the start lights and returns over the line.
for cue,key,level in [(1.25,73,.187),(1.5,76,.152),(1.75,78,.207),(17.5,71,.163),(18.,73,.202),(18.5,76,.263),(19.,78,.34),(88.5,73,.182),(89.,76,.244),(89.5,78,.233),(90.,85,.271)]:
    add(keys,cue,'glass',key,.664,level,.26*sin(key*.37))
    add(lead,cue+.018,'mallet',key-12,.342,level*.819,-.14)
# A left/right response in the quieter forest measures.
for b in [18,19,21,22,23,24]:
    chord=P[form[b]][1]
    for beat,idx in ((3,2),(7,4),(14,3)):
        add(keys,b*2+.125*beat+.012,'mallet',chord[idx]+12,.16,.143,.418*(-1)**beat)
print('melody',time.time()-st,flush=True)
# late 38th-bar tunnel, damp high end and then open the filter
def darken(x,f,level):
    a=round(75.83*sr);z=round(83.89*sr)
    t=clock((z-a)/sr)
    envelope=(ramp(t,.36)*fall(t,3.12)*level)[:,None]
    x[a:z]+=envelope*(filt(x[a:z],0,f)-x[a:z])
    return x
def reverb(x,rt,pre,lp):
    t=clock(rt)
    y=np.empty_like(x)
    mono=(x[:,0]+x[:,1])*.5
    for j in R(2):
        ir=rng.normal(size=len(t))*exp(-t*6.91/rt)*ramp(t,.043)
        ir=ir/np.linalg.norm(ir)
        for a,g in [(.013,.29),(.032,.21),(.046,.17),(.081,.14)]:
            ir[round((a+rng.random()*.011)*sr)]+=g
        ir=filt(ir,283,lp).astype(np.float32)
        k=round((pre+j*.004)*sr)
        y[:k,j]=0
        y[k:,j]=sp.oaconvolve(mono,ir)[:samples-k]
    return y
def echoes(x):
    wet=np.zeros_like(x)
    for k in R(1,6):
        d=round(k*sr*.375)
        wet[d:,k%2]+=x[:samples-d,1-k%2]*.247*(.51**(k-1))
    return filt(wet,420,3480).astype('f')
def stat(label,x):print(label,'pk',np.round(np.max(np.abs(x)),2),'rms',np.round(np.sqrt(np.mean(x**2)),3),flush=True)
for name in ('kick','kit','met','bass','chug','bed','keys','lead'):stat(name,globals()[name])
side=duck[:,None]
darken(met,3600,.77)
chug+=.27*filt(chug,780,3550)
darken(kit,2100,.54)
darken(keys,870,.92)
darken(lead,910,.97)
darken(bed,580,.61)
# trimmed form, soft knee and width in sustained layers
wet=reverb(kit*.204+met*.27+chug*.113,.73,.014,7150)
wet+=reverb(lead*.233+bed*.173+keys*.245+chug*.081,2.75,.036,5210)
wet+=echoes(lead+.42*keys)
stat('ambience',wet)
music=bed*1.06+chug*1.045+keys*.934+wet*1.076
music=np.tanh(music*.927)*side**.7+lead*(.72+.21*side)
music+=bass*side*.972
stat('music',music)
mix=music+kit*.892+kick*.961+met*1.125
stat('mix',mix)
mix=filt(mix,28,18600,2)
mix+=.113*filt(mix,6200)-.123*filt(mix,0,88)-.054*filt(mix,385,1200)+.067*filt(mix,1300,4300)
# Glue compression via linked envelope follower
x=np.max(np.abs(mix),axis=1)
x=sp.maximum_filter1d(x,size=1100) if hasattr(sp,'maximum_filter1d') else __import__('scipy.ndimage',fromlist=['maximum_filter1d']).maximum_filter1d(x,size=1000)
e=sp.lfilter([1-exp(-1/2300)],[1,-exp(-1/2300)],x)
gain=(np.maximum(e,1.)**(-.38))
mix*=gain[:,None]
mix=np.tanh(mix*.862)*.834
mix[-round(sr*2.5):,:]*=fall(clock(2.5),2.5)[:,None]
mix[:960]*=ramp(clock(.02),.02)[:,None]
stat('master',mix)
print('sections',np.round(20*np.log10(np.sqrt(np.mean(mix.reshape(48,-1)**2,axis=1))),1))
write('tuned.wav',sr,(32767*mix).astype(np.int16))
print('complete',time.time()-st,flush=True)
