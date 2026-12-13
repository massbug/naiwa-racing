extends Node3D
## Camera-relative dashboard. Arms aim from the two anchors on the handlebars
## toward independently moving shoulders. Scale follows vertical field of view.
const SEATS=[preload("Dash0.scn"),preload("Dash1.scn"),preload("Dash2.scn"),preload("Dash3.scn"),preload("Dash4.scn")]
const Patina=preload("patina.gd")
var surfaces:=Patina.new()
var index:int
var parts:Dictionary={}
var dash:Node3D
var camera:Camera3D
var turn:=0.
var gas:=0.
var stop:=0.
var speed:=0.
var bubbles:MeshInstance3D
var loadout:Array=[]

func _remember(branch:Node3D):
	parts[String(branch.name)]=branch
	surfaces.scan(branch)
	if branch.has_meta("soda"):loadout.append([branch,branch.transform,float(branch.get_meta("soda"))])
	for child in branch.get_children():
		_remember(child)

func setup(idx:int):
	surfaces.reset()
	loadout.clear()
	if dash:
		remove_child(dash)
		dash.queue_free()
		parts.clear()
		turn=0.
		gas=0.
		stop=0.
		speed=0.
	camera=get_parent() as Camera3D
	index=idx
	bubbles=null
	dash=SEATS[idx].instantiate()
	add_child(dash)
	_remember(dash)
	bubbles=parts.get("Latex",null)
	update_car({},0.,0.)

func update_car(c:Dictionary,t:float,dt:float):
	surfaces.age(c,dt)
	var d:Dictionary=c.get("drive",{})
	var body:Dictionary=d.get("body",{})
	var grip:=float(c.get("steer",d.get("steer",0)))
	var arc:=float(body.get("arc",d.get("arc",0)))
	var sub:=minf(dt,.075)
	var response:=1.-exp(-sub*15.)
	turn=lerpf(turn,grip+.43*arc*(1.-absf(grip)),response)
	gas=lerpf(gas,float(d.get("throttle",0)),response)
	stop=lerpf(stop,float(d.get("brake",0)),response)
	speed=lerpf(speed,float(c.get("v",d.get("speed",0))),1.-exp(-sub*8.))
	var boost:=clampf(float(d.get("boost",c.get("nitro",0))),0.,1.)
	var accel:=float(d.get("accel",0))
	var slide:=float(c.get("slide",d.get("slide",0)))
	var land:=float(c.get("land",d.get("land",0)))
	var air:=1. if c.get("air",false) else 0.
	var salvo:=float(c.get("salvo",d.get("salvo",0)))
	var rect:=get_viewport().get_visible_rect().size
	var f:=tan(deg_to_rad(camera.fov if camera else 75.)*.5)
	var fit:=clampf(rect.x/maxf(1.,rect.y)/1.18,.405,1.)
	var unit:=fit*f/.767
	var impact:=sin((.34-land)*19.)*minf(1.,land*4.) if land>0 else 0.
	var jitter:=(1.-air)*minf(1.,speed/37.)*(.0016*sin(36.*t)+.0011*sin(58.*t))
	var lean:=gas*.008+accel*.006-stop*.017+boost*.009
	var roll:=float(body.get("lean",.155*turn))
	var dip:=float(body.get("pitch",air*.041-impact*.105))
	var comp:=float(body.get("compression",impact*.12))
	var look:=float(body.get("look",turn*.085))
	dash.rotation=Vector3(.59*dip+.093*comp+.027*stop,-.26*look,.47*roll-.032*turn-.028*slide)
	dash.scale=Vector3(unit,unit,fit)
	dash.position=Vector3(-unit*(.026*turn+.093*look),f*(-.289/.767+.079*(1.-fit))+unit*(jitter-.022*impact+.009*air+lean*.5+.089*dip+.063*comp+.11*roll*roll),-.51+.047*comp-.021*air+.012*stop+.007*gas)
	if bubbles:bubbles.set_instance_shader_parameter("response",Vector4(t,minf(1.,speed*.032),turn,impact))
	for item in loadout:
		var can:Node3D=item[0]
		var rest:Transform3D=item[1]
		var phase:float=t*(16.4+item[2]*.371)+item[2]*1.751
		var shake:=minf(1.,speed*.033)*(.28+.64*absf(turn))+.35*absf(impact)
		var wobble:=Vector3(.042*gas-.072*stop+.071*impact,.052*sin(.47*phase)*shake,.09*turn+.033*sin(phase)*shake)
		can.transform=Transform3D(Basis.from_euler(wobble)*rest.basis,rest.origin+Vector3(-.011*turn,.004*shake*absf(sin(phase)),.009*gas-.012*stop))
	var cargo:Node3D=parts["Cargo"]
	cargo.rotation.x=.017*sin(6.*t)+.024*boost if index==3 else (jitter*4. if index==2 else 0.)
	cargo.position.z=.024*maxf(0.,sin((1.81-salvo)*30.8)) if index==1 and salvo>.55 else 0.
	var bar:Node3D=parts["Handlebar"]
	bar.position.z=-lean
	bar.rotation=Vector3(0,0,-.465*turn) if index==1 else Vector3(.075*gas-.13*stop,-.177*turn,-.055*turn)
	var frame:Transform3D=parts["Frame"].global_transform.affine_inverse()
	for side in [-1,1]:
		if parts.has("Lever%d"%side): parts["Lever%d"%side].rotation.y=-side*stop*.275
		var palm:Node3D=parts["Palm%d"%side]
		var arm:Node3D=parts["Arm%d"%side]
		palm.rotation.x=(.19 if side==1 else .075)*gas-.213*stop
		palm.scale.y=1.-.053*stop
		# Use the actual moving wrist, including the palm's grip rotation.
		arm.position=frame*(palm.global_transform*Vector3(0.,.012,.033))
		var shoulder:=Vector3(.392*side+.015*turn,-.224+.038*air-.124*comp-side*.078*roll,.375-.063*comp-.025*stop)
		arm.quaternion=Quaternion(Vector3.BACK,(shoulder-arm.position).normalized())
	if index==4:
		for name in ["Rim0","Rim1"]:
			if parts.has(name): parts[name].rotation.x=fmod(parts[name].rotation.x-speed*sub/.335,TAU)
	parts["Needle"].rotation.z=2.4-4.8*minf(1.,absf(speed)*3.6/220.)
	parts["LedFX"].set_instance_shader_parameter("response",Vector4(1.,.035,.009,0.) if stop>.25 else (Vector4(.01,.99,1.,0.) if boost>.2 else (Vector4(.18,1.,.4,0.) if gas>.2 else Vector4(.09,.09,.07,0.))))
