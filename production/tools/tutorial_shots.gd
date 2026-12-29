extends SceneTree
## Run with --embedded --disable-render-loop --audio-driver Dummy --fixed-fps 60.
## Set TUTORIAL_SHOTS to an output directory and NAIWA_TOUCH=1 for phones.
## The caller chooses the viewport size. No player state is saved.
const Lesson = preload("res://race/tutorial.gd")
const LABELS := ["01-gas", "02-left", "03-right", "04-brake", "05-boost", "06-skill"]
const DT := 1. / 60.
var folder := OS.get_environment("TUTORIAL_SHOTS")
var app
var mobile := false
var failed := false

func _initialize() -> void:
	if DisplayServer.get_name()!="embedded" or RenderingServer.get_rendering_device()==null:
		push_error("Capture requires an embedded display and an active GPU")
		quit(1)
		return
	call_deferred("run")

func capture(label: String) -> void:
	var name := ("mobile-" if mobile else "desktop-") + label + ".png"
	# Let the canvas redraw and temporal history settle at this exact pose.
	for i in 6:
		await process_frame
		RenderingServer.force_draw(false,DT)
	var image := root.get_texture().get_image()
	if not image or image.is_empty() or image.save_png(folder.path_join(name))!=OK:
		push_error("Could not capture "+name)
		failed = true
		return
	print("SHOT ",name,"  ",image.get_size(),"  ",app.state,"  t=",snappedf(app.elapsed,.01))

func press(step: int, down: bool) -> void:
	if not mobile or step==Lesson.GAS: return
	var touch = app.touch
	var zone: Rect2 = touch._zones[Lesson.CONTROL[step]]
	var point := zone.get_center()
	if step in [Lesson.LEFT, Lesson.RIGHT]:
		point.x += -81. if step==Lesson.LEFT else 81.
	var event := InputEventScreenTouch.new()
	event.index = step
	event.position = touch.panel.get_global_transform_with_canvas()*point
	event.pressed = down
	touch._input(event)

func drive(frames: int, step: int = -1) -> void:
	for j in frames:
		if mobile:
			var pad = app.touch
			app.fixed_inputs = {"throttle":pad.throttle,"steer":pad.driving_steer(),
				"brake":pad.brake,"nitro":pad.nitro,"skill":pad.consume_skill()}
		else:
			app.fixed_inputs = {"throttle":step!=Lesson.BRAKE,"brake":step==Lesson.BRAKE,
				"steer":-1. if step==Lesson.LEFT else 1. if step==Lesson.RIGHT else 0.,
				"nitro":step==Lesson.BOOST,"skill":step==Lesson.SKILL}
		app._process(DT)

func run() -> void:
	if not folder.is_absolute_path() or DirAccess.make_dir_recursive_absolute(folder)!=OK:
		push_error("Set TUTORIAL_SHOTS to an absolute output directory")
		quit(2)
		return
	seed(683001)
	var target := root.get_viewport_rid()
	RenderingServer.viewport_attach_to_screen(target,Rect2(),-1)
	RenderingServer.viewport_set_update_mode(target,RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	app = load("res://rally.tscn").instantiate()
	app.testing = true
	app.auto_pause = false
	root.add_child(app)
	app.set_process(false)
	app.set_process_input(false)
	app.set_process_unhandled_key_input(false)
	root.gui_disable_input = true
	app.sound.toggle(true)
	app.cfg = ConfigFile.new()
	app.album.load_from(app.cfg)
	mobile = app.touch.enabled
	if mobile: app.touch.read(app.cfg)
	app.command("quality",2 if mobile else 1)
	app.command("motion",2)
	app.command("car",2)
	app.command("tutorial")
	for i in Lesson.DONE:
		# Show the waiting label on right turn and the ready skill icon
		# before the tap. Other captures show the controls actually held.
		drive([0,28,80,30,24,34][i])
		var held: bool = i not in [Lesson.RIGHT,Lesson.SKILL]
		if held:
			press(i,true)
			drive([40,12,0,14,26,0][i],i)
		if app.tutorial.step!=i:
			push_error("Missed tutorial step "+str(i))
			failed = true
			break
		await capture(LABELS[i])
		if failed: break
		if not held: press(i,true)
		for frame in 40:
			drive(1,i)
			if app.tutorial.step!=i: break
		press(i,false)
		if app.tutorial.step!=i+1:
			push_error("Input did not advance tutorial step "+str(i))
			failed = true
			break
	if not failed:
		drive(34)
		await capture("07-finish")
		app.command("skip_tutorial")
		drive(48)
		await capture("08-garage")
	app.queue_free()
	for i in 4: await process_frame
	quit(int(failed))
