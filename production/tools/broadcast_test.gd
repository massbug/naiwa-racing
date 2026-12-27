extends SceneTree
## Exercise the finishing camera, spectating, UI and the recorded result together.
const Race = preload("res://race/race.gd")
const Score = preload("res://ui/theme.gd")
var app
var music
var failures := 0
var photos := OS.get_environment("NAIWA_BROADCAST_SHOTS")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = k
	app._unhandled_key_input(e)

func advance(count: int) -> void:
	for i in count:
		app._process(1./60.)
		music._process(1./60.)

func snap(label: String) -> void:
	if not photos.is_empty():
		for i in 7: await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_jpg(photos.path_join(label+".jpg"),.94)

func run() -> void:
	app = load("res://rally.tscn").instantiate()
	app.testing = true
	app.auto_pause = false
	root.add_child(app)
	app.set_process(false)
	app.set_process_input(false)
	app.cfg = ConfigFile.new()
	app.muted = false
	app.sound.toggle(false)
	AudioServer.set_bus_volume_db(0,-80.)
	music = Score.new()
	root.add_child(music)
	music.set_process(false)
	music.start(false,1.)
	music.follow(app)
	advance(50)
	check(music.stream==Score.SONG,"Garage")
	app.command("events")
	advance(50)
	check(music.stream==Score.EVENTS,"Event selector")
	app.command("back")
	app.command("car",2)
	app.command("course",0)
	app.command("discipline",0)
	app.command("start")
	app.count = 0.
	app.fixed_inputs = {"throttle":true}
	advance(290)
	check(music.stream==Score.RACE_SONG,"Downhill race")
	var r = app.game
	r.duel.retire(r,r.me,"stone")
	r.done = true
	advance(72)
	check(app.state=="finish" and app._offer_watch() and music.stream==Score.RETRY,"Retirement choice and score")
	var expected := Race.new()
	expected.copy_for_results(r)
	expected.settle_results()
	var frozen: float = r.time
	await snap("out")
	key(KEY_V)
	advance(48)
	check(app.watch_id>=0 and app.watch_id!=r.player and music.stream==Score.SPECTATE,"Watch and listen")
	check(app.state=="watch" and r.time==frozen and absf(app.standings.time-frozen-.8)<.012,"Live clock and frozen local result")
	var first: int = app.watch_id
	key(KEY_RIGHT)
	advance(8)
	check(app.watch_id!=first and app.gui.race.me.idx==app.watch_id,"Cycle live driver")
	key(KEY_LEFT)
	check(app.watch_id==first,"Cycle back")
	for i in 4:
		key(KEY_C)
		advance(12)
		check(app.camera.mode==(i+1)%4 and app.camera.transform.is_finite(),"Camera cycle")
		check(app.camera.seat.visible==(i==1),"Cockpit follows subject")
		await snap("view"+str(app.camera.mode))
		if i==1: check(app.camera.subject==app.watch_id,"Correct seat")
	key(KEY_3)
	advance(2)
	check(app.camera.mode==2 and r.me.out and r.player==2 and r.me.idx==2,"Spectator cannot take over driver")
	key(KEY_ENTER)
	for i in 450:
		if app.state=="results": break
		advance(1)
	advance(36)
	check(app.state=="results" and app.watch_id<0 and r.me.idx==2 and app.standings==null,"Settle on demand")
	check(app.camera.mode==0 and music.stream==Score.RETRY,"Restore camera and loss cue")
	for i in r.cars.size():
		check(r.leaders[i].idx==expected.leaders[i].idx and is_equal_approx(r.cars[i].finish,expected.cars[i].finish),"Spectating preserves finish order and times")
	await snap("result")
	app.command("home")
	app.command("course",1)
	app.command("start")
	app.count = 0.
	advance(45)
	check(music.stream==Score.FOREST_SONG,"Forest race")
	r = app.game
	r.duel.retire(r,r.me,"wall")
	r.done = true
	advance(40)
	app.command("watch")
	advance(3)
	first = app.watch_id
	if first>=0:
		app.standings.cars[first].finish = app.standings.time
		advance(2)
		check(app.watch_id>=0 and app.watch_id!=first,"Auto-follow another active driver")
		for car in app.standings.cars:
			if not car.out: car.finish = app.standings.time
		advance(5)
		check(app.watch_id<0 and app.state=="results","Last driver finished")
	else: check(false,"Forest spectator")
	app.command("home")
	app.command("course",0)
	app.command("start")
	app.count = 0.
	r = app.game
	r.time = 88.
	r.me.lap = 2
	r.me.s = Race.L
	r.me.finish = 88.
	r.me.u = 0.
	r.rank = 1
	r.leaders.erase(r.me)
	r.leaders.push_front(r.me)
	r.done = true
	advance(59)
	check(not app._offer_watch() and r.outcome()==1 and music.stream==Score.VICTORY,"Winner and podium track")
	await snap("win")
	app.command("settle")
	for i in 300:
		if app.state=="results": break
		advance(1)
	check(app.state=="results" and r.rank==1 and app.gui.race==r,"Return to results")
	await snap("podium")
	music.silence(true)
	app.sound.toggle(true)
	app.queue_free()
	for i in 8: await process_frame
	OS.delay_msec(60)
	print("Broadcast failures=",failures)
	quit(failures)
