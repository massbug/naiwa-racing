extends SceneTree
## Visual regression. Starts every pass on its own wheels. Optional camera
## movements are inspection only, not part of the normal racing controls.
var path=OS.get_environment("TAKES")
var level=int(OS.get_environment("LEVEL"))
var app
var r
var c
var forest=true
func _init():call_deferred("shoot")
func snap(label:String,orbit:=false):
 var cam:Camera3D=app.camera
 var t=cam.transform
 var fov=cam.fov
 if orbit:
  cam.position=r.track.pose(c.s-3.8,c.u-2.97,c.alt,.77)
  cam.look_at(r.track.pose(c.s-.54,c.u-.47,c.alt,.66))
  cam.fov=35.
 for j in 11:await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png(path.path_join(label+".png"))
 print(label," ",c.s," l=",c.wet_left," r=",c.wet_right," h=",c.height," pools=",app.fx.marks.streams.map(func(stream):return stream.head))
 cam.transform=t
 cam.fov=fov

func shoot():
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 root.add_child(app)
 app.set_process(false)
 app.sound.toggle(true)
 app.command("quality",level)
 app.solo=true
 app.selected=1
 for wood in [true,false]:
  app.woods=wood
  app._start()
  app.camera.mode=0
  app.count=.0
  app.hidden_ui=true
  r=app.game
  c=r.me
  var labels=[34.,36.,58.,61.,114.,117.,146.,163.,219.,235.,239.,245.,276.,288.,314.,322.,346.,365.] if wood else [64.,80.,92.,103.,229.,468.,565.,756.,873.]
  var slides=[[75.,88.],[211.,226.],[535.,555.]]
  for i in 3010:
   if app.state!="race" or labels.is_empty():break
   var steer=clampf((-c.u-c.vu*.136)*1.28+r.track.curvature(c.s+4.)*.011*c.v*c.v,-1.,1.)
   var brake=false
   if not wood:
    for marks in slides:
     if c.s>marks[0] and c.s<marks[1]:
      brake=true
      steer=-.83
   app.fixed_inputs={"throttle":true,"steer":steer,"brake":brake}
   app._process(1./60)
   if c.s>=labels[0]:
    var id=labels.pop_front()
    var name_=("woods" if wood else "pass")+"%03d"%id
    await snap(name_)
    if id in [36.,58.,117.,239.,276.,365.,80.,565.]:await snap(name_+"b",true)
 app.queue_free()
 for i in 4:await process_frame
 quit()
