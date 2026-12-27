extends Node3D
## A small sliding window of metal caps. Zero per-frame mesh allocation.
const Toy = preload("res://runtime/effects/toy_mesh.gd")
const Glow = preload("res://runtime/effects/twinkle.gdshader")
const SHADES := [Color("8d3a10"),Color("ff7718"),Color("ffc15d"),Color("ffdf92"),Color("f88827"),Color("191916")]
const RARE := [Color("332991"),Color("1676ce"),Color("39f2e0"),Color("e2feff"),Color("027fc9"),Color("11478c")]
const CONTOUR := [[.49,-.15],[.61,-.10],[.56,.025],[.51,.108],[.47,.133],[.434,.123],[.398,.104]]
const POOL := 14
var bodies: Array[MeshInstance3D] = []
var beams: Array[MeshInstance3D] = []
var stamps: Array[Mesh] = []

func _ready() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE*3.08
	stamps = [_make_cap(false),_make_cap(true)]
	for i in POOL:
		var model := MeshInstance3D.new()
		model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bodies.append(model)
		add_child(model)
		var beam := MeshInstance3D.new()
		beam.mesh = quad
		var mat := ShaderMaterial.new()
		mat.shader = Glow
		beam.material_override = mat
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		beams.append(beam)
		add_child(beam)
	visible = false

func _vertex(i: int,j: int) -> Vector3:
	var theta := TAU*i/36.
	var shape: Array = CONTOUR[j]
	var r: float = shape[0]
	if j<3 and i%2==1: r -= .056 if j<2 else .028
	return Vector3(r*sin(theta),r*cos(theta),shape[1])

func _make_cap(rare: bool) -> ArrayMesh:
	var toy := Toy.new()
	var colors: Array = RARE if rare else SHADES
	toy.smooth(false)
	for j in colors.size():
		toy.paint(colors[j],.63 if j==2 else 1.25 if j==3 else .38,.27)
		for i in 36:
			toy.quad(_vertex(i,j),_vertex(i,j+1),_vertex(i+1,j+1),_vertex(i+1,j))
	toy.paint(colors[5],.56 if rare else .09,.24)
	for i in 36: toy.tri(Vector3(0,0,.115),_vertex(i,6),_vertex(i+1,6))
	if rare:
		toy.paint(Toy.MILK,1.5)
		toy.star(Vector3(0,0,.125),.411,.224)
		toy.paint(Toy.GOLD,.95)
		toy.star(Vector3(0,0,.137),.34,.172)
	else:
		# Two forward chevrons, stamped into the deep enamel centre.
		toy.paint(Color("ffaf50"),1.15,.29)
		for i in 2:
			var v := Vector3(-.272+.229*i,.0,.129)
			var tip := v+Vector3(.158,.0,.0)
			var bar := Vector3(.143,.0,.0)
			var wing := Vector3(.0,.225,.0)
			toy.quad(v+wing,v+wing+bar,tip+bar,tip)
			toy.quad(tip,tip+bar,v-wing+bar,v-wing)
	toy.paint(colors[0],.21)
	for i in 36: toy.tri(Vector3(0,0,-.15),_vertex(i+1,0),_vertex(i,0))
	return toy.finish()

func follow(r,clock: float) -> void:
	var used := 0
	var c: Dictionary = r.me
	for i in range(c.coin,r.caps.coins.size()):
		var p: Dictionary = r.caps.coins[i]
		var d: float = p.s-c.s
		if d>144. or used>=POOL: break
		if c.s>=r.FORK and p.alt!=c.alt and p.s<r.EXIT: continue
		if d<.05: continue
		var body := bodies[used]
		var glow := beams[used]
		var t := clock*2.4+i*1.27
		var size := (1.42 if p.star else 1.)*(1.+smoothstep(14.,90.,d)*.48)*(1.-smoothstep(111.,144.,d))
		var road: Vector3 = r.track.rotation(p.s,p.alt)
		var pos: Vector3 = r.track.pose(p.s,p.u,p.alt,p.height+sin(t*1.7)*.085)
		body.visible = true
		body.mesh = stamps[int(p.star)]
		body.position = pos
		body.rotation = road+Vector3(-.1+.17*sin(t),.52*cos(t),.09*sin(t))
		body.scale = Vector3.ONE*size
		glow.visible = true
		glow.position = pos
		glow.rotation = road
		glow.scale = body.scale
		var mat: ShaderMaterial = glow.material_override
		mat.set_shader_parameter("phase",t)
		mat.set_shader_parameter("star",p.star)
		mat.set_shader_parameter("fade",smoothstep(1.,6.,d))
		used += 1
	for i in range(used,POOL):
		bodies[i].visible = false
		beams[i].visible = false
