extends SceneTree
## Validate the positions, rotations, FOV and clipping plane against the original
## binary lens record, including its unrounded rotation and 32-bit transforms.
func _initialize():
 var args:=OS.get_cmdline_user_args()
 if args.is_empty():
  printerr("Supply a capture folder or a shots.json file after --")
  quit(1)
  return
 var raw=FileAccess.open("res://production/tools/baseline.bin",FileAccess.READ).get_var()
 var origin=JSON.parse_string(FileAccess.get_file_as_string("res://production/tools/baseline.json"))
 var source=args[0] if args[0].ends_with(".json") else args[0].path_join("shots.json")
 var items=JSON.parse_string(FileAccess.get_file_as_string(source))
 var errors=PackedStringArray()
 if not (raw is Dictionary and origin is Dictionary and items is Dictionary) or items.is_empty():
  printerr("Missing or incomplete metadata.")
  quit(2)
  return
 for key in items:
  if not raw.has(key) or not origin.has(key):
   errors.append(key+" missing baseline")
   continue
  var lens=raw[key]
  var t:Transform3D=lens[0]
  var old=origin[key]
  var new=items[key]
  if not new.locked or not is_equal_approx(new.near,lens[2]) or not is_equal_approx(new.fov,lens[1]):
   errors.append(key+" projection")
  if new.eye!=old.eye or new.eye!=str(t.origin) or new.rotation!=old.rotation:
   errors.append(key+" transform")
  # Check the reconstructed global rotation as a matrix to avoid ambiguity
  # when two sets of Euler angles describe the same orientation.
  var angles=JSON.parse_string(new.rotation.replace("(","[").replace(")","]"))
  var check=Basis.from_euler(Vector3(angles[0],angles[1],angles[2]))
  if not check.is_equal_approx(t.basis.orthonormalized()):errors.append(key+" rotation")
 for message in errors:printerr(message)
 print("Matched lenses: ",items.size()-errors.size(),"/",items.size()," of ",raw.size(),". Errors: ",errors.size())
 quit(0 if errors.is_empty() else 3)
