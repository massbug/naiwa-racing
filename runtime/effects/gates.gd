extends Node3D
## Reuse the planes for the two closest rows. Keep the opening exactly as
## wide as the simulation, including a widened gate and the two fork lanes.
const Lights = preload("res://race/light_run.gd")
const GateShader = preload("res://runtime/effects/gate.gdshader")
var planes: Array[MeshInstance3D] = []

func _ready() -> void:
	var quad := QuadMesh.new()
	for i in 5:
		var plane := MeshInstance3D.new()
		var mat := ShaderMaterial.new()
		mat.shader = GateShader
		plane.mesh = quad
		plane.material_override = mat
		plane.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		plane.visible = false
		planes.append(plane)
		add_child(plane)

func follow(r) -> void:
	var lights: Lights = r.run.lights
	var used := 0
	for i in range(lights.index,mini(lights.rows.size(),lights.index+2)):
		for gate: Lights.Gate in lights.rows[i]:
			var ahead: float = gate.s-r.me.s
			if ahead>155.: continue
			if r.me.s>=r.FORK and gate.alt!=r.me.alt and gate.s<r.EXIT: continue
			var plane := planes[used]
			used += 1
			plane.visible = true
			var half := lights.width(gate) if i==lights.index else gate.half
			var height := 4.9 if gate.aerial else 3.25
			var base := Lights.AIR_HEIGHT if gate.aerial else .04
			if gate.u< -7.: base += r.Terrain.shelf(gate.s,gate.u)
			var center: Vector3 = r.track.pose(gate.s,gate.u,gate.alt,base+height*.5)
			var mat: ShaderMaterial = plane.material_override
			var spin := Basis(Vector3.UP,r.track.rotation(gate.s,gate.alt).y)
			plane.transform = Transform3D(spin*Basis.from_scale(Vector3(2.*half+1.6,height+1.6,1.)),center)
			mat.set_shader_parameter("opening",Vector2(half,height*.5))
			mat.set_shader_parameter("rare",gate.gold)
			mat.set_shader_parameter("high",gate.aerial)
			mat.set_shader_parameter("phase",r.time)
			mat.set_shader_parameter("fade",(1.-smoothstep(91.,155.,ahead))*(1. if i==lights.index else .54))
	for i in range(used,planes.size()): planes[i].visible = false
