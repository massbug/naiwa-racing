extends SceneTree
## Close material inspections on the same stage and sun as gameplay.
## Use as promotional inserts only. Course, driver and focus are recorded.
var directory=OS.get_environment("TAKES")
var app
const EYES=[1.909,2.079,2.105,2.017,1.688]
func _init():call_deferred("run")
func run():
 seed(7339)
 DirAccess.make_dir_recursive_absolute(directory)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 root.add_child(app)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",int(OS.get_environment("LEVEL")))
 var keep=OS.get_environment("ANGLES").split(",",false)
 var marks=[["face",false,1346.,2.04,-.717,.05,21.5],["front",false,94.,1.87,-.284,-.02,19.],["bahia",false,138.,4.15,-1.93,-.72,28.],["woods",true,12.49,2.46,-1.2,.08,20.]]
 for shot in marks:
  if keep.size() and not shot[0] in keep:continue
  for id in 5:
   app.selected=id
   app.solo=true
   app.woods=shot[1]
   app._start()
   app.camera.mode=0
   app.count=0.
   app.hidden_ui=true
   var c=app.game.me
   c.s=shot[2]
   c.u=0.
   c.drive.throttle=.25
   c.v=7.
   app.elapsed=2.462
   for j in 5:app._render(.01666)
   var tr=app.game.track
   var cam=app.camera
   var height=EYES[id]
   var target=app.rigs[id].global_transform*Vector3(.0,height-.041-(.35 if shot[0]=="bahia" else .0),-.278)
   cam.position=app.rigs[id].global_transform*Vector3(shot[4],height+shot[5],-shot[3])
   cam.look_at(target)
   cam.fov=shot[6]
   cam.focus(cam.position.distance_to(target),.112)
   app.stage.portrait_shadow(cam.position.distance_to(target))
   app.grade.set_shader_parameter("flow",Vector2.ZERO)
   if app.shutter:app.shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),0,app.Shutter.light(cam,app.stage.sun.light_energy,app.stage.last_tint,app.stage.to_sun))
   for j in 19:await process_frame
   await RenderingServer.frame_post_draw
   var label=shot[0]+str(id)
   var image=root.get_texture().get_image()
   var err=image.save_png(directory.path_join(label+".png"))
   assert(err==OK)
   print("TEST ",label," ",cam.position," ",cam.fov)
 app.queue_free()
 for k in 16:await process_frame
 quit()
