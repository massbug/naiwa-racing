@tool
extends Node3D
## Surveyed set pieces. Geometry stays in independent compressed sectors.
const ROOT="res://landscape/features/"
const MAPS="res://landscape/materials/"
const PASS=[[1906.,"beacons",563.],[151.,"haul0",385.],[1347.,"haul1",385.],[2395.,"alpsBase",438.],[2328.,"alpsFinish",298.],[196.,"takeoff196",236.],[594.,"takeoff594",198.],[1072.,"takeoff1072",198.],
 [1408.,"takeoff1408",232.],[1908.,"takeoff1908",257.],[2240.,"takeoff2240",281.],
 [362.,"ice362",275.],[1441.,"ice1441",302.],
 [228.,"pass0",578.],[1380.,"pass1",549.],[1750.,"pass2",532.],[2170.,"pass3",562.],
 [1905.,"rockcuts",667.],[1905.,"gallery",563.],[1650.,"portal1650",422.],[2160.,"portal2160",425.],[1650.,"shutters",422.]]
const FOREST=[[2395.,"pineBase",168.],[2328.,"pineFinish",266.],[320.,"brook320",113.],[1052.,"brook1052",132.],[1825.,"brook1825",120.]]
const SHADERS=[preload("res://landscape/cliff.gdshader"),preload("res://landscape/falls.gdshader"),preload("res://landscape/current.gdshader"),preload("res://landscape/aerosol.gdshader"),preload("res://landscape/spray.gdshader"),preload("res://landscape/engineering.gdshader"),preload("res://landscape/timing.gdshader"),preload("res://landscape/rallyworks.gdshader")]
var lifts=preload("res://landscape/lifts.gd").new()
var cache:Dictionary={}
var arrival:Dictionary={}
var resources:Dictionary={}
var data=[]
var active:=false
var quality:=1

func _ready():
 name="Landmarks"
 add_child(lifts)
 if Engine.is_editor_hint():position=Vector3(3.670127,-.74311,277.8708)

func shader(id:int):
 if resources.has(id):return resources[id]
 var settings=ShaderMaterial.new()
 settings.shader=SHADERS[id]
 var names=[["outcrop","outcrop_nh","brook","brook_nh","moss","weather"],["weather","brook_nh"],["weather","brook","brook_nh"],["weather"],[],["weather","grit"]]
 if id==7:
  settings.set_shader_parameter("livery",load(ROOT+"printed/raceprint.svg"))
  resources[id]=settings
  return settings
 if id==6:
  for name_ in ["banner","boards","fence"]:
   var file="finish" if name_=="banner" else name_
   settings.set_shader_parameter(name_,load(ROOT+"printed/"+file+".png"))
  settings.set_shader_parameter("weather",load(MAPS+"weather.png"))
  resources[id]=settings
  return settings
 for k in names[id]:
  var path=MAPS+k+(".png" if k.ends_with("_nh") or k=="weather" else ".jpg")
  if k=="moss":path="res://landscape/textures/aerial_grass_rock_diff.jpg"
  settings.set_shader_parameter(k,load(path))
 if id>0 and id<5:settings.render_priority=[0,2,1,3,4][id]
 resources[id]=settings
 return settings

func unpack(raw:PackedByteArray,cursor:int,mat:Material,clear_rail:=false)->Array:
 var n=raw.decode_u32(cursor+4)
 var m=raw.decode_u32(cursor+8)
 cursor+=12
 var a:=[]
 a.resize(Mesh.ARRAY_MAX)
 a[Mesh.ARRAY_VERTEX]=raw.slice(cursor,cursor+n*12).to_vector3_array()
 cursor+=n*12
 a[Mesh.ARRAY_NORMAL]=raw.slice(cursor,cursor+n*12).to_vector3_array()
 cursor+=n*12
 a[Mesh.ARRAY_COLOR]=raw.slice(cursor,cursor+n*16).to_color_array()
 cursor+=n*16
 a[Mesh.ARRAY_TEX_UV]=raw.slice(cursor,cursor+n*8).to_vector2_array()
 cursor+=n*8
 a[Mesh.ARRAY_INDEX]=raw.slice(cursor,cursor+m*4).to_int32_array()
 cursor+=m*4
 if clear_rail:
  var points:PackedVector3Array=a[Mesh.ARRAY_VERTEX]
  for i in points.size():
   if preload("res://landscape/snowfield.gd").in_cut(points[i].x,points[i].z):points[i].y-=24.
  a[Mesh.ARRAY_VERTEX]=points
 var mesh=ArrayMesh.new()
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
 mesh.surface_set_material(0,mat)
 return [mesh,cursor]

func fill(label:String)->Node3D:
 var raw:PackedByteArray=arrival[label] if arrival.has(label) else preload("res://runtime/arrival.gd").unpack(ROOT+label+".rte")
 arrival.erase(label)
 var bytes:=raw.size()
 var root=Node3D.new()
 root.name=label
 var cursor:=4
 for i in raw.decode_u32(0):
  var id=raw.decode_u32(cursor)
  var packed=unpack(raw,cursor,shader(id),label=="pass0")
  var mesh=packed[0]
  cursor=packed[1]
  var obj=MeshInstance3D.new()
  obj.mesh=mesh
  if label in ["gallery","beacons"]:obj.layers=2
  if label=="beacons":obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  if id>0 and id<5:obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  if id==3:obj.extra_cull_margin=4.
  if id==4:obj.extra_cull_margin=8.
  root.add_child(obj)
 assert(cursor==bytes)
 if label.ends_with("Base") and get_parent().grove:
  var plants:=FileAccess.get_file_as_bytes(ROOT+label.trim_suffix("Base")+"Stand.rte")
  var mm:=MultiMesh.new()
  mm.transform_format=MultiMesh.TRANSFORM_3D
  mm.use_colors=true
  mm.mesh=get_parent().grove.ridge_mesh(3)
  mm.instance_count=plants.size()>>6
  mm.buffer=plants.to_float32_array()
  var stand:=MultiMeshInstance3D.new()
  stand.multimesh=mm
  stand.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  root.add_child(stand)
 add_child(root)
 return root

func choose(wood:bool):
 data=(FOREST if wood else PASS).duplicate()
 var width:=300. if wood else 400.
 for j in (8 if wood else 6):
  data.append([(j+.5)*width,("trailFlags" if wood else "passFlags")+str(j),369. if wood else 627.])
 if not wood:lifts.build(self)
 lifts.visible=not wood
 for node in cache.values():node.visible=false

func drive(s:float,time:float,opened:bool):
 active=false
 if lifts.visible:lifts.drive(s,time)
 for row in data:
  var label=row[1]
  var d=s-row[0]
  var show_now=d<row[2]*.54 and d> -row[2]
  if label.begins_with("pass") or label in ["gallery","beacons","rockcuts"]:show_now=absf(d)<row[2]
  if opened and label=="shutters":show_now=false
  if show_now:
   if not cache.has(label):cache[label]=fill(label)
   active=true
  if cache.has(label):cache[label].visible=show_now
 if active:
  for id in [1,2,3,4,6,7]:
   if resources.has(id):resources[id].set_shader_parameter("clock_s",time)
