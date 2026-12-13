extends SceneTree

## Render each live game character to a transparent texture. The fixed
## key, rim and HDR use the same coordinate convention as the race.
const RIG = preload("res://vehicles/rig.gd")
const DAY = preload("res://landscape/textures/day.hdr")
const HEAD_Y := [1.865,1.875,1.879,1.959,1.518]
const HEIGHT := [1.32,1.018,1.061,1.13,1.188]
const STEERING := [.041,-.128,.16,-.062,.175]
const BOOST := [.33,.49,.2,.31,.073]
const ANGLE := [.53,.91,.61,.82,-.68]
const SKY_SHADER := """
shader_type sky;
uniform sampler2D day : filter_linear_mipmap,repeat_enable;
void sky() {
	vec3 d=EYEDIR;
	vec2 uv=vec2(atan(-d.x,d.z)/6.2831853+.311,.5-asin(clamp(d.y,-1.,1.))/3.1415926);
	COLOR=min(vec3(16.),textureLod(day,uv,0.).rgb)*vec3(1.23,1.14,1.11);
}
"""

func _initialize() -> void:
	_run.call_deferred()

func _light(vp: SubViewport,location: Vector3,tint: Color,energy: float,shadow: bool) -> void:
	var lamp := DirectionalLight3D.new()
	vp.add_child(lamp)
	lamp.position = location
	lamp.look_at(Vector3.ZERO)
	lamp.light_color = tint
	lamp.light_energy = energy
	lamp.shadow_enabled = shadow
	lamp.directional_shadow_max_distance = 9.
	lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	lamp.shadow_normal_bias = .4
	lamp.shadow_bias = .018
	lamp.light_angular_distance = .8

func _lighting(vp: SubViewport) -> Environment:
	var shader := Shader.new()
	shader.code = SKY_SHADER
	var sky_material := ShaderMaterial.new()
	sky_material.shader = shader
	sky_material.set_shader_parameter("day",DAY)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.sky = Sky.new()
	env.sky.sky_material = sky_material
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.ambient_light_energy = 1.15
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.11
	env.tonemap_agx_contrast = 1.22
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.055
	env.ssao_enabled = true
	env.ssao_radius = .45
	env.ssao_intensity = 2.25
	env.ssao_power = 1.39
	var world := WorldEnvironment.new()
	world.environment = env
	vp.add_child(world)
	_light(vp,Vector3(.95,.22,.62),Color("e0f1ff"),2.45,false)
	_light(vp,Vector3(-.6,.82,-.93),Color("ffe7ca"),2.56,true)
	return env

# Forward+ disables subsurface scattering on a transparent viewport.
# Two opaque exposures keep the live skin shader and animated hair intact.
# The studio uses a fixed HDR sky, so changing the clear colour only
# affects pixels where the rider does not cover the background.
func _isolate(vp: SubViewport,env: Environment) -> Image:
	env.background_color = Color.BLACK
	for i in 4: await process_frame
	await RenderingServer.frame_post_draw
	var dark := vp.get_texture().get_image()
	env.background_color = Color.WHITE
	for i in 2: await process_frame
	await RenderingServer.frame_post_draw
	var lit := vp.get_texture().get_image()
	dark.convert(Image.FORMAT_RGBA8)
	lit.convert(Image.FORMAT_RGBA8)
	var a := dark.get_data()
	var b := lit.get_data()
	var threshold := roundi(float(b[0]-a[0])*.81)
	assert(threshold>50)
	for i in range(0,a.size(),4):
		if b[i]-a[i]>threshold and b[i+1]-a[i+1]>threshold and b[i+2]-a[i+2]>threshold:
			a[i+3]=0
	dark.set_data(vp.size.x,vp.size.y,false,Image.FORMAT_RGBA8,a)
	dark.fix_alpha_edges()
	dark.shrink_x2()
	return dark

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Portrait baking needs the real GPU renderer.")
		quit(1)
		return
	var output := OS.get_environment("PORTRAITS")
	if output.is_empty(): output = ProjectSettings.globalize_path("res://ui/roster")
	if DirAccess.make_dir_recursive_absolute(output)!=OK:
		push_error("Cannot create the output folder. " + output)
		quit(1)
		return
	var vp := SubViewport.new()
	vp.own_world_3d = true
	vp.size = Vector2i(1440,1200)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	vp.use_taa = false
	vp.msaa_3d = Viewport.MSAA_DISABLED
	root.add_child(vp)
	var env := _lighting(vp)
	var camera := Camera3D.new()
	vp.add_child(camera)
	camera.current = true
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	var status := 0
	for i in 5:
		var rider := RIG.new()
		vp.add_child(rider)
		rider.setup(i)
		for part in rider.car.get_children():
			part.visible = part==rider.parts["Suspension"]
		for part in rider.parts["Suspension"].get_children():
			part.visible = part==rider.skeleton
		rider.shadow.visible = false
		rider.update_car({"drive":{"steer":STEERING[i],"boost":BOOST[i]}},.21,.02)
		camera.size = HEIGHT[i]
		var subject := Vector3(0.,HEAD_Y[i],-.135)
		camera.position = subject+Vector3(ANGLE[i],.245,-4.4)
		camera.look_at(subject)
		var image := await _isolate(vp,env)
		var bounds := image.get_used_rect()
		if bounds.size.x<100 or bounds.size.y<100 or image.get_pixel(0,0).a>.01:
			push_error("Invalid portrait %d. Check the render backend and skeleton."%i)
			status = 1
		else:
			var path := output.path_join("driver%d.png"%i)
			if image.save_png(path)!=OK: status = 1
			print(path," ",image.get_size()," ",bounds)
		rider.queue_free()
		await process_frame
	vp.queue_free()
	await process_frame
	quit(status)
