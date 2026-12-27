@tool
extends Node3D
## Terrain clustered on visibility and relief error. The common boundary
## vertices and world-space projection keep lighting continuous across cuts.
const DIR="res://landscape/alpine/"
const TILES=8
var mat:=ShaderMaterial.new()
var grids:Dictionary={}
var stands:Dictionary={}
var active:=0
var quality:=0
var arrival:Dictionary={}

func _ready():
 name="Bernese Alps"
 mat.shader=preload("res://landscape/massif.gdshader")
 mat.set_shader_parameter("radiance_map",load(DIR+"radiance.jpg"))
 mat.set_shader_parameter("veins",load("res://landscape/materials/outcrop.jpg"))
 mat.set_shader_parameter("shingle",load("res://landscape/materials/talus.jpg"))
 mat.set_shader_parameter("weather",load("res://landscape/materials/weather.png"))
 if Engine.is_editor_hint():position=Vector3(3.670127,-.74311,277.8708)

func _grid(size:int)->Node3D:
 var group:=Node3D.new()
 group.name="Relief_"+str(size)
 var chunks:=TILES*TILES
 var raw:PackedByteArray=arrival[size] if arrival.has(size) else preload("res://runtime/arrival.gd").relief(size)
 arrival.erase(size)
 var length:=raw.size()
 var p:=0
 for i in chunks:
  var count:=raw.decode_u32(p)
  var indices:=raw.decode_u32(p+4)
  p+=8
  var data:=[]
  data.resize(Mesh.ARRAY_MAX)
  data[Mesh.ARRAY_VERTEX]=raw.slice(p,p+count*12).to_vector3_array()
  p+=count*12
  data[Mesh.ARRAY_INDEX]=raw.slice(p,p+indices*4).to_int32_array()
  p+=indices*4
  var surface:=ArrayMesh.new()
  surface.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data)
  var block:=MeshInstance3D.new()
  block.mesh=surface
  block.material_override=mat
  block.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  group.add_child(block)
 assert(p==length)
 var wood=preload("res://landscape/treeline.gd").new()
 group.add_child(wood)
 stands[size]=wood
 wood.plant(size==768,arrival.get("pines",[]))
 arrival.erase("pines")
 add_child(group)
 return group

func choose(woods:bool,level:int):
 quality=level
 visible=not woods
 if woods:return
 var next:=768 if level==0 else 384
 if next==active:
  stands[next].quality(level)
  return
 if not grids.has(next):grids[next]=_grid(next)
 if grids.has(active):grids[active].visible=false
 grids[next].visible=true
 active=next
 stands[next].quality(level)

func sunlight(direction:Vector3,dusk:bool):
 if active==0:return
 for surface in [mat,stands[active].shader]:
  surface.set_shader_parameter("solar",direction)
  surface.set_shader_parameter("sunset",float(dusk))

func move(cover:float,elapsed:float,inside:bool=false):
 if not visible:return
 if stands.has(active):stands[active].drive(cover,elapsed,inside)
 mat.set_shader_parameter("forest",cover)
 mat.set_shader_parameter("cloud_time",elapsed*2.3)
