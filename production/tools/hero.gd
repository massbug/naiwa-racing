extends SceneTree
## Key art and promo lens tests, rendered directly on the active race stage.
## These are explicitly staged shots, never used as normal driving evidence.
var target=OS.get_environment("TAKES")
var app
func _init():call_deferred("run")
func run():
 seed(31245)
 DirAccess.make_dir_recursive_absolute(target)
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 app.auto_pause=false
 root.add_child(app)
 app.set_process(false)
 app.set_process_unhandled_key_input(false)
 app.set_process_input(false)
 root.gui_disable_input=true
 app.sound.toggle(true)
 app.command("quality",0)
 var selection=OS.get_environment("MARKS").split(",",false)
 app.selected=2 if "naiwa" in selection else 1
 app.woods=false
 app.solo=false
 app._start()
 app.hidden_ui=true
 app.count=0.
 var track=app.game.track
 var frames=[
  ["naiwa",1272.,[-12.48,-.17,.63],[1.8,.308,2.46],31.65,true,3],
  ["five",134.,[-12.89,-.27,.79],[2.4,.0,2.415],30.,true,1],
  ["pack",135.,[-11.3,-1.67,.78],[2.,-.11,2.05],31.,true,1],
  ["brake",319.,[-12.,.41,1.1],[2.5,.02,2.84],28.,true,1],
  ["curve",349.,[-11.,-1.46,1.35],[.28,-.11,2.55],30.,true,1],
  ["line",1254.,[-11.6,-1.8,1.12],[.74,.12,2.51],32.,true,1],
  ["raceway",125.,[-9.66,-4.75,.88],[1.5,-3.19,1.72],29.,true,2],
  ["blaze",141.,[-7.45,-5.55,.85],[.63,-3.16,1.77],32.,true,2],
  ["regatta",145.,[-6.78,-3.8,.70],[.69,-2.3,1.39],35.,true,2],
  ["glider",367.,[-10.,-5.19,.78],[1.2,-3.29,1.35],28.,true,2],
  ["sailing",339.,[-9.9,-4.82,.38],[.1,-3.15,1.81],28.,true,2],
  ["highway",1254.,[-8.95,-4.51,.82],[.45,-2.68,1.75],31.,true,2],
  ["forest",2375.,[-11.3,-1.1,1.27],[2.,-.11,2.57],31.,true,1],
  ["ascent",136.,[-10.,-4.6,1.41],[-.1,-2.9,1.09],34.,true],
  ["party",134.,[-9.,-5.68,1.39],[.0,-3.86,1.131],32.,true],
  ["rock",333.,[-9.,-4.1,1.61],[.0,-3.27,1.13],33.,true],
  ["beyond",1216.,[-9.,-3.48,1.136],[.0,-2.84,1.32],32.,true],
  ["spur",1458.,[-11.,-4.4,2.01],[.0,-4.,1.52],29.,true],
  ["sky",136.,[-9.,-4.63,1.03],[.0,-3.71,1.23],30.,false],
  ["race",151.,[-8.,-5.6,2.83],[.0,-3.29,1.23],34.,false],
  ["green",2237.,[-8.,-5.36,2.26],[.0,-3.39,1.165],37.,true],
  ["ahead",1332.,[8.,-4.6,1.15],[.0,-3.34,1.28],34.,false],
  ["ford",140.,[10.,-5.7,1.53],[.0,-3.61,1.67],32.,false],
  ["star",86.,[7.,-5.57,.89],[.0,-3.92,1.16],29.5,false],
  ["crest",359.,[9.,-5.8,1.08],[.0,-3.81,1.48],33.,false]
 ]
 for take in frames:
  var label=take[0]
  if selection.size()>0 and not label in selection:continue
  var nai:bool=label=="naiwa"
  var order:=[2,0,1,3,4] if nai else [1,0,2,3,4]
  var s:float=take[1]
  var eye=take[2]
  var look=take[3]
  var flip=take[5]
  var direction=-signf(eye[0])
  var lineup=[[0.,.37],[2.76,3.59],[5.13,2.25],[-2.18,3.58],[-4.28,6.71]]
  if take.size()>6:
   if take[6]==1:lineup=[[0.,0.],[2.41,1.74],[5.12,2.58],[-2.36,1.52],[-5.13,3.02]]
   if take[6]==2:lineup=[[.2,0.],[3.58,3.45],[4.97,8.26],[-2.04,3.54],[-4.,6.95]]
   if take[6]==3:lineup=[[.0,-3.57],[2.42,1.10],[5.17,2.53],[-2.45,1.08],[-5.15,2.62]]
  for i in 5:
   var c=app.game.cars[order[i]]
   c.s=s+lineup[i][1]*direction
   c.u=lineup[i][0]
   c.v=25.+float(i)*.3
   c.steer=[-.166,.17,-.16,-.21,.19][i]*direction
   c.drive.throttle=.72
  app.elapsed=3.29
  app.camera.mode=0
  for j in 8:app._render(.016666667)
  app.fx.reset()
  if nai:
   app.tokens.hide()
   app.festival.hide()
   app.stage.evening(true)
   app.stage.drive(s,false,false,1.42)
   var fill=app.fill
   fill.visible=true
   fill.global_position=track.pose(s-6.36,1.25,false,4.03)
   fill.omni_range=14.2
   fill.light_color=Color("ffefdd")
   fill.omni_attenuation=1.12
   fill.light_energy=8.
  for i in 5:
   var id=order[i]
   var c=app.game.cars[id]
   var driver=app.rigs[id]
   driver.visible=true
   if nai:driver.hat.wear(0)
   var tr=Basis.from_euler(track.rotation(c.s))
   driver.basis=tr*Basis(Vector3.UP,(PI if flip else .0)+([-.17 if nai else -.25,-.22,-.16,-.02,.12][i] if take.size()>6 else [.168,-.029,.021,.078,-.019][i]))
  var cam=app.camera
  cam.position=track.pose(s+eye[0],eye[1],false,eye[2])
  cam.look_at(track.pose(s+look[0],look[1],false,look[2]))
  cam.fov=take[4]
  cam.focus(.0,.0)
  app.grade.set_shader_parameter("flow",Vector2.ZERO)
  if app.shutter:app.shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),0)
  for i in 16:await process_frame
  await RenderingServer.frame_post_draw
  var img=root.get_texture().get_image()
  var code=img.save_png(target.path_join(label+".png"))
  assert(code==OK)
  if nai:
   var jpeg_error=img.save_jpg(target.path_join("summit.jpg"),.96)
   assert(jpeg_error==OK)
   app.stage.evening(false)
   app.fill.hide()
  print("Plate ",label," ",cam.position)
 app.queue_free()
 for i in 6:await process_frame
 quit()
