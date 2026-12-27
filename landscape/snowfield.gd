@tool
extends Node3D
## The same analytical field supplies the mesh, the four wheels and flight.
## Geometry is built once. No body nodes or track-wide contact queries.
const Terrain = preload("res://race/terrain.gd")
const Track = preload("res://race/track.gd")
static var survey := Track.new()
var alpine: MeshInstance3D
var roots: Array[MeshInstance3D] = []

static func in_cut(x: float,z: float) -> bool:
	if z> -505 or z< -645 or x>74 or x<10: return false
	survey.setup(false)
	var s := 300.0-(z+562.82)
	var d: Vector3
	var yaw: float
	for i in 4:
		d = Vector3(x,0,z)-survey.pose(s)
		yaw = survey.rotation(s).y
		s -= d.x*sin(yaw)+d.z*cos(yaw)
	var u := d.x*cos(yaw)-d.z*sin(yaw)
	return s>244 and s<399 and u< -6.46 and u> -Terrain.extent(s)-2.6

static func clear_instances(data: PackedFloat32Array,stride: int) -> void:
	for i in range(0,data.size(),stride):
		if in_cut(data[i+3],data[i+11]): data[i+7] -= 24.0

func _ready() -> void:
	survey.setup(false)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(244,397):
		var s := float(i)
		var width := Terrain.extent(s)
		for j in 33:
			var u := -lerpf(6.64,width,j/32.0)
			var h := Terrain.shelf(s,u)
			if j==32: h += 0.34
			_point(st,survey,s,u,h+0.025,Color.WHITE)
		_point(st,survey,s,-width-0.3,-6.0,Color("7990a0"))
		if i>244: _row(st,(i-245)*34,34)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://landscape/snowfield.gdshader")
	mat.set_shader_parameter("weather",preload("res://landscape/materials/weather.png"))
	mat.set_shader_parameter("planks",preload("res://landscape/materials/larch.jpg"))
	alpine = _build(st,mat)
	var trail := Track.new()
	trail.setup(true)
	for root in Terrain.ROOTS:
		st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in 13:
			var s: float = root[0]-4+i*0.5
			for j in 9:
				var u: float = root[1]+(j-4)*0.22
				_point(st,trail,s,u,Terrain.root_height(s,u,root)+0.018,Color("8f6845").lerp(Color("49372b"),(i%3)*0.25))
			if i>0: _row(st,(i-1)*9,9)
		var wood := StandardMaterial3D.new()
		wood.vertex_color_use_as_albedo = true
		wood.cull_mode = BaseMaterial3D.CULL_DISABLED
		roots.append(_build(st,wood))

func _point(st: SurfaceTool,track,s: float,u: float,h: float,color: Color) -> void:
	st.set_color(color)
	st.set_uv(Vector2(s,-u))
	st.set_normal(Vector3.UP)
	st.add_vertex(track.pose(s,u,false,h))

func _row(st: SurfaceTool,start: int,width: int) -> void:
	for i in range(start,start+width-1):
		for k in [i,i+1,i+width,i+1,i+width+1,i+width]: st.add_index(k)

func _build(st: SurfaceTool,mat: Material) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	obj.mesh = st.commit()
	obj.material_override = mat
	obj.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	obj.visible = false
	add_child(obj)
	return obj

func drive(s: float,forest: bool) -> void:
	alpine.visible = not forest and s>12 and s<559
	for i in roots.size():
		roots[i].visible = forest and absf(s-Terrain.ROOTS[i][0])<139
