extends Node
var root:Window
## Optional instrumented run. Start via --script res://runtime/trial.gd.
## No movie writer, no artificial clock, no direct updates to the player pose.
## The test only supplies ordinary controls. CSV writeout occurs after each lap.
var app
var viewport_id:RID
var directory:=OS.get_environment("NAIWA_METRICS")
var cases:=OS.get_environment("NAIWA_RUNS")
var version=Engine.get_version_info().string
var start_ms=Time.get_ticks_msec()
var config:Dictionary
const HEAD="t_us,phase,s,u,v,cam,alt,air,draws,tris,scale,cpu_ms,gpu_ms,canvas,mesh,surface,draw,specialization,vram_mb"

var checkpoints:Dictionary={}
func _ready():
 root=get_tree().root

func _mark(name_:String):
 checkpoints[name_]=Time.get_ticks_msec()
 print("ELAPSED ",name_," ",checkpoints[name_]," ms")

func _controls()->Dictionary:
 var r=app.game
 var c=r.me
 var target:=.0
 if not r.forest:
  if c.s<45.:target=.0
  elif c.s<226.:target=-3.28
  elif c.s<862.:target=3.34
  elif c.s<1110.:target=2.83
  elif c.s<1454.:target=-3.46
  elif c.s<1575. or not c.alt:
   target=4.77 if c.s<2220. else -2.98
  else:target=-1.02 if c.s>2120. else .54
 else:
  target=.39*sin(c.s*.037)
 var feed=0. if c.alt else r.track.curvature(c.s+2.8)*c.v*c.v*(.0113 if r.forest else .0166)
 var steer=clampf((target-c.u-.118*c.vu)*.893+feed,-1.,1.)
 var attack=not r.solo and c.s>100. and config.get("skills",true)
 return {"steer":steer,"throttle":true,"skill":attack,"alt":attack and c.s>208.,"nitro":c.energy>48. or (c.nitro and c.energy>3.)}

func row(phase:int):
 var c=app.game.me
 return [Time.get_ticks_usec(),phase,app.game.distance(c),c.u,c.v,app.camera.mode,int(c.alt),int(c.air),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME),
  root.scaling_3d_scale,RenderingServer.viewport_get_measured_render_time_cpu(viewport_id),
  RenderingServer.viewport_get_measured_render_time_gpu(viewport_id),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),
  RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION),
  float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED))/1048576.]

func lap(case:Dictionary):
 config=case
 var label=String(case.get("name","sample")).validate_filename()
 var level=int(case.get("level",1))
 var trail=bool(case.get("trail",false))
 var length=float(case.get("length",app.Race.L*app.Race.Run.LAPS))
 var cam=int(case.get("cam",2 if trail else 0))
 var frames=[]
 var stat={"configuration":case,"godot":version,"size":str(root.size),"audio":AudioServer.get_driver_name(),"gpu":RenderingServer.get_video_adapter_name(),"vsync":DisplayServer.window_get_vsync_mode(),"user_driver":OS.get_name(),"max_fps":Engine.max_fps,"video":Engine.get_write_movie_path(),"test_begin_ms":Time.get_ticks_msec()}
 for stand in app.stage.massif.stands.values():stand.visible=true
 app.woods=trail
 app.solo=bool(case.get("solo",false))
 app.selected=int(case.get("driver",1))
 app.command("quality",level)
 app._start()
 app.adaptive=case.get("adaptive",not case.has("scale"))
 app.camera.mode=cam
 app.hidden_ui=case.get("no_hud",false)
 if case.has("scale"):root.scaling_3d_scale=float(case.scale)
 if case.has("aa"):
  root.use_taa=case.aa=="taa"
  root.scaling_3d_mode=Viewport.SCALING_3D_MODE_METALFX_TEMPORAL if case.aa=="metal" else Viewport.SCALING_3D_MODE_BILINEAR
  root.screen_space_aa=Viewport.SCREEN_SPACE_AA_FXAA if case.aa=="fxaa" else Viewport.SCREEN_SPACE_AA_DISABLED
 if case.has("tweaks"):
  var tweak=case.tweaks
  if "shadow" in tweak:app.stage.sun.shadow_enabled=false
  if "split" in tweak:app.stage.sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
  if "ao" in tweak:app.stage.env.ssao_enabled=false
  if "ssil" in tweak:app.stage.env.ssil_enabled=false
  if "fog" in tweak:app.stage.env.volumetric_fog_enabled=false
  if "grove" in tweak:app.stage.grove.visible=false
  if "range" in tweak:app.stage.massif.visible=false
  if "treeline" in tweak:
   for stand in app.stage.massif.stands.values():stand.visible=false
  if "smallmap" in tweak:RenderingServer.directional_shadow_atlas_set_size(2048,true)
  if "medmap" in tweak:RenderingServer.directional_shadow_atlas_set_size(3072,true)
  if "cloud" in tweak:app.stage.sky_mat.set_shader_parameter("veil",0.)
  if "rigs" in tweak:
   for obj in app.rigs:
    for m in obj.find_children("*","GeometryInstance3D",true,false):m.layers=0
 if case.has("skip_count"):app.count=.1
 stat.ready_ms=Time.get_ticks_msec()
 stat.launch=checkpoints.duplicate()
 _mark("ready "+label)
 for i in 16500:
  app.fixed_inputs=_controls()
  await get_tree().process_frame
  if app.state!="race":break
  frames.append(row(int(app.count<=0.)))
  if i==0:_mark("grid "+label)
  if app.game.distance(app.game.me)>=length:break
  if i%600==0 and i>0:print("TRACE ",label," s=",int(app.game.me.s)," frames=",i," wall=",Time.get_ticks_msec())
 stat.end_ms=Time.get_ticks_msec()
 stat.adaptation=app.budget.history.duplicate(true)
 stat.finish=app.game.me.finish
 stat.retired=app.game.me.out
 stat.jumps=app.game.me.flights
 stat.gate=app.game.me.usedTunnel
 stat.distance=app.game.distance(app.game.me)
 stat.rank=app.game.rank
 stat.count=frames.size()
 stat.time=app.game.time
 var f=FileAccess.open(directory.path_join(label+".csv"),FileAccess.WRITE)
 f.store_line(HEAD)
 for sample in frames:f.store_csv_line(PackedStringArray(sample))
 f.close()
 var meta=FileAccess.open(directory.path_join(label+".json"),FileAccess.WRITE)
 meta.store_string(JSON.stringify(stat,"  "))
 meta.close()
 print("COMPLETE ",label," ",JSON.stringify(stat))

func begin(loaded:PackedScene=null,launch:Dictionary={},prepared=null):
 checkpoints=launch.duplicate()
 if directory.is_empty():directory=ProjectSettings.globalize_path("user://performance")
 DirAccess.make_dir_recursive_absolute(directory)
 var tests=JSON.parse_string(cases) if not cases.is_empty() else [{"name":"snow","level":1},{"name":"woods","level":1,"trail":true}]
 if not tests is Array or tests.is_empty():
  push_error("NAIWA_RUNS must be a JSON array.")
  get_tree().quit(2)
  return
 seed(100731)
 _mark("load")
 var scene=loaded if loaded else load("res://rally.tscn")
 _mark("loaded")
 if AudioServer.get_driver_name()!="Dummy" and Engine.get_write_movie_path().is_empty():
  # Keep CoreAudio, the complete mixer graph, cues and reverb working in a
  # benchmark without unexpectedly playing a loud race in the background.
  AudioServer.set_bus_volume_db(0,-68.)
 app=prepared if prepared else scene.instantiate()
 app.testing=true
 app.auto_pause=false
 if not prepared:root.add_child(app)
 root.gui_disable_input=true
 app.set_process_unhandled_key_input(false)
 app.muted=false
 app.sound.toggle(false)
 viewport_id=root.get_viewport_rid()
 RenderingServer.viewport_set_measure_render_time(viewport_id,true)
 _mark("scene")
 for i in 15:
  await get_tree().process_frame
  if i==1:
   _mark("visible")
   _metadata()
 for test in tests:
  await lap(test)
 app.sound.toggle(true)
 for j in 8:await get_tree().process_frame
 app.queue_free()
 for j in 8:await get_tree().process_frame
 _mark("shutdown")
 _metadata()
 get_tree().quit()

func _metadata():
 var f=FileAccess.open(directory.path_join("timings.json"),FileAccess.WRITE)
 if f:
  f.store_string(JSON.stringify({"startup":checkpoints,"version":version,"release":OS.has_feature("release"),"device":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name()}, "  "))
  f.close()
