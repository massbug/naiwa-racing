extends SceneTree
## Convert the Blender extraction to native, self-contained Godot scenes.
## Invocation uses WORKSHOP_OUT and CARS to select the source directory and racers.
const D="res://vehicles/"
const INDUSTRY=["paint","oak","metal","brass","chrome","enamel","tyre","canvas","leather","rope","flag","brake","dial","needle","led","balloon","hair","tail","stitch","plate","wheel","lips"]
const ACTOR=["skin","lids","paw","fur"]
const MATERIAL_TILES={"oak":"oak","metal":"steel","plate":"steel","brass":"steel","chrome":"steel","enamel":"steel","wheel":"steel","canvas":"canvas","leather":"leather","rope":"canvas","flag":"pennant","dial":"dial"}
var payload:PackedByteArray
var materials={}
var source:String
var driver_id=1
var cab:bool
var n=0
var count=0
var shapes=0
func raw(pointer:Array)->PackedByteArray:
	return payload.slice(int(pointer[0]),int(pointer[0]+pointer[1]))
func vec(a:Array)->Vector3:
	return Vector3(a[0],a[1],a[2])
func pose(tm:Array)->Transform3D:
	var b=Basis(vec(tm[0]),vec(tm[1]),vec(tm[2])).transposed()
	return Transform3D(b,Vector3(tm[0][3],tm[1][3],tm[2][3]))
func tile(key):
	var t=load(D+"surfaces/"+key+".png")
	assert(t!=null,"Missing image "+key)
	return t
func mat(finish:String):
	if materials.has(finish):return materials[finish]
	var m=ShaderMaterial.new()
	m.resource_name=finish.capitalize()
	var path="workshop"
	if finish in ACTOR:path="complexion"
	elif finish in ["cornea","glass"]:path="crystal"
	elif finish=="iris":path="iris"
	m.shader=load(D+path+".gdshader")
	assert(m.shader!=null)
	if path=="workshop":
		var kind=INDUSTRY.find(finish)
		assert(kind!=-1,"No shader for "+finish)
		m.set_shader_parameter("kind",kind)
		var tex=MATERIAL_TILES.get(finish,"")
		if tex:
			m.set_shader_parameter("detail",tile(tex))
			if tex in ["oak","steel"]:m.set_shader_parameter("relief",tile(tex+"_n"))
		m.set_shader_parameter("driver",driver_id)
	elif path=="complexion":
		m.set_shader_parameter("kind",ACTOR.find(finish))
	elif path=="crystal":
		m.set_shader_parameter("instrument",finish=="glass")
	elif path=="iris":m.set_shader_parameter("brown",driver_id==3)
	if path in ["workshop","complexion"]:
		m.set_shader_parameter("marks",tile("mist"))
		m.set_shader_parameter("onboard",cab)
	materials[finish]=m
	return m

func chunk(rec:Dictionary,owner:Node3D,parent:Node3D):
	var part=MeshInstance3D.new()
	var mesh=ArrayMesh.new()
	var key=rec.name
	if parent.name==key or parent.has_node(key):key+="_detail"
	part.name=key
	parent.add_child(part)
	part.owner=owner
	part.visible=not rec.hidden
	part.set_meta("finish",rec.finish)
	if rec.has("offset"):
		part.position=vec(rec.offset)
		part.set_meta("shard",true)
	part.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED if rec.shadow and not cab else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if not rec.hidden:n+=1
	var data=rec.arrays
	var arrays=[]
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX]=raw(data.p).to_vector3_array()
	arrays[Mesh.ARRAY_NORMAL]=raw(data.n).to_vector3_array()
	arrays[Mesh.ARRAY_COLOR]=raw(data.color).to_color_array()
	arrays[Mesh.ARRAY_TEX_UV]=raw(data.uv).to_vector2_array()
	arrays[Mesh.ARRAY_TEX_UV2]=raw(data.uv2).to_vector2_array()
	arrays[Mesh.ARRAY_INDEX]=raw(data.t).to_int32_array()
	if data.has("joints"):
		arrays[Mesh.ARRAY_BONES]=raw(data.joints).to_int32_array()
		arrays[Mesh.ARRAY_WEIGHTS]=raw(data.weights).to_float32_array()
		part.skeleton=NodePath("..")
		part.skin=parent.create_skin_from_rest_transforms()
		part.extra_cull_margin=1.14
	elif rec.finish in ["flag","tail","hair","fur","balloon"]:part.extra_cull_margin=.44
	if not rec.hidden:count+=arrays[Mesh.ARRAY_INDEX].size()/3
	var blends:Array[Array]=[]
	mesh.blend_shape_mode=Mesh.BLEND_SHAPE_MODE_NORMALIZED
	for label in rec.shapes:
		var row=[]
		row.resize(Mesh.ARRAY_MAX)
		row[Mesh.ARRAY_VERTEX]=raw(data["morphed_"+label]).to_vector3_array()
		row[Mesh.ARRAY_NORMAL]=raw(data["normal_"+label]).to_vector3_array()
		mesh.add_blend_shape(label)
		blends.append(row)
		shapes+=1
	var lods:Dictionary={}
	for k in rec.lod:
		lods[float(k)]=raw(rec.lod[k]).to_int32_array()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays,blends,lods)
	assert(mesh.get_surface_count()==1,"Bad surface "+key)
	mesh.surface_set_material(0,mat(rec.finish))
	mesh.resource_name=key
	part.mesh=mesh
	if rec.finish in ["cornea","iris","lids","lips"] and not cab:
		part.visibility_range_end=48.
		part.visibility_range_end_margin=2.
	if rec.finish in ["stitch","rope"] and not cab:
		part.visibility_range_end=40.
		part.visibility_range_end_margin=2.
	if rec.finish in ["dial","needle","led","glass","lids","iris","lips","cornea","hair","fur","stitch","skin"]:return
	if rec.finish=="tyre" and parent.has_meta("base"):part.set_meta("caster",true)
	if rec.finish=="tyre" and parent.name=="Tyre":part.set_meta("rolling",true)

func model(spec:Dictionary,root:Node3D=null,parent:Node3D=null):
	var o:Node3D=Skeleton3D.new() if spec.has("joints") else Node3D.new()
	o.name=spec.name
	if parent:
		parent.add_child(o)
		o.owner=root
	else:root=o
	o.transform=pose(spec.xform)
	o.visible=not spec.hidden
	for k in spec.meta:o.set_meta(k,vec(spec.meta[k]) if k=="anchor" else spec.meta[k])
	var attachment:BoneAttachment3D
	if spec.has("joints"):
		for item in spec.joints:
			var j=o.add_bone(item.name)
			o.set_bone_parent(j,int(item.parent))
			o.set_bone_rest(j,Transform3D(Basis.IDENTITY,vec(item.rest)))
			o.reset_bone_pose(j)
		attachment=BoneAttachment3D.new()
		attachment.name="Face"
		o.add_child(attachment)
		attachment.owner=root
		attachment.bone_idx=2
		attachment.bone_name="Head"
	for c in spec.children:
		model(c,root,attachment if c.name=="FacePivot" else o)
	for part in spec.parts:chunk(part,root,o)
	return o
func _initialize():
	source=OS.get_environment("WORKSHOP_OUT")
	var kinds:=OS.get_environment("MODELS")
	if kinds.is_empty():kinds="Chassis,Dash"
	if "Salvage" in kinds:DirAccess.make_dir_recursive_absolute(D+"salvage")
	for i in OS.get_environment("CARS").split(","):
		driver_id=int(i)
		for code in kinds.split(","):
			cab=code=="Dash"
			n=0
			shapes=0
			count=0
			materials.clear()
			var label=code+i
			payload=FileAccess.get_file_as_bytes(source+"/"+label+".bin")
			var spec=JSON.parse_string(FileAccess.get_file_as_string(source+"/"+label+".packed.json"))
			print("Installing ",label)
			var root_node=model(spec)
			var scene=PackedScene.new()
			assert(scene.pack(root_node)==OK)
			var path=D+("salvage/" if code=="Salvage" else "")+label+".scn"
			assert(ResourceSaver.save(scene,path,ResourceSaver.FLAG_COMPRESS)==OK)
			print(path, " mesh instances=",n," triangles=",count," morphs=",shapes)
			root_node.free()
	quit()
