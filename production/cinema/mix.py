"""48 kHz stereo picture mix for the 96-second master.
Carries the original gameplay buses over to the edit. The staged inserts use
the same independent wheel, foliage and water recordings generated for the game.
"""
import json,subprocess as sp
from functools import lru_cache
from pathlib import Path
import numpy as np
from scipy.io import wavfile
from scipy import signal,ndimage
from edit import ROOT,N,PLAY,PLATE,SHOW,FPS
SR=48000
S=SR//FPS
DURATION=S*N
RNG=np.random.default_rng(1213)
def stats(x):
 return [round(float(20*np.log10(max(.000001,a))),3) for a in (np.sqrt(np.mean(x*x)),np.max(np.abs(x)))]
def read(path):
 hz,v=wavfile.read(path)
 assert v.dtype==np.int16
 v=v.astype('f')/32768.
 if hz!=SR:
  k=int(np.gcd(hz,SR))
  v=signal.resample_poly(v,SR//k,hz//k,axis=0).astype('f')
 if v.ndim==1:v=np.repeat(v[:,None],2,axis=1)
 return v
def bank(key):
 return read(ROOT/'ui/sounds'/(key+'.wav'))
def ramp(n):
 return (.5-.5*np.cos(np.linspace(0,np.pi,n,dtype='f')))[:,None]
def fade(v,i,o):
 v=v.copy()
 a=min(len(v),round(i*SR))
 b=min(len(v),round(o*SR))
 if a:v[:a]*=ramp(a)
 if b:v[-b:]*=ramp(b)[::-1]
 return v
def filter_sound(x,lo,hi):
 return signal.sosfilt(signal.butter(2,[lo,hi],btype='band',output='sos',fs=SR),x,axis=0).astype('f')
def hit(length,base):
 t=np.arange(round(length*SR),dtype='f')/SR
 fundamental=base*t+3.7*(1.-np.exp(-t*31.))
 x=(np.sin(fundamental*6.283)+.34*np.sin(fundamental*12.566))*np.exp(-t*7.)
 return np.stack((x,x),axis=1)
def ao(root,tag):
 v=sp.check_output(['ffmpeg','-loglevel','error','-nostdin','-i',str(root/tag/'g.avi'),'-map','0:a:0','-ar','48000','-ac','2','-f','f32le','-'])
 return np.frombuffer(v,dtype='f').reshape(-1,2)
def mix(root,cuts,out):
 bus=np.zeros((DURATION,2),'f')
 levels=[]
 # Extract once per long camera reel, indexing by exact 800-sample frames.
 for tag in sorted({c['src'] for c in cuts if c['kind']!=PLATE}):
  raw=ao(root,tag)
  for item in cuts:
   if item['src']!=tag:continue
   a,b=item['begin']*S,item['end']*S
   i=item['first']*S
   chunk=raw[i:i+b-a]
   assert len(chunk)==b-a and np.max(np.abs(chunk))>.001,tag
   gain=np.clip((.077 if item['kind']==SHOW else .071)/(1.e-5+np.sqrt(np.mean(chunk*chunk))),.48,2.0)
   bus[a:b]+=fade(chunk,.023,.046)*gain
   levels.append([tag,item['begin'],stats(chunk),float(gain)])
  del raw
 sweet=np.zeros_like(bus)
 def put(key,at,level,pan=0.,duration=None,pitch=1.,fadein=.006,fadeout=.038,offset=0.):
  x=bank(key) if isinstance(key,str) else key
  if pitch!=1.:
   speed=round(100*pitch)
   x=signal.resample_poly(x,100,speed,axis=0).astype('f')
  if offset:x=x[round(offset*SR):]
  i=round(at*SR)
  n=min(len(x),DURATION-i)
  if duration:n=min(n,round(duration*SR))
  p=fade(x[:n],fadein,fadeout)
  p*=np.sqrt(np.array([1.-pan,1.+pan],'f'))
  sweet[i:i+n]+=level*p
 def air(at,vol,seconds=1.12,right=True):
  n=round(SR*seconds)
  t=np.linspace(-1.,1.,n,dtype='f')
  w=filter_sound(RNG.normal(size=(n,2)).astype('f'),290,3500)
  w+=(filter_sound(w,380,1320)*1.34)
  w/=np.abs(w).max()
  side=t*.867*(1. if right else -1.)
  w*=np.sqrt(np.stack((1.-side,1.+side),axis=1))
  w*=(np.exp(-np.abs(t*2.8)**1.62))[:,None]
  put(w,at-seconds*.5,vol,fadein=.09,fadeout=.108)
 # Start almost still. Slowly introduce the different mechanical timbres.
 put('alpine',.0,.265,duration=7.88,fadein=.35,fadeout=1.8)
 put('wind',.16,.197,duration=3.37,fadein=1.8,fadeout=.62,pitch=.77)
 put('chair',2.87,.26,.16,1.26,.8,.14,.18)
 put('brush',3.03,.16,-.13,pitch=1.28)
 put('skiff',3.875,.29,-.25,2.29,.77,.16,.49)
 put('leaves',5.01,.33,.15,pitch=.65)
 put('wind',4.87,.21,-.23,1.44,1.32,.23,.36)
 put('select',6.759,.23,.02,pitch=1.62)
 put('start',7.64,.224)
 for i,key in enumerate(['latex','chair','skiff','tin','cart']):
  cue=8.+2.*i
  put(key,cue-.118,.32,.23,2.37,.972+.047*i,.18,.257,.24)
  put('tarmac' if i!=1 else 'gravel',cue-.048,.153,-.031,2.194,1.03+.084*i,.186,.324)
  air(cue,.268 if i==0 else .169,.65+.061*i,i%2==0)
  put(hit(.74,52+i*1.3),cue,.104)
 put('wind',12.39,.123,duration=6.98,fadein=2.2,fadeout=.67)
 for i in range(3):put('count',18.+i*.5,.266,pitch=.92+.044*i)
 put('surge',18.23,.247,-.16,2.82,1.,.6,.37)
 air(20.,.27,2.)
 put('pressure',22.7,.263,.13,2.58,.768,.48,.26)
 put('pass',23.31,.275,-.34,pitch=.86)
 put('falls',24.46,.293,.38,4.53,.92,.58,.38)
 put('tin',26.32,.213,-.49,2.36,1.27,.19,.23)
 put('skiff',26.51,.164,.28,2.31,1.29,.18,.27)
 put('boost',28.482,.30,.02)
 put('wind',28.31,.143,duration=6.69,fadein=.74,fadeout=.8)
 put('scrub',33.91,.199,.16,2.07,1.21,.343,.38)
 put('cart',33.82,.30,-.31,2.28,1.32,.23,.32)
 put('pass',34.88,.307,-.46,pitch=.674)
 air(35.32,.318,1.22,False)
 # The forest has its own continuously running bed through the camera cuts.
 put('grove',35.63,.279,duration=17.99,pitch=.964,fadein=.65,fadeout=2.)
 put('rill',38.04,.348,-.223,5.61,.916,1.09,.89)
 put('tin',40.76,.212,.27,2.56,1.16,.267,.51)
 put('land_dirt',41.05,.185,-.27)
 put('leaves',43.17,.213,.5)
 put('pass',48.81,.195,.4,pitch=.83)
 put('gravel',48.89,.174,-.11,3.435,1.02,.19,.58)
 put('tin',48.823,.236,.21,1.93,1.36,.212,.23)
 put('cart',50.336,.286,-.11,1.91,1.23,.116,.25)
 put('spray',50.629,.222,-.27,1.513,1.35,.188,.532)
 put('leaves',52.857,.23,-.64)
 air(55.5,.228,.773)
 # Synchronized with the V-key timeline (actual event sample from lap.json).
 reel=json.loads((root/'full-reel/lap.json').read_text())
 def when(actor,kind,action):
  frame=next(e[0] for e in reel['events'] if e[1]==kind and e[2]==actor and e[-1]==action)
  cut=next(c for c in cuts if c['kind']==SHOW and 0<=frame-c['offset']<c['end']-c['begin'])
  return (cut['begin']+frame-cut['offset'])/FPS
 bang=when(1,'out','backfire')
 throw=when(0,'out','rope')
 put(hit(.88,47),bang,.278)
 put('retire_skiff',bang+.053,.134,-.194,pitch=.78)
 put('alpine',bang+.54,.212,duration=4.,fadein=.5,fadeout=1.)
 put('select',bang+2.19,.163,.07,pitch=.716)
 put('latex',64.183,.248,.3,1.66,1.32,.112,.28)
 put('scrub',64.158,.224,-.2,1.54,1.18,.32,.17)
 air(65.75,.26,.82)
 put('splash',when(3,'out','soda'),.285,-.18,pitch=.85)
 put(hit(.78,60),throw,.143)
 put('retire_tin',throw,.187,.18,pitch=1.08)
 put('land_dirt',throw+.64,.198,-.16,pitch=1.26)
 # Gated tunnel reverb on the staged pickup. Original in-game reverb stays in PLAY.
 put('pressure',75.44,.212,.0,5.64,.877,.71,.69)
 air(76.02,.27,1.6)
 put('chair',79.215,.324,.15,2.027,1.26,.244,.29)
 put('pass',79.77,.335,.43,pitch=.53)
 put('wind',79.34,.25,duration=2.31,pitch=.69,fadein=.42,fadeout=.51)
 for j,v in enumerate([.26,.16,.117]):
  a=int(79.45*SR)
  b=int(81.05*SR)
  k=int((.061+.047*j)*SR)
  sweet[a+k:b+k]+=v*filter_sound(sweet[a:b,::-1],250,5300)
 air(83.942,.27,1.852)
 put('tarmac',87.31,.264,.0,2.778,1.41,.21,.31)
 put('surge',87.22,.191,.1,2.492,1.28,.45,.457)
 put('line',89.201,.352,.02,pitch=.96)
 air(90.,.25,1.3)
 put('alpine',89.66,.183,duration=6.31,fadein=.636,fadeout=2.)
 put(hit(.94,50),90.296,.184)
 put('select',92.126,.244,-.05,pitch=.73)
 score=read(root/'score'/'tuned.wav')
 assert score.shape==bus.shape
 # Keep the sight gags intelligible. The suspension of the lead and the
 # little UI chime leave room for the sound of wood falling back to earth.
 envelope=np.array([(0.,.81),(5.75,.78),(6.6,.62),(7.68,.46),(8.,.83),
 (19.55,.82),(20.,.64),(23.,.76),(31.83,.75),(35.79,.717),(36.13,.61),(42.,.795),
 (42.98,.69),(55.6,.74),(57.8,.7),(bang-.188,.72),(bang-.015,.225),(bang+1.62,.175),(bang+2.466,.25),
 (64.31,.847),(65.63,.7),(throw-.1,.716),(throw+.021,.51),(throw+.89,.49),(75.62,.728),(83.89,.74),
 (84.09,.865),(88.79,.816),(89.66,.67),(90.24,.83),(96.,.774)])
 for i in range(96):
  a=i*SR
  score[a:a+SR]*=np.interp(i+np.arange(SR)/SR,envelope[:,0],envelope[:,1]).astype('f')[:,None]
 print('RMS/peak (dBFS)',stats(score),stats(sweet),stats(bus),flush=True)
 x=.972*score+.938*bus+.86*sweet
 del score,sweet,bus
 x=filter_sound(x,25,19170)
 top=np.amax(np.abs(x),axis=1)
 look=ndimage.maximum_filter1d(top,size=1472)
 follow=signal.lfilter([1.-np.exp(-1./688)],[1.,-np.exp(-1./688)],look)
 x*=(np.maximum(1.,follow/.671)**(-.48)).astype('f')[:,None]
 x=np.tanh(x*1.109)*.913
 x[:1024]*=ramp(1024)
 x[-7200:]*=ramp(7200)[::-1]
 print('Master RMS / peak (dBFS)',stats(x),'boom',bang,'tin',throw)
 wavfile.write(out,SR,np.rint(np.clip(x,-.953,.953)*32767).astype(np.int16))
 info={'stems':levels,'hits':[bang,throw],'rms_peak':stats(x),'bars':[stats(t)[0] for t in np.split(x,48)]}
 out.with_suffix('.json').write_text(json.dumps(info,indent=2))
if __name__=='__main__':
 import sys
 from edit import timeline
 folder=Path(sys.argv[1])
 mix(folder,timeline(folder),folder/'score'/'master.wav')
