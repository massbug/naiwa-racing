extends SceneTree
## Exercise actual countdown, fixed-step accumulator, camera, score screen
## and touch retry using a disposable profile. Never writes player records.
const Race = preload("res://race/race.gd")
const Run = Race.Run
var errors := 0
var checks := 0
var app

func _init() -> void:
	call_deferred("run")

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(label)

func _frame(dt: float) -> void:
	app._process(dt)

func _timing_straight() -> void:
	for wood in [false,true]:
		app.command("course",int(wood))
		app._start()
		app.count = 0.
		var r = app.game
		var car: Dictionary = r.me
		var rival: Dictionary = r.cars[(car.idx+1)%5]
		car.s = Race.L-.15
		car.v = 43.
		rival.lap = 2
		rival.s = 7.
		app.camera.flow_speed = .95
		app._render(1./60.)
		var link = app.lap_link
		check(link.visible and r.leaders.size()==5 and app.rigs[rival.idx].visible,"Rival across timing line")
		var before: Vector3 = link.to_local(app.rigs[rival.idx].position)
		r.step(1./90.,{"throttle":true})
		app._render(1./60.)
		check(car.lap==2 and r.forest==wood and app.stage.wood==wood and link.visible,"Stay on the same course")
		check(before.distance_to(link.to_local(app.rigs[rival.idx].position))<1.,"Continuous rival position")
		check(app.camera.flow_speed>.85 and app.camera.transform.is_finite(),"Preserve chase speed")
		car.s = Race.L-4.
		app._render(1./60.)
		check(not link.visible,"Unobstructed final finish")
		app.command("home")
	app.command("course",0)

func run() -> void:
	app = load("res://rally.tscn").instantiate()
	app.testing = true
	app.auto_pause = false
	root.add_child(app)
	app.set_process(false)
	app.cfg = ConfigFile.new()
	app.assist = 0
	app.gui.assist = 0
	app.woods = false
	app.selected = 2
	for i in Run.NAMES.size():
		check(app.discipline==i and app.gui.discipline==i,"Menu mode %s"%i)
		app.command("solo")
		await process_frame
	check(app.discipline==Run.CLASSIC,"Mode wrap")
	app.command("events")
	await process_frame
	await process_frame
	check(app.gui.buttons.filter(func(b): return b[1]=="discipline").size()==Run.NAMES.size(),"All modes selectable")
	app.command("back")
	app.command("discipline",Run.LIGHT)
	app._start()
	app.count = 0.
	app._render(.01)
	check(app.gates.visible and app.gates.planes[0].visible and app.stage.dusk,"First light gate")
	if app.touch.enabled:
		check(not app.touch._zones.has("alt"),"No secondary attack in light mode")
	app.command("home")
	app.command("discipline",Run.CLASSIC)
	check(not app.gates.visible and not app.stage.dusk,"Restore daylight")
	_timing_straight()
	app.command("discipline",Run.CUP)
	app.command("start")
	check(app.festival.visible and not app.game.solo and not app.game.cup.final,"Festival on the grid")
	app.count = 0.
	app.fixed_inputs = {"throttle":true}
	for i in 1600:
		_frame(.1)
		if app.state=="results": break
	check(app.state=="results" and app.game.cup.settled,"Opener settled")
	var order: PackedInt32Array = app.game.cup.opener.duplicate()
	app.command("home")
	check(not app.festival.visible and app.gui.cup_resume,"Saved stage offered")
	app.command("start")
	check(app.game.cup.final and app.game.forest and app.stage.dusk and app.game.rank==5-order.find(2),"Resume on reversed grid")
	app.command("pause")
	app.command("again")
	check(app.game.cup.final and app.count>3 and app.game.cup.opener==order,"Restart only current leg")
	app.command("home")
	app.command("discipline",Run.CLASSIC)
	check(not app.festival.visible and not app.stage.dusk,"Leave festival")
	app.cfg = ConfigFile.new()
	app.fixed_inputs = {}
	var reference: Array = []
	var aerial: Array = []
	for fps in [30,45,60,90,120]:
		app.discipline = Run.TIME
		app._start()
		app.fixed_inputs = {"throttle":true,"steer":-0.11}
		for f in 10*fps:
			if f==6*fps: app.fixed_inputs = {"throttle":true}
			_frame(1.0/fps)
		var r = app.game
		var c: Dictionary = r.me
		var result := [r.time,c.s,c.u,c.v,c.vu,c.yaw,c.air,c.flights,c.height,c.landing,r.run.score]
		print(fps," fps, after countdown: ",result)
		if not reference: reference = result
		check(result==reference and is_equal_approx(r.time,6.8),"Fixed step %d"%fps)
		check(app.camera.transform.is_finite(),"Camera %d"%fps)
		# Launch repeatedly with a steering and flip window aligned to
		# multiples of 200 ms, representable at all five test rates.
		app._start()
		app.count = 0.
		r = app.game
		c = r.me
		c.s = 177.0
		c.u = -3.22
		c.v = 36.0
		r.run.furthest = c.s
		Race.Terrain.sample(r.track,c)
		for frame in 3*fps:
			var turn := float(frame>=int(.8*fps) and frame<int(1.6*fps))
			app.fixed_inputs = {"throttle":true,"brake":frame<int(.4*fps),"steer":turn,"pitch":turn}
			_frame(1./fps)
		var landed := [r.time,c.s,c.v,c.u,c.air_distance,c.turns,c.flips,c.landing,r.run.pending]
		if not aerial: aerial = landed
		check(landed==aerial and c.turns==1 and c.flips==1 and c.landing==3,"Jump at %d"%fps)
		await process_frame
	app.discipline = Run.FREE
	app._start()
	app.count = 0.
	app.fixed_inputs = {"throttle":true}
	for i in 284: _frame(1./30.)
	var free = app.game
	check(free.run.checkpoint==212 and app.stage.descent.alpine.visible,"Shelf and checkpoint")
	var mark: float = free.run.spawn.s
	if app.touch.enabled:
		var pad = app.touch
		check(not pad._zones.has("alt"),"Free pedal layout")
		for down in [true,false]:
			var e := InputEventScreenTouch.new()
			e.index = 8
			e.position = pad.panel.get_global_transform_with_canvas()*pad._zones.skill.get_center()
			e.pressed = down
			pad._input(e)
		_frame(1./60.)
	else: app.command("checkpoint")
	check(free.me.s==mark and free.run.pending==0 and app.count==0,"Retry from HUD")
	app.command("pause")
	app.command("assist",2)
	check(app.assist==2 and app.game.assist==2,"Manual assist")
	if app.touch.enabled:
		app.command("settings")
		app.command("settings_tab",1)
		await process_frame
		check(app.gui.buttons.any(func(b): return b[1]=="assist"),"Mobile selector")
		app.command("back")
	app.command("resume")
	app.command("again")
	check(app.game.me.s==0 and app.count<1,"Quick restart")
	for mode in [Run.TIME,Run.STYLE,Run.FREE,Run.LIGHT]:
		app.discipline = mode
		app.command("home")
		app.command("start")
		app.assist = 0
		app.game.assist = 0
		app.count = 0.
		var r = app.game
		var c: Dictionary = r.me
		for tick in 23000:
			var steer := clampf((-3.22-c.u-c.vu*.24)*.33,-1,1)
			if c.air: steer = 1.0 if c.airtime>.11 and c.airtime<.82 else 0.0
			r.step(1./90.,{"throttle":true,"steer":steer,"brake":not c.air and c.lip-c.s<20 and c.lip-c.s>1.6})
			if tick%45==0:
				app._render(.05)
				if not app.camera.transform.is_finite() or not app.rigs[c.idx].transform.is_finite():
					check(false,"Orientation")
					break
			if r.done: break
		_frame(1./60.)
		for i in 24: _frame(.1)
		await process_frame
		check(app.state=="results" and c.finish>0 and r.run.valid,"Results %d"%mode)
		check(app._best()>0 if mode!=Run.FREE else app._best()==0,"Record %d"%mode)
		if mode==Run.TIME:
			app.command("again")
			var ghost = app.ghost
			app.game.time = 10.
			ghost.follow(app.game)
			check(ghost.samples.size()>800 and app.game.run.reference.size()==12,"Loaded previous run")
			var at: Vector3 = ghost.samples[200]
			app.game.me.s = 320.
			ghost.follow(app.game)
			check(ghost.visible and ghost.position.is_equal_approx(at) and app.game.leaders.size()==1,"Ghost is scenery only")
			check(ghost.shape.find_children("*","MeshInstance3D",true,false).any(func(part): return part.is_visible_in_tree() and part.material_override!=null),"Ghost mesh visible")
			app.command("home")
			check(not ghost.visible,"Ghost reset")
		await process_frame
	app.discipline = Run.CLASSIC
	app.command("home")
	app._start()
	app.count = 0.
	app.game.duel.retire(app.game,app.game.me,"stone")
	app.game.done = true
	_frame(1./60.)
	check(app.state=="finish" and app.standings!=null,"Start remaining drivers")
	for frame in 1100:
		_frame(1./60.)
		if app.state=="results": break
	check(app.state=="results" and app.standings==null and app.game.leaders.all(func(o): return o.finish or o.out),"Resolved the finish table")
	app.command("home")
	app.command("help")
	await process_frame
	check(app.gui.stage=="help","Guide")
	print("Scene checks: ",checks," failures=",errors," touch=",app.touch.enabled)
	quit(1 if errors else 0)
