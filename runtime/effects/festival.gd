extends Node3D
## Shared vertex-coloured meshes. The pole spacing and balloon positions
## are in track metres. Motion follows race time, including pause and reset.
const CREAM := Color("fff7e5")
const CORAL := Color("fa5722")
const GOLD := Color("ffa348")
const AQUA := Color("225572")
const DARK := Color("19212a")
const RALLY := [CORAL,CREAM,DARK,CORAL,CREAM,DARK]
const SKY := [
	# chainage, lateral offset, height, scale, envelope
	[218,-89,18,1.24,0],[262,-72,26,.99,1],[273,-127,49,.79,2],
	[343,26,33,1.17,1],[432,0,45,.7,2],
	[1490,-79,34,1.18,2],[1550,-41,59,.93,1],[1492,-119,54,.86,0],
	[1730,-22,36,1.11,1],[1918,-37,45,.9,2],[2030,-15,21,1.,0],
	[2418,35,46,.96,2],[2460,-23,34,1.09,0],[2504,25,47,.87,1]
]
# Cross the trail well *before* the lips so ropes cannot intersect a jump.
const WOODS := [39,106,324,563,820,1098,1346,1518,1852,2158,2370]
const PASS := [62,461,535,794,902,1010,1187,1562,1830,2204,2352]
var _balloons: Array[MeshInstance3D] = []
var _lanterns: Array[MeshInstance3D] = []
var _strings: Array[MeshInstance3D] = []
var _surface := SurfaceTool.new()
var _mat := ShaderMaterial.new()

func _ready() -> void:
	_mat.shader = preload("res://runtime/effects/festival.gdshader")
	# The bulbs are drawn in the same surface as the unlit spans of wire.
	var garland := _garland()
	for i in maxi(WOODS.size(),PASS.size()):
		_strings.append(_instance(garland))
	var pair := _lantern_pair()
	for i in WOODS.size():
		for j in 3: _lanterns.append(_instance(pair))
	var envelopes := [_balloon(0),_balloon(1),_balloon(2)]
	for row in SKY:
		var node := _instance(envelopes[row[4]])
		node.scale = Vector3.ONE*row[3]
		_balloons.append(node)

func _instance(geo: Mesh) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = geo
	node.visible = false
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: Color) -> void:
	_surface.set_color(tint.srgb_to_linear())
	for p in [a,b,c,a,c,d]: _surface.add_vertex(p)

func _line(a: Vector3,b: Vector3,r: float,col: Color) -> void:
	var v := (a-b).normalized()
	var x := v.cross(Vector3.FORWARD).normalized()*r
	var y := v.cross(x)
	_quad(a+x,b+x,b-x,a-x,col)
	_quad(a+y,b+y,b-y,a-y,col)

func _orb(centre: Vector3,scale3: Vector3,tint: Color,sides:=10) -> void:
	for j in 6:
		var a := PI*j/6.
		var b := PI*(j+1)/6.
		for i in sides:
			var theta := TAU*i/sides
			var phi := TAU*(i+1)/sides
			var u := Vector3(cos(theta),0,sin(theta))
			var v := Vector3(cos(phi),0,sin(phi))
			_quad(centre+scale3*(u*sin(a)+Vector3.UP*cos(a)),centre+scale3*(v*sin(a)+Vector3.UP*cos(a)),
				centre+scale3*(v*sin(b)+Vector3.UP*cos(b)),centre+scale3*(u*sin(b)+Vector3.UP*cos(b)),tint)

func _begin() -> void:
	_surface.clear()
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_material(_mat)
	_surface.set_smooth_group(-1)
	_surface.set_uv(Vector2.ZERO)

func _end() -> Mesh:
	_surface.generate_normals()
	_surface.index()
	return _surface.commit()

func _rib(i: int,h: float,r: float) -> Vector3:
	var t := TAU*i/48.
	return Vector3(sin(t),0.,cos(t))*r*(.988-.012*cos(i*PI))+Vector3.UP*h

func _balloon(style: int) -> Mesh:
	_begin()
	var widths := [.95,1.1,1.46,2.83,4.25,5.26,5.72,5.86,5.78,5.25,4.52,3.4,2.,.01]
	var main: Color = [CORAL,DARK,AQUA][style]
	_surface.set_smooth_group(0)
	_surface.set_uv(Vector2(.103,0))
	for j in widths.size()-1:
		var y := float(j)-7.
		for i in 48:
			var tint := main
			# Six sewn gores per colour block. Staggered diamonds along
			# the equator distinguish the three flights from below.
			var gore := i/2
			var panel := (gore+j/3)%6
			if j<=1: tint = DARK
			elif j in [2,12]: tint = CORAL
			elif j in [4,10]: tint = CREAM if style!=0 else DARK
			elif style==0:
				if gore%6<=1: tint = CREAM
				elif gore%6==5: tint = DARK
			elif style==1:
				if (gore%6==0 and j>5 and j<9) or gore%6==1: tint = CORAL
				elif gore%6>=4: tint = CREAM
			else:
				if panel<=1: tint = CREAM
				elif panel==2: tint = GOLD
			if i%2==0: tint = tint.darkened(.09)
			_quad(_rib(i,y,widths[j]),_rib(i+1,y,widths[j]),_rib(i+1,y+1.,widths[j+1]),_rib(i,y+1.,widths[j+1]),tint)
	for x in [-.66,.66]:
		for z in [-.66,.66]:
			_line(Vector3(x,-6.9,z),Vector3(x,-9.1,z),.052,DARK)
	_orb(Vector3(0,-9.41,0),Vector3(1.13,.86,1.13),Color("a05525"),8)
	_orb(Vector3(0,-8.93,0),Vector3(1.24,.23,1.24),DARK,8)
	_surface.set_uv(Vector2(6.,0))
	_orb(Vector3(0,-8.12,0),Vector3(.35,.62,.35),GOLD,8)
	return _end()

func _wire(x: float) -> Vector3:
	return Vector3(x,6.78+.022*x*x,.38*cos(.17*x))

func _garland() -> Mesh:
	_begin()
	for side in [-1.,1.]:
		_line(Vector3(9.*side,-2,0),_wire(9.*side),.077,DARK)
	for i in 32:
		var x := (i-16)*.5625
		var a := _wire(x)
		var b := _wire(x+.5625)
		_line(a,b,.023,DARK)
		if i%2:
			var drop := Vector3(0,-.39 if i%4==1 else -.68,.01)
			_line(a,a+drop,.021,DARK)
			_surface.set_uv(Vector2(6.1,0))
			_orb(a+drop,Vector3(.153,.216,.153),Color("ffba5c"),6)
			_surface.set_uv(Vector2.ZERO)
		else:
			var v := (a+b)*.5+Vector3(0,-.7,.09)
			_surface.set_uv(Vector2(.16,0))
			_surface.set_color(RALLY[(i/2)%6].srgb_to_linear())
			for p in [a,b,v]: _surface.add_vertex(p)
			_surface.set_uv(Vector2.ZERO)
	return _end()

func _lantern_pair() -> Mesh:
	_begin()
	for side in [-1.,1.]:
		var foot := Vector3(4.48*side,0,0)
		var centre := foot+Vector3(-.6*side,1.95,0)
		var arm := centre+Vector3(0,.82,0)
		_line(foot-Vector3.UP*.61,foot+Vector3.UP*2.88,.064,DARK)
		_line(foot+Vector3.UP*2.77,arm,.055,DARK)
		_line(arm,centre,.029,DARK)
		for j in [-1,1]: _orb(centre+Vector3.UP*j*.31,Vector3(.19,.074,.19),DARK,6)
		_surface.set_uv(Vector2(3.1,0))
		_orb(centre,Vector3(.243,.337,.243),Color("ff9c45"),8)
		_surface.set_uv(Vector2.ZERO)
		_line(centre-Vector3.UP*.35,centre-Vector3.UP*.67,.035,CORAL)
	return _end()

func follow(r,t: float) -> void:
	var s: float = r.me.s
	var track = r.track
	var positions: Array = WOODS if r.forest else PASS
	for i in _strings.size():
		var node := _strings[i]
		node.visible = i<positions.size() and absf(positions[i]-s)<(130. if r.forest else 450.) and not r.me.alt
		if not node.visible: continue
		var station: float = positions[i]
		node.position = track.pose(station,0.)
		node.rotation.y = track.rotation(station).y
	for i in _lanterns.size():
		var node := _lanterns[i]
		var station: float = WOODS[i/3]+9.+(i%3)*13.
		node.visible = r.forest and station>100 and station<2300 and absf(station-s)<127.
		if node.visible:
			node.position = track.pose(station,0.)
			node.rotation.y = track.rotation(station).y
	for i in _balloons.size():
		var node := _balloons[i]
		var row: Array = SKY[i]
		node.visible = not r.forest and absf(row[0]-s)<720.
		if node.visible:
			var phase := t*.48+i*2.89
			node.position = track.pose(row[0],row[1]+sin(phase*.71)*2.,false,row[2]+sin(phase)*.94)
			node.rotation = Vector3(.028*sin(phase),track.rotation(row[0]).y*.46-.12+.19*sin(phase*.27),.054*cos(phase))
