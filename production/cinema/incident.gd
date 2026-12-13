extends SceneTree
## Film the five ordinary in-game retirement cameras under controlled conditions.
## Each case starts at a test mark. The same duel.retire() event as in the race
## is explicitly triggered here. This is separate from the gameplay recordings.
const CASES=[[3,"soda"],[4,"pair"],[2,"pair"],[1,"backfire"],[0,"rope"]]
const DURATION=270
const IMPACT=80
var folder=OS.get_environment("TAKES")
var app
func _init():call_deferred("record")
func record():
 assert(folder!="")
 DirAccess.make_dir_recursive_absolute(folder)
 seed(84325)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 # Recording owns the controls. Ignore physical keys and HUD hits in this viewport.
 root.gui_disable_input=true
 root.add_child(app)
 app.set_process_unhandled_key_input(false)
 app.set_process(false)
 app.command("quality",0)
 app.muted=false
 app.sound.toggle(false)
 app.woods=false
 app.solo=true
 for n in 23:await process_frame
 var first=-1
 var last=-1
 var frame=0
 var rows=[]
 var order=[]
 var images=[]
 for scene in CASES:
  var id=scene[0]
  app.selected=id
  app._start()
  app.count=0.
  app.hidden_ui=true
  app.fixed_inputs={"throttle":true}
  app.camera.mode=3
  var c=app.game.me
  c.v=24.
  c.s=58.
  c.u=.07
  order.append([frame,id,scene[1],frame+IMPACT])
  for n in DURATION:
   if n==IMPACT:app.game.duel.retire(app.game,c,scene[1])
   app._process(1./60.)
   await RenderingServer.frame_post_draw
   if app.quality!=0 or app.stage.quality!=0:
    push_error("Capture quality changed during recording.")
    quit(18)
    return
   var index=Engine.get_frames_drawn()
   if first<0:first=index
   assert(index==first+frame)
   last=index
   if n in [49,93,108,131,172,207,242,266]:
    var name="case-%d-%03d.png"%[id,n]
    var error=root.get_texture().get_image().save_png(folder.path_join(name))
    assert(error==OK)
    images.append([frame,name])
   rows.append([frame,index,id,n,app.state,c.s,c.out,c.retire_age])
   frame+=1
   await process_frame
  print("CASE ",id," ",scene[1]," ",c.s," ",app.state," ",c.retire_age)
  assert(c.out and c.cause==scene[1] and app.state=="finish" and c.retire_age>3.05)
 var f=FileAccess.open(folder.path_join("frame.csv"),FileAccess.WRITE)
 f.store_line("step,frame,driver,case_frame,state,s,out,retire_age")
 for row in rows:f.store_csv_line(PackedStringArray(row))
 f.close()
 var doc={"take":"incident","state":"test","count":frame,"first":first,"last":last,"canvas":str(root.size),"cases":order,"images":images,"setting":0,"device":RenderingServer.get_video_adapter_name(),"audio":AudioServer.get_driver_name(),"version":Engine.get_version_info().string}
 f=FileAccess.open(folder.path_join("lap.json"),FileAccess.WRITE)
 f.store_string(JSON.stringify(doc,"  "))
 f.close()
 app.queue_free()
 for n in 9:await process_frame
 quit()
