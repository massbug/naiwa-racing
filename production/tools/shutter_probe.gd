extends SceneTree
## Moving-frame comparison. Render exactly once for every racing step. No
## paused TAA settling. NO_SHUTTER=1 disables both effects for a control.
var dir=OS.get_environment("TAKES")
var off=OS.get_environment("NO_SHUTTER")=="1"
var app
func _init():call_deferred("run")
func run():
 seed(1117112)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 root.add_child(app)
 app.set_process(false)
 app.sound.toggle(true)
 var level=int(OS.get_environment("LEVEL"))
 app.command("quality",level)
 app.selected=1
 app.solo=true
 for trail in [true,false]:
  app.woods=trail
  app._start()
  app.hidden_ui=true
  app.count=.0
  app.camera.mode=2 if trail else 0
  var c=app.game.me
  for i in 152:
   await process_frame
   var target=.32 if trail else (-3.21 if c.s>63. else .0)
   var steer=clampf((target-c.u-.143*c.vu)*1.23,-1.,1.)
   app.fixed_inputs={"throttle":true,"steer":steer,"nitro":c.s>26. and c.s<90.}
   app._process(1./30)
   if off:
    if app.shutter:app.shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),level)
    app.grade.set_shader_parameter("flow",Vector2.ZERO)
   if i in [88,105,126,147]:
    await RenderingServer.frame_post_draw
    var path=("pine" if trail else "ridge")+str(i)
    root.get_texture().get_image().save_png(dir.path_join(path+".png"))
    print("SHUTTER ",path," ",app.camera.position," ",c.s," ",c.v)
 app.queue_free()
 for j in 6:await process_frame
 quit()
