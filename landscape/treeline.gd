@tool
extends Node3D
## The distant canopy uses a nested geometry budget. Every density is a
## deterministic subset of the next, with altitude fitted to the actual LOD.
var cells:Array[MultiMesh]=[]
var shader:=ShaderMaterial.new()
var crowns:=[]
var level:=-1
var canopy:=Node3D.new()

func _crown(sides:int,tiers:int)->ArrayMesh:
 var faces:=PackedInt32Array()
 var vertices:=PackedVector3Array()
 var normals:=PackedVector3Array()
 for h in tiers:
  var frac:=h/float(tiers)
  var top:=1. if h==tiers-1 else .65+.317*frac
  var low:=.039+.653*frac
  var apex:=vertices.size()
  vertices.append(Vector3(.031*frac,top,.0))
  normals.append(Vector3(.16,.89,-.13))
  for k in sides:
   var a:=TAU*k/float(sides)+h*.537
   var normal:=Vector3(cos(a),.266+.31*frac,sin(a))
   var arm:=(1.158-.82*frac)*(.883+.15*sin(a*5.18+.22))
   vertices.append(Vector3(normal.x*arm,low+.053*sin(3.4*a+.673),normal.z*arm))
   normals.append(normal.normalized())
   faces.append(apex)
   faces.append(apex+1+k)
   faces.append(apex+1+(k+1)%sides)
 var attrs:=[]
 attrs.resize(Mesh.ARRAY_MAX)
 attrs[Mesh.ARRAY_VERTEX]=vertices
 attrs[Mesh.ARRAY_NORMAL]=normals
 attrs[Mesh.ARRAY_INDEX]=faces
 var m:=ArrayMesh.new()
 m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,attrs)
 m.surface_set_material(0,shader)
 return m

func plant(fine:bool,prepared:Array=[]):
 add_child(canopy)
 name="Tree line"
 shader.shader=preload("res://landscape/treeline.gdshader")
 shader.set_shader_parameter("weather",load("res://landscape/materials/weather.png"))
 crowns=[_crown(7,4),_crown(5,3),_crown(4,2)]
 var tables:=prepared if not prepared.is_empty() else preload("res://runtime/arrival.gd").pines(fine)
 for table in tables:
  var size:=int(table.size()/16)
  var m:=MultiMesh.new()
  m.transform_format=MultiMesh.TRANSFORM_3D
  m.use_custom_data=true
  m.mesh=crowns[0 if fine else 1]
  m.instance_count=size
  m.buffer=table
  cells.append(m)
  var trees:=MultiMeshInstance3D.new()
  trees.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  trees.multimesh=m
  trees.extra_cull_margin=2.
  canopy.add_child(trees)

func quality(next:int):
 if level==next:return
 level=next
 for cell in cells:
  cell.mesh=crowns[next]
  cell.visible_instance_count=ceili(cell.instance_count*[1.,.49,.28][next])

func drive(cover:float,time:float,inside:bool=false):
 # At full forest fog the opposing slope is completely obscured. Keep
 # the DEM underneath it and the roadside vegetation at all times.
 canopy.visible=cover<.955 and not inside
 if not canopy.visible:return
 shader.set_shader_parameter("forest",cover)
 shader.set_shader_parameter("cloud_time",time*2.3)
