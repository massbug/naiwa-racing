extends SceneTree
## Six 90 degree brackets of the actual gallery. At unit scene exposure, PNG
## would clip the fixtures. Scale linear light by 1/8 before storing the faces.
func _init():call_deferred("run")
func run():
 var directory=OS.get_environment("BAKE_CUBE")
 assert(directory and root.size.x==root.size.y)
 DirAccess.make_dir_recursive_absolute(directory)
 var stage=load("res://landscape/stage.gd").new()
 root.add_child(stage)
 stage.set_quality(1)
 stage.choose(false)
 var road=load("res://race/track.gd").new()
 road.setup(false)
 stage.drive(1894.,true,true,0.)
 var env=stage.env
 env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
 env.tonemap_exposure=.125
 env.adjustment_enabled=false
 env.background_mode=Environment.BG_COLOR
 env.background_color=Color(.16,.193,.247)
 env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 env.ambient_light_color=Color("adc7cb")
 env.ambient_light_energy=.43
 env.reflected_light_source=Environment.REFLECTION_SOURCE_DISABLED
 env.volumetric_fog_enabled=false
 env.fog_enabled=false
 var cam=Camera3D.new()
 cam.cull_mask=2
 cam.fov=90.
 root.add_child(cam)
 cam.make_current()
 cam.position=road.pose(1894.,.0,true,1.48)
 var dirs=[Vector3.RIGHT,Vector3.LEFT,Vector3.UP,Vector3.DOWN,Vector3.BACK,Vector3.FORWARD]
 for k in 6:
  var axis=Vector3.FORWARD if k in [2,3] else Vector3.UP
  cam.look_at(cam.position+dirs[k],axis)
  for j in 14:await process_frame
  await RenderingServer.frame_post_draw
  var face=root.get_texture().get_image()
  face.save_png(directory.path_join("face%d.png"%k))
  print("Baked ",k," view ",cam.global_basis)
 cam.queue_free()
 stage.queue_free()
 for j in 4:await process_frame
 quit()
