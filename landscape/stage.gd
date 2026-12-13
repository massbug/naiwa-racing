@tool
extends Node3D
# 60 m blocks. Packed little-endian streams store world-space geometry
# followed by transforms for native MultiMeshes. Only nearby blocks draw.
const TIMBER=preload("res://landscape/timber.gdshader")
const PORTAL=preload("res://landscape/portal.gdshader")
const SURFACE=preload("res://landscape/surface.gdshader")
const PROPS=preload("res://landscape/props.gdshader")
const PLANTS=preload("res://landscape/canopy.gdshader")
const SKY=preload("res://landscape/distance.gdshader")
const DIR="res://landscape/"
var atlas: Dictionary
var env:=Environment.new()
var sun:DirectionalLight3D
var sky_mat:=ShaderMaterial.new()
var mats: Dictionary={}
var textures: Dictionary={}
var blocks: Dictionary={}
var gates: Array=[]
var course: String=""
var quality=1
var last_tint:=-1.0
var wood:=false
const SCREE=preload("res://landscape/scree.gdshader")
const TRAIL=preload("res://landscape/trail.gdshader")
const MATERIALS=DIR+"materials/"
var current_light:=-2.0
var exposure_bias:=1.0
var capture_scale:=1.
var grove:Node3D
var massif:Node3D
var features:Node3D
var gallery:Node3D
var benches:Node3D
var scale_target:=1.
var warm_list:Array=[]
var applied_level:=-1
var arrival:Dictionary={}

func _ready():
 atlas=JSON.parse_string(FileAccess.get_file_as_string(DIR+"routes/atlas.json"))
 var world:=WorldEnvironment.new()
 world.environment=env
 add_child(world)
 env.background_mode=Environment.BG_SKY
 env.sky=Sky.new()
 env.sky.radiance_size=Sky.RADIANCE_SIZE_256
 sky_mat.shader=SKY
 sky_mat.set_shader_parameter("gallery_light",load(DIR+"alpine/tunnel.hdr"))
 sky_mat.set_shader_parameter("cumulus",load(DIR+"alpine/cumulus.jpg"))
 sky_mat.set_shader_parameter("cirrus",load(MATERIALS+"kloofendal_38d_partly_cloudy_puresky.hdr"))
 sky_mat.set_shader_parameter("sky_light",load(DIR+"textures/day.hdr"))
 sky_mat.set_shader_parameter("tree_light",load(MATERIALS+"monks_forest.hdr"))
 env.sky.sky_material=sky_mat
 env.ambient_light_source=Environment.AMBIENT_SOURCE_SKY
 env.reflected_light_source=Environment.REFLECTION_SOURCE_SKY
 env.ambient_light_energy=1.12
 env.tonemap_mode=Environment.TONE_MAPPER_AGX
 env.tonemap_exposure=1.14
 env.tonemap_agx_contrast=1.25
 env.adjustment_enabled=true
 env.adjustment_saturation=1.025
 env.ssao_radius=.69
 env.ssao_intensity=2.5
 env.ssao_power=1.46
 env.ssao_light_affect=.33
 env.ssil_radius=2.6
 env.ssil_intensity=.83
 env.ssr_max_steps=44
 env.glow_bloom=0.
 env.glow_hdr_threshold=2.2
 env.glow_intensity=.16
 env.glow_strength=.56
 env.fog_enabled=true
 env.fog_sky_affect=.0
 env.fog_light_color=Color("a6bccb")
 env.fog_light_energy=.87
 env.fog_sun_scatter=.095
 env.fog_density=.00105
 env.volumetric_fog_length=92.
 env.volumetric_fog_anisotropy=.56
 env.volumetric_fog_temporal_reprojection_amount=.77
 env.volumetric_fog_albedo=Color("f4f6f4")
 env.volumetric_fog_ambient_inject=.43
 env.volumetric_fog_sky_affect=.38
 sun=DirectionalLight3D.new()
 add_child(sun)
 sun.position=Vector3(-.86,.77,-.37)*50.
 sun.look_at(Vector3.ZERO)
 sun.light_color=Color("ffebd4")
 sun.light_energy=3.32
 sun.shadow_enabled=true
 sun.directional_shadow_split_1=.082
 sun.directional_shadow_split_2=.232
 sun.directional_shadow_split_3=.495
 sun.shadow_normal_bias=.52
 sun.shadow_bias=.026
 sun.shadow_blur=1.06
 sun.light_volumetric_fog_energy=1.35
 massif=preload("res://landscape/massif.gd").new()
 massif.arrival=arrival
 add_child(massif)
 features=preload("res://landscape/features.gd").new()
 features.arrival=arrival
 add_child(features)
 gallery=preload("res://landscape/gallery.gd").new()
 add_child(gallery)
 if ResourceLoader.exists(DIR+"grove/grove.gd"):
  grove=load(DIR+"grove/grove.gd").new()
  grove.arrival=arrival
  add_child(grove)
  benches=preload("res://landscape/benches.gd").new()
  add_child(benches)
  benches.install(self)
  grove.highland=benches
 if Engine.is_editor_hint():
  choose(false)
  drive(0.,false,false,0.)
  return
 set_quality(quality)

func set_quality(level:int):
 quality=level
 var ultra=quality==0
 var balanced=quality==1
 env.ssao_enabled=quality!=2
 env.ssil_enabled=ultra
 env.ssr_enabled=ultra
 env.volumetric_fog_enabled=ultra
 env.glow_enabled=ultra
 sun.directional_shadow_blend_splits=ultra
 sun.directional_shadow_max_distance=[112.,83.,62.][level]
 sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if ultra else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
 sun.directional_shadow_split_1=.082 if ultra else (.268 if balanced else .314)
 sun.shadow_blur=1.06 if ultra else .92
 if applied_level!=level and not Engine.is_editor_hint():
  applied_level=level
  RenderingServer.directional_shadow_atlas_set_size(4096 if ultra else 2048,not ultra)
  RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM,RenderingServer.SHADOW_QUALITY_SOFT_LOW,RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW][level])
  RenderingServer.environment_set_ssao_quality(RenderingServer.ENV_SSAO_QUALITY_HIGH if ultra else RenderingServer.ENV_SSAO_QUALITY_MEDIUM,true,.5,2 if ultra else 1,29.,105. if ultra else 72.)
  RenderingServer.environment_set_ssil_quality(RenderingServer.ENV_SSIL_QUALITY_MEDIUM,true,.54,2,25.,87.)
 sun.light_angular_distance=.38 if ultra else 0.
 if gallery:gallery.level(level)
 if grove:grove.set_quality(level)
 if course!="" and massif:massif.choose(wood,level)
 for m in mats.values():
  if m.shader in [TRAIL,SURFACE,SCREE]:m.set_shader_parameter("fine",ultra)
 var vp=get_viewport()
 vp.use_taa=ultra or balanced
 vp.screen_space_aa=Viewport.SCREEN_SPACE_AA_DISABLED if quality!=2 else Viewport.SCREEN_SPACE_AA_FXAA
 var raw=Vector2(get_window().size)
 # Keep the HUD at the output resolution. High and smooth can step down
 # from these ceilings under sustained load (runtime/frame_budget.gd).
 scale_target=minf(1.,sqrt([3686400.,2073600.,921600.][level]/maxf(1.,raw.x*raw.y)))
 vp.scaling_3d_scale=scale_target
 last_tint=-3.

func portrait_shadow(distance:float):
 # Place the entire face and hair in the nearest cascade. Use constant
 # splits for each lens class to keep shadow texels stable as the body moves.
 if quality!=0:return
 var close=distance>0. and distance<3.72
 var split=.041 if close else .082
 if not is_equal_approx(sun.directional_shadow_split_1,split):
  sun.directional_shadow_split_1=split

func map_file(id:String)->Texture2D:
 var f:=MATERIALS+id+(".png" if id.ends_with("_nh") or id in ["weather","resurfaced","watershed"] else ".jpg")
 if not textures.has(f):textures[f]=load(f)
 return textures[f]

func _common(mat:ShaderMaterial,ids:Array,forest:bool):
 for k in ids:mat.set_shader_parameter(k,map_file(k))
 mat.set_shader_parameter("fine",quality==0)
 var ao=DIR+"grove/"+("trail_ao" if forest else "pass_ao")+".png"
 if ResourceLoader.exists(ao):mat.set_shader_parameter("grove_ao",load(ao))

func tex(id:String):
 if textures.has(id):return textures[id]
 for ext in [".jpg",".webp",".png"]:
  var file=DIR+"textures/"+id+ext
  if ResourceLoader.exists(file):
   textures[id]=load(file)
   return textures[id]
 return null

func material(kind:String,img:String,bypass:bool=false,instances:bool=false):
 var key=kind+"_"+img+("_fork" if bypass else "")+("_deck" if instances and img=="extra12" else "")
 if mats.has(key):return mats[key]
 var m:=ShaderMaterial.new()
 if img in ["extra3","extra8","extra12"]:
  m.shader=TIMBER
  m.set_shader_parameter("boards",tex(img))
  for k in ["larch","larch_nh","weather"]:m.set_shader_parameter(k,map_file(k))
  var uses=0 if img=="extra3" else (3 if img=="extra8" else (1 if instances else 2))
  m.set_shader_parameter("use_case",uses)
  mats[key]=m
  return m
 if img=="extra9":
  m.shader=PORTAL
  for k in ["pour","pour_nh","lichen","lichen_nh"]:
   m.set_shader_parameter(k,load(DIR+"masonry/"+k+(".png" if k.ends_with("_nh") else ".jpg")))
  m.set_shader_parameter("weather",map_file("weather"))
  mats[key]=m
  return m
 if kind=="mud":
  m.shader=TRAIL
  _common(m,["loam","loam_nh","litter","litter_nh","silt","silt_nh","grit","talus","watershed","weather"],true)
  m.set_shader_parameter("moss",tex("aerial_grass_rock_diff"))
  mats[key]=m
  return m
 if kind=="road":
  m.shader=SURFACE
  _common(m,["road","road_nh","repair","repair_nh","grit","grit_nh","loam","loam_nh","litter","weather","resurfaced"],false)
  m.set_shader_parameter("bypass",bypass)
  mats[key]=m
  return m
 elif kind in ["arch","earth"]:
  m.shader=SCREE
  _common(m,["talus","talus_nh","outcrop","outcrop_nh","grit","grit_nh","litter","weather"],false)
  m.set_shader_parameter("moss",tex("aerial_grass_rock_diff"))
  m.set_shader_parameter("portal",kind=="arch")
  mats[key]=m
  return m
 elif kind=="branch" or kind=="pine":
  m.shader=PLANTS
  m.set_shader_parameter("pine",kind=="pine")
 else:
  m.shader=PROPS
  m.set_shader_parameter("kind",maxi(0,["solid","steel","bark","paint","unlit","cave","grass"].find(kind)))
  m.set_shader_parameter("weather",map_file("weather"))
  if kind=="bark":m.set_shader_parameter("relief",tex("grooves"))
  elif kind=="cave":m.set_shader_parameter("relief",tex("rock_face_03_nor_gl"))
 if img!="":m.set_shader_parameter("tex",tex(img))
 mats[key]=m
 return m

func _block(group_id:int,bytes:int,surfaces:Array):
 var chunk:=Node3D.new()
 chunk.name=course+str(group_id)
 var raw=FileAccess.get_file_as_bytes(DIR+"routes/"+course+"_"+str(group_id)+".rte").decompress(bytes,FileAccess.COMPRESSION_DEFLATE)
 assert(raw.size()==bytes)
 var p:=0
 for row in surfaces:
  var n:=int(row[2])
  var nt:=int(row[3])
  var total:=int(row[4])
  var rebuilt:bool=course=="alps" and row[0]=="earth" and n==1173 and raw.decode_float(p+n*40)>0. and benches!=null and benches.sectors.has(group_id)
  # Keep the existing timing stripe, replacing only the two old notice boards.
  var obsolete_sign:bool=group_id==2400 and row[0]=="solid" and total==0 and n in [4,24]
  if obsolete_sign or rebuilt or (grove and grove.replaces(course,row)):
   p+=n*48+nt*4+total*64
   continue
  var arrays=[]
  arrays.resize(Mesh.ARRAY_MAX)
  arrays[Mesh.ARRAY_VERTEX]=raw.slice(p,p+n*12).to_vector3_array()
  arrays[Mesh.ARRAY_NORMAL]=raw.slice(p+n*12,p+n*24).to_vector3_array()
  arrays[Mesh.ARRAY_COLOR]=raw.slice(p+n*24,p+n*40).to_color_array()
  arrays[Mesh.ARRAY_TEX_UV]=raw.slice(p+n*40,p+n*48).to_vector2_array()
  p+=n*48
  arrays[Mesh.ARRAY_INDEX]=raw.slice(p,p+nt*4).to_int32_array()
  p+=nt*4
  var mesh:=ArrayMesh.new()
  mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
  mesh.surface_set_material(0,material(row[0],row[1],group_id>4400 and row[0]=="road",total>0))
  var part: GeometryInstance3D
  if total>0:
   var mm:=MultiMesh.new()
   mm.transform_format=MultiMesh.TRANSFORM_3D
   mm.use_colors=true
   mm.mesh=mesh
   mm.instance_count=total
   mm.buffer=raw.slice(p,p+total*64).to_float32_array()
   p+=total*64
   var inst:=MultiMeshInstance3D.new()
   inst.multimesh=mm
   part=inst
  else:
   var inst:=MeshInstance3D.new()
   inst.mesh=mesh
   part=inst
  if group_id>4400:part.layers=2
  if row[5]>0:gates.append(part)
  if row[0] in ["paint","grass","unlit","road","mud"]:
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  if row[0]=="grass":
   part.visibility_range_end=64.
  if row[0]=="solid" and row[1]=="" and nt==24 and total>0:
   # Shoulder gravel is measured in centimetres. There is no visible
   # contribution to distant cascades or a 100 m traffic sight line.
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
   part.visibility_range_end=101.
  if row[0]=="stone" and total>0:
   part.visibility_range_end=188. if nt==60 else 260.
   if nt==60:part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  if row[0] in ["branch","pine","bark"]:
   part.extra_cull_margin=2.
   part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
  chunk.add_child(part)
 assert(p==bytes)
 if Engine.is_editor_hint():chunk.position=Vector3(3.670127,-.74311,277.8708)
 add_child(chunk)
 return chunk

func choose(is_forest:bool):
 var next="pine" if is_forest else "alps"
 wood=is_forest
 if next==course:return
 course=next
 if features:features.choose(wood)
 if benches:benches.visible=not wood
 if grove:grove.choose(wood)
 if massif:massif.choose(wood,quality)
 last_tint=-3.
 for child in blocks.values():child.visible=false
 # The live band still controls visibility. During menu / grid time build
 # one remaining sector per frame, starting with the heaviest features.
 warm_list.clear()
 if not Engine.is_editor_hint():
  for data in atlas[course]:
   if not blocks.has(course+str(int(data[0]))):warm_list.append(data)
  for feature in features.data:
   if not features.cache.has(feature[1]):warm_list.append(String(feature[1]))

func prime():
 while not warm_list.is_empty():
  var job=warm_list.pop_back()
  if job is String:
   if features.cache.has(job):continue
   var root=features.fill(job)
   root.visible=false
   features.cache[job]=root
  else:
   var n=int(job[0])
   var key=course+str(n)
   if blocks.has(key):continue
   var root=_block(n,int(job[1]),job[2])
   root.visible=false
   blocks[key]=root
  return

func drive(s:float,opened:bool,cave:bool,t:float):
 if features:features.drive(s,t,opened)
 if gallery:gallery.drive(cave and not wood,s)
 if grove:grove.drive(s,t)
 if benches and not wood:benches.drive(s,quality)
 var woods:=1. if wood else smoothstep(396.,523.,s)*(1.-smoothstep(1100.,1235.,s))
 var dark:=smoothstep(1647.,1666.,s)*(1.-smoothstep(2144.,2162.,s)) if cave else 0.
 if massif:massif.move(woods,t)
 var tint:=woods-dark
 if absf(tint-last_tint)>.017 or (is_zero_approx(tint) and last_tint!=tint):
  last_tint=tint
  var light:=snappedf(tint,.25)
  if light!=current_light:
   current_light=light
   sky_mat.set_shader_parameter("veil",maxf(0.,light))
   sky_mat.set_shader_parameter("shelter",maxf(0.,-light))
  env.fog_light_color=Color("9cb4cd").lerp(Color("b2c7c9"),woods)
  env.fog_mode=Environment.FOG_MODE_DEPTH if wood else Environment.FOG_MODE_EXPONENTIAL
  # The lower sky seen through a break in the forest must meet the same
  # air column as a far trunk. Otherwise bare white holes flash over lips.
  env.fog_sky_affect=.982 if wood else .27*woods
  env.fog_depth_begin=3.3
  env.fog_depth_end=102. if quality==0 else 94.
  env.fog_depth_curve=.94
  env.fog_density=(.94 if wood else lerpf(.00096,.0084 if quality==0 else .012,woods))
  env.fog_light_energy=.91-.24*woods-.36*dark
  env.volumetric_fog_density=lerpf(.00010,.00335,woods)
  env.tonemap_exposure=(1.105+woods*.31+dark*.23)*exposure_bias
  env.ambient_light_energy=1.01+.19*woods+.21*dark
  sun.light_volumetric_fog_energy=.91+woods*5.2
 var under_cloud=smoothstep(.35,1.54,sin(.032*s+t*.028)+.61*cos(.065*s))*(1.-woods)*smoothstep(39.,104.,s)
 sun.light_energy=(3.32+woods*.28)*(1.-.96*dark)*(1.-.27*under_cloud)
 for data in atlas[course]:
  var n=int(data[0])
  if Engine.is_editor_hint() and abs(n)>120:continue
  var key=course+str(n)
  var show_now=n> s-(164 if wood else 236) and n<s+(193 if wood else 422)
  if n>4400:show_now=absf(s-1905.)<638
  if show_now and not blocks.has(key):blocks[key]=_block(n,int(data[1]),data[2])
  if blocks.has(key):blocks[key].visible=show_now
 for g in gates:g.visible=not opened
