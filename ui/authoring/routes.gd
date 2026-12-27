extends SceneTree
## Native course stills for the tour. The look-at and eye are track coordinates.
var out := OS.get_environment("ROUTE_STILLS")
# [file, distance, lateral offset, eye height, aim distance, aim lane, aim height, field of view]
const VIEWS := [
 ["pass",92,3.9,1.16,51,0,3.85,54],
 ["descent",179,4,8.4,54,0,-2,45],
 ["alpenglow",1298,2.9,3.6,72,0,9.3,62],
 ["grove",1419,2.8,1.18,55,0.1,3,58],
 ["bridge",1797,-2.5,1.7,57,0.5,5.6,52],
 ["twilight",2344,-3.84,0.6,38,1.58,2.35,61]
]
func _initialize(): call_deferred("run")
func run():
 if not out: out=ProjectSettings.globalize_path("res://ui/routes")
 if DirAccess.make_dir_recursive_absolute(out)!=OK:
  quit(1)
  return
 seed(349)
 var app=load("res://rally.tscn").instantiate()
 app.auto_pause=false
 app.testing=true
 root.add_child(app)
 app.set_process(false)
 app.set_process_input(false)
 app.set_process_unhandled_key_input(false)
 root.gui_disable_input=true
 app.command("quality",0)
 var cam=app.camera
 for forest in [0,1]:
  app.command("course",forest)
  app._start()
  app.hidden_ui=true
  app.count=0.
  var track=app.game.track
  app.gui.visible=false
  app.camera.seat.visible=false
  for rig in app.rigs: rig.hide()
  app.tokens.hide()
  app.fx.reset()
  for dusk in [0,1]:
   app.stage.evening(bool(dusk))
   for i in range(forest*3,forest*3+3):
    if (i%3==2)!=bool(dusk):continue
    var name: String = VIEWS[i][0]
    var spec: Array = VIEWS[i].slice(1)
    var s:float=spec[0]
    app.stage.drive(s,false,false,17.)
    cam.position=track.pose(s,spec[1],false,spec[2])
    cam.look_at(track.pose(s+spec[3],spec[4],false,spec[5]))
    cam.fov=spec[6]
    cam.focus(.0,.0)
    app.grade.set_shader_parameter("flow",Vector2.ZERO)
    if app.shutter:
     var sun=app.Shutter.light(cam,app.stage.sun.light_energy,app.stage.last_tint,app.stage.to_sun)
     app.shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),0,sun)
    for tick in 17:await process_frame
    await RenderingServer.frame_post_draw
    var code:=root.get_texture().get_image().save_jpg(out.path_join(name+".jpg"),.93)
    if code!=OK:
     push_error("Cannot write "+name)
     quit(code)
     return
    print("Plate ",name)
  app.command("home")
 app.queue_free()
 for i in 5:await process_frame
 quit()
