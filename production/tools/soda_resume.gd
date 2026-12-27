extends SceneTree
## Run via production/tools/soda_resume. Each phase starts a separate engine
## process so that a surviving in-memory ConfigFile cannot hide a lost save.
const Pilot = preload("res://production/tools/summit_pilot.gd")
const Records = preload("res://runtime/records.gd")
const Save = preload("res://runtime/save.gd")
const SAVE := "user://rally.cfg"
var grid := PackedInt32Array([3,2,4,1,0,5])
var app
var errors := 0

func _initialize() -> void:
	var home := OS.get_environment("NAIWA_TEST_HOME")
	if home.is_empty() or not home.get_file().begins_with("naiwa-resume.") or not OS.get_user_data_dir().begins_with(home+"/"):
		printerr("Use production/tools/soda_resume with a disposable home.")
		quit(5)
		return
	call_deferred("_run")

func check(ok: bool,label: String) -> void:
	if not ok:
		errors += 1
		push_error(label)
	else:
		print("PASS ",label)

func _drive(expire := false) -> bool:
	var pilot = Pilot.new()
	for j in 3200:
		# Only inject inputs during the drive. Finish and save exactly as
		# during normal play, with no test override on the result screen.
		app.testing = app.state=="race"
		if app.testing:
			if expire: app.fixed_inputs = {"brake":true}
			elif app.count>0.: app.fixed_inputs = {"throttle":true,"nitro":app.count<.5}
			else: app.fixed_inputs = pilot.input(app.game)
		app._process(.1 if expire else 1./30.)
		if app.state=="results": return true
	return false

func _run() -> void:
	var phase := OS.get_cmdline_user_args()[0]
	if phase=="earn":
		if FileAccess.file_exists(SAVE):
			quit(6)
			return
		var cfg := ConfigFile.new()
		cfg.set_value(Records.GROUP,"pass_time",61.12)
		cfg.set_value(Records.GROUP,"pass_cup_grid_2",grid)
		cfg.set_value("game","muted",true)
		var old := Save.earlier_file()
		if old.is_empty() or not old.begins_with(OS.get_environment("NAIWA_TEST_HOME")+"/"):
			quit(6)
			return
		check(DirAccess.make_dir_recursive_absolute(old.get_base_dir())==OK,"Legacy user folder")
		check(cfg.save(old)==OK and not FileAccess.file_exists(SAVE),"Legacy profile written")
	app = load("res://rally.tscn").instantiate()
	app.auto_pause = false
	app.testing = phase=="earn"
	root.add_child(app)
	app.set_process(false)
	app.testing = false
	check(app.selected==2,"Default or persisted driver")
	check(app.muted and app.cfg.get_value(Records.GROUP,"pass_time",0.)==61.12 and Records.pending(app.cfg,false,2)==grid,"Time, cup and sound preserved")
	match phase:
		"earn":
			app.command("tour")
			app.command("tour_play")
			check(_drive() and app.album.stars==3,"Earn three stars")
			app.command("prize")
			app.command("wear")
			app.command("pace",2)
			app.command("relay")
			app.command("flavour",1)
			app.command("relay_play")
			check(_drive() and app.game.relay.passed,"First leg recorded")
			var original := ConfigFile.new()
			check(FileAccess.file_exists(SAVE) and original.load(Save.earlier_file())==OK and not original.has_section("summit_v1") and not original.has_section("relay_v1"),"Old file left intact")
		"resume":
			check(app.gui.relay.leg==2 and app.gui.relay.woods and app.gui.relay.bank>0.,"Second leg and bank reloaded")
			var kept: int = app.gui.relay.kept
			var seed_id: int = app.gui.relay.session
			var offers: PackedInt32Array = app.gui.relay.choices.duplicate()
			app.command("car",3)
			check(app.gui.relay.leg==1 and app.gui.relay.best==0 and app.rigs[3].hat.worn==0,"New driver has independent progress")
			app.command("car",2)
			app.command("relay")
			check(app.gui.relay.choices==offers and app.gui.relay.session==seed_id,"Same recipe on switching back")
			app.command("relay_play")
			app.command("again")
			check(app.game.relay.leg==2 and app.game.relay.kept==kept and app.game.relay.choices==offers,"Retry keeps the same leg and drinks")
			check(_drive(true) and app.game.course.expired,"Clock ran out")
		"after":
			check(app.gui.relay.leg==1 and app.gui.relay.best>=2400,"After expiry only the best distance remains")
		_: check(false,"Unknown phase")
	if phase!="earn":
		check(app.album.stars==3 and app.album.open(1) and app.album.pace==2 and app.album.worn[2]==1,"Tour, outfit and difficulty reloaded")
	app.queue_free()
	for i in 5: await process_frame
	print("Resume ",phase," failures=",errors)
	quit(int(errors>0))
