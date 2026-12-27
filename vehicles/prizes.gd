extends BoneAttachment3D
## All rewards are geometry attached to the original animated Head joint.
## The five rest offsets are fitted to the crown (including the bob cut).
const Toy = preload("res://runtime/effects/toy_mesh.gd")
const HEIGHTS := [.427,.536,.497,.805,.54]
const SIZES := [.84,1.,.98,1.2,1.19]
const GOLD := Color("ffb119")
const LEMON := Color("ffdc51")
const CORAL := Color("fa374c")
const TEAL := Color("03d7b0")
const BASE := Color("252150")
const MILK := Color("fff0bf")
var worn := 0
var driver := 0
var badge: MeshInstance3D
var rotor: MeshInstance3D
var models := {}

func bind(skeleton: Skeleton3D,id: int) -> void:
	driver = id
	skeleton.add_child(self)
	bone_name = "Head"
	badge = MeshInstance3D.new()
	badge.name = "Reward"
	add_child(badge)
	badge.position = Vector3(0,HEIGHTS[id],-.026)
	badge.rotation = Vector3(-.025,PI,.096 if id%2==0 else -.093)
	badge.scale = Vector3.ONE*SIZES[id]
	rotor = MeshInstance3D.new()
	badge.add_child(rotor)
	rotor.position = Vector3(0,.318,0)
	badge.hide()

func wear(id: int) -> void:
	if worn==id: return
	worn = id
	badge.visible = id!=0
	if id==0: return
	if not models.has(id):
		var a := Toy.new()
		match id:
			1: _soda(a)
			2: orange(a)
			3: _propeller(a)
			4: _cream(a)
			5: _pirate(a)
			6: _crown(a)
		models[id] = a.finish()
	badge.mesh = models[id]
	rotor.visible = id==3

func animate(t: float,speed: float) -> void:
	if worn==3: rotor.rotation.y = fmod(t*8.,TAU)+speed*.24

static func _berry(a: Toy,p: Vector3,r: float) -> void:
	a.paint(CORAL,.27,.28)
	a.oval(p,Vector3.ONE*r)
	a.paint(Color("457732"))
	a.rod(p+Vector3.UP*r*.67,p+Vector3(.91,1.87,0)*r,r*.112)
	a.paint(Color("aff53b"))
	a.oval(p+Vector3(1.39,1.67,0)*r,Vector3(.8,.23,.45)*r,10,5)
	a.paint(MILK,.8)
	a.oval(p+Vector3(.41,.49,.74)*r,Vector3.ONE*r*.175,7,4)

static func _soda(a: Toy) -> void:
	a.paint(CORAL,.36)
	a.rod(Vector3(0,-.055,0),Vector3(0,.245,0),.133,.168,28)
	a.paint(MILK)
	for z in [-1.,1.]:
		a.oval(Vector3(0,.115,.151*z),Vector3(.088,.092,.016),18)
		a.paint(CORAL,.62)
		a.star(Vector3(0,.115,.171*z),.07,.035)
		a.paint(MILK)
	a.rod(Vector3(0,.24,0),Vector3(0,.275,0),.187,.182,28)
	a.paint(TEAL)
	a.rod(Vector3(0,.275,0),Vector3(0,.312,0),.16,.14,24)
	for i in 6:
		a.paint(CORAL if i%2 else MILK)
		a.rod(Vector3(-.054-.011*i,.31+.033*i,0),Vector3(-.065-.011*i,.343+.033*i,0),.021)
	_berry(a,Vector3(.067,.356,-.011),.072)

static func orange(a: Toy) -> void:
	a.paint(Color("ff750c"),.44,.4)
	a.oval(Vector3(0,.09,0),Vector3(.242,.206,.242),28,16)
	a.smile(Vector3(0,.099,.228),.166)
	a.paint(Color("fdda58"),.67)
	for j in 14:
		var theta := j*TAU/14
		var p := Vector3(sin(theta)*.212,.174+sin(j*1.3)*.014,cos(theta)*.212)
		a.oval(p,Vector3.ONE*.013,6,4)
	a.paint(Color("438632"))
	a.rod(Vector3(0,.266,0),Vector3(.01,.38,0),.022,.016)
	a.paint(Color("83e12c"),.28)
	a.oval(Vector3(.092,.345,0),Vector3(.117,.035,.071))
	a.paint(Color("4eb335"))
	a.oval(Vector3(-.06,.324,0),Vector3(.09,.024,.061))

func _propeller(a: Toy) -> void:
	a.paint(Color("2270e7"))
	a.oval(Vector3(0,-.059,0),Vector3(.279,.268,.274),24,12)
	a.paint(LEMON)
	a.oval(Vector3(0,.009,.207),Vector3(.264,.029,.192))
	a.rod(Vector3(0,-.042,0),Vector3(0,.011,0),.283,.279,28)
	a.paint(CORAL)
	a.oval(Vector3(0,.196,0),Vector3(.073,.037,.073))
	a.rod(Vector3(0,.21,0),Vector3(0,.325,0),.019)
	a.paint(MILK,.61)
	a.star(Vector3(0,.085,.253),.076,.036)
	var b := Toy.new()
	b.paint(LEMON)
	b.oval(Vector3.ZERO,Vector3.ONE*.054)
	for side in [-1.,1.]:
		b.paint(CORAL)
		b.oval(Vector3(side*.147,0,0),Vector3(.163,.018,.052))
		b.paint(MILK)
		b.oval(Vector3(side*.25,.002,0),Vector3(.026,.019,.044))
	rotor.mesh = b.finish()

static func _cream(a: Toy) -> void:
	a.paint(Color("cb700c"))
	a.rod(Vector3(0,-.067,0),Vector3(0,.135,0),.115,.177,22)
	a.paint(LEMON)
	for j in 14:
		var x := TAU*j/14
		for dir in [-1.,1.]:
			for k in 3:
				var y: float = x+.257*k*dir
				var z: float = y+.257*dir
				a.rod(Vector3(sin(y)*(.127+.016*k),-.036+k*.056,cos(y)*(.127+.016*k)),
					Vector3(sin(z)*(.143+.016*k),.02+k*.056,cos(z)*(.143+.016*k)),.006,-1,5)
	a.paint(Color("ff8eae"))
	a.oval(Vector3(0,.20,0),Vector3.ONE*.191,24,12)
	for j in 9:
		var x := TAU*j/9
		a.oval(Vector3(.149*sin(x),.161,.149*cos(x)),Vector3.ONE*.057,10,6)
	a.paint(MILK)
	a.oval(Vector3(0,.342,0),Vector3(.14,.117,.14))
	_berry(a,Vector3(.025,.474,0),.066)
	for i in 12:
		var dir := Vector3(sin(TAU*i/12),0,cos(TAU*i/12))
		var p := Vector3.UP*(.263+.029*sin(i*2.))+.18*dir
		a.paint(TEAL if i%2==0 else LEMON)
		a.rod(p,p+Vector3(.014,.028,0),.013,-1,6)

static func _pirate(a: Toy) -> void:
	a.paint(BASE)
	a.oval(Vector3(0,.026,-.045),Vector3(.278,.224,.238),24,12)
	a.oval(Vector3(0,.001,0),Vector3(.388,.062,.283),26,10)
	a.paint(CORAL)
	a.rod(Vector3(0,-.069,0),Vector3(0,.013,0),.24,.26,24)
	for s in [-1.,1.]:
		for i in 20:
			var x := (i-10)*.038
			var y := x+.038
			var p := Vector3(x,.31-.214*smoothstep(.03,.33,absf(x)),s*(.206-x*x*.66))
			var q := Vector3(y,.31-.214*smoothstep(.03,.33,absf(y)),s*(.206-y*y*.66))
			a.paint(BASE)
			a.quad(Vector3(p.x,.01,p.z),p,q,Vector3(q.x,.01,q.z))
			a.paint(GOLD,.4)
			a.rod(p,q,.021,-1,7)
		a.paint(MILK,.66)
		a.star(Vector3(0,.156,.22*s),.114,.062)
		a.paint(GOLD)
		a.star(Vector3(0,.156,.23*s),.076,.04)

static func _crown(a: Toy) -> void:
	a.paint(GOLD,.41,.22)
	a.rod(Vector3(0,-.054,0),Vector3(0,.091,0),.211,.24,28)
	a.paint(CORAL)
	a.rod(Vector3(0,.0,0),Vector3(0,.072,0),.232,.246,28)
	a.paint(LEMON)
	a.rod(Vector3(0,.067,0),Vector3(0,.104,0),.25,.258,28)
	for i in 8:
		var t := TAU*i/8
		var high := i%2==0
		var tip := Vector3(.296*sin(t),.38 if high else .316,.296*cos(t))
		var dir := Vector3(sin(t),0,cos(t))
		var p := Vector3(sin(t-PI/8)*.251,.097,cos(t-PI/8)*.251)
		var q := Vector3(sin(t+PI/8)*.251,.097,cos(t+PI/8)*.251)
		a.paint(GOLD if high else LEMON,.48,.23)
		a.tri(p,tip,q)
		a.rod(p,tip,.011,-1,7)
		a.rod(q,tip,.011,-1,7)
		a.paint(LEMON,.62)
		a.oval(tip,Vector3.ONE*.039,9,6)
		a.paint(CORAL if high else TEAL,.55,.24)
		a.oval(dir*.255+Vector3.UP*.156,Vector3(.038,.058,.038),8,5)
