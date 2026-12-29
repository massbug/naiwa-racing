extends SceneTree
## Simulate Godot controller events locally. This does not require a paired
## device and cannot originate input in another desktop application.
var app
var failures := 0
var checks := 0
var captures := OS.get_environment("NAIWA_PAD_SHOTS")
const DEVICE := 99

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func button(id: JoyButton,down: bool) -> void:
	var e := InputEventJoypadButton.new()
	e.device = DEVICE
	e.button_index = id
	e.pressed = down
	app._input(e)

func tap(id: JoyButton) -> void:
	button(id,true)
	button(id,false)

func axis(id: JoyAxis,v: float) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = DEVICE
	e.axis = id
	e.axis_value = v
	app._input(e)

func frame(name_: String="") -> void:
	for j in 3: await process_frame
	if captures and name_ and DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(captures.path_join(name_+".png"))

func navigation() -> void:
	var pad = app.pad
	var ui = app.gui
	var list: Array = ui.buttons
	check(not list.is_empty(),"Draw controls")
	if list.is_empty(): return
	pad._select(ui)
	var start: int = pad.focus
	var reachable := [start]
	var index := 0
	while index<reachable.size():
		for d in pad.ARROWS:
			pad.focus = reachable[index]
			tap(d)
			if not pad.focus in reachable: reachable.append(pad.focus)
		index += 1
	for i in list.size():
		check(i in reachable,"%s control unreachable with D-pad: %s %s"%[ui.stage,list[i][1],list[i][2]])
	pad.focus = start

func run() -> void:
	app = load("res://rally.tscn").instantiate()
	app.auto_pause = false
	app.testing = true
	root.add_child(app)
	app.cfg = ConfigFile.new()
	app.set_process(false)
	axis(JOY_AXIS_LEFT_X,.08)
	check(not app.pad.active,"Ignore a resting controller")
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	await frame("menu")
	check(app.selected==3 and app.pad.active,"Bumper wraps from the lead driver to the first portrait")
	navigation()
	app.command("tutorial")
	check(app.state=="race" and app.tutorial!=null,"Enter tutorial from garage")
	tap(JOY_BUTTON_B)
	await frame()
	check(app.state=="menu" and app.tutorial==null and app.selected==3,"B skips tutorial and keeps driver")
	app.command("tutorial")
	axis(JOY_AXIS_TRIGGER_RIGHT,.8)
	for j in 12: app._process(.1)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	for side in [-.75,.75]:
		axis(JOY_AXIS_LEFT_X,side)
		for j in 4: app._process(.1)
	axis(JOY_AXIS_LEFT_X,0.)
	axis(JOY_AXIS_TRIGGER_LEFT,.8)
	for j in 5: app._process(.1)
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	button(JOY_BUTTON_X,true)
	button(JOY_BUTTON_A,true)
	for j in 9: app._process(.1)
	check(app.tutorial.release_skill and not app.game.me.cd,"Pre-held X cannot skip the skill prompt")
	button(JOY_BUTTON_A,false)
	button(JOY_BUTTON_X,false)
	app._process(.04)
	tap(JOY_BUTTON_X)
	app._process(.04)
	check(app.tutorial.step==app.Race.Tutorial.DONE and app.game.me.cd>0.,"Complete the tutorial using a controller")
	tap(JOY_BUTTON_B)
	app.command("events")
	await frame()
	navigation()
	tap(JOY_BUTTON_B)
	await frame()
	check(app.gui.stage=="menu","Return from event selector")
	app.command("settings")
	await frame()
	navigation()
	app.command("settings_tab",1)
	await frame()
	navigation()
	tap(JOY_BUTTON_B)
	await frame()
	check(app.gui.stage=="menu","Return from options")
	tap(JOY_BUTTON_BACK)
	await frame("help")
	check(app.dialog=="help","Guide")
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(app.gui.pit.guide==1,"Next guide")
	var vibration: bool = app.pad.vibration
	tap(JOY_BUTTON_Y)
	check(app.pad.vibration!=vibration,"Rumble can be disabled")
	tap(JOY_BUTTON_B)
	await frame()
	tap(JOY_BUTTON_LEFT_STICK)
	tap(JOY_BUTTON_DPAD_LEFT)
	check(app.dialog=="closet" and app.album.preview==6,"Preview last hat")
	tap(JOY_BUTTON_B)
	tap(JOY_BUTTON_Y)
	axis(JOY_AXIS_LEFT_X,.9)
	axis(JOY_AXIS_LEFT_X,0.)
	check(app.dialog=="relay" and app.gui.relay.cursor==1,"Choose recipe")
	tap(JOY_BUTTON_B)
	tap(JOY_BUTTON_X)
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(app.album.cursor==1 and app.dialog=="tour","Navigate map")
	tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_A)
	check(app.state=="race" and app.game.tour.id==0,"Start selected stop")
	app.count = .57
	button(JOY_BUTTON_A,true)
	axis(JOY_AXIS_TRIGGER_RIGHT,.84)
	for j in 10: app._process(1./30.)
	await frame("launch")
	for j in 14: app._process(1./30.)
	check(app.game.me.v>6. and app.game.me.launch>0. and app.pad.throttle,"Rocket on button edge")
	axis(JOY_AXIS_LEFT_X,-.77)
	axis(JOY_AXIS_LEFT_Y,.74)
	axis(JOY_AXIS_TRIGGER_LEFT,.82)
	var controls: Dictionary = app._input_state()
	check(controls.steer<-.5 and controls.steer>-.8 and controls.pitch>.5 and controls.brake,"Stick and brake")
	axis(JOY_AXIS_TRIGGER_LEFT,0.)
	axis(JOY_AXIS_LEFT_X,.09)
	axis(JOY_AXIS_LEFT_Y,.08)
	check(app.pad.stick==Vector2.ZERO,"Stick dead zone")
	tap(JOY_BUTTON_X)
	app._process(.04)
	check(app.game.me.magnet>0.,"Short skill tap survives fixed-step boundary")
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	button(JOY_BUTTON_LEFT_SHOULDER,true)
	app._process(.04)
	check(app.camera.mode==1 and app.camera.reverse,"View and glance")
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	for j in 18: app._process(1./30.)
	await frame("race")
	tap(JOY_BUTTON_START)
	button(JOY_BUTTON_A,false)
	axis(JOY_AXIS_TRIGGER_RIGHT,0.)
	await frame("pause")
	check(not app.pad.boost and not app.pad.throttle and not app.pad.skill and app.dialog=="pause","Release on pause")
	navigation()
	tap(JOY_BUTTON_B)
	check(app.dialog=="","Resume")
	axis(JOY_AXIS_TRIGGER_RIGHT,1.)
	app._pad_changed(DEVICE,false)
	check(app.dialog=="pause" and not app.pad.active and not app.pad.throttle,"Dropping a pad pauses safely")
	tap(JOY_BUTTON_X)
	check(app.state=="race" and app.dialog=="" and app.count<1.6 and app.game.tour.id==0,"Restart from pause")
	app.command("home")
	await frame()
	tap(JOY_BUTTON_A)
	check(app.state=="race" and not app.game.tour,"Default A starts classic")
	for i in 50: app._process(.1)
	tap(JOY_BUTTON_X)
	tap(JOY_BUTTON_Y)
	check(app.primary and app.secondary,"Primary and secondary taps")
	var e := InputEventKey.new()
	e.keycode = KEY_A
	e.pressed = true
	app._input(e)
	check(not app.pad.active,"Keyboard takes over")
	app.command("home")
	app.queue_free()
	for i in 6: await process_frame
	print("Controller failures=",failures," checks=",checks)
	quit(int(failures>0))
