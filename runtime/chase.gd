extends Camera3D
const Wreck=preload("res://runtime/wreckage.gd")
## The path determines where to look. A damped head and the hand grips follow
## forces at different rates so a dip or a wheel strike doesn't move them twice.
var flow_speed:=0.
var roll_amount:=0.
var lean:=0.
var boom:=0.
var surge:=0.
var boost_latch:=0.
var height_lag:=0.
var landing:=0.
var compression:=0.
var rebound:=0.
var shake:=0.
var peek:=0.
var optics:=CameraAttributesPractical.new()
var mode:=0
var motion:=1.
var reverse:=false
var glance:=Vector2.ZERO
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
 clear_glance()
 flow_speed=0.
 lean=0.
 roll_amount=0.
 shake=0.
 boom=0.
 surge=0.
 boost_latch=0.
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

func showroom(track,s,t,tall:=0.):
 seat.visible=false
 var at=track.pose(s,0.0,false,1.23+.115*tall)
 var yaw=track.rotation(s).y
 var eye=Vector3(-3.83+.91*sin(t*.219),.078+.132*sin(t*.39),-6.93+.39*cos(t*.219)).rotated(Vector3.UP,yaw)
 position=at+eye
 look_at(at+Vector3.UP*(.074+.041*sin(t*.38)))
 focus(eye.length(),.105)
 fov=clampf(54.5/aspect,29.5,67.)+1.1*tall
 rotate_object_local(Vector3.UP,atan(tan(deg_to_rad(fov*.5))*minf(aspect,2.56)*.325))

func finish(r,clock,tall:=0.):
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
 var reach=5.68+.63*(1.-ease)+.56*tall
 if c.out:
  height+=.71*reveal-.47*ease
  reach+=1.38*reveal-.38*ease
 # Follow the grade in the 40% descents. A horizontal boom would look
 # almost vertically down at the rider, or cut through a bank on a bend.
 var width=q.half_width(s+reach)-.43
 var eye_x=clampf(u-1.93+2.7*sin(clock*.62),-width,width)
 position=q.pose(s+reach,eye_x,c.alt,height)
 var subject_h=(.86+1.04*reveal+Wreck.lift(c.idx,clock)) if c.out else 1.34+.21*tall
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
 flow_speed=lerpf(flow_speed,clampf(c.v/45.,0.,1.2),1.-exp(-dt*5.4))
 var speed:=flow_speed
 var travel:=clampf(c.v/43.,0.,1.)
 var life:=1.-exp(-dt*7.35)
 var bound:float=3.95 if alt else (r.Terrain.extent(s) if not r.forest and u<0 else q.half_width(s))-.3
 var basis0:=Basis.from_euler(q.rotation(s,alt))
 var local_forward:Vector3=-basis0.z
 var across:Vector3=basis0.x
 var pt:Vector3=q.pose(s,u,alt)
 var camera_id:=9 if reverse else mode if count<=0. else 0
 var snap:=camera_id!=previous
 previous=camera_id
 var curve:float=0. if alt else clampf((q.curvature(s)*.46+q.curvature(s+7.)*.34+q.curvature(s+13.+speed*9.)*.20)*20.,-.42,.42)
 var turn:float=clampf(curve*2.32+c.steer*.18+c.travel*.71,-1.,1.)
 var driver:float=clampf(c.vu/9.,-1.,1.)
 _springs(c,dt,s,travel,r.forest)
 shake=maxf(0.,shake-3.25*dt)
 var knock:=motion*shake*shake*.072*sin(21.*t)
 # A quick dolly on ignition, slower settling when the jet cuts out.
 # Keep the wide-angle part tied to velocity even after a long boost.
 var push:=1.32 if c.overdrive>0 else float(c.nitro or c.boost>0.)
 surge=maxf(surge*exp(-dt*4.75),push-boost_latch)
 boost_latch=push
 boom=lerpf(boom,push,1.-exp(-dt*(9.2 if push>boom else 4.3)))
 lean=lerpf(lean,driver,life)
 height_lag=lerpf(height_lag,c.height,1.-exp(-dt*11.5))
 forward_bias=lerpf(forward_bias,turn,1.-exp(-dt*6.8))
 var phi:=clampf(-.114*forward_bias-.061*c.steer-.086*c.slide,-.188,.188)
 roll_amount=lerpf(roll_amount,phi*(.17+.83*travel),1.-exp(-dt*6.3))
 var pressure:=0.
 var close_pass:=0.
 for other in r.cars:
  if not other.bot or other.out or other.finish or other.lap!=c.lap or other.alt!=alt:continue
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
  fov=47. if reverse else 39.+motion*boom*1.7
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
  var lift:float=clampf((c.attitude-c.grade if c.air else c.slope)*.36-.052*drop*flight,-.115,.101)
  air_pitch=lerpf(air_pitch,lift,1.-exp(-dt*10.))
  var body:=motion*clampf(roll_amount,-.175,.175)
  var rise:float=1.575+.53*c.get("contact_heave",.0)-.076*gas-.12*brake+peek+knock+motion*(compression+.43*vibration)
  var offset:=clampf(.115*c.steer+.129*forward_bias+.04*lean,-.251,.251)
  position=pt+across*offset+Vector3.UP*(rise+c.height*.8+height_lag*.2)+local_forward*(.51-.101*pull+.069*brake-peek*.43-.07*boom)
  var head:float=1.39+c.height*(.74-.52*drop)+peek*.27-.24*brake
  var target:Vector3=q.pose(s+reach,u*.8+forward_bias*.58,alt,head)
  if alt and s+reach>2220.:target.x=pt.x
  _aim(target,dt,snap)
  rotate_object_local(Vector3.RIGHT,motion*(air_pitch+.018*pull-.028*weight+.24*compression)+.29*knock)
  rotate_object_local(Vector3.BACK,body+knock*.17)
  fov=lerpf(72.,65.6+speed*8.65+boom*6.35+surge*.56-3.25*weight+1.12*near_miss,motion)
  if subject!=c.idx:
   seat.setup(c.idx)
   subject=c.idx
  c.drive.body={"arc":turn,"lean":body,"roll":body,"pitch":air_pitch+.012*pull+.36*vibration+.22*c.get("contact_pitch",.0),"compression":clampf(-compression*4.7,-.28,1.),"look":forward_bias*.42+driver*.12}
  seat.visible=true
  seat.update_car(c,t,dt)
  return
 var pre:=smoothstep(0.,2.25,count)
 var x:=clampf(shoulder*2.1,-bound-u,bound-u) if low else 0.
 var side:float=x+(-lean*.63-forward_bias*.41+(.71+.36*motion)*c.slide)*(.37+.63*motion)-u*pre
 if r.forest:side=clampf(side,-bound-u,bound-u)
 var in_air:=smoothstep(.26,3.8,height_lag)
 var rush:=lerpf(.41,smoothstep(.31,1.29,speed),motion)*(1.-pre)
 var plunge:=smoothstep(1.26,15.,height_lag)
 var back:float=(4.94 if low else 7.02)+pre*5.3+motion*(boom*.215+.234*pull+surge*.16)+in_air*.78-rush*(.41 if low else .77)
 back+=motion*(.44*absf(c.slide)+.52*c.drift_flash)
 var high:float=(1.27-.18*rush if low else 2.89-.52*rush)+pre*1.62+in_air*.42-.11*weight
 high+=plunge*(1.67 if low else 2.52)
 if not low:high+=.94 if c.idx==1 else .46
 # Keep a near-constant elevation relative to the rider. A 20 m dive
 # needs to see both the wheels and the transition at the end of the gap.
 var ride_height:float=lerpf(c.height,height_lag,.46)
 var bias:float=ride_height+motion*(compression*.62+vibration*.51)+knock
 # Use the actual trailing point on hairpins, where a straight boom exits the road.
 var path:Vector3=q.pose(s-back,u+side,alt)
 var anchor:Vector3=pt-local_forward*back+across*side
 if (r.forest or not alt) and count<=0.:anchor=anchor.lerp(path,.55 if r.forest else .25)
 position=anchor+Vector3.UP*(high+bias)
 var distance_ahead:=7.5+travel*3.25+in_air*4.1+maxf(0.,speed-.81)*4.
 var target:Vector3=q.pose(s+distance_ahead,u*(.81-.76*pre)+x*.52+.42*forward_bias+.55*lean,alt,1.03+ride_height*.43+clampf(c.attitude-c.grade if c.air else c.slope,-.19,.19)*.71-.12*weight)
 if alt and s+distance_ahead>2220.:target.x=pt.x
 # Blend toward a line through the rider on big jumps. The world
 # trajectory beyond the landing can be much steeper than the take-off.
 if in_air>0.:
  var hero:Vector3=pt+Vector3.UP*(c.height+1.02)-position
  var focus_pitch:=atan2(hero.y,Vector2(hero.x,hero.z).length())
  var ahead_pitch:=focus_pitch+(.048 if low else .097)+.061*plunge
  var aim_dist:=Vector2(target.x-position.x,target.z-position.z).length()
  var descent_y:=position.y+tan(clampf(ahead_pitch,-1.21,.82))*aim_dist
  target.y=lerpf(target.y,descent_y,in_air)
 _aim(target,dt,snap)
 rotate_object_local(Vector3.BACK,roll_amount*motion*(.34+.14*rush))
 var angle:float=(59.8 if low else 48.6)+speed*8.24+2.42*rush+boom*7.56+.91*surge+shake*.65+near_miss*1.28+in_air*2.05-weight*1.86
 fov=lerpf(67. if low else 56.,angle,motion)

# Apply user input after the chase springs, without feeding offsets back into
# yaw_lag or pitch_lag. On release the residual is below 1% in 0.4 seconds.
func clear_glance():
 glance=Vector2.ZERO
 if seat:seat.basis=Basis.IDENTITY

func free_look(r,drag:Vector2,dt:float):
 if reverse:
  clear_glance()
  return
 glance=glance.lerp(drag,1.-exp(-dt*(12. if drag.is_zero_approx() else 24.)))
 if glance.length_squared()<.000025:
  clear_glance()
  return
 if mode==2:
  var head=Basis.from_euler(Vector3(-glance.y*.33,-glance.x*1.16,0.))
  basis=basis*head
  seat.basis=head.inverse()
  return
 seat.basis=Basis.IDENTITY
 var c=r.me
 var pivot:Vector3=r.track.pose(c.s,c.u,c.alt,1.2+c.height)
 var offset:=position-pivot
 var yaw:float=-glance.x*(.48 if c.alt else .93 if r.forest else 1.16)
 var pitch:float=clampf(-glance.y*.33,-.12 if mode!=0 else -.23,.12 if c.alt else .33)
 var orbit:=Basis(Vector3.UP,yaw)*Basis(basis.x,-pitch)
 var moved:=orbit*offset
 var right:Vector3=Basis.from_euler(r.track.rotation(c.s,c.alt)).x
 var width:float=3.6 if c.alt else (r.Terrain.extent(c.s) if not r.forest and c.u<0 else r.track.half_width(c.s))-.25
 var side:=moved.dot(right)
 var previous_side:=offset.dot(right)
 var limit:=clampf(side,minf(previous_side,-width-c.u),maxf(previous_side,width-c.u))
 moved+=right*(limit-side)
 var floor_y:float=r.track.pose(c.s-moved.dot(basis.z),c.u+limit,c.alt,.8).y
 moved.y=maxf(moved.y,floor_y-pivot.y)
 if moved.length_squared()<1.:return
 basis=Basis(Quaternion(offset.normalized(),moved.normalized()))*basis
 position=pivot+moved
