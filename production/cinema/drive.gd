extends SceneTree
## Godot owns the simulation update, draw calls and audio mix. This SceneTree
## only selects a run, supplies button presses and logs race events and frames.
## No manual transform, result, time, or free-camera overrides are used here.
const Pilot=preload("res://production/cinema/pilot.gd")
var app
var target=OS.get_environment("TAKES")
var take=OS.get_environment("RUN_ID")
var step=0
var epoch=0
var pilot
var snap_stride:=int(OS.get_environment("SNAP_STRIDE"))
var snap_marks:=OS.get_environment("SNAP_MARKS").split(",",false)
var airborne_frames:=0
var snapshots:=[]
var rows=[]
var events=[]
var starts:=0
var info={}
var demo=false
var first=0
var last=0
var limit=int(OS.get_environment("LIMIT"))
var level=int(OS.get_environment("LEVEL"))
var hud=OS.get_environment("CLEAN")!="1"
var live
var distance=float(OS.get_environment("STOP_M"))
func _init():call_deferred("record")

func note(kind,c,extra):
 if kind in ["go","hit","out","skill","jam","land","fly","hint","gate","fork","line","boost","wall","strip","drift","block","fog","note","splash"]:
  var value:String=extra if extra is String else ""
  events.append([step,kind,c.idx,snappedf(c.s,.01),value])

func _history():
 var c=app.game.me
 var key=app.fixed_inputs
 var location=Time.get_ticks_usec()
 rows.append([step,location,Engine.get_frames_drawn(),app.state,app.count,app.game.time,c.s,c.u,c.v,c.height,int(c.air),c.dmg,app.game.rank,app.reel.index if demo else app.camera.mode,c.idx,
  int(key.get("throttle",false)),int(key.get("brake",false)),int(key.get("nitro",false)),int(key.get("skill",false)),int(key.get("alt",false)),int(key.get("steer",0)),int(c.alt),app.camera.fov,root.scaling_3d_scale])
 if step%300==0:print("RUN ",take,"  ",step,"  ",app.state,"  ",roundi(c.s),"m  #",Engine.get_frames_drawn(),"  ",Time.get_ticks_msec(),"ms")
 step+=1

func _still():
 # Lossless source for the gallery. This path is intentionally unreachable
 # while logging normal wall-clock playback. No draw calls or transforms added.
 if snap_stride<1 and snap_marks.is_empty():return
 var c=app.game.me
 airborne_frames=airborne_frames+1 if c.air else 0
 if not (str(step) in snap_marks or (snap_stride>0 and (step%snap_stride==0 or airborne_frames==18))):return
 var name="still-%05d.png"%step
 var e=root.get_texture().get_image().save_png(target.path_join(name))
 if e==OK:snapshots.append([step,name,c.s])
 else:push_error("Could not write "+name+" ("+str(e)+")")

func record():
 assert(target!="")
 DirAccess.make_dir_recursive_absolute(target)
 seed(100731)
 demo=take=="reel"
 if not demo:pilot=Pilot.new(take,int(OS.get_environment("STYLE")))
 app=load("res://rally.tscn").instantiate()
 app.auto_pause=false
 app.testing=true
 # Recording owns the controls. Ignore physical keys and HUD hits in this viewport.
 root.gui_disable_input=true
 root.add_child(app)
 app.set_process_unhandled_key_input(false)
 app.command("quality",level)
 app.muted=false
 app.sound.toggle(false)
 info={"take":take,"movie":Engine.get_write_movie_path(),"setting":level,"renderer":RenderingServer.get_current_rendering_driver_name(),"device":RenderingServer.get_video_adapter_name(),"version":Engine.get_version_info().string,"canvas":str(root.size),"audio":AudioServer.get_driver_name(),"hud":hud,"seed":1617}
 # Let the start-up, camera jitter history and the audio buses settle in
 # the menu. These frames are excluded from the deliverable.
 if Engine.get_write_movie_path().is_empty() and OS.get_environment("WALL_CLOCK")=="1":
  live=load("res://production/cinema/wall_clock.gd").new()
  live.prepare(root,target)
  app.adaptive=true
 for frame in 22:await process_frame
 if demo:
  app._demo()
  app.gui.panel.visible=hud
 else:
  app.selected=pilot.cfg[0]
  app.woods=pilot.cfg[1]
  app.solo=pilot.cfg[2]
  app._start()
  app.hidden_ui=not hud
  app.camera.mode=pilot.cfg[3]
  app.adaptive=live!=null
 app.game.event.connect(note)
 first=Engine.get_frames_drawn()
 info["first"]=first
 if live:live.start()
 epoch=Time.get_ticks_usec()
 var result_age=0
 for i in 9800:
  if not demo:
   app.camera.mode=pilot.camera(app.game.me.s)
   # Only keys are handed over to the normal running scene.
   app.fixed_inputs=pilot.controls(app.game) if app.state=="race" else {}
  await RenderingServer.frame_post_draw
  if app.quality!=level or app.stage.quality!=level:
   push_error("Capture quality changed during recording.")
   quit(18)
   return
  if demo and app.state!="reel":break
  if not live:_still()
  _history()
  if live:live.capture(root,step-1)
  if limit and step>=limit:break
  if distance>0. and app.game.me.s>=distance:break
  if app.state=="results":
   result_age+=1
   if result_age>=141:break
  await process_frame
 # The demonstration returns to the menu on its last update. Exclude this
 # single boundary frame from both the movie trim and the event history.
 var raw_end=Engine.get_frames_drawn()
 last=int(rows.back()[2])
 info["last"]=last
 info["exit_frame"]=raw_end
 info["duration_real"]=(Time.get_ticks_usec()-epoch)*1.e-6
 info["count"]=step
 info["state"]=app.state
 info["events"]=events
 info["stills"]=snapshots
 if app.game:
  var c=app.game.me
  info.merge({"air":c.flights,"s":c.s,"end_s":c.finish,"out":c.out,"cause":c.cause,"tunnel":c.usedTunnel,"driver":c.idx,"rank":app.game.rank,"course":"woods" if app.game.forest else "road"})
 if live:
  live.finish_audio()
  app.sound.toggle(true)
  app.set_process(false)
  for n in 9:await process_frame
  info["writer"]=live.stop()
 var file=FileAccess.open(target.path_join("lap.json"),FileAccess.WRITE)
 file.store_string(JSON.stringify(info,"  "))
 file.close()
 var trace=FileAccess.open(target.path_join("frame.csv"),FileAccess.WRITE)
 trace.store_line("step,wall_us,frame,state,count,time,s,u,v,height,air,damage,rank,camera_or_clip,driver,throttle,brake,nitro,skill,secondary,steer,tunnel,fov,scale")
 for row in rows:trace.store_csv_line(PackedStringArray(row))
 trace.close()
 print("SAVED ",first," to ",last," count ",step," elapsed ",info.duration_real,"s state ",app.state)
 app.sound.toggle(true)
 await process_frame
 app.queue_free()
 for i in 13:await process_frame
 quit()
