extends SceneTree
## Project a point in the driver's chest onto the live view, with no render
## backend or screen readback. Includes all five drivers, both approaches to
## the fork, sustained boost, natural launches and racing through tall trees.
const Ride=preload("res://race/race.gd")
const Camera=preload("res://runtime/chase.gd")
const Guide=preload("res://production/tools/summit_pilot.gd")
const Step=1./90.
var checked:=0
var failures:=0
var camera=Camera.new()
var maximum:=0.
var peak_speed:=0.
var jumps:=0
var worst:=Vector2.ZERO
var largest_step:=.0
var wind=0

func _initialize():
 call_deferred("audit")

func inspect(r,dt:float):
 var c:Dictionary=r.me
 var before=camera.rotation
 var old=camera.previous
 camera.racing(r,.0,dt,r.time)
 var pt:Vector3=r.track.pose(c.s,c.u,c.alt,c.height+1.23)
 var local:Vector3=camera.transform.affine_inverse()*pt
 var half:float=maxf(.001,-local.z*tan(deg_to_rad(camera.fov*.5)))
 var screen:=Vector2(local.x/(half*1.6),-local.y/half)
 var bearing:float=absf(angle_difference(before.y,camera.rotation.y))
 var tip:float=absf(angle_difference(before.x,camera.rotation.x))
 if old==camera.previous:largest_step=maxf(largest_step,maxf(tip,bearing))
 checked+=1
 if c.height>1.:jumps+=1
 peak_speed=maxf(peak_speed,c.v*3.6)
 maximum=maxf(maximum,c.height)
 worst=Vector2(maxf(worst.x,absf(screen.x)),maxf(worst.y,absf(screen.y)))
 if local.z>-.1 or not screen.is_finite() or absf(screen.x)>.93 or absf(screen.y)>.91 or camera.fov<41. or camera.fov>90.:
  failures+=1
  if failures<7:
   print("Outside ",r.forest," m ",snappedf(c.s,.1)," lens ",camera.mode," air ",snappedf(c.height,.01)," uv ",screen," driver ",c.idx)
 if r.forest and c.height>3.:
  for cross in preload("res://runtime/effects/festival.gd").WOODS:
   if absf(c.s-cross)<3.:wind+=1

func audit():
 root.add_child(camera)
 var r=Ride.new()
 for forest in [true,false]:
  for j in 10:
   var pilot=Guide.new()
   r.setup(j%5,forest,j>=5,42+73*j,1 if j>=5 else 0)
   camera.mode=j/5
   camera.reset()
   if j%3==0 or j==2:r.me.launch=1.26
   for frame in 2600:
    var intent=pilot.input(r)
    for k in 3:r.step(Step,intent)
    if r.done or r.me.finish or r.me.out:break
    inspect(r,Step*3.)
 print("Chase frames %d, airborne %d, peak %.2f m, %.1f km/h, drift %s, largest turn %.3f, wires %d"%[checked,jumps,maximum,peak_speed,worst,largest_step,wind])
 if checked<15000 or maximum<9. or peak_speed<170. or wind:failures+=1
 camera.queue_free()
 await process_frame
 print("Chase failures=",failures)
 quit(int(failures>0))

