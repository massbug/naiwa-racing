extends SceneTree
## Float32 tuples [s, x, y, z, pitch, yaw, curvature, half_width] in course order.
func _init():
 for woods in [false,true]:
  var track=load("res://race/track.gd").new()
  track.setup(woods)
  var table=PackedFloat32Array()
  for s in range(-235,2711):
   var p=track.pose(s)
   table.append_array(PackedFloat32Array([s,p.x,p.y,p.z,track.pitch(s),track.rotation(s).y,track.curvature(s),track.half_width(s)]))
  var dest=OS.get_environment("TABLES").path_join("pine.f32" if woods else "alps.f32")
  FileAccess.open(dest,FileAccess.WRITE).store_buffer(table.to_byte_array())
 quit()
