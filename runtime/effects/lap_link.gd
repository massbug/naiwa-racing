extends Node3D
## A single covered timing straight shared by the bottom and top of the descent.
## Local -Z is forward. Only its road transform changes at the split.
const Toy = preload("res://runtime/effects/toy_mesh.gd")
const HALF := 16.
const WIDTH := 6.82
const ROOF := 4.04
const INK := Color("132231")
const STEEL := Color("314453")
const ORANGE := Color("ff631d")
const MINT := Color("53f4db")
const WHITE := Color("fff1d2")
const VIEWS := [
	preload("res://runtime/effects/link0.jpg"), preload("res://runtime/effects/link1.jpg"),
	preload("res://runtime/effects/link2.jpg"), preload("res://runtime/effects/link3.jpg"),
	preload("res://runtime/effects/link4.jpg"), preload("res://runtime/effects/link5.jpg"),
	preload("res://runtime/effects/link6.jpg"), preload("res://runtime/effects/link7.jpg")
]
var windows: Array[ShaderMaterial] = []
var view := -1

func _ready() -> void:
	visible = false
	var shell := MeshInstance3D.new()
	var kit := Toy.new()
	kit.smooth(false)
	kit.paint(INK,.46,.82)
	kit.quad(Vector3(-WIDTH,ROOF,HALF),Vector3(WIDTH,ROOF,HALF),
			Vector3(WIDTH,ROOF,-HALF),Vector3(-WIDTH,ROOF,-HALF))
	for side in [-1.,1.]:
		var x: float = side*WIDTH
		kit.paint(STEEL,.41,.83)
		kit.quad(Vector3(x,-.6,HALF),Vector3(x,ROOF,HALF),Vector3(x,ROOF,-HALF),Vector3(x,-.6,-HALF))
		for k in 8:
			var z := HALF-4.*k
			kit.paint(INK,.27,.82)
			_panel(kit,x*.998,z,z-3.91,.37,3.6)
			kit.paint(ORANGE,1.1)
			_panel(kit,x*.996,z,z-3.88,.28,.49)
			kit.paint(WHITE,1.9)
			_panel(kit,x*.996,z,z-3.4,3.62,3.77)
			for n in 3:
				var tip := Vector3(.993*x,1.96,z-1.42-n*.83)
				var back := Vector3.BACK*.41
				var wing := Vector3.UP*.83
				var tail := tip+Vector3.BACK*.61
				kit.paint(MINT if k>=4 else ORANGE,1.32)
				kit.quad(tip,tip+back,tail+wing+back,tail+wing)
				kit.quad(tip,tip+back,tail-wing+back,tail-wing)
			kit.paint(WHITE,2.05)
			var light := Vector3(side*3.72,ROOF-.032,z-.36)
			kit.quad(light,light+Vector3.RIGHT*.28,light+Vector3.RIGHT*.28+Vector3.FORWARD*2.82,light+Vector3.FORWARD*2.82)
		# A narrow timing strip joins the two road surfaces.
		kit.paint(MINT,1.23)
		kit.quad(Vector3(x*.96,.044,-8),Vector3(x*.938,.044,-8),
				Vector3(x*.938,.044,8),Vector3(x*.96,.044,8))
	# Match the timing mat on both sides of the coordinate change.
	kit.paint(INK,.64,.86)
	_strip(kit,-1.46,1.46,.045)
	kit.paint(WHITE,.91)
	for edge in [-1.31,1.12]: _strip(kit,edge,edge+.19,.055)
	kit.paint(MINT,1.18)
	_strip(kit,-.06,.06,.055)
	_header(kit)
	shell.mesh = kit.finish()
	add_child(shell)
	# Only the distant view is baked. Keep actual 3D cars in front of it.
	var opening := QuadMesh.new()
	opening.size = Vector2(WIDTH*2.,ROOF+1.)
	for side in [-1.,1.]:
		var end := MeshInstance3D.new()
		end.mesh = opening
		var screen := ShaderMaterial.new()
		screen.shader = preload("res://runtime/effects/lap_exit.gdshader")
		windows.append(screen)
		end.material_override = screen
		end.position = Vector3(0.,(ROOF-1.)*.5,side*HALF)
		end.rotation.y = PI if side>0. else 0.
		end.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(end)

func _panel(kit: Toy,x: float,a: float,b: float,low: float,high: float) -> void:
	kit.quad(Vector3(x,low,a),Vector3(x,high,a),Vector3(x,high,b),Vector3(x,low,b))

func _strip(kit: Toy,a: float,b: float,y: float) -> void:
	kit.quad(Vector3(-WIDTH,y,a),Vector3(WIDTH,y,a),Vector3(WIDTH,y,b),Vector3(-WIDTH,y,b))

func _sign(kit: Toy,x: float,y: float,w: float,h: float,z: float) -> void:
	var a := Vector3(x,y,z)
	kit.quad(a,a+Vector3.UP*h,a+Vector3(w,h,0.),a+Vector3.RIGHT*w)

func _header(kit: Toy) -> void:
	kit.paint(INK,.52)
	_sign(kit,-7.16,ROOF,14.32,1.88,HALF)
	kit.paint(ORANGE,1.15)
	_sign(kit,-7.16,ROOF,14.32,.12,HALF+.02)
	for side in [-1.,1.]:
		var x: float = WIDTH*side-.2
		_sign(kit,x,-.4,.4,ROOF+.4,HALF+.02)
		for j in 6:
			var a := Vector3(side*(2.88+j*.64),ROOF+.27,HALF+.02)
			var b := a+Vector3.RIGHT*.29
			var lean := Vector3(-side*.53,1.39,0.)
			kit.quad(a,b,b+lean,a+lean)
	# Stencilled LAP 2 fascia covers the usual finish banner on lap one.
	var glyphs := [[4,4,4,4,7],[7,5,7,5,5],[7,5,7,4,4],[7,1,7,4,7]]
	for j in glyphs.size():
		kit.paint(MINT if j==3 else WHITE,1.31)
		for y in 5:
			for x in 3:
				if glyphs[j][y] & (4>>x):
					_sign(kit,(-8.+j*4+x+int(j==3))*.265,ROOF+.37+(4-y)*.265,.265,.265,HALF+.03)

func follow(r,dusk: bool) -> void:
	var c: Dictionary = r.me
	var offset: float = c.s-r.L if c.lap==1 else c.s
	visible = r.laps==2 and absf(offset)<260.
	if not visible: return
	var centre: float = r.L if c.lap==1 else 0.
	transform = Transform3D(Basis.from_euler(r.track.rotation(centre)),r.track.pose(centre))
	var index := int(r.forest)*4+int(dusk)*2
	if view!=index:
		view = index
		for i in 2: windows[i].set_shader_parameter("route",VIEWS[view+i])
	windows[0].set_shader_parameter("cover",1.-smoothstep(1.,12.,offset))
	windows[1].set_shader_parameter("cover",smoothstep(-12.,-1.,offset))
