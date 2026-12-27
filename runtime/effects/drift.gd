extends MultiMeshInstance3D
## One batch of wind-borne seeds and turning leaves. The shader wraps their
## world positions outside the camera's visible neighbourhood.
var mat := ShaderMaterial.new()

func _ready() -> void:
	mat.shader = preload("res://runtime/effects/drift.gdshader")
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var rng := RandomNumberGenerator.new()
	rng.seed = 176112
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_3D
	batch.use_custom_data = true
	batch.mesh = QuadMesh.new()
	batch.instance_count = 920
	for i in batch.instance_count:
		batch.set_instance_transform(i,Transform3D.IDENTITY)
		batch.set_instance_custom_data(i,Color(rng.randf(),rng.randf(),rng.randf(),rng.randf()))
	custom_aabb = AABB(Vector3.ONE * -34.,Vector3.ONE * 68.)
	multimesh = batch

func follow(camera: Camera3D,t: float,woods: float,quality: int,speed:=0.) -> void:
	visible = woods>-.95
	if not visible: return
	position = camera.global_position
	multimesh.visible_instance_count = [920,720,480][quality]
	mat.set_shader_parameter("phase",t)
	mat.set_shader_parameter("speed",speed)
	mat.set_shader_parameter("canopy",clampf(woods,0.,1.))
	mat.set_shader_parameter("density",1.+minf(0.,woods))
