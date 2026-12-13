extends SceneTree
## Compare artist rebuilds by payload rather than the random UIDs of temporary
## editor imports. Run after importing the main project, with -- /path/to/build.
var logbook: Dictionary = {}
var suspect = []
func digest(root_node: Node, nodes: Dictionary, tree: Node):
 var ctx = HashingContext.new()
 ctx.start(HashingContext.HASH_SHA256)
 ctx.update(var_to_bytes([tree.get_class(), tree.transform]))
 if tree is Skeleton3D:
  for b in tree.get_bone_count():
   ctx.update(var_to_bytes([tree.get_bone_name(b), tree.get_bone_parent(b), tree.get_bone_rest(b)]))
 if tree is MeshInstance3D:
  var mesh: ArrayMesh = tree.mesh
  for surface in mesh.get_surface_count():
   ctx.update(var_to_bytes(mesh.surface_get_arrays(surface)))
   ctx.update(var_to_bytes(mesh.surface_get_blend_shape_arrays(surface)))
   var mat: ShaderMaterial = mesh.surface_get_material(surface)
   if mat and mat.shader:
    ctx.update(var_to_bytes(mat.shader.resource_path))
  for i in mesh.get_blend_shape_count():
   ctx.update(var_to_bytes(mesh.get_blend_shape_name(i)))
  if tree.skin:
   for b in tree.skin.get_bind_count():
    ctx.update(var_to_bytes([tree.skin.get_bind_bone(b),tree.skin.get_bind_name(b),tree.skin.get_bind_pose(b)]))
 nodes[String(root_node.get_path_to(tree))] = ctx.finish().hex_encode()
 for child in tree.get_children():
  digest(root_node, nodes, child)

func payload(path):
 var packed = ResourceLoader.load(path,"PackedScene",ResourceLoader.CACHE_MODE_IGNORE)
 if packed == null:
  push_error("Missing scene "+path)
  return {}
 var obj = packed.instantiate()
 var nodes = {}
 digest(obj, nodes, obj)
 obj.free()
 return nodes

func _initialize():
 var args = OS.get_cmdline_user_args()
 if args.size()!=1:
  push_error("Pass the workshop build root after --")
  quit(1)
  return
 var out = args[0]
 for i in 5:
  for label in ["Chassis","Dash","salvage/Salvage"]:
   var name_ = "vehicles/"+label+str(i)+".scn"
   var game = payload("res://"+name_)
   var build = payload(out.path_join(name_))
   var diff = []
   for key in game:
    if game[key]!=build.get(key):diff.append(key)
   for key in build:
    if not game.has(key):diff.append(key)
   if game.is_empty() or not diff.is_empty():suspect.append(name_)
   logbook[name_] = {"nodes":game.size(),"rebuilt":build.size(),"differences":diff,
       "base_digest":JSON.stringify(game).sha256_text(),"rebuilt_digest":JSON.stringify(build).sha256_text()}
   print(name_, " • nodes ",game.size()," • differences ",diff.size()," ",diff.slice(0,2))
 var file = FileAccess.open(out.path_join("payload.json"), FileAccess.WRITE)
 if file:
  file.store_string(JSON.stringify(logbook,"  "))
  file.close()
 quit(0 if suspect.is_empty() and file else 2)
