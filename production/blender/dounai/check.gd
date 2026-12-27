extends SceneTree
## Exercise the installed resources through the game's real driver and dashboard.
const Rig = preload("res://vehicles/rig.gd")
const Seat = preload("res://vehicles/seat.gd")
var failures := 0

func expect(ok: bool, label: String):
	if not ok:
		push_error(label)
		failures += 1

func _initialize():
	call_deferred("run")

func run():
	var rig = Rig.new()
	root.add_child(rig)
	rig.setup(3)
	var camera := Camera3D.new()
	root.add_child(camera)
	var seat = Seat.new()
	camera.add_child(seat)
	seat.setup(3)
	var parts = rig.parts
	expect(parts.has("Locks") and not parts.has("Brow") and not parts.has("Details"), "Old facial attachments")
	expect(parts.Iris.mesh.surface_get_material(0).get_shader_parameter("brown"), "Iris pigment")
	expect(parts.Face.bone_name == "Head", "Expression pivot")
	expect(parts.Driver.skin.get_bind_count()==9 and parts.Seated.skin.get_bind_count()==9,"Skin")
	expect(rig.cushions.size()==4 and seat.bubbles!=null, "Pressure rows")
	var triangles := 0
	for role in ["Driver","Locks","Iris","Cornea","Mouth","Lids"]:
		triangles += int(parts[role].mesh.surface_get_array_index_len(0)/3)
	expect(triangles>=30000 and triangles<=50000, "Race mesh budget")
	expect(not parts.Seated.visible,"Race feet")
	var apex := 0.
	var grip_error := 0.
	for i in 600:
		var t := i/60.
		var steering := sin(t*2.4)
		var cast := .8 if i>=160 and i<190 else .0
		var input := {"v":34.,"steer":steering,"cast":cast,"air":i>=60 and i<90,
			"land":.2 if i==90 else 0.,"hit":.24 if i==245 else 0.,
			"drive":{"throttle":1.,"boost":float(i%70<25),"brake":float(i%71>60)}}
		rig.update_car(input,t,1./60.)
		seat.update_car(input,t,1./60.)
		apex = maxf(apex,parts.Lids.get_blend_shape_value(3))
		for k in 2:
			var wrist: Vector3 = rig.skeleton.get_bone_pose_position(3+k)
			var center: Vector3 = rig.actor.grip_pivot
			var target: Vector3 = center+parts.Handlebars.basis*(rig.actor.neutral[3+k]-center)
			if cast==0. or k==0:
				grip_error = maxf(grip_error, wrist.distance_to(target))
			else:
				expect(wrist.y-target.y>.3, "Throwing hand")
		expect(seat.dash.transform.is_finite() and parts.Locks.transform.is_finite(),"Transform")
	expect(apex>.98 and grip_error<.001,"Blink and steering lock")
	rig.driver_only(true)
	expect(parts.Seated.is_visible_in_tree(),"Release feet")
	for i in 100:
		rig.update_car({"retire_age":i/60.},i/60.,1./60.)
		expect(rig.skeleton.transform.is_finite(),"Landing")
	rig.driver_only(false)
	expect(not parts.Seated.visible,"Reset feet")
	print("Dounai triangles=",triangles," blink=",apex," grip error=",grip_error," failures=",failures)
	camera.free()
	rig.free()
	quit(1 if failures else 0)
