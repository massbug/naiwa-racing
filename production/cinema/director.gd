extends SceneTree
## Promotional tracking cameras. All plates use the shipped course geometry,
## rig, light, dashboard-free compositor, cloth and water. This is blocking for
## the trailer only. Never presented as a player viewpoint or used in a race.
const PLATES=preload("res://production/cinema/board.gd").PLATES
const ORDER=[1,0,2,3,4]
const ROLL=[-.25,-.22,-.16,-.02,.12]
const SHOW=[[0.,0.],[2.41,1.74],[5.12,2.58],[-2.36,1.52],[-5.13,3.02]]
const LINE=[[0.,0.],[-2.56,1.56],[-5.02,2.84],[4.94,2.88],[2.55,1.19]]
const PACK=[[0.,0.],[-2.32,2.43],[-4.82,5.5],[4.04,1.21],[2.22,4.3]]
var directory:=OS.get_environment("TAKES")
var keep:=OS.get_environment("MARKS").split(",",false)
var probe:=Engine.get_write_movie_path().is_empty()
var app
var camera
var knots={}
var clip
var debut=0
var body_mode=false
var trio=false
var preview_steps=[.0,.5,1.]
var trace=[]
func _init():call_deferred("record")

func _station(c,lane:float,progress:float):
 var role:String=clip[14]
 var md=app.game.track
 var flag=role=="cave"
 var s=lerpf(clip[4],clip[5],progress)
 var speed=(clip[5]-clip[4])/clip[1]
 var phase=.9+2.*c.idx
 var groove=sin(phase+4.34*progress)
 var home=role=="home"
 var group=role=="group"
 var k=ORDER.find(c.idx)
 if home:
  s+=SHOW[k][1]
  lane=SHOW[k][0]
 elif group:
  s-=LINE[k][1]+(.0 if k==0 else .52*groove)
  lane=LINE[k][0]
 elif role=="pack":
  var stagger=2.93*progress*progress
  # Opening fan, then one competitor draws level on each flank.
  lane=PACK[k][0]+.192*groove
  s+=PACK[k][1]+(stagger if k==3 else -stagger if k==1 else .0)
 c.s=s
 c.alt=flag
 c.u=lane
 c.v=maxf(.0,speed)
 c.height=.0
 c.air=false
 c.steer=clampf(.081*groove+2.47*md.curvature(s),-.238,.238)
 c.drive.throttle=.03 if home else .71
 c.drive.accel=.12+.091*groove
 c.drive.steer=c.steer
 c.drive.speed=c.v
 if flag:
  c.dash=.48
  c.boost=.56
 if role=="wild":c.off=true

func _move(phase:float,dt:float,ready:bool):
 var style:String=clip[14]
 var s=lerpf(clip[4],clip[5],phase)
 var speed=(clip[5]-clip[4])/clip[1]
 var q=app.game.track
 var t=phase*clip[1]
 var blend=lerpf(phase,smoothstep(0.,1.,phase),.37)
 var c=app.game.me
 var pivot=app.rigs[int(clip[2])]
 app.elapsed=debut+t
 app.game.time=app.elapsed
 var eye=_mix(clip[7],clip[8],blend)
 var aim=_mix(clip[9],clip[10],blend)
 for driver in app.game.cars:
  if driver.bot and not trio:continue
  _station(driver,clip[6],phase)
 app._render(dt)
 for other in app.game.cars:
  if other.off:continue
  if trio:
   var model=app.rigs[other.idx]
   model.visible=true
   if style=="home":
    var tilt=Basis.from_euler(q.rotation(other.s))
    model.basis=tilt*Basis(Vector3.UP,PI+ROLL[ORDER.find(other.idx)])
 var point:Vector3
 if body_mode:
  var tr=pivot.global_transform
  point=tr*Vector3(aim.y,aim.z,-aim.x)
  camera.global_position=tr*Vector3(eye.y,eye.z,-eye.x)
 else:
  var flag=style=="cave"
  point=q.pose(s+aim.x,aim.y,flag,aim.z)
  camera.global_position=q.pose(s+eye.x,eye.y,flag,eye.z)
 camera.look_at(point)
 camera.fov=clip[11]
 camera.rotate_object_local(Vector3.UP,atan(tan(deg_to_rad(camera.fov*.5))*1.7777778*clip[12]))
 camera.rotate_object_local(Vector3.BACK,deg_to_rad(clip[13])*(.513+.487*phase))
 var focal=camera.global_position.distance_to(point)
 var amount=.142 if style=="detail" else (.104 if style=="cast" else (.044 if style in ["pack","group"] else .0))
 camera.focus(focal,amount)
 app.stage.portrait_shadow(focal if style=="detail" else .0)
 app.grade.set_shader_parameter("flow",Vector2.ZERO)
 app.grade.set_shader_parameter("impulse",.0)
 if app.shutter:
  var disk=app.Shutter.light(camera,app.stage.sun.light_energy,app.stage.last_tint,app.stage.to_sun)
  var motion=not ready and speed>10. and style not in ["detail","home","wild"]
  app.shutter.update(dt,motion,clampf(speed/42.,0.,1.),false,.0,.0,Vector2(.5,.46),0,disk)

func _mix(a,b,k:float)->Vector3:
 return Vector3(a[0],a[1],a[2]).lerp(Vector3(b[0],b[1],b[2]),k)

func record():
 if directory.is_empty():
  push_error("Set TAKES to an empty recording directory")
  quit(2)
  return
 DirAccess.make_dir_recursive_absolute(directory)
 seed(64031)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 # Recording owns the controls. Ignore physical keys and HUD hits in this viewport.
 root.gui_disable_input=true
 root.add_child(app)
 app.set_process_unhandled_key_input(false)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",0)
 camera=app.camera
 for step in 12:await process_frame
 var selected=OS.get_environment("STOPS")
 if selected=="mid":preview_steps=[.5]
 for plate in PLATES:
  var key=plate[0]
  if keep.size()>0 and not key in keep:continue
  assert(plate.size()==15)
  clip=plate
  var style=clip[14]
  body_mode=style in ["cast","detail"]
  trio=style in ["pack","group","home"]
  app.selected=plate[2]
  app.woods=plate[3]
  app.solo=not trio
  app._start()
  app.game.open=style=="cave"
  app.count=0.
  app.hidden_ui=true
  app.camera.mode=0
  app.fx.reset()
  debut=.195 if key=="eye" else (3.29 if style=="home" else 1.092 if style=="cast" else 5.552)
  var num=roundi(plate[1]*60.)
  if probe:
   for p in preview_steps:
    for i in 13:
     _move(p,1./60.,true)
     await process_frame
    await RenderingServer.frame_post_draw
    if app.quality!=0 or app.stage.quality!=0:
     push_error("Capture quality changed during recording.")
     quit(18)
     return
    var file=directory.path_join(key+"-%02d.png"%roundi(p*10.))
    var error=root.get_texture().get_image().save_png(file)
    assert(error==OK)
    trace.append([key,p,str(camera.global_position),str(camera.global_rotation),camera.fov])
   print("PROBE ",key," ",preview_steps.size())
   await process_frame
  else:
   for j in 19:
    _move(.0,1./60.,true)
    await process_frame
   var first=0
   for j in num:
    var phase=float(j)/float(num-1)
    _move(phase,1./60.,j==0)
    await RenderingServer.frame_post_draw
    if app.quality!=0 or app.stage.quality!=0:
     push_error("Capture quality changed during recording.")
     quit(18)
     return
    if j==0:first=Engine.get_frames_drawn()
    trace.append([key,j,Engine.get_frames_drawn(),phase,str(camera.global_position),camera.fov])
    if j in [0,num>>1,num-1]:
     var err=root.get_texture().get_image().save_png(directory.path_join(key+"-%04d.png"%j))
     assert(err==OK)
    await process_frame
   var last=trace.back()[2]
   assert(last-first+1==num)
   knots[key]={"first":first,"count":num,"driver":plate[2],"woods":plate[3],"from_m":plate[4],"to_m":plate[5],"type":style}
   print("SHOT ",key," ",first," ",num," ",Time.get_ticks_msec())
   _save()
 _save()
 app.queue_free()
 for i in 12:await process_frame
 quit()

func _save():
 var doc={"type":"Promotional cameras only","engine":Engine.get_version_info().string,
  "canvas":str(root.size),"godot_frames":Engine.get_frames_drawn(),"shots":knots,"path":trace}
 var file=FileAccess.open(directory.path_join("director.json"),FileAccess.WRITE)
 file.store_string(JSON.stringify(doc))
 file.close()
