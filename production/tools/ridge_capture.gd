extends SceneTree
## A continuous Movie Maker take using the live camera, steering, timing,
## game audio and race order. Requires --fixed-fps 60. See production/RIDGE.md.
const HZ := 60
const Pilot = preload("res://production/tools/summit_pilot.gd")
# Forest, driver, race type, camera, dashboard, launch boost, end distance.
const TAKES := {
	"pass": [false, 2, 0, 0, true, false, 2400],
	"trail": [true, 2, 0, 0, true, true, 2400],
	"sunset": [false, 2, 4, 0, false, false, 1520],
	"cockpit": [true, 1, 0, 2, false, true, 710],
	"low": [false, 0, 0, 1, false, true, 455],
}
var app
var pilot := Pilot.new()
var music
var recipe: Array
var frame := 0
var live := 0
var last := -1
var closing := 0
var result := 0
var events := {}
var name := ""

func _initialize() -> void:
	call_deferred("_begin")

func _begin() -> void:
	var args := OS.get_cmdline_user_args()
	name = args[0] if args.size() else "pass"
	if not TAKES.has(name):
		push_error("Choose from " + str(TAKES.keys()))
		quit(2)
		return
	recipe = TAKES[name]
	seed(683001)
	app = load("res://rally.tscn").instantiate()
	app.auto_pause = false
	app.testing = true
	app.adaptive = false
	root.add_child(app)
	app.set_process(false)
	app.set_process_input(false)
	app.set_process_unhandled_key_input(false)
	root.gui_disable_input = true
	app.cfg = ConfigFile.new()
	app.album.load_from(app.cfg)
	app.sound.levels.reset()
	if OS.get_environment("NAIWA_FX_ONLY")=="1": app.sound.levels.set_level(0, 0)
	app.muted = false
	app.sound.toggle(false)
	app.command("quality",1)
	app.command("motion",2)
	app.command("car",recipe[1])
	app.command("discipline",recipe[2])
	app.command("course",int(recipe[0]))
	music = load("res://ui/theme.gd").new()
	root.add_child(music)
	music.start(false,app.sound.levels.gain[0])
	music.follow(app)
	print("TAKE ",name," ",recipe," ",root.size)

func _note(kind: String,c: Dictionary,_data) -> void:
	if c.bot: return
	events[kind] = events.get(kind,0)+1
	if kind in ["rocket","hit","fly","line","go","pass","land","gate","triple","pop","smash","dodge","magnet","sling","ready","draft_pass"]:
		print("EVENT ",frame," ",kind," s=",roundi(c.s)," rank=",app.game.rank)

func _stop() -> void:
	print("CUT ",frame," ",events)
	music.silence(true)
	app.sound.toggle(true)
	closing = 1

func _process(_delta: float) -> bool:
	if closing:
		closing += 1
		if closing==8:
			music.queue_free()
			app.queue_free()
		# With a headless, unbounded test clock the mixer can still have
		# active voices when capture stops mid-lap. Drain them before exit.
		if closing==14 and Engine.get_write_movie_path().is_empty():
			OS.delay_msec(45)
		if closing>=24: quit()
		return false
	if not app: return false
	frame += 1
	if frame==HZ*2:
		app.command("start")
		app.command("camera",recipe[3])
		app.hidden_ui = not recipe[4]
		app.game.event.connect(_note)
	if app.state=="race":
		var car: Dictionary = app.game.me
		if app.count>0.:
			app.fixed_inputs = {"throttle":true,"nitro":recipe[5] and app.count<.52}
		else:
			# Same 30 Hz controller as the headless chase audit.
			if live%2==0: app.fixed_inputs = pilot.input(app.game)
			live += 1
		var mark := floori(car.s/25.)
		if mark!=last:
			last = mark
			print("TRACK %d %.2f %.1f %.2f %.1f %s" % [frame,car.s,car.v*3.6,car.height,app.camera.fov,car.alt])
		if recipe[6]<2400 and car.s>=recipe[6]:
			_stop()
			return false
	if app.state=="results":
		result += 1
		if result==1:
			print("RESULT ",frame," rank=",app.game.rank," finish=",app.game.me.finish," valid=",app.game.run.valid)
			if not app.game.run.valid or not app.game.me.finish:
				quit(3)
				return false
		if result==HZ*2:
			_stop()
			return false
	app._process(1./HZ)
	if frame>HZ*94: quit(4)
	return false

