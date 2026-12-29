extends SceneTree
## Run from descent_suite with a disposable HOME. Drive via input events so
## the automatic pedal, short skill presses and the real save path are tested.
const Tutorial = preload("res://race/tutorial.gd")
const Save = preload("res://runtime/save.gd")
var app
var mobile := false
var failures := 0

func _init() -> void:
	var home := OS.get_environment("NAIWA_TEST_HOME")
	if home.is_empty() or not OS.get_user_data_dir().begins_with(home+"/") or FileAccess.file_exists(Save.FILE):
		printerr("Use production/tools/descent_suite with a fresh test profile.")
		quit(5)
		return
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)

func boot() -> bool:
	if change_scene_to_file("res://launch.tscn")!=OK: return false
	for i in 1600:
		await process_frame
		if current_scene and current_scene.name=="NaiwaRacing":
			app = current_scene
			app.set_process(false)
			app.auto_pause = false
			mobile = app.touch.enabled
			return true
	return false

func control(step: int, down: bool) -> void:
	if mobile:
		var zone: Rect2 = app.touch._zones[Tutorial.CONTROL[step]]
		var event := InputEventScreenTouch.new()
		event.index = step
		event.pressed = down
		event.position = zone.get_center()
		if step in [Tutorial.LEFT,Tutorial.RIGHT]:
			event.position.x += -85. if step==Tutorial.LEFT else 85.
		event.position = app.touch.panel.get_global_transform_with_canvas()*event.position
		root.push_input(event,true)
	else:
		var event := InputEventKey.new()
		event.keycode = [KEY_W,KEY_A,KEY_D,KEY_S,KEY_SHIFT,KEY_SPACE][step]
		event.pressed = down
		Input.parse_input_event(event)
		Input.flush_buffered_events()

func click(cmd: String) -> void:
	for i in 3: await process_frame
	for button in app.gui.buttons:
		if button[1]!=cmd: continue
		for down in [true,false]:
			var event = InputEventScreenTouch.new() if mobile else InputEventMouseButton.new()
			if not mobile: event.button_index = MOUSE_BUTTON_LEFT
			event.pressed = down
			event.position = app.gui.panel.get_global_transform_with_canvas()*button[0].get_center()
			root.push_input(event,true)
		return
	check(false,"Missing button "+cmd)

func drive() -> void:
	var r = app.game
	check(not r.forest and r.solo and r.leaders.size()==1 and not r.run.valid,"Unranked solo on snow")
	for i in Tutorial.DONE:
		var automatic: bool = i==Tutorial.GAS and mobile and app.touch.auto_throttle
		if not automatic:
			for j in 15: app._process(.1)
			var s: float = r.me.s
			app._process(.1)
			check(r.tutorial.waiting and r.me.s==s and r.tutorial.step==i,"Wait for input at step %d"%i)
			if i==Tutorial.LEFT:
				control(Tutorial.RIGHT,true)
				app._process(.1)
				control(Tutorial.RIGHT,false)
				check(r.tutorial.progress==0.,"Wrong direction cannot advance the lesson")
			control(i,true)
			if i==Tutorial.SKILL: control(i,false)
		var speed: float = r.me.v
		for j in 24:
			app._process(.05)
			if r.tutorial.step!=i: break
		if not automatic and i!=Tutorial.SKILL: control(i,false)
		check(r.tutorial.step==i+1,"Complete step %d"%i)
		if i==Tutorial.BRAKE: check(r.me.v<speed,"Brake reduces speed")
		if i==Tutorial.BOOST: check(r.me.v>speed and r.me.energy<70.,"Boost accelerates and spends energy")
		if i==Tutorial.SKILL: check(r.me.cd>0.,"Driver used their primary skill")
		await process_frame

func run() -> void:
	if not await boot() or not app.tutorial:
		push_error("New profile did not start the tutorial")
		quit(1)
		return
	await drive()
	var saved := ConfigFile.new()
	check(saved.load(Save.FILE)==OK and saved.get_value("game","tutorial_done",false),"Persist completion before leaving")
	check(not saved.has_section("descent_v1") and not saved.has_section("summit_v1") and not app.album.visits,"No scores or prizes")
	await click("skip_tutorial")
	check(app.state=="menu" and not app.touch.active,"Return to garage")
	await click("tutorial")
	check(app.tutorial and app.tutorial.step==Tutorial.GAS,"Replay from garage")
	if mobile:
		app.command("pause")
		app.command("settings")
		app.command("auto",0)
		app.command("back")
		app.command("resume")
		app._process(.05)
		check(app.touch._zones.has("gas") and app.game.me.s==0.,"Manual throttle waits at start")
		await drive()
	await click("skip_tutorial")
	# Also exercise the upgrade path for profiles predating the new flag.
	if not mobile:
		saved.erase_section_key("game","tutorial_done")
		saved.set_value("game","driver",4)
		saved.set_value("summit_v1","finishes",7)
		check(saved.save(Save.FILE)==OK,"Prepare existing profile")
	check(await boot() and app.state=="menu" and not app.tutorial,"Returning player goes straight to garage")
	if not mobile: check(app.selected==4 and app.album.visits==7,"Existing driver and progress preserved")
	print("Tutorial failures=",failures," touch=",mobile)
	quit(int(failures>0))
