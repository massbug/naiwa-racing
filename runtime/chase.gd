extends Camera3D
const Wreck=preload("res://runtime/wreckage.gd")
## The path determines where to look. A damped head and the hand grips follow
## forces at different rates so a dip or a wheel strike doesn't move them twice.
var roll_amount:=0.
var lean:=0.
var boom:=0.
var height_lag:=0.
var landing:=0.
var compression:=0.
var rebound:=0.
var shake:=0.
var peek:=0.
var optics:=CameraAttributesPractical.new()
var mode:=0
var reverse:=false
var hq:=true
var seat
var subject:=-1
var air_pitch:=0.
var shoulder:=1.
var aspect:=1.78
var weight:=0.
var forward_bias:=0.
var vibration:=0.
var pitch_lag:=0.
var yaw_lag:=0.
var near_miss:=0.
var pull:=0.
var last_touched:=false
var previous:=-1
var flow_center:=Vector2(.5,.465)
var lateral_flow:=.0

func _ready():
 near=.049
 far=12000.
 attributes=optics
 seat=preload("res://vehicles/seat.gd").new()
 add_child(seat)
 seat.visible=false

func reset():
 lean=0.
 roll_amount=0.
 shake=0.
 boom=0.
 peek=0.
 rebound=0.
 compression=0.
 air_pitch=0.
 height_lag=0.
 reverse=false
 seat.visible=false
 shoulder=1.
 last_touched=false
 previous=-1
 weight=0.
 pull=0.
 landing=0.
 forward_bias=0.
 vibration=0.
 near_miss=0.
 flow_center=Vector2(.5,.465)
 lateral_flow=0.

func focus(distance:float,amount:float):
 aspect=get_viewport().get_visible_rect().size.aspect()
 var active=hq and amount>.001
 optics.dof_blur_far_enabled=active
 optics.dof_blur_near_enabled=active
 if not active:return
 optics.dof_blur_far_distance=distance+1.72
 optics.dof_blur_far_transition=distance*1.54
 optics.dof_blur_near_distance=maxf(.35,distance-1.85)
 optics.dof_blur_near_transition=distance*.54
 optics.dof_blur_amount=amount

func grid(track,count):
 var t=3.2-count
 var dist=25.1-1.1*t
 position=track.pose(dist,.22*sin(t*1.68),false,.89+.07*t)
 look_at(track.pose(0.,0.,false,1.23))
 focus(dist,.074)
 fov=rad_to_deg(2.*atan(.289/minf(aspect,2.48)))
 seat.visible=false

func showroom(track,s,t):
 seat.visible=false
 var at=track.pose(s,0.0,false,1.23)
 var yaw=track.rotation(s).y
 var eye=Vector3(-3.83+.91*sin(t*.219),.078+.132*sin(t*.39),-6.93+.39*cos(t*.219)).rotated(Vector3.UP,yaw)
 position=at+eye
 look_at(at+Vector3.UP*(.027+.047*sin(t*.38)))
 focus(eye.length(),.105)
 fov=clampf(52.5/aspect,29.,67.)
 rotate_object_local(Vector3.UP,atan(tan(deg_to_rad(fov*.5))*minf(aspect,2.56)*.325))

func finish(r,clock):
 seat.visible=false
 var c=r.me
 var q=r.track
 var drift=Wreck.offset(c,clock,q) if c.out else Vector2.ZERO
 var s=c.s+drift.y
 var u=c.u+drift.x
 var settle=smoothstep(2.48 if c.out else 1.32,3.17 if c.out else 1.96,clock)
 var ease=smoothstep(.05,1.74,clock)
 var reveal=1.-smoothstep(.08,.81,clock) if c.out else 0.
 var height=1.52+.28*(1.-ease)
 var reach=5.42+.63*(1.-ease)
 if c.out:
  height+=.71*reveal-.47*ease
  reach+=1.38*reveal-.38*ease
 # Follow the grade in the 40% descents. A horizontal boom would look
 # almost vertically down at the rider, or cut through a bank on a bend.
 var width=q.half_width(s+reach)-.43
 var eye_x=clampf(u-1.93+2.7*sin(clock*.62),-width,width)
 position=q.pose(s+reach,eye_x,c.alt,height)
 var subject_h=(.86+1.04*reveal+Wreck.lift(c.idx,clock)) if c.out else 1.24
 var target=q.pose(s,u,c.alt,subject_h)
 look_at(target)
 fov=36.-3.7*ease+4.*reveal
 focus(position.distance_to(target),.112)
 rotate_object_local(Vector3.UP,atan(tan(deg_to_rad(fov*.5))*minf(aspect,2.6)*.318*settle))

func bump(power):
 shake=maxf(shake,power)

func _springs(c,dt:float,s:float,travel:float,forest:bool):
 # Integrate in substeps for comparable landings at 30, 60 and 120 Hz.
 var touched:bool=c.land>0.
 if touched and not last_touched:
  var impulse:=clampf(c.impact/11.,.24,1.34)
  rebound-=4.35*impulse
  landing=impulse
 last_touched=touched
 var acc:float=clampf(c.drive.accel,-1.15,1.15)
 var bumps:=.61*sin(.886*s+.69*sin(s*.45))+.28*cos(1.56*s)+.11*sin(s*2.2)
 var contact:float=0. if c.air else 1.
 var measured:float=c.get("surface_feedback",.0)
 var road:=(bumps*(.012 if forest else .004)+measured*.78)*travel*contact
 var rest:float=road-.024*absf(acc)*travel
 var left:=minf(dt,.1)
 while left>.00001:
  var h:=minf(1./180.,left)
  rebound+=((rest-compression)*386.-rebound*19.2)*h
  compression+=rebound*h
  left-=h
 landing=maxf(0.,landing-2.2*dt)
 vibration=lerpf(vibration,road,1.-exp(-dt*58.))
 pull=lerpf(pull,acc*.86+.14*float(c.nitro),1.-exp(-dt*7.9))
 weight=lerpf(weight,c.drive.brake*.65+.35*maxf(.0,-pull),1.-exp(-dt*10.))

func _aim(target:Vector3,dt:float,snap:bool):
 var diff:Vector3=(target-global_position).normalized()
 var pitch:=asin(clampf(diff.y,-.994,.994))
 var yaw:=atan2(-diff.x,-diff.z)
 if snap or absf(angle_difference(yaw_lag,yaw))>.72:
  pitch_lag=pitch
  yaw_lag=yaw
 pitch_lag=lerpf(pitch_lag,pitch,1.-exp(-dt*21.))
 yaw_lag=lerp_angle(yaw_lag,yaw,1.-exp(-dt*32.))
 rotation=Vector3(pitch_lag,yaw_lag,0.)

func racing(r,count:float,dt:float,t:float):
 seat.visible=false
 if count>1.58 and not r.solo and not r.forest:
  grid(r.track,count)
  return
 var c=r.me
 var q=r.track
 var s:float=c.s
 var u:float=c.u
 var alt:bool=c.alt
 var look:bool=(mode==3 or reverse) and count<=0.
 var eye:bool=mode==2 and not reverse and count<=0.
 var low:bool=mode==1 and count<=0.
 var speed:=clampf(c.v/45.,0.,1.2)
 var travel:=clampf(c.v/43.,0.,1.)
 var life:=1.-exp(-dt*7.35)
 var bound:float=3.95 if alt else q.half_width(s)-.3
 var basis0:=Basis.from_euler(q.rotation(s,alt))
 var local_forward:Vector3=-basis0.z
 var across:Vector3=basis0.x
 var pt:Vector3=q.pose(s,u,alt)
 var camera_id:=9 if reverse else mode if count<=0. else 0
 var snap:=camera_id!=previous
 previous=camera_id
 var curve:float=0. if alt else clampf((q.curvature(s)*.46+q.curvature(s+7.)*.34+q.curvature(s+14.)*.20)*20.,-.42,.42)
 var turn:float=clampf(curve*2.32+c.steer*.29,-1.,1.)
 var driver:float=clampf(c.vu/9.,-1.,1.)
 _springs(c,dt,s,travel,r.forest)
 shake=maxf(0.,shake-3.25*dt)
 var knock:=shake*shake*(.052*sin(57.*t)+.068*cos(39.*t))
 boom=lerpf(boom,float(c.nitro or c.boost>0.),life)
 lean=lerpf(lean,driver,life)
 height_lag=lerpf(height_lag,c.height,1.-exp(-dt*11.5))
 forward_bias=lerpf(forward_bias,turn,1.-exp(-dt*6.8))
 var phi:=clampf(-.114*forward_bias-.061*c.steer-.086*c.slide,-.188,.188)
 roll_amount=lerpf(roll_amount,phi*(.17+.83*travel),1.-exp(-dt*6.3))
 var pressure:=0.
 var close_pass:=0.
 for other in r.cars:
  if not other.bot or other.out or other.finish or other.alt!=alt:continue
  var gap:float=other.s-s
  var sidegap:=absf(other.u-u)
  if gap>.35 and gap<8.:
   pressure=maxf(pressure,[.78,1.12,.81,.77,.63][other.idx]*(1.-smoothstep(2.2,7.7,gap))*(1.-smoothstep(.63,1.98,sidegap)))
  if absf(gap)<3.8 and sidegap<3.4:
   close_pass=maxf(close_pass,(1.-smoothstep(1.76,3.4,sidegap))*(1.-smoothstep(.0,3.8,absf(gap)))*smoothstep(2.,9.,absf(c.v-other.v)))
 var edge:=smoothstep(.53,1.,absf(u)/maxf(1.,bound-.45))
 near_miss=lerpf(near_miss,maxf(edge,close_pass)*travel,1.-exp(-dt*11.))
 lateral_flow=clampf(forward_bias*.006+.008*lean,-.014,.014)
 flow_center=Vector2(.5-.061*forward_bias-.068*lean,.456+.14*pitch_lag)
 if u>bound*.35:shoulder=-1.
 if u< -bound*.35:shoulder=1.
 if look:
  var x:=0. if reverse else clampf(3.12*shoulder,-bound-u,bound-u)
  var z:=6.36 if reverse else sqrt(5.68**2-x*x)
  var back_pt:Vector3=q.pose(s+z,clampf(u+x,-bound,bound),alt)
  position=back_pt+Vector3.UP*(1.64+c.height*.91+knock)
  look_at(pt+Vector3.UP*(1.21+c.height))
  rotate_object_local(Vector3.BACK,c.steer*.029)
  fov=47. if reverse else 39.+boom*1.7
  focus(6.1 if reverse else 5.42,.114)
  return
 focus(0.,0.)
 var reach:=clampf(7.8+speed*7.,7.,16.)
 if eye:
  peek=lerpf(peek,pressure,1.-exp(-dt*(10.5 if pressure>peek else 5.8)))
  var gas:float=c.drive.throttle
  var brake:float=c.drive.brake
  # Let the eye rise with the lip. Blend toward a predicted landing on the way down.
  var drop:=.0
  var flight:=smoothstep(.0,1.75,c.height)
  if c.air:
   var rel_v:float=c.vy-c.v*sin(q.pitch(s))
   var gravity:=11.65 if r.forest else 16.
   var remaining:float=(rel_v+sqrt(rel_v*rel_v+2.*gravity*c.height))/gravity
   drop=1.-smoothstep(.14,1.08,remaining)
   reach+=flight*minf(8.,remaining*c.v*.46)
  var lift:float=clampf(c.slope*.36-.052*drop*flight,-.115,.101)
  air_pitch=lerpf(air_pitch,lift,1.-exp(-dt*10.))
  var body:=clampf(roll_amount,-.175,.175)
  var rise:float=1.575+.53*c.get("contact_heave",.0)-.076*gas-.12*brake+peek+compression+knock+.43*vibration
  var offset:=clampf(.115*c.steer+.129*forward_bias+.04*lean,-.251,.251)
  position=pt+across*offset+Vector3.UP*(rise+c.height*.8+height_lag*.2)+local_forward*(.51-.101*pull+.069*brake-peek*.43-.07*boom)
  var head:float=1.39+c.height*(.74-.52*drop)+peek*.27-.24*brake
  var target:Vector3=q.pose(s+reach,u*.8+forward_bias*.58,alt,head)
  if alt and s+reach>2220.:target.x=pt.x
  _aim(target,dt,snap)
  rotate_object_local(Vector3.RIGHT,air_pitch+.018*pull-.028*weight+.24*compression+.29*knock)
  rotate_object_local(Vector3.BACK,body+knock*.17)
  fov=65.6+travel*8.65+boom*6.75-3.25*weight+1.12*near_miss
  if subject!=c.idx:
   seat.setup(c.idx)
   subject=c.idx
  c.drive.body={"arc":turn,"lean":body,"roll":body,"pitch":air_pitch+.012*pull+.36*vibration+.22*c.get("contact_pitch",.0),"compression":clampf(-compression*4.7,-.28,1.),"look":forward_bias*.42+driver*.12}
  seat.visible=true
  seat.update_car(c,t,dt)
  return
 var pre:=smoothstep(0.,2.25,count)
 var x:=clampf(shoulder*2.1,-bound-u,bound-u) if low else 0.
 var side:float=x-lean*.63-forward_bias*.41+.71*c.slide-u*pre
 if r.forest:side=clampf(side,-bound-u,bound-u)
 var back:float=(4.96 if low else 7.18)+pre*5.3+boom*.44+.16*pull
 var high:float=(1.27 if low else 2.89)+pre*1.62
 var bias:float=height_lag*(.87 if low else .715)+compression*.58+vibration*.45+knock
 # Use the actual trailing point on hairpins, where a straight boom exits the road.
 var path:Vector3=q.pose(s-back,u+side,alt)
 var anchor:Vector3=pt-local_forward*back+across*side
 if (r.forest or not alt) and count<=0.:anchor=anchor.lerp(path,.55 if r.forest else .25)
 position=anchor+Vector3.UP*(high+bias)
 var distance_ahead:=7.5+travel*3.25
 var target:Vector3=q.pose(s+distance_ahead,u*(.78-.73*pre)+x*.52+.31*forward_bias,alt,1.03+height_lag*.39+c.slope*.71)
 if alt and s+distance_ahead>2220.:target.x=pt.x
 _aim(target,dt,snap)
 rotate_object_local(Vector3.BACK,roll_amount*.41)
 fov=(60. if low else 49.)+speed*7.23+boom*7.26+shake*1.14+near_miss*.74
