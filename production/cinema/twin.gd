extends SceneTree
## Two full runs of the native renderer. Pass A measures the original camera.
## Pass B independently drives the current game and inherits only the lens
## and its transform. No gameplay or body transforms are copied across.
## The ordinary race recordings have no such camera override.
const STEP=1./60.
const DEBRIS=[[3,"soda"],[4,"pair"],[1,"backfire"],[0,"rope"],[2,"pair"]]
var target=OS.get_environment("TAKES")
var base=OS.get_environment("BASE_LENSES")
var current=not base.is_empty()
var game
var glass=[]
var records=[]
var index=0
var first=-1
var stills=[]
var clips=[]
var check=[]
var fov_delta=.0
var position_delta=.0
var quality=0

func _init():
 call_deferred("_film")

func _start(driver,wood,solo,mode):
 game.woods=wood
 game.selected=driver
 game.solo=solo
 game._start()
 game.count=0.
 game.hidden_ui=true
 game.camera.mode=mode
 game.fixed_inputs={"throttle":true}

func _pilot(wood):
 var c=game.game.me
 var s=c.s
 var lane=.25 if wood else (-.03 if s<57. else (-3.27 if s<241. else .75))
 var boost=(s>72. and s<127. or s>265. and s<320. or s>447. and s<524.) if wood else (s>31. and s<86. or s>240. and s<290.)
 game.fixed_inputs={"steer":clampf((lane-c.u-.145*c.vu)*1.4,-1.,1.),"nitro":boost,"throttle":true}

func _clip(key:String,offset:int,n:int):
 var begin=index+offset
 clips.append([key,begin,n])
 for t in [0,n/4,n/2,3*n/4,n-1]:
  check.append(begin+int(t))

func _frame(scene:String,local:int):
 var cam=game.camera
 var c=game.game.me
 var state=[scene,local,game.state,c.idx,c.s,c.u,c.v,c.height,int(c.air),int(c.out),game.game.time,game.finish_clock]
 if current:
  var ref=glass[index]
  assert(state==ref[3],"Simulation changed at frame %d"%index)
  cam.global_transform=ref[0]
  cam.fov=ref[1]
  cam.near=ref[2]
  assert(cam.global_transform.is_equal_approx(ref[0]) and is_equal_approx(cam.fov,ref[1]) and is_equal_approx(cam.near,ref[2]))
  position_delta=maxf(position_delta,cam.global_position.distance_to(ref[0].origin))
  fov_delta=maxf(fov_delta,absf(cam.fov-ref[1]))
  if "shutter" in game and game.shutter:
   var disk=game.Shutter.light(cam,game.stage.sun.light_energy,game.stage.last_tint,game.stage.to_sun)
   var moving=game.state=="race" and cam.mode!=3 and local>3
   game.shutter.update(STEP,moving,clampf(c.v/45.,0.,1.2),cam.seat.visible,cam.boom,cam.near_miss,cam.flow_center,quality,disk)
 else:
  glass.append([cam.global_transform,cam.fov,cam.near,state])
 await RenderingServer.frame_post_draw
 if game.quality!=quality or game.stage.quality!=quality:
  push_error("Capture quality changed during recording.")
  quit(18)
  return
 var frame=Engine.get_frames_drawn()
 if first<0:first=frame
 assert(frame==first+index)
 var tr=cam.global_transform
 var b=tr.basis
 records.append([index,frame]+state+[tr.origin.x,tr.origin.y,tr.origin.z,b.x.x,b.x.y,b.x.z,b.y.x,b.y.y,b.y.z,b.z.x,b.z.y,b.z.z,cam.fov,cam.near,root.scaling_3d_scale])
 if index in check:
  var label="lens-%04d.png"%index
  var e=root.get_texture().get_image().save_png(target.path_join(label))
  assert(e==OK)
  stills.append([index,label])
 index+=1
 await process_frame

func _film():
 assert(not target.is_empty() and not Engine.get_write_movie_path().is_empty())
 assert(root.size==Vector2i(1920,1080))
 DirAccess.make_dir_recursive_absolute(target)
 if current:
  glass=FileAccess.open(base,FileAccess.READ).get_var()
 seed(914127)
 game=load("res://rally.tscn").instantiate()
 game.testing=true
 game.auto_pause=false
 # Recording owns the controls. Ignore physical keys and HUD hits in this viewport.
 root.gui_disable_input=true
 root.add_child(game)
 game.set_process_unhandled_key_input(false)
 game.set_process(false)
 game.command("quality",quality)
 game.muted=false
 game.sound.toggle(false)
 for n in 24:await process_frame
 assert(is_equal_approx(root.scaling_3d_scale,1.))
 game._demo()
 game.gui.panel.visible=false
 _clip("grid",10,120)
 _clip("boat",311,288)
 for i in 600:
  if i:game._process(STEP)
  await _frame("reel",i)
 print("DUAL reel ",index)
 for trail in [false,true]:
  _start(0 if trail else 1,trail,trail,2 if trail else 0)
  var label="forest" if trail else "road"
  var start=181 if trail else 45
  _clip(label,start,600)
  for i in start+604:
   if not trail or i>=160:_pilot(trail)
   game._process(STEP)
   await _frame(label,i)
  assert(game.game.me.flights>0)
  print("DUAL ",label," ",index," ",game.game.me.s," m, ",game.game.me.flights," flights")
 for run in DEBRIS:
  var key="out"+str(run[0])
  _start(run[0],false,true,3)
  var c=game.game.me
  c.v=24.
  c.s=58.
  c.u=.07
  _clip(key,22,240)
  for i in 266:
   if i==80:game.game.duel.retire(game.game,c,run[1])
   game._process(STEP)
   await _frame(key,i)
  assert(c.out and c.cause==run[1] and game.state=="finish")
  print("DUAL ",key," ",index," ",game.finish_clock)
 if current:
  assert(index==glass.size())
 else:FileAccess.open(target.path_join("reference.bin"),FileAccess.WRITE).store_var(glass)
 var f=FileAccess.open(target.path_join("frame.csv"),FileAccess.WRITE)
 f.store_line("index,frame,segment,step,state,driver,s,u,v,height,air,out,t,finish_clock,x,y,z,xx,xy,xz,yx,yy,yz,zx,zy,zz,fov,near,scale")
 for record in records:f.store_csv_line(PackedStringArray(record))
 f.close()
 var info={"take":"camera comparison","current":current,"setting":quality,"device":RenderingServer.get_video_adapter_name(),"renderer":RenderingServer.get_current_rendering_driver_name(),"version":Engine.get_version_info().string,"canvas":str(root.size),"images":stills,"first":first,"last":first+index-1,"count":index,"clips":clips,"position_delta_m":position_delta,"fov_delta_deg":fov_delta}
 f=FileAccess.open(target.path_join("lap.json"),FileAccess.WRITE)
 f.store_string(JSON.stringify(info,"  "))
 f.close()
 game.sound.toggle(true)
 game.queue_free()
 for n in 9:await process_frame
 quit()
