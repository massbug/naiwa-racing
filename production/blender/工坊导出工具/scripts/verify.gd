extends SceneTree
## Reload the native files in a second process. This catches missing external
## materials, wrong root names, unbound skin weights and broken steering pivots.
const BASE = "res://vehicles/"
const REQUIRED_CAR = [
	["Handlebars", "TailFX", "Ears", "Cover", "Trapdoor", "Sling", "Dents"],
	["Helm", "FlagFX", "Broadside -1", "Broadside 1", "Fire -1", "Fire 1"],
	["Umbrella", "Soda cargo", "Soda 0", "Soda 1", "Soda 2", "Soda 3", "Spray"],
	["Handlebars", "Locks", "Bubble row 0", "Bubble row 1", "Bubble row 2", "Bubble row 3"],
	[]
]
const REQUIRED_CAB = ["Frame", "Handlebar", "Arm1", "Arm-1", "Palm1", "Palm-1", "Cargo", "LedFX", "Crystal", "Needle"]
const BONES = ["Seat", "Chest", "Head", "Left grip", "Right grip", "Left elbow", "Right elbow", "Left foot", "Right foot"]
const SEAT = ["Seat", "Deck", "Floor", "Seat", "Seat"]
var failures := PackedStringArray()
var logbook := {}
var current := ""
var names := {}
var hubs := 0
var meshes := 0
var triangles := 0
var shapes := 0

func check(condition: bool, detail: String):
	if not condition:
		failures.append(current+"  "+detail)

func visit(node: Node3D):
	var key := String(node.name)
	names[key] = node
	check(node.transform.is_finite(), key + " • invalid transform")
	if node.has_meta("base"):
		check(node.has_node("Tyre") and node.has_meta("r") and node.has_meta("side"), key + " • axle")
		hubs += 1
	if node is MeshInstance3D:
		meshes += 1
		var mesh := node.mesh as ArrayMesh
		if mesh == null or mesh.get_surface_count() != 1:
			check(false, key+" • expected a single ArrayMesh surface")
			return
		check(mesh.surface_get_array_len(0) > 2, key+" • vertices")
		check(mesh.surface_get_array_index_len(0) > 2, key+" • triangles")
		check(mesh.get_aabb().is_finite(),key+" • bounds")
		triangles += int(mesh.surface_get_array_index_len(0) / 3)
		shapes += mesh.get_blend_shape_count()
		var material := mesh.surface_get_material(0) as ShaderMaterial
		check(material != null and material.shader != null,key+" • shader")
		if material != null and material.shader != null:
			var file := material.shader.resource_path.get_file()
			if file in ["workshop.gdshader","complexion.gdshader"]:
				check(material.get_shader_parameter("marks") is Texture2D, key+" • grime map")
		if key in ["Driver", "Seated"]:
			check(node.skin != null and node.skin.get_bind_count() == 9,key+" • skin bindings")
		if key in ["Lids", "Mouth"]:
			var expected: Array = ["Quarter", "Half", "ThreeQuarter", "Shut"] if key == "Lids" else ["Daze", "Strain", "Laugh"]
			check(mesh.get_blend_shape_count() == expected.size(), key+" • missing blend shapes")
			for j in mini(expected.size(), mesh.get_blend_shape_count()):
				check(mesh.get_blend_shape_name(j) == expected[j], key+" • blend shape order")
	for child in node.get_children():
		visit(child)

func require(list: Array):
	for key in list:
		check(names.has(key), "missing "+key)

func verify(kind: String, id: int):
	current = kind+str(id)
	var path := BASE+("salvage/" if kind == "Salvage" else "")+current+".scn"
	var file := load(path) as PackedScene
	if not file:
		check(false,"cannot reload "+path)
		return
	var parent := file.instantiate() as Node3D
	if not parent:
		check(false,"cannot instantiate "+path)
		return
	check(parent.name == current, "root "+str(parent.name))
	names.clear()
	hubs=0
	meshes=0
	triangles=0
	shapes=0
	visit(parent)
	if kind == "Chassis":
		require(["Rider", "Suspension", "BrakeFX", "Driver", "Face", "FacePivot", "Lids", "Mouth", "Iris", "Cornea"])
		require(REQUIRED_CAR[id])
		if id != 4:
			require(["Seated"])
		check(hubs == 4, "expected four wheel pivots")
		check(shapes == 7, "expected seven facial blend channels")
		var rider = names.get("Rider")
		if rider is Skeleton3D:
			check(rider.get_bone_count() == BONES.size(), "nine-bone skeleton")
			for j in mini(BONES.size(), rider.get_bone_count()):
				check(rider.get_bone_name(j) == BONES[j], "bone index mismatch")
		else:
			check(false, "missing skeleton")
	elif kind == "Dash":
		require(REQUIRED_CAB)
		if id == 3:
			require(["Latex"])
		if id == 4:
			require(["Rim0", "Rim1"])
	else:
		require([SEAT[id]])
		check(parent.get_child_count() == meshes and meshes >= 1, "invalid shard layout")
		for piece in parent.get_children():
			check(piece is MeshInstance3D and piece.has_meta("shard") and piece.get_child_count() == 0, piece.name+" • invalid shard")
	logbook[current] = {"meshes":meshes,"triangles":triangles,"blend_shapes":shapes}
	print(current, " • ", meshes, " batches, ", triangles, " triangles, ", shapes, " facial shapes")
	parent.free()

func _initialize():
	for label in OS.get_environment("CARS").split(","):
		for kind in ["Chassis", "Dash", "Salvage"]:
			verify(kind,int(label))
	if not failures.is_empty():
		for line in failures:
			push_error(line)
		quit(2)
		return
	var file := FileAccess.open(OS.get_environment("WORKSHOP_OUT")+"/verified.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(logbook, "  "))
		file.close()
		print("Naiwa workshop verification complete")
		quit()
	else:
		quit(3)
