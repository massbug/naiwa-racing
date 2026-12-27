extends SceneTree
## Run headless. Place each rival between the lens and the player without
## advancing physics, then check recovery, reverse, cockpit and menu resets.
var failures:=0
var app

func _initialize():
 call_deferred("run")

func expect(ok:bool,label:String):
 if not ok:
  failures+=1
  push_error(label)

func run():
 app=load("res://rally.tscn").instantiate()
 app.testing=true
 root.add_child(app)
 app.solo=false
 app.woods=false
 for selected in [0,1]:
  app.selected=selected
  app.command("start")
  app.count=0.
  var me=app.game.me
  me.s=100.
  me.u=0.
  for c in app.game.cars:
   if c.bot:
    c.s=me.s-3.
    c.u=0.
  for i in 10:app._render(1./60.)
  for c in app.game.cars:
   var model=app.rigs[c.idx]
   if not c.bot:
    expect(model.sight_cut==Vector3.ZERO,"Player was cut")
    continue
   expect(model.visible and model.sight_cut.z>.92,"Blocked view %d"%c.idx)
   expect(model.sight_cut.x>.35 and model.sight_cut.x<.65,"Projection")
   for row in model.shadow_parts:
    var mesh=row[0]
    expect(mesh.get_instance_shader_parameter("sight_cut")==model.sight_cut,"Mismatched mesh %s"%mesh.name)
    for j in mesh.mesh.get_surface_count():
     var mat=mesh.get_active_material(j)
     expect(mat is ShaderMaterial and mat.shader.code.contains("cut_rival("),"Material %s"%mesh.name)
   c.u=4.
  app._render(1./120.)
  var rival=app.rigs[1-selected]
  expect(rival.sight_cut.z>0. and rival.sight_cut.z<1.,"No gradual recovery")
  for i in 42:app._render(1./120.)
  expect(rival.sight_cut==Vector3.ZERO,"Residual fade at 120 Hz")
  var other=app.game.cars[1-selected]
  other.u=0.
  other.s=me.s+3.
  app._render(1./30.)
  expect(rival.sight_cut==Vector3.ZERO,"Unobstructed lead car")
  app.camera.mode=3
  other.u=1.55*app.camera.shoulder
  for i in 5:app._render(1./30.)
  expect(rival.sight_cut.z>.8,"Reverse angle")
  app.camera.mode=2
  app._render(1./60.)
  expect(rival.sight_cut==Vector3.ZERO,"Cockpit reset")
  app.camera.mode=0
  other.s=me.s-3.
  other.u=0.
  app._render(1./30.)
  expect(rival.sight_cut.z>0.,"Return to chase")
  app.command("home")
  expect(rival.sight_cut==Vector3.ZERO and rival.visible,"Showroom reset")
 print("Sight checks failures ",failures)
 quit(failures)
