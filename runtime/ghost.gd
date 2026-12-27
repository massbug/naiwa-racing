extends Node3D
## A personal best is only a tinted rendering of sampled poses. It never
## enters the roster, collision pairs, scoring or projectile targeting.
const Rig = preload("res://vehicles/rig.gd")
const Run = preload("res://race/run.gd")
var samples := PackedVector3Array()
var shape: Node3D
var driver := -1

func clear() -> void:
	visible = false
	samples = PackedVector3Array()

func prepare(r) -> void:
	clear()
	if r.run.mode!=Run.TIME or r.run.ghost.size()<4: return
	samples = r.run.ghost
	if driver==r.run.ghost_driver: return
	if shape: shape.free()
	driver = r.run.ghost_driver
	shape = Rig.CARS[driver].instantiate()
	add_child(shape)
	shape.transform = Transform3D.IDENTITY
	var tint := StandardMaterial3D.new()
	tint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tint.albedo_color = Color(0.46,0.89,0.95,0.20)
	for part in shape.find_children("*","MeshInstance3D",true,false):
		part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.visible = part.name in ["Metal","Tyre","Wheel","Driver","Enamel","Leather","Oak","Canvas","Latex","Chrome"]
		if part.visible: part.material_override = tint

func follow(r) -> void:
	var f: float = r.time*Run.TRACE_HZ
	var i := floori(f)*2
	visible = false
	if i+3>=samples.size(): return
	# Hide the ghost on the other descent; never interpolate across the mountain.
	if r.run.reference.size()>=Run.GATES.size():
		var crossing: float = r.run.reference[Run.GATES.size()-1]
		if (r.time>=crossing)!=(r.me.lap>1): return
	if samples[i].distance_squared_to(samples[i+2])>400.: return
	var t := f-floorf(f)
	var pos := samples[i].lerp(samples[i+2],t)
	var me: Vector3 = r.track.pose(r.me.s,r.me.u,r.me.alt,r.me.height)
	var dist := pos.distance_squared_to(me)
	if dist<5.76 or dist>6400: return
	position = pos
	var a := samples[i+1]
	var b := samples[i+3]
	rotation = Vector3(lerp_angle(a.x,b.x,t),lerp_angle(a.y,b.y,t),lerp_angle(a.z,b.z,t))
	visible = true
