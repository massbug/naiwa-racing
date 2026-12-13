"""Bake cliff cuts, erosion bowls, snowmelt and the ravines below the bridges.
Colours carry occlusion, moisture and moss probability on rock. Water UVs are
lateral distance and time of flight so the flow accelerates down each fall.
"""
from mesh_workshop import *
from survey import Course,Banks
ROCK,CASCADE,FLOW,MIST,SPRAY=range(5)
def cutting(course,bank,sector,s0,span,crest,approach,drop,spread,woods=False):
 rng=np.random.default_rng(round(s0)+732)
 x=np.linspace(-span,span,int(span*5)+1)
 y=np.linspace(0,1,int(crest*2.6)+9)
 ds,v=np.meshgrid(x,y)
 base=course.attr(s0,2)
 src=course.attr(s0+ds,2)
 # Vary the upper silhouette and layer spacing, shearing the rock along
 # its bedding. The crest folds back to meet the original hillside.
 extent=step(span,span*.54,np.abs(ds)+2.5*lattice(ds*.23,1.))
 cap=step(.73,1.,v)
 joint=np.abs(lattice(ds*.35+.56*v,v*5.2,36))
 ledge=np.abs(lattice(ds*.125,12*v+ds*.045,240))
 ridge=fbm(ds*.114+v*.89,v*3.2,5)
 scar=fbm(ds*.751+.72*v,v*20,3)
 height=crest*(.91+.177*fbm(.12*ds,17,4))+.72*lattice(.35*ds,23.)
 ribbon=step(spread*2.85,spread*.7,np.abs(ds)+.24*ridge)
 height=height*(1-ribbon*.16)+crest*.15*ribbon
 height=np.maximum(height,crest*(.79+.13*ribbon))
 # The water overtops a dark ledge rather than an exposed knife edge.
 remote=1.-extent
 smooth=step(.12,.32,v)*step(1.,.74,v)
 toe=approach-1.16+drop*.02
 if woods:toe=11.3
 h=-2.25+v*(height+3.75)*1.28
 h+=.71*ridge+.32*scar+.095*joint+.38*ledge
 h+=v*.83*np.sin(.61*ds+v*4.3)
 h-=cap*(height*1.65+4.3)
 h-=remote*(height+7)
 if woods:h-=5.4
 offset=toe+v*(drop*.118)+.28*v*v*crest+cap*8.3
 offset+=1.31*ridge+.73*joint+.41*scar-.59*ledge
 offset+=np.round((.48*ridge+v+ds*.018)*4.1)*.162
 offset+=.29*np.sin(51*v+.72*ds)+.13*np.sin(153*v+.44*ds)
 offset+=ribbon*(.64+.53*step(.54,.29,v))
 offset+=remote*4.7
 offset=np.maximum(offset,8.73+.53*ledge if not woods else 8.85)
 along=s0+ds+v*v*1.72+.38*ridge+.11*scar
 bed_base=course.attr(along,2)
 h+=base-bed_base
 h+=.76*(bed_base-base)*(1-ribbon)
 p=course.pose(along,offset,h)
 seep=step(spread*1.74,spread*.28,np.abs(ds+1.7*v+ridge))*step(1.,.78,v)
 inner=step(1.,.48,joint)*step(1.,.49,ledge)
 brightness=sat(.75+.215*ridge+.24*scar-.17*joint-.18*ledge-.14*seep)
 moss=sat(.31+.33*ridge+.32*inner+.23*seep+.24*cap+(.2 if woods else 0.))
 sector[ROCK].add(p,uv(ds,h),rgba(brightness,sat(.69*seep+.18*inner),moss,.95))
 # Bedded ribs follow the eroded vertical face. Their long axis extends
 # inside the rock. The exposed ends catch narrow wedges of sunlight.
 for j in range(26 if woods else 85):
  iy=rng.integers(5,round(v.shape[0]*.72))
  ix=rng.integers(round(v.shape[1]*.155),round(v.shape[1]*.845))
  pt=p[iy,ix].copy()
  if h[iy,ix]<1.52 or abs(ds[iy,ix])<spread*(1.13+v[iy,ix]) or extent[iy,ix]<.52:continue
  half_s=rng.uniform(.71,4.75)
  half_y=rng.uniform(.31,1.24)
  lateral=offset[iy,ix]
  if lateral<10.6: continue
  half_u=min(lateral-9.6,rng.uniform(1.06,2.32))
  # More than half the stone is anchored behind the mapped cut.
  pt+=course.pose(along[iy,ix],half_u*.78)-course.pose(along[iy,ix])
  crag(sector[ROCK],pt,[half_u,half_y,half_s],course.attr(along[iy,ix],5)+rng.uniform(-.196,.196),-.23+rng.uniform(-.034,.135),j+int(s0),rng.uniform(.02,.35),rng.uniform(.06,.52),j%3==0)
 for j in range(int(span*3.1)):
  q=float(rng.uniform(-.91,.91)*span)
  s=s0+q
  u=float(rng.uniform(8.42,14.1) if not woods else rng.uniform(7.6,14.1))
  r=max(.11,rng.random()**2*1.41)
  if not woods:r=min(r,(u-7.91)/1.47)
  if abs(q)<spread*1.22:r*=.31
  pt=bank.at(s,u)
  pt[1]-=r*.28
  boulder(sector[ROCK],pt,[r*1.06,r*(.62+.67*rng.random()),r*(1.+.26*rng.random())],rng.random()*3.14+rng.random(),round(s0*10)+j,.77+.15*rng.random(),.45 if abs(q)<spread*1.5 else .032,rng.uniform(.27,.88),r>1.14)
 # Embedded waterfall head. Samples are ballistic over the main drop and
 # spread onto a broken splash tray in the final tenth.
 start=crest*.875-(5.25 if woods else 0.)
 end=1.06 if not woods else -2.65
 delta=start-end
 lip=toe+drop*.118*.58+.28*.47*crest+2.05
 near=(9.17 if not woods else 8.9)
 target=near
 if woods:lip+=2.38
 def flowline(v):
  # The water meets a second ledge, splays outward, then drops in thin streams.
  return lip+(target-lip)*(1.-np.power(1.-v,1.64))+.53*step(.15,.51,v)-.53*step(.53,.76,v)
 # For each ribbon the falling water travels out from the cliff.
 for j in range(18 if not woods else 10):
  n=int(crest*3.68)
  vv=np.linspace(0,1,n)
  per=0. if j==0 else (rng.uniform(-1.16,1.16) if j>2 else (-.74 if j==1 else .71))
  wide=spread*(.79 if j==0 else rng.uniform(.021,.227))
  if j in [1,2]:wide=spread*.212
  q,f=np.meshgrid(np.linspace(-1.,1.,12 if j==0 else 5),vv)
  width=wide*(.66+.21*f+.36*f*f+.123*np.sin(f*19.+j))
  duration=np.sqrt(2*delta/9.81+.16)-.24
  elapsed=f*duration
  height=start-delta*(.18*f+.82*f*f)
  slide=(f*.48+.52*f*f)
  travel=flowline(f)
  along=s0+per*spread+q*width+.26*slide+.38*np.sin(f*8+j)*f
  warp=fbm(q*.35-j*7.3,3.1*f,3)
  along+=warp*(.17+.49*f)+per*(.17+.74*step(.51,.76,f))
  height+=.076*warp-.21*per*per
  travel+=warp*.29+q*.14+.36*np.sin(j*1.71)+.36*step(.33,.55,f)*np.sin(j-.71*f)
  travel+=(1.-step(0.,.14,f))*(2.4+1.*per)
  travel-=.22*(j in [1,2,4])+.27*f*f+.31*np.sin(j*1.93)
  p=course.pose(along,travel,base+height-course.attr(along,2))
  edge=sat((1-abs(q))*2.21)
  edge*=step(-.008,.081,f)*step(1.01,.93,f)
  opacity=.64 if j==0 else rng.uniform(.29,.83)
  sector[CASCADE].add(p,uv(q*wide+per*spread,elapsed+.348*per),rgba(edge,opacity,f,j/18.),flip=True)
 # Wide flat stones, the small catching ledge directly below the fall.
 if not woods:
  # A continuous damp slope, embedded at all four edges. All splash
  # stones have a lower point below this contact surface or below the bank.
  q,f=np.meshgrid(np.linspace(-1,1,43),np.linspace(0,1,23))
  lat=7.39+f*3.97
  along=s0+q*(spread*2.42+.42*np.sin(4.*f))
  edge=step(1.,.52,abs(q))
  stem=step(.0,.386,f)*step(1.,.784,f)*edge
  foot=base-course.attr(along,2)
  rock_uplift=(end+foot)*(1.-.29*step(8.5,7.8,lat))
  height=-.56*(1.-stem)+(rock_uplift-.2+.14*fbm(q*10,f*5))*stem
  sector[ROCK].add(course.pose(along,lat,height),uv(q,f),rgba(.46+.27*stem,.83,.22,.69))
  for j in range(62):
   q=rng.uniform(-1,1)*spread*1.94
   along=s0+q
   lateral=rng.uniform(8.02,10.21)
   ry=rng.uniform(.12,.53)
   floor=bank.at(along,lateral)[1]
   desired=base+end-.37+.345*step(.2,1.2,abs(q)/spread)
   x=course.pose(along,lateral,min(desired,floor+ry*.69)-course.attr(along,2))
   r=min(lateral-7.67,rng.uniform(.3,.84))
   crag(sector[ROCK],x,[r,ry,ry*rng.uniform(1.18,2.13)],course.attr(s0,5)+rng.uniform(-.42,.46),rng.uniform(-.19,.14),j+810,.78,rng.uniform(.21,.56),j%7==0)
  # Outflow winds through the rocks and drains into the roadside channel.
  r,f=np.meshgrid(np.linspace(-1,1,13),np.linspace(0,1,32))
  along=s0+r*spread*(1.17-.89*f)+f*f*1.36
  lateral=9.81-2.38*f+r*.067
  grade=base+end-.02-.088*f-.43*f**2
  height=np.maximum(course.attr(along,2)-.012,grade-.84*step(.36,1.,f)-.55*step(.71,1.,f))
  ripple=.022*np.sin(55*f+4*r)*np.sin(r*7.-17*f)
  p=course.pose(along,lateral,height-course.attr(along,2)+ripple)
  sector[FLOW].add(p,uv(r*spread,f*2),rgba(sat(3.-3.*abs(r))*step(1.,.67,f),1.-.36*f,.69,.73),flip=True)
 # Localized spray billboards. Encoded turn, diameter, opacity, travel.
 add_mist(sector,course,s0,near,end,spread*1.39,36 if woods else 86,rng)
 add_mist(sector,course,s0,flowline(.60),start-delta*.43,spread*.85,14 if woods else 34,rng)
 # Thousands of fine transparent droplets share one draw and flow ballistically.
 for i in range(680 if woods else 1540):
  f=rng.choice([0.,.54,1.],p=[.19,.29,.52])
  ds=rng.uniform(-1.38,1.38)*spread
  u=flowline(f)+rng.uniform(-.65,.24)
  if f==.0:u-=1.6
  ht=start-delta*(.18*f+.82*f*f)
  alt=ht+course.attr(s0,2)-course.attr(s0+ds,2)
  if f<1:
   vel=np.array([rng.normal(-2.84 if f<.1 else -1.44,.29),rng.uniform(-3.,-.8),rng.normal(.11,.65)])
   duration=(np.sqrt(vel[1]**2+19.62*(ht-end))+vel[1])/9.81
  else:
   vel=np.array([rng.uniform(-2.7,1.1),rng.uniform(.71,5.08),rng.normal(0.,1.41)])
   duration=vel[1]*2./9.81
  pt=course.pose(s0+ds,u,alt)
  yaw=course.attr(s0,5)
  vx=vel[0]*np.cos(yaw)+vel[2]*np.sin(yaw)
  vz=-vel[0]*np.sin(yaw)+vel[2]*np.cos(yaw)
  tint=(rng.random(),duration/3.2,np.linalg.norm(vel)/8.,rng.uniform(.12,.61))
  sector[SPRAY].add(np.tile(pt,(2,2,1)),uv(*np.meshgrid([-1.,1.],[-1.,1.])),tint,unit(np.array([vx,vel[1],vz])))
def add_mist(batch,course,s0,u,y,w,count,rng):
 for i in range(count):
  ds=rng.normal(0,w*.59)
  p=course.pose(s0+ds,u+rng.uniform(-.69,.37),y+rng.uniform(-.25,.49)+course.attr(s0,2)-course.attr(s0+ds,2))
  d=rng.uniform(.35,2.94)
  tint=(rng.random(),d/3.,rng.uniform(.26,.95),rng.random())
  batch[MIST].add(np.tile(p,(2,2,1)),uv(*np.meshgrid([-1.,1.],[-1.,1.])),tint,(0.,1.,0.))
def stream(bank,sector,t,centre):
 rng=np.random.default_rng(centre*3)
 # The bridge decks are part of the original road. Sweep a meltwater reach
 # beneath the deck and dress both shorelines with wet gravel and moss.
 r,f=np.meshgrid(np.linspace(-1,1,25),np.linspace(0,1,147))
 x=17.9-39.2*f
 axis=centre+np.sin(11*f)*1.16+.74*np.cos(17*f)
 ch=step(.0,.3,f)*step(.99,.79,f)
 along=axis+r*(2.19+.66*np.sin(21*f+1.2)+.94*ch)+r*fbm(f*6,r*5)*.45
 h0={320:-3.19,1052:-3.09,1825:-4.88}[centre]
 grade=h0+.105*x+.59*step(7.,14.,x)-.4*step(-7.,-11.,x)
 h=grade+.065*fbm(along*2.,x*2.)+.038*np.cos(x*4+3*r)*ch
 height=t.attr(centre,2)+h
 p=t.pose(along,x,height-t.attr(along,2))
 depth=sat(.69+fbm(x*.29,along*.4)*.58-.35*r*r)
 floor=p.copy()
 floor[:,:,1]-=.25+.47*depth+.32*abs(r)
 sector[ROCK].add(floor,uv(r*2.7,39.2*f),rgba(.53,.9,.28,.67),flip=True)
 sector[FLOW].add(p,uv(r*2.7,39.2*f),rgba(step(1,.64,abs(r))*step(.01,.10,f)*step(1.,.90,f),depth,.38,.36),flip=True)
 def at(f,r):
  i=int(f*146);j=int(12+12*r)
  return p[i,j]
 for j in range(185):
  f=rng.uniform(.136,.923)
  r=rng.choice([-1.,1.])*rng.uniform(.57,1.) if j%4 else rng.uniform(-.67,.66)
  mid=at(f,r).copy()
  R=rng.uniform(.14,.69)*(1.61 if j%12==1 else 1.)
  mid[1]-=R*rng.uniform(.13,.79)
  boulder(sector[ROCK],mid,[R*.83,R,R*1.24],rng.uniform(-3.,3.),j*7+centre,rng.uniform(.48,.87),rng.uniform(.6,1.),rng.uniform(.22,.72))
def main():
 for name in ['alps','pine']:
  t=Course(name)
  bank=Banks(t)
  if name=='alps':
   for s,width,head,horiz,fall in [(362,34,24,11.,22),(1441,33,36,11.8,34)]:
    batch=Sector()
    cutting(t,bank,batch,s,width,head,horiz,fall,1.87 if s==362 else 2.71)
    batch.write('ice'+str(s))
  else:
   for centre in [320,1052,1825]:
    batch=Sector()
    stream(bank,batch,t,centre)
    if centre==1052:cutting(t,bank,batch,centre,11,14,12.,12,1.43,True)
    batch.write('brook'+str(centre))
if __name__=='__main__':main()
