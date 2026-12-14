extends Control
## Native frame from production/tools/hero.gd ("five"). Only independent
## texture files and pure byte decompression run on workers. Packed scenes,
## GDScript preloads and all nodes stay on the scene thread.
const GAME="res://rally.tscn"
const COVER=preload("res://ui/summit.jpg")
const CREST=preload("res://ui/crest.svg")
const HEAD=preload("res://ui/Rally800.ttf")
const BODY=preload("res://ui/Rally500.ttf")
const NUMBER=preload("res://ui/ApexDisplay.ttf")
const PAPER=Color("fffdf7")
const LIGHT=Color("ff8a4a")
const DESIGN=Vector2(1600.,900.)
const SETTINGS="user://rally.cfg"
const MAPS={
 "alpine/":"radiance.jpg cumulus.jpg tunnel.hdr",
 "grove/":"trail_ao.png pass_ao.png",
 "materials/":"watershed.png weather.png kloofendal_38d_partly_cloudy_puresky.hdr monks_forest.hdr resurfaced.png outcrop.jpg outcrop_nh.png talus.jpg talus_nh.png grit.jpg grit_nh.png litter.jpg litter_nh.png brook.jpg brook_nh.png road.jpg road_nh.png repair.jpg repair_nh.png loam.jpg loam_nh.png larch.jpg larch_nh.png silt.jpg silt_nh.png",
 "textures/":"aerial_grass_rock_diff.jpg bark.jpg grooves.jpg day.hdr rock_face_03_nor_gl.jpg rock_face_03_diff.jpg extra3.png extra4.png extra5.png extra6.png extra8.png extra9.png extra10.png extra11.png extra12.png extra13.png extra14.png",
 "grove/textures/":"lichen.jpg lichen_n.jpg sprays.webp pine.jpg pine_n.jpg spruce.webp swordfern.webp celandine.webp schist.jpg schist_n.jpg stump.jpg stump_n.jpg dry.jpg dry_n.jpg",
 "masonry/":"pour.jpg pour_nh.png lichen.jpg lichen_nh.png",
 "features/printed/":"finish.png boards.png fence.png"
}
var pack:=preload("res://runtime/arrival.gd").new()
var tasks:Array[String]=[]
var pinned:Array[Resource]=[]
var requests:Array[String]=[]
var queued:Array[String]=[]
var maps:=0
var step:=0
var loading:=false
var ready_for_track:=false
var amount:=.0
var time:=.0
var message:="载入车手与赛道"
var test:=false
var timeline:Dictionary={}
var failed:=false
var entered:=false
var settings:=ConfigFile.new()
var silent:=false
var score
var game
var level:=1
var started:int
var probe:=false

func _enter_tree():
 # Use the current screen's working area on Retina displays. Keep the requested
 # frame size for editor embedding, capture, benchmarks and windowed launches.
 if DisplayServer.get_name()!="macOS" or not Engine.get_write_movie_path().is_empty():return
 # Godot consumes its own --resolution/--position before exposing arguments.
 var args:=OS.get_cmdline_user_args()
 if "--windowed" in args:return
 if "--maximized" not in args:
  if "--benchmark" in args or "--switch-check" in args:return
  if "--script" in OS.get_cmdline_args() or "-s" in OS.get_cmdline_args():return
 var window:=get_window()
 if window.mode==Window.MODE_WINDOWED and not window.is_embedded() and not window.borderless:
  window.mode=Window.MODE_MAXIMIZED

func _ready():
 started=Time.get_ticks_usec()
 timeline["start"]=Time.get_ticks_msec()
 test="--benchmark" in OS.get_cmdline_user_args() and not OS.get_environment("NAIWA_METRICS").is_empty()
 probe="--switch-check" in OS.get_cmdline_user_args() and not OS.get_environment("TAKES").is_empty()
 if probe:get_tree().root.add_child.call_deferred(load("res://runtime/travel.gd").new())
 settings.load(SETTINGS)
 silent=settings.get_value("game","muted",false)
 var default_quality:=2 if OS.has_feature("mobile") else 1
 level=clampi(settings.get_value("game","quality",default_quality),0,2)
 if settings.has_section_key("game","quality") and not settings.has_section_key("game","quality_format"):
  level=2 if level==1 else 0
 call_deferred("_start")

func _start():
 if not test and DisplayServer.get_name()!="headless" and (AudioServer.get_driver_name()!="Dummy" or not Engine.get_write_movie_path().is_empty()):
  score=preload("res://ui/theme.gd").new()
  get_tree().root.add_child(score)
  var levels=preload("res://ui/levels.gd").new()
  levels.read(settings)
  score.start(silent,levels.gain[0])
 if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
 timeline["splash"]=Time.get_ticks_msec()
 for group in ["Chassis","Dash","salvage/Salvage"]:
  for idx in 5:tasks.append("res://vehicles/"+group+str(idx)+".scn")
 tasks.append("res://ui/sound_bank.gd")
 for folder in MAPS:
  for file in MAPS[folder].split(" "):queued.append("res://landscape/"+folder+file)
 maps=queued.size()
 pack.begin(level)
 loading=true

func _error(path:String):
 loading=false
 failed=true
 message="载入失败   /   请检查工程资源"
 push_error("Could not load "+path)
 queue_redraw()

func _images():
 # A bounded queue limits temporary decode memory and shutdown latency.
 for i in range(requests.size()-1,-1,-1):
  var path=requests[i]
  var status:=ResourceLoader.load_threaded_get_status(path)
  if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
  requests.remove_at(i)
  var item=ResourceLoader.load_threaded_get(path)
  if item:pinned.append(item)
  else:
   _error(path)
   return
 while not queued.is_empty() and requests.size()<8:
  var path:String=queued.pop_front()
  if ResourceLoader.load_threaded_request(path)==OK:requests.append(path)
  else:
   _error(path)
   return

func _process(_dt:float):
 if failed:return
 time=(Time.get_ticks_usec()-started)*.000001
 if loading:
  _images()
  if failed:return
  var deadline=Time.get_ticks_usec()+9000
  while step<tasks.size():
   var item=ResourceLoader.load(tasks[step])
   if not item:
    _error(tasks[step])
    return
   pinned.append(item)
   step+=1
   if Time.get_ticks_usec()>=deadline:break
  var textures=1.-float(requests.size()+queued.size())/maps
  amount=.34*step/tasks.size()+.26*textures+.12*pack.progress()
  if step>5:message="装配座舱与车身"
  if step>12:message="准备山林与路面"
  if step>=tasks.size() and queued.is_empty() and requests.is_empty() and pack.complete():
   loading=false
   timeline["resources"]=Time.get_ticks_msec()
   call_deferred("_enter")
 queue_redraw()

func _enter():
 var scene=ResourceLoader.load(GAME) as PackedScene
 if scene==null:
  _error(GAME)
  return
 pinned.append(scene)
 timeline["scene_loaded"]=Time.get_ticks_msec()
 amount=.78
 message="准备雪岭公路"
 await get_tree().process_frame
 var tree=get_tree()
 var viewport=get_viewport()
 viewport.disable_3d=true
 game=scene.instantiate()
 game.testing=test
 # Keep the threaded cache entries available to stage.prime, which may
 # first need the finish banners or a bridge after the initial menu draw.
 for asset in pinned:
  if asset is Texture2D:game.get_node("Stage").textures[asset.resource_path]=asset
 game.prepare_menu(pack.pending)
 pack.pending={}
 tree.root.add_child(game)
 # Keep the lobby soundtrack, close action and progress running while each
 # band is attached. Instancing happens once per scene, never on a key press.
 amount=.83
 timeline["attached"]=Time.get_ticks_msec()
 await tree.process_frame
 game.prepare_course(false)
 amount=.9
 message="准备雾林速降"
 await tree.process_frame
 game.prepare_course(true)
 amount=.96
 message="准备发车"
 await tree.process_frame
 game.muted=silent
 game.sound.toggle(silent)
 game.open_menu()
 if score:score.follow(game)
 pinned.clear()
 viewport.disable_3d=false
 ready_for_track=true
 amount=1.
 timeline["bands"]=Time.get_ticks_msec()
 if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
 entered=true
 set_process(false)
 hide()
 if test:
  var profile=load("res://runtime/profile.gd").new()
  add_child(profile)
  profile.begin(scene,timeline,game)
  return
 tree.current_scene=game
 get_parent().queue_free()

func _unhandled_key_input(event:InputEvent):
 if entered or test or probe:return
 if not event is InputEventKey or not event.pressed or event.echo or event.meta_pressed or event.ctrl_pressed:return
 if event.keycode==KEY_M:
  silent=not silent
  settings.set_value("game","muted",silent)
  settings.save(SETTINGS)
  if score:score.silence(silent)
  if game:
   game.muted=silent
   game.sound.toggle(silent)
  get_viewport().set_input_as_handled()

func _exit_tree():
 # Never abandon a decoder while Godot is tearing down the rendering device.
 for path in requests:ResourceLoader.load_threaded_get(path)
 requests.clear()
 pack.close()
 if not entered and is_instance_valid(score):score.stop()

func _shade(y:float,d:float,high:float,low:float):
 var a:=Color(.013,.029,.045,high)
 var b:=Color(.013,.029,.045,low)
 draw_polygon(PackedVector2Array([Vector2(0.,y),Vector2(1600.,y),Vector2(1600.,y+d),Vector2(0.,y+d)]),PackedColorArray([a,a,b,b]))

func _draw():
 var scale0:=minf(size.x/DESIGN.x,size.y/DESIGN.y)
 if scale0<.01:return
 draw_rect(Rect2(Vector2.ZERO,size),Color("0d1517"))
 var fit:=(size-DESIGN*scale0)*.5
 draw_set_transform(fit,0.,Vector2.ONE*scale0)
 var z=1.005+.047*(1.-exp(-.42*time))+.004*sin(.81*time)
 var crop=DESIGN*(z-1.)
 draw_texture_rect(COVER,Rect2(-crop*Vector2(.5+.14*sin(time*.39),.68),DESIGN*z),false)
 _shade(.0,463.,.56,.0)
 _shade(663.,237.,.0,.86)
 var anchor:=fit+Vector2(800.,204.)*scale0
 var letters:=HEAD.get_string_size("奶团飞车",HORIZONTAL_ALIGNMENT_LEFT,-1,119).x
 draw_set_transform(anchor-Vector2(letters*.5+67.,.0)*scale0,0.,Vector2.ONE*scale0)
 draw_texture_rect(CREST,Rect2(-8.,-69.,118.,83.),false)
 var start=anchor+Vector2(-letters*.5+64.,.0)*scale0
 draw_set_transform_matrix(Transform2D(Vector2.RIGHT*scale0,Vector2(-.152,1.)*scale0,start))
 draw_string(HEAD,Vector2(1.,16.),"奶团飞车",HORIZONTAL_ALIGNMENT_LEFT,-1,119,Color(.008,.022,.04,.25))
 draw_string(HEAD,Vector2(0.,11.),"奶团飞车",HORIZONTAL_ALIGNMENT_LEFT,-1,119,PAPER)
 draw_set_transform(fit,0.,Vector2.ONE*scale0)
 var line=Color(1.,.98,.96,.69)
 for side in [-1.,1.]:draw_line(Vector2(800.+side*149.,263.),Vector2(800.+side*256.,263.),line,1.4,true)
 var word="MILKY RALLY"
 var pen=800.-(NUMBER.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x+66.)*.5
 for letter in word:
  draw_char(NUMBER,Vector2(pen,273.),letter,30,LIGHT)
  pen+=NUMBER.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x+6.6
 var pct:=roundi(amount*100.)
 var y:=836.
 var span:=clampf(amount,.0,1.)*1446.
 for i in 3:
  var v:=Vector2(78.+14.*i,y-9.)
  var pulse:=.36+.64*pow(.5+.5*cos(time*8.-1.23*i),2.)
  draw_polyline(PackedVector2Array([v+Vector2(0.,-10.),v+Vector2(8.,0.),v+Vector2(0.,10.)]),Color(LIGHT,pulse),4.,true)
 draw_string(BODY,Vector2(141.,y),message,HORIZONTAL_ALIGNMENT_LEFT,-1,23,PAPER)
 if not failed:
  draw_string(NUMBER,Vector2(1387.,y),"%d"%pct,HORIZONTAL_ALIGNMENT_RIGHT,105,32,PAPER)
  draw_string(BODY,Vector2(1500.,y-1.),"%",HORIZONTAL_ALIGNMENT_LEFT,-1,22,LIGHT)
 draw_rect(Rect2(77.,858.,1446.,4.),Color(1.,1.,1.,.23))
 draw_rect(Rect2(77.,858.,span,4.),LIGHT)
 if not failed:draw_rect(Rect2(77.+maxf(0.,span-8.),855.,8.,10.),PAPER)
 if not test:
  draw_rect(Rect2(77.,61.,27.,27.),Color(PAPER,.69),false,1.5)
  draw_string(NUMBER,Vector2(84.,81.),"M",HORIZONTAL_ALIGNMENT_LEFT,-1,18,PAPER)
  draw_string(BODY,Vector2(116.,81.),"声音关" if silent else "声音开",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color(PAPER,.92))
