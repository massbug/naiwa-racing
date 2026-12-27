extends RefCounted
## Vertex-coloured shapes used to build the track toys and wearable prizes.
## Local front is +Z. All parts of one toy share a single indexed surface.
const PAINT = preload("res://runtime/effects/toy.gdshader")
const MILK := Color("fff7de")
const INK := Color("251935")
const GOLD := Color("ffb619")
const CHERRY := Color("fa384f")
const BLUE := Color("21ded1")
var _surface := SurfaceTool.new()
var _group := 0

func _init() -> void:
	var finish := ShaderMaterial.new()
	finish.shader = PAINT
	_surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	_surface.set_material(finish)
	paint(MILK)

func finish() -> ArrayMesh:
	_surface.generate_normals()
	_surface.index()
	return _surface.commit()

func paint(color: Color,light:=.21,roughness:=.39) -> void:
	_surface.set_color(color.srgb_to_linear())
	_surface.set_uv(Vector2(light,roughness))

func smooth(on:=true) -> void:
	_group += 1
	_surface.set_smooth_group(_group if on else -1)

func tri(a: Vector3,b: Vector3,c: Vector3) -> void:
	_surface.add_vertex(a)
	_surface.add_vertex(b)
	_surface.add_vertex(c)

func quad(a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	tri(a,b,c)
	tri(a,c,d)

func oval(p: Vector3,r: Vector3,n:=16,steps:=8) -> void:
	smooth()
	for i in n:
		var a := TAU*i/n
		var b := TAU*(i+1)/n
		var x := Vector3(cos(a),0,sin(a))
		var y := Vector3(cos(b),0,sin(b))
		for j in steps:
			var u := PI*j/steps
			var v := PI*(j+1)/steps
			var q := p+Vector3.UP*r.y*cos(u)
			var t := p+Vector3.UP*r.y*cos(v)
			var top := r*sin(u)
			var bot := r*sin(v)
			if j>0: tri(q+x*top,q+y*top,t+y*bot)
			if j+1<steps: tri(q+x*top,t+y*bot,t+x*bot)

func rod(start: Vector3,end: Vector3,r: float,top: float=-1.,n:=12) -> void:
	smooth()
	if top<0.: top = r
	var dir := (end-start).normalized()
	var side := dir.cross(Vector3.FORWARD if absf(dir.z)<.94 else Vector3.RIGHT).normalized()
	var up := side.cross(dir)
	for i in n:
		var a := TAU*i/n
		var b := TAU*(i+1)/n
		var x := side*cos(a)+up*sin(a)
		var y := side*cos(b)+up*sin(b)
		quad(start+x*r,start+y*r,end+y*top,end+x*top)
	smooth(false)
	for i in n:
		var a := TAU*i/n
		var b := TAU*(i+1)/n
		var x := side*cos(a)+up*sin(a)
		var y := side*cos(b)+up*sin(b)
		tri(start,start+y*r,start+x*r)
		if top>0.: tri(end,end+x*top,end+y*top)

func star(origin: Vector3,outer: float,inner: float,radians:=0.) -> void:
	for i in 10:
		var a := .2*PI*i+radians
		var b := a+.2*PI
		tri(origin,origin+Vector3(sin(a),cos(a),0)*(outer if i%2==0 else inner),
			origin+Vector3(sin(b),cos(b),0)*(inner if i%2==0 else outer))

func smile(origin: Vector3,size: float) -> void:
	for x in [-1.,1.]:
		paint(INK)
		oval(origin+Vector3(.34*x,.15,0)*size,Vector3(.102,.15,.063)*size,10,6)
		paint(MILK,1.)
		oval(origin+Vector3(.34*x-.022,.2,.057)*size,Vector3.ONE*.033*size,7,4)
		paint(CHERRY,.44)
		oval(origin+Vector3(.49*x,-.085,0)*size,Vector3(.128,.061,.024)*size,10,4)
	paint(INK)
	for i in 7:
		var a := (i-3.5)*.066
		var b := a+.066
		rod(origin+Vector3(a,1.8*a*a-.23,0)*size,origin+Vector3(b,1.8*b*b-.23,0)*size,.04*size,-1,6)
