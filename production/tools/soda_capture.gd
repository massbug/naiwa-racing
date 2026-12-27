extends SceneTree
## Capture one uninterrupted 30 Hz take with Movie Maker. Select one of
## "classic", "tour" or "relay" after --. Use a temporary HOME, like input_test.
const Race = preload("res://race/race.gd")
const HZ := 30.
var app
var mode := ""
var frame := 0
var result := 0
var music
var pilot
var elapsed_mark := -1
var events := {}
var last := ""
var closing := 0

func _initialize() -> void:
	call_deferred("_begin")

# Earn the map, car and prizes by driving the preceding stops in memory.
func _qualify() -> bool:
	for index in 7:
		var race := Race.new()
		race.setup(2,false,false,1617,0,index)
		var guide = load("res://production/tools/summit_pilot.gd").new()
		if race.caps: race.me.launch = 1.26
		for tick in 3600:
			var keys: Dictionary = guide.input(race)
			for step in 3: race.step(1./90.,keys)
			if race.done: break
		race.settle_results()
		if not app.album.score_run(app.cfg,race): return false
	return app.album.open(7) and app.album.owns(3)

func _begin() -> void:
	var args := OS.get_cmdline_user_args()
	mode = args[0] if args.size() else "classic"
	if mode not in ["classic","tour","relay"]:
		quit(2)
		return
	app = load("res://rally.tscn").instantiate()
	app.auto_pause = false
	app.testing = true
	root.add_child(app)
	app.cfg = ConfigFile.new()
	app.album.load_from(app.cfg)
	app.set_process(false)
	# Never feed local keyboard, controller or pointer input into a scripted take.
	app.set_process_input(false)
	app.set_process_unhandled_key_input(false)
	root.gui_disable_input = true
	app.sound.levels.reset()
	app.muted = false
	app.sound.toggle(false)
	app.command("quality",1)
	pilot = load("res://production/tools/summit_pilot.gd").new()
	if mode=="tour" and not _qualify():
		push_error("Could not unlock the course")
		quit(1)
		return
	app.command("car",1 if mode=="classic" else 2)
	if mode=="tour": app.command("closet")
	if mode=="relay": app.command("relay")
	music = load("res://ui/theme.gd").new()
	root.add_child(music)
	music.start(false,1.)
	music.follow(app)

func _mark(kind: String,c: Dictionary,_data) -> void:
	if c.bot: return
	events[kind] = events.get(kind,0)+1
	if kind in ["rocket","hit","fly","line","go","pass","land","gate","triple","pop","orange","smash","dodge","magnet","sling","ready","draft_pass"]:
		print("EVENT ",frame," ",kind," s=",roundi(c.s)," rank=",app.game.rank)

func _open(cmd: String) -> void:
	app.command(cmd)
	app.game.event.connect(_mark)

func _keys(r) -> Dictionary:
	if app.count>0.:
		return {"throttle":true,"nitro":mode!="classic" and app.count<.52}
	if mode!="classic": return pilot.input(r)
	# Let the other cars launch first. Seek the cap line and fire the
	# ship's broadside with the normal primary button.
	var c: Dictionary = r.me
	var item: Dictionary = r.caps.next(c,clampf(c.v*1.6,48.,92.))
	var goal: float = item.u if item else 0.
	if c.s>1515 and c.s<1590: goal = 4.6
	var feed: float = 0. if c.alt else r.track.curvature(c.s+7)*c.v*c.v*.006
	var steer := 0. if c.air else clampf((goal-c.u-c.vu*.28-c.yaw*2.83)*.35+feed,-1,1)
	return {"throttle":true,"nitro":c.foam==6 or c.energy>48 or c.nitro and c.energy>4,"steer":steer,"skill":r.time>4.5}

func _process(_dt: float) -> bool:
	if closing:
		closing += 1
		if closing==6: app.queue_free()
		if closing>=17: quit()
		return false
	if not app: return false
	frame += 1
	if mode=="classic" and frame==85: _open("start")
	if mode=="tour":
		match frame:
			26: app.command("look",1)
			51: app.command("look",3)
			113: app.command("wear")
			136:
				app.command("tour")
				app.command("stop",7)
			228: _open("tour_play")
	if mode=="relay":
		match frame:
			43: app.command("flavour",1)
			110: _open("relay_play")
	if app.state=="race":
		app.fixed_inputs = _keys(app.game)
		var marker := floori(app.game.me.s/100.)
		if marker!=elapsed_mark:
			elapsed_mark = marker
			print("TRACK ",frame," ",marker*100)
	if result>0 or app.state=="results":
		result += 1
		if result==1:
			print("RESULT ",frame," ",app.game.rank," finish=",app.game.me.finish," stars=",app.album.stars," ",events)
			if not app.game.run.valid or not app.game.me.finish:
				quit(3)
				return false
		if mode=="relay" and result==94: app.command("again")
		if mode=="tour" and result==103: app.command("prize")
		if result>(172 if mode!="classic" else 111):
			print("CUT ",frame)
			music.silence(true)
			app.sound.toggle(true)
			closing = 1
			return false
	app._process(1./HZ)
	var state: String = app.state+" "+app.dialog
	if last!=state:
		print("SCENE ",frame," ",state)
		last = state
	if frame>3800: quit(4)
	return false
