extends RefCounted
## A controller can drive the full menu and the race. Track state from
## events to avoid polling disconnected pads and to preserve short taps.
const Race = preload("res://race/race.gd")
const SPECIAL := ["tour","closet","relay","help","mix"]
const ARROWS := {JOY_BUTTON_DPAD_UP:Vector2.UP,JOY_BUTTON_DPAD_DOWN:Vector2.DOWN,
	JOY_BUTTON_DPAD_LEFT:Vector2.LEFT,JOY_BUTTON_DPAD_RIGHT:Vector2.RIGHT}
const LABELS := {"ENTER":"A","ESC":"B","SHIFT":"A","空格":"X","F":"Y","Y":"L3",
	"J":"X","K":"Y","F1":"?","P":"II","B":"X","C":"RB"}
var device := -1
var active := false
var vibration := true
var stick := Vector2.ZERO
var throttle := false
var brake := false
var boost := false
var skill := false
var alt := false
var rear := false
var horizontal := 0
var vertical := 0
var stage := ""
var focus := -1
var _last_rumble := -1000
var hint_time := 0.

func release() -> void:
	stick = Vector2.ZERO
	throttle = false
	brake = false
	boost = false
	skill = false
	alt = false
	rear = false
	horizontal = 0
	vertical = 0
	if device>=0 and Input.get_connected_joypads().has(device):
		Input.stop_joy_vibration(device)

func unplug(id: int) -> bool:
	if id!=device: return false
	var driving := active
	release()
	device = -1
	active = false
	return driving

func disable(ui) -> void:
	if not active: return
	active = false
	stage = ""
	release()
	ui.panel.queue_redraw()

func _axis(value: float) -> float:
	var magnitude := clampf((absf(value)-.15)/.85,0.,1.)
	return signf(value)*magnitude*(.73+.27*magnitude)

func _select(ui) -> void:
	var cmd := ""
	match ui.stage:
		"menu": cmd = "start"
		"pause": cmd = "resume"
		"results": cmd = "advance" if ui.race.tour and ui.race.tour.flags and ui.album.open(ui.race.tour.id+1) else "again"
		"settings": cmd = "back"
	stage = ui.stage
	focus = 0
	for i in ui.buttons.size():
		if ui.buttons[i][1]==cmd:
			focus = i
			break

func _current(ui) -> Array:
	if ui.buttons.is_empty(): return []
	if stage!=ui.stage or focus<0 or focus>=ui.buttons.size(): _select(ui)
	return ui.buttons[focus]

func highlight(ui) -> void:
	if not active or ui.stage in SPECIAL or ui.stage in ["race","reel","broadcast"]: return
	var option := _current(ui)
	if not option: return
	var rect: Rect2 = option[0]
	var ring := rect.grow(5.)
	ui.panel.draw_rect(ring,Color("101619"),false,8.,true)
	ui.panel.draw_rect(ring,Color("fffdf7"),false,4.,true)
	ui.panel.draw_circle(Vector2(ring.position.x,ring.get_center().y),9.,Color("ff8041"),true,-1.,true)

func _navigate(app,d: Vector2) -> void:
	var ui = app.gui
	var prev := _current(ui)
	if not prev: return
	var origin: Rect2 = prev[0]
	var mid := origin.get_center()
	var pick := focus
	var best := INF
	for i in ui.buttons.size():
		if i==focus: continue
		var next: Rect2 = ui.buttons[i][0]
		var difference := next.get_center()-mid
		var towards := d.dot(difference)
		if towards<10.: continue
		var across := absf(d.orthogonal().dot(difference))
		var size := (next.size+origin.size)*.5
		var misaligned := maxf(0.,across-absf(d.orthogonal().dot(size)))
		var separation := maxf(0.,towards-absf(d.dot(size)))
		var cost := separation+towards*.52+across*.70+misaligned*2.4
		if cost<best:
			best = cost
			pick = i
	if pick!=focus:
		focus = pick
		app.sound.cue("click")

func _key(app,k: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = k
	event.pressed = true
	app._unhandled_key_input(event)

func _move(app,d: Vector2) -> void:
	if app.dialog in SPECIAL:
		_key(app,KEY_LEFT if d.x<0 else KEY_RIGHT if d.x>0 else KEY_UP if d.y<0 else KEY_DOWN)
	elif app.dialog or app.state in ["menu","results"]:
		_navigate(app,d)

func _accept(app) -> void:
	if app.dialog in SPECIAL or app.state=="reel":
		_key(app,KEY_ENTER)
		return
	var selected := _current(app.gui)
	if selected: app.command(selected[1],selected[2])

func _menu_button(app,b: int) -> void:
	if b in ARROWS:
		_move(app,ARROWS[b])
		return
	if b==JOY_BUTTON_B:
		_key(app,KEY_ESCAPE)
		return
	if b==JOY_BUTTON_START:
		if app.dialog=="pause": app.command("resume")
		else: _key(app,KEY_ENTER)
		return
	if b==JOY_BUTTON_A:
		_accept(app)
		return
	if app.dialog=="mix":
		if b==JOY_BUTTON_X: _key(app,KEY_SPACE)
		if b==JOY_BUTTON_Y: _key(app,KEY_M)
		return
	if app.dialog=="help" and b==JOY_BUTTON_Y:
		vibration = not vibration
		app.cfg.set_value("game","vibration",vibration)
		app._save()
		return
	if app.dialog=="pause" and b==JOY_BUTTON_X:
		app.command("again")
		return
	if app.dialog: return
	if app.state=="menu":
		match b:
			JOY_BUTTON_LEFT_SHOULDER: _key(app,KEY_A)
			JOY_BUTTON_RIGHT_SHOULDER: _key(app,KEY_D)
			JOY_BUTTON_X: app.command("tour")
			JOY_BUTTON_Y: app.command("relay")
			JOY_BUTTON_LEFT_STICK: app.command("closet")
			JOY_BUTTON_BACK: app.command("help")
	elif app.state=="results":
		if b==JOY_BUTTON_X: app.command("again")
		if b==JOY_BUTTON_Y: app.command("prize")

func _drive_button(app,b: int,down: bool) -> void:
	match b:
		JOY_BUTTON_B:
			if down and app.tutorial: app.command("skip_tutorial")
		JOY_BUTTON_START:
			if down: app.command("pause")
		JOY_BUTTON_A: boost = down
		JOY_BUTTON_X:
			if down and app.count<=0. and app.game.run.mode==Race.Run.FREE:
				app.command("checkpoint")
				return
			skill = down
			if down and app.count<=0.: app.primary = true
		JOY_BUTTON_Y:
			alt = down
			if down and app.count<=0.: app.secondary = true
		JOY_BUTTON_LEFT_SHOULDER: rear = down
		JOY_BUTTON_RIGHT_SHOULDER:
			if down: app.command("camera",app.camera.mode+1)

func handle(app,event: InputEvent) -> bool:
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton):
		if active and (event is InputEventKey and event.pressed or event is InputEventScreenTouch and event.pressed or event is InputEventMouseButton and event.pressed or event is InputEventMouseMotion and event.relative.length()>3.):
			disable(app.gui)
		return false
	var axis := event is InputEventJoypadMotion
	var intentional: bool = absf(event.axis_value)>.36 if axis else event.pressed
	if not active or device!=event.device:
		if not intentional: return false
		release()
		device = event.device
		active = true
		hint_time = app.gui.anim
		stage = ""
		app.gui.cursor = Vector2(-10,-10)
	if app.gui.stage=="broadcast" and not app.dialog:
		if not axis and event.pressed:
			match event.button_index:
				JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_DPAD_LEFT: app.command("follow",-1)
				JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_DPAD_RIGHT: app.command("follow",1)
				JOY_BUTTON_Y: app.command("camera",app.camera.mode+1)
				JOY_BUTTON_A: app.command("watch" if app._offer_watch() else "settle")
				JOY_BUTTON_B,JOY_BUTTON_START: app.command("settle")
		return true
	var racing: bool = app.state=="race" and app.dialog==""
	if axis:
		var v: float = event.axis_value
		match event.axis:
			JOY_AXIS_TRIGGER_RIGHT: throttle = v>.17
			JOY_AXIS_TRIGGER_LEFT: brake = v>.17
			JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y:
				var x: bool = event.axis==JOY_AXIS_LEFT_X
				var last := horizontal if x else vertical
				var edge := int(signf(v)) if absf(v)>.60 else 0 if absf(v)<.34 else last
				if x:
					horizontal = edge
					stick.x = _axis(v)
				else:
					vertical = edge
					stick.y = _axis(v)
				if not racing and edge and edge!=last:
					_move(app,(Vector2.RIGHT if x else Vector2.DOWN)*edge)
	elif racing:
		_drive_button(app,event.button_index,event.pressed)
	elif event.pressed and app.state!="finish":
		_menu_button(app,event.button_index)
	elif not event.pressed:
		# A button may be released while pausing, finishing or changing a page.
		if event.button_index==JOY_BUTTON_A: boost = false
		if event.button_index==JOY_BUTTON_X: skill = false
		if event.button_index==JOY_BUTTON_Y: alt = false
		if event.button_index==JOY_BUTTON_LEFT_SHOULDER: rear = false
	app.gui.panel.queue_redraw()
	return true

func rumble(kind: String) -> void:
	if not active or not vibration or device<0: return
	var pulse: Vector3
	match kind:
		"pop","rocket": pulse = Vector3(.33,.38,.16)
		"triple","drift": pulse = Vector3(.19,.09,.07)
		"tumble","orange","hit": pulse = Vector3(.28,.53,.18)
		"land": pulse = Vector3(.12,.26,.092)
		"draft_pass","smash": pulse = Vector3(.29,.37,.13)
		_: return
	var now := Time.get_ticks_msec()
	if now<_last_rumble+80 or not Input.get_connected_joypads().has(device): return
	Input.start_joy_vibration(device,pulse.x,pulse.y,pulse.z)
	_last_rumble = now
