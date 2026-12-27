extends SceneTree
## Staged development angles, independent from the locked before/after takes.
## Supply a list of [label, forest, distance, mode, eye offset?, target?, FOV?].
var out=OS.get_environment("TAKES")
var marks=OS.get_environment("VIEWS")
var app
func _init():call_deferred("run")
func run():
 DirAccess.make_dir_recursive_absolute(out)
 seed(1007)
 app=load("res://rally.tscn").instantiate()
 app.auto_pause=false
 app.testing=true
 root.add_child(app)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",int(OS.get_environment("LEVEL")))
 var prev=-1
 var views=JSON.parse_string(marks)
 if not views:
  push_error("VIEWS must be a non-empty JSON array.")
  quit(1)
  return
 for data in views:
  var wood=bool(data[1])
  if int(wood)!=prev:
   app.selected=1
   app.woods=wood
   app.solo=true
   app._start()
   app.hidden_ui=true
   app.count=0.
   prev=int(wood)
  var c=app.game.me
  var s=float(data[2])
  c.s=s
  c.u=0.
  c.v=33.
  c.alt=str(data[0]).begins_with("tunnel")
  app.game.open=c.alt and s>1650.
  c.drive.throttle=.8
  app.elapsed=s/31.
  app.camera.reset()
  app.camera.mode=maxi(0,int(data[3]))
  for i in 8:app._render(1./30)
  var cam=app.camera
  if data.size()>4:
   for r in app.rigs:r.visible=false
   cam.seat.visible=false
   app.grade.set_shader_parameter("flow",Vector2.ZERO)
   cam.focus(0.,0.)
   var eye=data[4]
   var at=data[5]
   cam.global_position=app.game.track.pose(s+eye[0],eye[1],c.alt,eye[2])
   cam.look_at(app.game.track.pose(s+at[0],at[1],c.alt,at[2]))
   cam.fov=data[6]
   if "shutter" in app and app.shutter:
    var disk=app.Shutter.light(cam,app.stage.sun.light_energy,app.stage.last_tint,app.stage.to_sun)
    app.shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),app.quality,disk)
  for step in 13:await process_frame
  await RenderingServer.frame_post_draw
  var e=root.get_texture().get_image().save_png(out.path_join(data[0]+".png"))
  assert(e==OK)
  print("Inspect ",data[0]," from ",cam.global_position," terrain ",s)
 app.queue_free()
 for j in 5:await process_frame
 quit()
