extends Node3D
## Painted chevrons follow the actual take-off surface. Each launch site
## is one vertex-coloured mesh, including the soft flags outside the rail.
const Toy = preload("res://runtime/effects/toy_mesh.gd")
const Track = preload("res://race/track.gd")
const Ground = preload("res://landscape/contact.gd")
const INK := Color("192745")
const MILK := Color("fff1bf")
const TANGERINE := Color("ff5727")
const GOLD := Color("ffbc11")
const AQUA := Color("0dd4b4")
const OCEAN := Color("124375")
var sites := {}
var course := -1

func prepare(track) -> void:
	course = int(track.forest)
	visible = true
	for n in get_children(): n.hide()
	if sites.has(course): return
	sites[course] = []
	if track.forest:
		for lip in Track.TRAIL_LIPS:
			_install(track,lip[0],0.,false)
	else:
		for ramp in Track.JUMPS:
			_install(track,ramp[0],ramp[1],false)
		_install(track,Track.FORK,4.55,true)

func follow(c: Dictionary) -> void:
	if course<0: return
	for row in sites[course]:
		var ahead: float = row[0]-c.s
		var model: MeshInstance3D = row[1]
		model.visible = ahead> -34 and ahead<202 and (not c.alt or row[0]>=Track.EXIT)

func _install(track,lip: float,u: float,fork: bool) -> void:
	var toy := Toy.new()
	var x: float = signf(u) if u else 1.
	var w: float = track.half_width(lip)
	if fork:
		for i in 4:
			var s := lip-30.+i*7.
			_arrows(toy,track,s,3.48+i*.36,0.,false,true)
		_panel(toy,track,lip-8.,w+.22,true,1.)
		_panel(toy,track,lip-37.,w+.22,true,1.)
	else:
		for i in 3:
			var s := lip-8.9+3.07*i
			_arrows(toy,track,s,u,lip,track.forest,false)
		_panel(toy,track,lip-.86,(w+.16)*x,false,x)
		if track.forest:
			_panel(toy,track,lip-.86,-(w+.16),false,-1.)
		else:
			_panel(toy,track,lip-13.,(w+.16)*x,false,x)
	var n := MeshInstance3D.new()
	n.mesh = toy.finish()
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible = false
	add_child(n)
	sites[course].append([lip,n])

func _painted(track,s: float,u: float,lip: float,woods: bool) -> Vector3:
	var h := Ground.deck(true,s,u,false)+.075 if woods else .078 if lip==0. else .09+Track.RAMP_H*(1.+(s-lip)/Track.RAMP_LEN)
	return track.pose(s,u,false,h)

func _arrows(a: Toy,track,s: float,u: float,lip: float,woods: bool,fork: bool) -> void:
	a.smooth(false)
	# Follow the curved road all the way to the outside tips.
	for side in [-1.,1.]:
		for j in 4:
			var x := float(j)/4.
			var y := float(j+1)/4.
			var w := (1.41 if fork else 1.54)*float(side)
			var h := .87 if woods else 1.1
			var fx := s+1.18-1.47*x
			var fy := s+1.18-1.47*y
			a.paint((AQUA if fork else GOLD) if j<3 else MILK,.58 if woods else .32,.72)
			a.quad(_painted(track,fx,u+x*w,lip,woods),_painted(track,fy,u+y*w,lip,woods),
				_painted(track,fy-h,u+y*w,lip,woods),_painted(track,fx-h,u+x*w,lip,woods))

func _panel(a: Toy,track,s: float,u: float,fork: bool,side: float) -> void:
	var base: Vector3 = track.pose(s,u)
	var face: Basis = Basis(Vector3.UP,track.rotation(s).y-.105*side)
	var up := Vector3.UP
	var front := face.z
	var right := face.x
	var size := .80 if track.forest else 1.0
	var ink := AQUA if fork else GOLD
	var bg := OCEAN if fork else TANGERINE
	var centre := base+up*(2.53*size)+right*side*.46*size
	var pole := base+right*side*.064
	a.paint(INK,.097)
	a.rod(pole-up*.31,pole+up*(3.98*size),.071,.05,8)
	a.paint(ink,.55)
	a.oval(pole+up*(4.*size),Vector3.ONE*.114,10,5)
	var bottom := centre-up*1.49*size
	a.smooth(false)
	for j in 9:
		var low := j*.321*size
		var high := low+.322*size
		var w := right*size*.51
		var pos := bottom+up*low
		var end := bottom+up*high
		a.paint(ink if j==8 else bg,.23)
		a.quad(pos-w,end-w,end+w,pos+w)
		if j<2:
			for k in 4:
				var x := .5*k-1.
				a.paint(INK if (j+k)%2 else MILK,.3)
				a.quad(pos+w*x+front*.018,end+w*x+front*.018,end+w*(x+.501)+front*.018,pos+w*(x+.501)+front*.018)
	# Repeated arrowheads and a split tail are legible at high speed.
	var x_axis := -up if fork else right
	var y_axis := right if fork else up
	for j in 2:
		var tip := centre+front*.033+up*((.90-.67*j)*size)+y_axis*.12*size
		if fork: tip -= right*.005
		a.paint(MILK,.94)
		for k in [-1.,1.]:
			var p: Vector3 = tip+(x_axis*(.364*k)-y_axis*.346)*size
			var thickness := y_axis*.261*size
			a.quad(tip,p,p-thickness,tip-thickness)
	a.paint(bg,.28)
	for k in [-1.,1.]:
		a.tri(bottom,bottom+right*(.51*k)*size,bottom+(right*(.51*k)-up*.315)*size)
