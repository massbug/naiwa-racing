@tool
extends Node3D
## Rock cuts, eroded shoulders and tree-line relief up to the DEM. Surface
## registration uses the same world space and indices as the old road bed.
const SOURCE="res://landscape/alpine/benches.rte"
var sectors:Dictionary={}
var elevations:Dictionary={}
var bytes:int
var fingerprint:PackedByteArray
var spruce:Array

func install(stage):
 name="Highland"
 if Engine.is_editor_hint():position=Vector3(3.670127,-.74311,277.8708)
 var raw:PackedByteArray=stage.arrival["benches"] if stage.arrival.has("benches") else preload("res://runtime/arrival.gd").unpack(SOURCE)
 stage.arrival.erase("benches")
 var count:=raw.decode_u32(0)
 var fixes:=raw.decode_u32(4)
 bytes=raw.decode_u32(8)
 fingerprint=raw.slice(12,24)
 var cursor:=24
 for j in fixes:
  elevations[raw.decode_u32(cursor)]=raw.decode_float(cursor+4)
  cursor+=8
 var earth=stage.material("earth","aerial_grass_rock_diff")
 var cliff=stage.features.shader(0)
 spruce=[stage.grove.ridge_mesh(3),stage.grove.ridge_mesh(4)]
 for i in count:
  var k:=raw.decode_s32(cursor)
  var station:=raw.decode_s32(cursor+4)
  var crags:=raw.decode_u32(cursor+8)
  var trees:=raw.decode_u32(cursor+12)
  cursor+=16
  var sector=Node3D.new()
  sector.name="Spur"+str(station)
  sector.visible=false
  add_child(sector)
  for j in (1+crags):
   var m=stage.features.unpack(raw,cursor,earth if j==0 else cliff)
   cursor=m[1]
   var obj=MeshInstance3D.new()
   obj.mesh=m[0]
   if j>0:obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   sector.add_child(obj)
  var mm:MultiMesh
  if trees>0:
   mm=MultiMesh.new()
   mm.transform_format=MultiMesh.TRANSFORM_3D
   mm.use_colors=true
   mm.mesh=spruce[1]
   mm.instance_count=trees
   # Keep a local transform cache across the two ridge LODs. See grove.gd.
   mm.get_instance_transform(0)
   mm.buffer=raw.slice(cursor,cursor+trees*64).to_float32_array()
   cursor+=trees*64
   var obj=MultiMeshInstance3D.new()
   obj.multimesh=mm
   obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   sector.add_child(obj)
  sectors[k]=[sector,station+50,mm]
 assert(cursor==raw.size())

func adjust_heights(raw:PackedByteArray):
 var hash:=HashingContext.new()
 hash.start(HashingContext.HASH_SHA256)
 hash.update(raw)
 if raw.size()!=bytes or hash.finish().slice(0,12)!=fingerprint:
  push_error("Grove changed. Re-run production/tools/benches.py to reproject the tree line.")
  return
 for offset in elevations:raw.encode_float(offset,elevations[offset])

func drive(s:float,level:int):
 for k in sectors:
  var entry=sectors[k]
  var delta:float=entry[1]-s
  var active:=delta<728. and delta> -392.
  entry[0].visible=active
  if not active or entry[2]==null:continue
  var mesh=spruce[0 if absf(delta)<147. and level==0 else 1]
  if entry[2].mesh!=mesh:entry[2].mesh=mesh
