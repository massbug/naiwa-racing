extends SceneTree
## Technical test only. Force the retirement event at a known road coordinate.
## This does not represent an unassisted race or an FPS run with live opponents.
var app
var path=OS.get_environment("TAKES")
var bench=OS.get_environment("METRICS")=="1"
var level=int(OS.get_environment("LEVEL"))
var at=float(OS.get_environment("STATION")) if OS.has_environment("STATION") else 102.
var forest=OS.get_environment("WOOD")=="1"
func _init():call_deferred("shoot")
func img(name_):
 for i in 9:await process_frame
 await RenderingServer.frame_post_draw
 var image=root.get_texture().get_image()
 image.save_png(path.path_join(name_+".png"))

func shoot():
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 root.add_child(app)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",level)
 app.woods=forest
 app.solo=true
 var trials=[1,0,2,3,4,1] if bench else [0,1,2,3,4]
 var rows=[]
 var iteration=0
 for index in trials:
  iteration+=1
  app.selected=index
  app._start()
  app.count=0.
  app.hidden_ui=true
  var r=app.game
  var c=r.me
  c.v=26.1
  c.s=at-13.
  c.u=0.
  app.fixed_inputs={"throttle":true}
  for a in 28:
   app._process(1./60)
   if bench:await process_frame
  if not bench:
   await img("%d-a"%index)
  r.duel.retire(r,c,["rope","backfire","pair","soda","pair"][index])
  var last=Time.get_ticks_usec()
  for j in 200:
   app._process(1./60)
   if bench:
    await process_frame
    var now=Time.get_ticks_usec()
    rows.append([iteration,index,j,(now-last)*.001,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)])
    last=now
   elif j in [13,48,127,196]:await img("%d-"%index+{13:"b",48:"c",127:"d",196:"e"}[j])
  print("DONE ",index," ",app.state)
 if bench:
  var file=FileAccess.open(path.path_join("cost.csv"),FileAccess.WRITE)
  file.store_line("pass,id,frame,dt_ms,compilations,tris")
  for row in rows:file.store_csv_line(PackedStringArray(row))
  file.close()
 app.queue_free()
 for i in 6:await process_frame
 quit()
