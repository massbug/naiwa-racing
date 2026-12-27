extends SceneTree
## Replays the original controls at 30 Hz, including 90 Hz race ticks.
## With LOCK_CAMERAS=1, load the reference camera at each matching mark.
## Keep the normal gameplay capture (no override) as a separate set.
var app
var directory=OS.get_environment("TAKES")
var cameras=OS.get_environment("CAMERAS")
var locked=OS.get_environment("LOCK_CAMERAS")=="1"
var subset=OS.get_environment("SET")
var selected=OS.get_environment("MARKS").split(",",false)
var level=int(OS.get_environment("LEVEL"))
var poses={}
var meta={}
var count=0
func _init():call_deferred("run")
func mark(label):
 if not selected.is_empty() and not selected.has(label):return
 var cam=app.camera
 var original=[cam.global_transform,cam.fov,cam.near]
 if locked:
  assert(poses.has(label),label)
  cam.global_transform=poses[label][0]
  cam.fov=poses[label][1]
  cam.near=poses[label][2]
  assert(cam.global_transform.is_equal_approx(poses[label][0]) and is_equal_approx(cam.fov,poses[label][1]))
  # These stills use the baseline transform, not the running camera.
  # Sample its illumination explicitly. Transient motion is assessed in the films.
  if "shutter" in app and app.shutter:
   var disk=app.Shutter.light(cam,app.stage.sun.light_energy,app.stage.last_tint,app.stage.to_sun)
   app.shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),level,disk)
 else:
  poses[label]=original
 var key=""
 if app.state=="race":key="race"
 elif app.state=="reel":key="reel"
 else:key="menu"
 var info={"mode":key,"eye":str(cam.global_position),"rotation":str(cam.global_rotation),"fov":cam.fov,"near":cam.near,"locked":locked,"clock":app.elapsed,"quality":level,"viewport":str(root.size),"scale":root.scaling_3d_scale}
 if app.game:
  var c=app.game.me
  info.merge({"s":c.s,"u":c.u,"v":c.v,"track":"pine" if app.game.forest else "alps","driver":c.idx,"camera":cam.mode,"air":c.air,"height":c.height,"out":c.out,"retire_age":app.game.time-c.outAt if c.out else -1.,"time":app.game.time})
 for n in 12: await process_frame
 await RenderingServer.frame_post_draw
 if app.quality!=level or app.stage.quality!=level:
  push_error("Capture quality changed during recording.")
  quit(18)
  return
 var picture=root.get_texture().get_image()
 var e=picture.save_png(directory.path_join(label+".png"))
 assert(e==OK,"Cannot save "+label)
 count+=1
 info["draws"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
 info["tris"]=RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
 meta[label]=info
 print("FRAME ",label," ",JSON.stringify(info))
 cam.global_transform=original[0]
 cam.fov=original[1]
 cam.near=original[2]

func start(idx:int,woods:bool,solo:bool,cam:int):
 app.selected=idx
 app.woods=woods
 app.solo=solo
 app._start()
 app.count=0.
 app.camera.mode=cam
 app.hidden_ui=true

func action():
 var c=app.game.me
 var s=c.s
 var lane=.25 if app.woods else (-.03 if s<57. else (-3.27 if s<241. else .75))
 var err=lane-c.u-.145*c.vu
 var burst=(s>72 and s<127 or s>265 and s<320 or s>447 and s<524) if app.woods else (s>31 and s<86 or s>240 and s<290)
 app.fixed_inputs={"steer":clampf(err*1.4,-1.,1.),"nitro":burst,"throttle":true}

func play_reel():
 app._demo()
 app.gui.panel.visible=false
 var frames={24:"grid",104:"mouse",159:"boat",174:"boat-action",205:"backfire",211:"blast",214:"ignition",218:"splinters",221:"advance",226:"fall",230:"coals",235:"loft",243:"smoke",272:"retired",293:"charred",367:"basket",430:"bubbles",472:"lost",596:"lasso",626:"eject",641:"mouse-fall",655:"mouse-out",664:"mouse-touch",677:"mouse-roll",688:"mouse-rest",744:"gate",806:"egg"}
 if locked:
  for k in frames.keys():
   if not poses.has(frames[k]):frames.erase(k)
 for i in 813:
  if i:app._process(1./30)
  if frames.has(i):await mark(frames[i])

func play_road():
 start(1,false,false,0)
 var frames={22:"launch",61:"grid-drive",106:"chase",133:"bend",162:"pass",192:"ramp",197:"ramp-lip",208:"jump",217:"peak",225:"land",254:"turn",286:"sweep",347:"straight",415:"cockpit-road",511:"forest-road"}
 for i in 525:
  action()
  if i==370:app.camera.mode=2
  app._process(1./30)
  if frames.has(i):await mark(frames[i])

func play_trail():
 start(0,true,true,2)
 var frames={7:"mtb-start",32:"sunbreak",47:"grove",61:"entry",75:"trail",92:"lip",103:"flight",119:"touchdown",136:"roots",150:"rut",173:"forest",191:"bank",204:"puddle",230:"bridge",253:"bridge-view",265:"descent",294:"top",326:"mist",350:"speed",372:"exit",413:"crown",454:"slope",502:"trail-follow",546:"forest-air"}
 app.fixed_inputs={"throttle":true}
 for i in 40:app._process(.067)
 for i in 550:
  action()
  if i==420:app.camera.mode=0
  app._process(1./30)
  if frames.has(i):await mark(frames[i])

func scouting():
 for woods in [false,true]:
  start(1,woods,true,0)
  var c=app.game.me
  var marks=[0,53,89,147,184,254,327,402,515,725,979,1129,1212,1313,1399,1529,1588,1660,1876,1978,2103,2167,2265,2346,2380] if not woods else [0,51,75,112,160,209,281,313,405,482,580,650,723,805,939,1039,1100,1230,1306,1414,1530,1620,1799,1926,2081,2227,2304,2382]
  for s in marks:
   c.s=float(s)
   c.u=.0
   c.v=31.
   c.drive.throttle=.69
   app.elapsed=s/31.
   app.camera.mode=2 if woods else 0
   for i in 12:app._render(1./30)
   await mark(("pine" if woods else "road")+str(s))
 start(4,false,true,0)
 var c=app.game.me
 for s in [1585,1612,1633,1658,1694,1880,2120,2151,2177,2213]:
  c.s=float(s)
  c.u=4.9 if s<1590 else 0.
  c.v=33.
  c.alt=s>=1590
  app.game.open=s>1650
  app.elapsed=s/33.
  for i in 10:app._render(1./30)
  await mark("tunnel"+str(s))
func menus():
 for j in [1,3,0,2,4]:
  app.woods=false
  app.selected=j
  app._home()
  for i in 24:app._process(1./30)
  await mark("menu"+str(j))
 app.woods=true
 app.selected=1
 app._home()
 for i in 18:app._process(1./30)
 await mark("menu-pine")
func run():
 assert(directory!="","Set TAKES to an absolute directory")
 DirAccess.make_dir_recursive_absolute(directory)
 if locked:
  poses=FileAccess.open(cameras,FileAccess.READ).get_var()
 seed(914127)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 # Recording owns the controls. Ignore physical keys and HUD hits in this viewport.
 root.gui_disable_input=true
 root.add_child(app)
 app.set_process_unhandled_key_input(false)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",level)
 if subset=="" or subset.contains("menu"):await menus()
 if subset=="" or subset.contains("reel"):await play_reel()
 if subset=="" or subset.contains("road"):await play_road()
 if subset=="" or subset.contains("trail"):await play_trail()
 if subset=="" or subset.contains("scout"):await scouting()
 FileAccess.open(directory.path_join("shots.json"),FileAccess.WRITE).store_string(JSON.stringify(meta,"  "))
 if cameras!="" and not locked:FileAccess.open(cameras,FileAccess.WRITE).store_var(poses)
 print("Captured ",count," frames")
 app.queue_free()
 for i in 4:await process_frame
 quit()
