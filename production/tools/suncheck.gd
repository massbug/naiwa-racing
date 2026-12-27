extends SceneTree
## Native GPU reference test. Consecutive pairs must remain equal under
## occlusion, and differ in an unobstructed sky of the same orientation.
const Shutter=preload("res://runtime/effects/shutter.gd")
var folder=OS.get_environment("TAKES")
var app
func _init():call_deferred("run")
func run():
 seed(1053)
 DirAccess.make_dir_recursive_absolute(folder)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 root.add_child(app)
 app.set_process(false)
 app.command("quality",int(OS.get_environment("LEVEL")))
 app.sound.toggle(true)
 root.use_taa=false
 app.stage.env.ssao_enabled=false
 for mark in [["pass",false,162.,false],["spruce",false,56.,false],["pine",true,95.,false],["shaft",true,318.,false],["dark",false,1830.,true]]:
  var s=mark[2]
  app.woods=mark[1]
  app.solo=true
  app._start()
  app.hidden_ui=true
  app.count=.0
  app.game.me.s=s
  app.game.me.alt=mark[3]
  app.elapsed=6.
  for i in 4:app._render(.0166667)
  var camera=app.camera
  for rig in app.rigs:rig.visible=false
  camera.seat.visible=false
  camera.global_position=app.game.track.pose(s,.0,mark[3],1.23)
  var ray:Vector3=app.stage.to_sun
  camera.look_at(camera.global_position+ray.rotated(Vector3.UP,-.445)+Vector3.DOWN*.321)
  camera.fov=58.4
  camera.focus(0.,0.)
  # Keep a forced exposure when looking at a tunnel wall, to exercise the
  # GPU occlusion test independently of the normal light-level early exit.
  var disk=Shutter.light(camera,3.32,app.stage.last_tint,app.stage.to_sun)
  print("FLARE ",mark[0]," ",disk)
  for j in 2:
   app.shutter.update(0.,false,0.,false,0.,0.,Vector2(.5,.5),app.quality,disk if j==1 else Vector4.ZERO)
   for k in 16:await process_frame
   await RenderingServer.frame_post_draw
   var status=root.get_texture().get_image().save_png(folder.path_join(mark[0]+str(j)+".png"))
   assert(status==OK)
 app.queue_free()
 for i in 15:await process_frame
 quit()
