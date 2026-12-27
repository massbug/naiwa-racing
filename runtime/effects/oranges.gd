extends Node3D
## The motion and the collision use the same race clock, even after pause.
const Tour = preload("res://race/tour.gd")
const Toy = preload("res://runtime/effects/toy_mesh.gd")
const Prizes = preload("res://vehicles/prizes.gd")
var toys: Array[Node3D] = []
var pads: Array[MeshInstance3D] = []

func _ready() -> void:
	var a := Toy.new()
	Prizes.orange(a)
	var ball := a.finish()
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://runtime/effects/orange_pad.gdshader")
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE*3.4
	plane.material = mat
	for i in 3:
		var pivot := Node3D.new()
		add_child(pivot)
		toys.append(pivot)
		var obj := MeshInstance3D.new()
		obj.mesh = ball
		obj.scale = Vector3(4.8,5.4,4.8)
		obj.position.y = -.486
		pivot.add_child(obj)
		var pad := MeshInstance3D.new()
		pad.mesh = plane
		pad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pad)
		pads.append(pad)
	visible = false

func follow(r) -> void:
	var c: Dictionary = r.me
	var used := 0
	for i in range(c.orb,r.course.fruit.size()):
		var p: Dictionary = r.course.fruit[i]
		if p.s>c.s+165 or used>=toys.size(): break
		if c.s>=r.FORK and p.alt!=c.alt and p.s<r.EXIT: continue
		var lane := Tour.lane(p,r.time)
		var rise := Tour.height(p,r.time)
		var pos: Vector3 = r.track.pose(p.s,lane,p.alt)
		var angle: Vector3 = r.track.rotation(p.s,p.alt)
		var pad := pads[used]
		pad.visible = true
		pad.position = pos+Vector3.UP*.112
		pad.rotation = angle
		pad.scale = Vector3.ONE*(1.-.19*(rise-Tour.RADIUS))
		var ball := toys[used]
		ball.visible = true
		ball.position = pos+Vector3.UP*rise
		ball.rotation = angle+Vector3(-.11,0,-lane/Tour.RADIUS)
		used += 1
	for i in range(used,toys.size()):
		toys[i].visible = false
		pads[i].visible = false
