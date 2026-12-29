extends Control
## Native frame from production/tools/hero.gd ("naiwa"). Only independent
## texture files and pure byte decompression run on workers. Packed scenes,
## GDScript preloads and all nodes stay on the scene thread.
const GAME="res://rally.tscn"
const COVER=preload("res://ui/summit.jpg")
const Marks=preload("res://ui/markings.gd")
const CREST=Marks.CREST
const HEAD=preload("res://ui/Rally800.ttf")
const BODY=preload("res://ui/Rally500.ttf")
const NUMBER=preload("res://ui/ApexDisplay.ttf")
const PAPER=Color("fffdf7")
const LIGHT=Color("ff8041")
const DESIGN=Vector2(1600.,900.)
const BEFORE_FIRST_FRAME:=.94
const FINISH_SPEED:=.55
const Save=preload("res://runtime/save.gd")
const MAPS={
 "alpine/":"radiance.jpg cumulus.jpg tunnel.hdr",
 "grove/":"trail_ao.png pass_ao.png",
 "materials/":"watershed.png weather.png kloofendal_38d_partly_cloudy_puresky.hdr monks_forest.hdr resurfaced.png outcrop.jpg outcrop_nh.png talus.jpg talus_nh.png grit.jpg grit_nh.png litter.jpg litter_nh.png brook.jpg brook_nh.png road.jpg road_nh.png repair.jpg repair_nh.png loam.jpg loam_nh.png larch.jpg larch_nh.png silt.jpg silt_nh.png",
 "textures/":"aerial_grass_rock_diff.jpg bark.jpg grooves.jpg day.hdr rock_face_03_nor_gl.jpg rock_face_03_diff.jpg extra3.png extra4.png extra5.png extra6.png extra8.png extra9.png extra10.png extra11.png extra12.png extra13.png extra14.png",
 "grove/textures/":"lichen.jpg lichen_n.jpg sprays.webp pine.jpg pine_n.jpg spruce.webp swordfern.webp celandine.webp schist.jpg schist_n.jpg stump.jpg stump_n.jpg dry.jpg dry_n.jpg",
 "masonry/":"pour.jpg pour_nh.png lichen.jpg lichen_nh.png",
 "features/printed/":"finish.png boards.png fence.png raceprint.svg"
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
var displayed:=.0
var revealing:=false
var first_draw_pending:=false
var probe:=false
var startup_report:=""
var conditional_metal:=false

func _mount_metal_library()->bool:
 # The universal export keeps these entries out of Godot's cache search
 # path until we know the active device supports the compiled libraries.
 const LIBRARY="res://.godot/shader_cache/apple9.zip"
 if not OS.has_feature("macos") or RenderingServer.get_current_rendering_driver_name()!="metal":return false
 if not FileAccess.file_exists(LIBRARY):return false
 if OS.get_version().get_slice(".",0).to_int()<26:return false
 if not RenderingServer.get_video_adapter_name().ends_with("(Apple9)"):return false
 return ProjectSettings.load_resource_pack(LIBRARY,false)

func _enter_tree():
 get_window().title=Marks.DISPLAY_NAME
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
 if OS.has_feature("mobile") and DisplayServer.get_name()!="headless":Engine.max_fps=30
 timeline["start"]=Time.get_ticks_msec()
 conditional_metal=_mount_metal_library()
 if "--startup-check" in OS.get_cmdline_user_args():
  startup_report=OS.get_environment("NAIWA_STARTUP")
  if not startup_report.is_absolute_path() or not RenderingServer.get_rendering_device():
   printerr("Startup check needs a rendering device and an absolute NAIWA_STARTUP path.")
   get_tree().quit(2)
   return
  if DisplayServer.get_name()=="embedded":
   var rid:=get_tree().root.get_viewport_rid()
   RenderingServer.viewport_attach_to_screen(rid,Rect2(),-1)
   RenderingServer.viewport_set_update_mode(rid,RenderingServer.VIEWPORT_UPDATE_ALWAYS)
  seed(683001)
 test="--benchmark" in OS.get_cmdline_user_args() and not OS.get_environment("NAIWA_METRICS").is_empty()
 probe="--switch-check" in OS.get_cmdline_user_args() and not OS.get_environment("TAKES").is_empty()
 if probe:get_tree().root.add_child.call_deferred(load("res://runtime/travel.gd").new())
 Save.read_into(settings)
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
 # Serialize dummy texture uploads for repeatable headless scene tests.
 # Keep the mobile/desktop render paths at their existing parallel depth.
 var max_requests:=1 if DisplayServer.get_name()=="headless" else 8
 while not queued.is_empty() and requests.size()<max_requests:
  var path:String=queued.pop_front()
  if ResourceLoader.load_threaded_request(path)==OK:requests.append(path)
  else:
   _error(path)
   return

func _process(_dt:float):
 if failed:return
 # A slow upload must not make the next animation frame jump forward.
 var tick:=minf(_dt,.033)
 time+=tick
 if revealing:
  # Start the clock only after the first 3D submission. Capping the fade
  # at 33 ms per frame can keep the cover up for minutes on a software GPU.
  var elapsed:=(Time.get_ticks_msec()-int(timeline.first_3d))*.001
  var finish_time:=(1.-BEFORE_FIRST_FRAME)/FINISH_SPEED
  displayed=minf(1.,BEFORE_FIRST_FRAME+elapsed*FINISH_SPEED)
  modulate.a=clampf(1.-(elapsed-finish_time)*4.5,0.,1.)
 else:
  displayed=move_toward(displayed,amount,tick*maxf(FINISH_SPEED,8.*(amount-displayed)))
 if loading:
  _images()
  if failed:return
  var deadline=Time.get_ticks_usec()+(4000 if OS.has_feature("mobile") else 9000)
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
 await get_tree().process_frame
 var scene=ResourceLoader.load(GAME) as PackedScene
 if scene==null:
  _error(GAME)
  return
 pinned.append(scene)
 timeline["scene_loaded"]=Time.get_ticks_msec()
 amount=.78
 message="组装车手与赛道"
 await get_tree().process_frame
 var tree=get_tree()
 var viewport=get_viewport()
 viewport.disable_3d=true
 game=scene.instantiate()
 game.testing=test
 game.get_node("Stage").quality=level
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
 # Both default entries use the road. Warm both tracks, ending on the
 # one we are about to show, so no third scenery swap is needed.
 message="准备雾林速降"
 await tree.process_frame
 game.prepare_course(true)
 amount=.9
 message="准备雪岭公路"
 await tree.process_frame
 game.prepare_course(false)
 # The first 3D submission can block the main loop while the driver
 # builds its pipelines. Show the last *completed* step before submitting,
 # and reserve the last segment for an actual rendered frame.
 first_draw_pending=true
 amount=BEFORE_FIRST_FRAME
 displayed=amount
 message="正在准备 3D 画面"
 queue_redraw()
 if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
 await tree.process_frame
 game.muted=silent
 game.sound.toggle(silent)
 game.open_menu(not test and not probe)
 if score:score.follow(game)
 pinned.clear()
 viewport.disable_3d=false
 timeline["bands"]=Time.get_ticks_msec()
 if DisplayServer.get_name()!="headless":await RenderingServer.frame_post_draw
 timeline["first_3d"]=Time.get_ticks_msec()
 first_draw_pending=false
 ready_for_track=true
 message="准备发车"
 amount=1.
 if not test and not probe and DisplayServer.get_name()!="headless":
  print("Naiwa startup (ms)   assets ",timeline.resources-timeline.start,"   stage ",timeline.bands-timeline.resources,"   first 3D ",timeline.first_3d-timeline.bands,"   total ",timeline.first_3d)
  revealing=true
  while modulate.a>0.:await tree.process_frame
 entered=true
 set_process(false)
 hide()
 if test:
  var profile=load("res://runtime/profile.gd").new()
  add_child(profile)
  profile.begin(scene,timeline,game)
  return
 tree.current_scene=game
 if not startup_report.is_empty():
  await RenderingServer.frame_post_draw
  _report_startup()
  return
 get_parent().queue_free()

func _report_startup():
 # Use normal profile routing and actual rendered frames, including the
 # reveal. Only the explicit diagnostic mode reads back an optional PNG.
 var result={
  "total_ms":timeline.first_3d,"first_3d_ms":timeline.first_3d-timeline.bands,
  "visible_ms":Time.get_ticks_msec(),"timeline":timeline,
  "renderer":RenderingServer.get_current_rendering_method(),
  "driver":RenderingServer.get_current_rendering_driver_name(),
  "gpu":RenderingServer.get_video_adapter_name(),"display":DisplayServer.get_name().to_lower(),
  "draws":RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
  "quality":game.quality,"tutorial":game.tutorial!=null,"conditional_metal":conditional_metal,
  "resolution":str(get_viewport().size),"scale":get_viewport().scaling_3d_scale,
  "taa":get_viewport().use_taa,
 }
 var out:=FileAccess.open(startup_report,FileAccess.WRITE)
 if not out or result.draws<=0:
  get_tree().quit(2)
  return
 out.store_string(JSON.stringify(result,"  "))
 out.close()
 if OS.get_environment("NAIWA_STARTUP_PNG")=="1":
  get_viewport().get_texture().get_image().save_png(startup_report.get_basename()+".png")
 # Allow pending pipeline requests to drain before shutting down the RD.
 # On WARP each extra 3D frame can take many seconds. Stop submitting
 # new 3D work once the Windows diagnostic has finished measuring.
 if OS.has_feature("windows"):get_viewport().disable_3d=true
 for i in 30:await get_tree().process_frame
 get_tree().quit()

func _unhandled_key_input(event:InputEvent):
 if entered or test or probe:return
 if not event is InputEventKey or not event.pressed or event.echo or event.meta_pressed or event.ctrl_pressed:return
 if event.keycode==KEY_M:
  silent=not silent
  settings.set_value("game","muted",silent)
  settings.save(Save.FILE)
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
 var a:=Color(.023,.032,.038,high)
 var b:=Color(.023,.032,.038,low)
 draw_polygon(PackedVector2Array([Vector2(0.,y),Vector2(size.x,y),Vector2(size.x,y+d),Vector2(0.,y+d)]),PackedColorArray([a,a,b,b]))

static func cover_rect(view:Vector2,_seconds:float)->Rect2:
 # The lineup sits low in the photograph. Crop more sky than road on phones.
 var extent:=DESIGN*maxf(view.x/DESIGN.x,view.y/DESIGN.y)
 return Rect2((view-extent)*Vector2(.5,.77),extent)

# Keep the loading page independent of race code and the HUD. The same
# launch composition can be previewed at different sizes by the art tools.
func _wordmark(fit:Vector2,zoom:float,title:String,typeface:Font=HEAD):
 var size_px:=mini(116,floori(500./maxi(1,title.length())))
 var anchor:=fit+Vector2(800.,169.)*zoom
 var letters:=typeface.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px).x
 var left:=anchor-Vector2(letters*.5+75.,.0)*zoom
 draw_set_transform(left,0.,Vector2.ONE*zoom)
 draw_texture_rect(CREST,Rect2(-6.,-39.,119.,83.),false)
 var start:=left+Vector2(145.,.0)*zoom
 var base:=(typeface.get_ascent(size_px)-typeface.get_descent(size_px))*.5
 draw_set_transform_matrix(Transform2D(Vector2.RIGHT*zoom,Vector2(-.152,1.)*zoom,start))
 draw_string(typeface,Vector2(1.,base+3.),title,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,Color(.008,.012,.015,.37))
 draw_string(typeface,Vector2(.0,base),title,HORIZONTAL_ALIGNMENT_LEFT,-1,size_px,PAPER)
 draw_set_transform(fit,0.,Vector2.ONE*zoom)
 for side in [-1.,1.]:draw_line(Vector2(800.+side*155.,266.),Vector2(800.+side*259.,266.),Color(PAPER,.6),1.4,true)
 var word:="NAIWA RACING"
 var pen:=800.-(NUMBER.get_string_size(word,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x+5.1*(word.length()-1))*.5
 for letter in word:
  draw_char(NUMBER,Vector2(pen,276.),letter,30,LIGHT)
  pen+=NUMBER.get_string_size(letter,HORIZONTAL_ALIGNMENT_LEFT,-1,30).x+5.1
 draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw():
 var scale0:=minf(size.x/DESIGN.x,size.y/DESIGN.y)
 if scale0<.01:return
 draw_texture_rect(COVER,cover_rect(size,time),false)
 _shade(0.,size.y*.5,.63,.0)
 _shade(size.y*.79,size.y*.21,.0,.72)
 # Snow moves independently of the photograph and stays clear of the footer.
 for i in 48:
  var depth:=.35+.65*fmod(i*.618,1.)
  var pos:=Vector2(fposmod(i*317.5-time*49.*depth,size.x+20.)-10.,fposmod(i*193.1+time*78.*depth,size.y*.83))
  var fade:=sin(PI*pos.y/(size.y*.83))
  draw_line(pos,pos+Vector2(-2.4,4.)*depth,Color(PAPER,.69*fade*depth),depth*3.,true)
 # The typography stays inside the safe 16:9 frame, independently of the photo.
 var fit:=(size-DESIGN*scale0)*.5
 # On wide displays the artwork naturally crops into the sky. Keep
 # the baseline of the Latin wordmark above the driver's eyes.
 var top=cover_rect(size,time)
 var available=maxf(0.,top.position.y+top.size.y*.382-fit.y)
 var title_scale=minf(scale0,maxf(.72*scale0,available/282.))
 var badge=fit+Vector2(800.*(scale0-title_scale),0.)
 _wordmark(badge,title_scale,Marks.DISPLAY_NAME)
 draw_set_transform(fit,0.,Vector2.ONE*scale0)
 var pct:=floori(displayed*100.)
 var y:=836.
 var span:=clampf(displayed,.0,1.)*1446.
 for i in 3:
  var v:=Vector2(78.+14.*i,y-9.)
  var pulse:=.36+.64*pow(.5+.5*cos(time*8.-1.23*i),2.)
  draw_polyline(PackedVector2Array([v+Vector2(0.,-10.),v+Vector2(8.,0.),v+Vector2(0.,10.)]),Color(LIGHT,pulse),4.,true)
 draw_string(BODY,Vector2(141.,y),message,HORIZONTAL_ALIGNMENT_LEFT,-1,23,PAPER)
 if first_draw_pending:
  draw_string(BODY,Vector2(462.,y),"首次打开可能要编译着色器，下次可复用缓存",HORIZONTAL_ALIGNMENT_LEFT,-1,22,Color(PAPER,.87))
 if not failed:
  draw_string(NUMBER,Vector2(1387.,y),"%d"%pct,HORIZONTAL_ALIGNMENT_RIGHT,105,32,PAPER)
  draw_string(BODY,Vector2(1500.,y-1.),"%",HORIZONTAL_ALIGNMENT_LEFT,-1,22,LIGHT)
 draw_rect(Rect2(77.,858.,1446.,5.),Color(1.,1.,1.,.23))
 draw_rect(Rect2(77.,858.,span,5.),LIGHT)
 if not failed:
  var head:=77.+span
  for i in 15:
   var x:=head-fmod(time*220.+i*8.,120.)
   if x>=77.:draw_rect(Rect2(x,858.,minf(8.,head-x),5.),Color(PAPER,.72*(1.-(head-x)/120.)))
  draw_line(Vector2(head-3,868.),Vector2(head+3,853.),PAPER,4.,true)
 if not test and not OS.has_feature("mobile"):
  draw_rect(Rect2(77.,61.,27.,27.),Color(PAPER,.69),false,1.5)
  draw_string(NUMBER,Vector2(84.,81.),"M",HORIZONTAL_ALIGNMENT_LEFT,-1,18,PAPER)
  draw_string(BODY,Vector2(116.,81.),"声音关" if silent else "声音开",HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color(PAPER,.92))
