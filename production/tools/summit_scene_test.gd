extends SceneTree
## Run once with NAIWA_TOUCH=1, once without. Click the actual drawn controls
## and drive from the countdown through the finish camera and rewards screen.
const Album = preload("res://runtime/album.gd")
const Race = preload("res://race/race.gd")
const Touch = preload("res://ui/touch.gd")
# Godot's expanded canvas keeps one dimension fixed. End on 16:9 for clicks.
const LAYOUTS := [
	Vector2(1600,1200), Vector2(1600,1000), Vector2(1950,900),
	Vector2(2000,900), Vector2(2160,900), Vector2(3200,900), Vector2(1600,900)
]
var app
var failures := 0
var checks := 0
var touch := false
var all_layouts := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool,description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func _key(k: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = k
	event.pressed = true
	app._unhandled_key_input(event)

func _layout() -> void:
	if not all_layouts:
		await _check_buttons()
		return
	var canvas: Control = app.gui.panel
	for size in LAYOUTS:
		canvas.size = size
		canvas.queue_redraw()
		await _check_buttons()
		check(canvas.size==size,"Canvas resized for %s" % size)

func _check_buttons() -> void:
	for i in 2: await process_frame
	var canvas: Control = app.gui.panel
	var bounds := Rect2(Vector2.ZERO,canvas.size)
	if touch: bounds = Touch.safe_area(canvas)
	var controls: Array = app.gui.buttons
	for i in controls.size():
		var a: Array = controls[i]
		var b: Rect2 = a[0]
		check(bounds.grow(1.).encloses(b),"Visible control %s in %s / %s, %s"%( [a[1],app.gui.stage,bounds,b] ))
		for j in i:
			# Adjacent buttons can share a border but not the tap centre.
			var other: Array = controls[j]
			var rect: Rect2 = other[0]
			check(not b.has_point(rect.get_center()) and not rect.has_point(b.get_center()),"Colliding buttons %s %s"%[a[1],other[1]])

func _click(cmd: String,value: int=-1) -> void:
	await _layout()
	for b in app.gui.buttons:
		if b[1]!=cmd or value>=0 and b[2]!=value: continue
		for down in [true,false]:
			if touch:
				var e := InputEventScreenTouch.new()
				e.index = 2
				e.position = b[0].get_center()
				e.pressed = down
				app.gui._pointer(e)
			else:
				var e := InputEventMouseButton.new()
				e.button_index = MOUSE_BUTTON_LEFT
				e.position = b[0].get_center()
				e.pressed = down
				app.gui._pointer(e)
		return
	check(false,"Missing control %s %s at %s"%[cmd,value,app.gui.stage])

func _nitro(down: bool) -> void:
	if touch:
		var event := InputEventScreenTouch.new()
		event.index = 7
		event.position = app.touch._zones.nitro.get_center()
		event.pressed = down
		app.touch._input(event)
		check(app.touch.nitro==down,"Touch boost")
		app.fixed_inputs = {"nitro":app.touch.nitro}
	else:
		app.fixed_inputs = {"nitro":down}
	app._process(1./60.)

func _landscape() -> void:
	app.command("course",0)
	var stage = app.stage
	var lifts = stage.features.lifts
	var ridge = stage.massif.stands[stage.massif.active].canopy
	check(lifts.lines.size()==2 and lifts.carriers.size()==14,"Surveyed cable lines and carrier count")
	stage.drive(151.,false,false,1.)
	var cabin: MeshInstance3D = lifts.carriers[0][1]
	var at := cabin.position
	stage.drive(151.,false,false,1.25)
	check(cabin.visible and cabin.position.distance_to(at)>1.4,"Cabins move along the cable")
	stage.drive(151.,false,false,1.)
	check(cabin.position.is_equal_approx(at),"Seeking the same instant restores the same cable geometry")
	stage.drive(721.,false,false,2.)
	check(not ridge.visible and stage.grove.visible,"Opaque woodland retains nearby trees")
	stage.drive(1347.,false,false,2.)
	check(ridge.visible and not cabin.visible,"Restore the skyline after leaving the canopy")
	stage.drive(1730.,true,true,2.)
	check(not ridge.visible and not stage.grove.visible and not stage.benches.visible,"Only hide the outside in a covered tunnel")
	check(stage.gallery.visible and stage.features.cache.beacons.visible,"Guide lights remain in the cave")
	stage.drive(1730.,false,false,2.)
	check(ridge.visible and stage.grove.visible and stage.benches.visible,"Main branch at the same distance must show the exterior")
	stage.drive(1760.,true,true,2.)
	app.command("course",1)
	check(not lifts.visible and stage.grove.visible and not stage.benches.visible,"Change course from inside a tunnel")
	check(app.fill.visible,"Forest garage lights the selected driver")
	app.command("reel")
	var steps := {}
	for frame in 288:
		if app.state!="reel": break
		steps[app.reel.index]=true
		check(not app.fill.visible and stage.wood==app.game.forest and stage.dusk==app.reel.evening,"Replay follows the shot and lighting schedule")
		app._process(.1)
	check(steps.size()==9 and app.state=="menu" and stage.wood and app.fill.visible,"Film returns to the selected course")
	app.command("course",0)
	check(not app.fill.visible and ridge.visible,"No garage light or visibility mask leaks to the ridge")

func run() -> void:
	# Exporting the mobile build instantiates the tool script off-tree.
	var before := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var preview := preload("res://landscape/stage.gd").new()
	preview.free()
	check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)==before,"No orphan from an unattached export preview")
	app = load("res://rally.tscn").instantiate()
	app.testing = true
	app.auto_pause = false
	root.add_child(app)
	app.set_process(false)
	app.cfg = ConfigFile.new()
	app.album.load_from(app.cfg)
	touch = app.touch.enabled
	_landscape()
	# The dummy display can report a square viewport even with --resolution.
	all_layouts = "--layouts" in OS.get_cmdline_user_args()
	if all_layouts or DisplayServer.get_name()=="headless":
		app.gui.panel.set_anchors_preset(Control.PRESET_TOP_LEFT,true)
		app.gui.panel.size = LAYOUTS[-1]
	await _layout()
	var paddock = app.gui.paddock
	check(paddock.views.is_empty(),"Garage does not load event photography")
	check(paddock.profiles.size()==2 and paddock.drop.size()==2,"Both course profiles")
	for lane in 2:
		var line: PackedVector2Array = paddock.profiles[lane]
		var route := Race.Track.new()
		route.setup(bool(lane))
		check(line.size()==121 and line[0]==Vector2.ZERO and line[-1].x==1.,"Distance from start to finish")
		check(paddock.drop[lane]==[349,655][lane],"Actual course drop")
		# The HUD labels the drop to the nearest metre. The graph retains
		# the fractional heights of the road, even at the finish line.
		check(roundi(line[-1].y*paddock.drop[lane])==paddock.drop[lane],"Finish elevation")
		for i in line.size():
			var m := i*20
			check(is_equal_approx(line[i].x,float(m)/Race.L) and absf(line[i].y*paddock.drop[lane]-(route.height(0.)-route.height(m)))<.001,"Road profile at %d m" % m)
	await _click("car",2)
	await _click("events")
	await _click("pace")
	await _click("back")
	check(app.album.pace==app.cfg.get_value(Album.GROUP,"pace",-1),"Pace saved")
	await _click("help")
	await _click("guide",2)
	check(app.gui.pit.guide==2 and app.dialog=="help","Help pages")
	await _click("back")
	if touch:
		await _click("settings")
		await _click("auto",0)
		await _layout()
		check(app.gui.buttons.filter(func(b): return b[1]=="test_key").size()==7,"Manual preview includes both skills and throttle")
		await _click("auto",1)
		await _click("size",2)
		await _click("back")
		check(app.touch.button_size==2 and app.dialog=="","Control settings")
	await _click("closet")
	await _click("look",6)
	check(app.rigs[2].hat.worn==6 and not app.album.owns(6),"Preview a locked hat")
	app.command("wear")
	check(not app.album.worn[2],"Cannot wear a locked hat")
	await _click("back")
	check(not app.rigs[2].hat.worn,"Leaving preview restores outfit")
	await _click("events")
	await _click("tour")
	await _layout()
	check(paddock.views.size()==1,"First event opens one route image")
	for idx in [1,2,4,5,10]:
		app.command("stop",idx)
		for frame in 2: await process_frame
	check(paddock.views.size()==6,"All course and time-of-day views reachable")
	for view in paddock.views.values():
		check(view is Texture2D and view.get_width()>=1280,"Course view included in build")
	await _click("stop",8)
	_key(KEY_ENTER)
	check(app.dialog=="tour" and not app.game,"Locked station cannot start via keyboard")
	await _click("stop",0)
	_key(KEY_DOWN)
	check(app.album.cursor==7,"Map navigation along return row")
	_key(KEY_UP)
	await _click("tour_play")
	var r = app.game
	check(r and r.tour.id==0 and app.tokens.visible and not app.oranges.visible and not app.gates.visible,"Start tour")
	app.count = 1.16
	app._process(.01)
	_nitro(true)
	for i in 6: app._process(.1)
	check(not r.me.launch,"Holding from before the window does not grant launch boost")
	_nitro(false)
	_nitro(true)
	_nitro(false)
	check(r.me.launch>0. and not r.me.v,"Ready on edge")
	app.count = .01
	app._process(.03)
	check(r.me.v>=5.2 and r.me.boost>0.,"Rocket ignition")
	await _layout()
	check(app.gui.buttons.any(func(b): return b[1]=="boost")!=touch,"Desktop boost is part of the speed readout")
	check(app.gui.buttons.any(func(b): return b[1]=="skill")!=touch,"Desktop skill and touch layer are exclusive")
	check(app.gui.dashboard.speed_center.x>0.,"Pickup trajectory targets the new cap meter")
	if touch: check(not app.touch._zones.has("alt"),"Single magnet button")
	_key(KEY_P)
	check(app.dialog=="pause" and not app.touch.active,"Pause clears touches")
	await _layout()
	check(not app.gui.buttons.any(func(b): return b[1] in ["boost","skill","alt"]),"Pause removes live controls")
	await _click("settings")
	if touch:
		await _layout()
		check(app.gui.buttons.filter(func(b): return b[1]=="test_key").size()==5,"Solo magnet preview matches the race")
		await _click("settings_tab",1)
	for level in [0,1,2]:
		await _click("motion",level)
		check(app.gui.motion_level==level and is_equal_approx(app.camera.motion,[0.,.58,1.][level]),"Saved camera movement preset")
	await _click("back")
	check(app.dialog=="pause","Return to pause after camera preset")
	await _click("mix")
	await _click("mix_close")
	await _click("ask_again")
	await _click("again")
	r = app.game
	check(app.count<1.6 and r.tour.id==0 and not r.me.caps and not r.me.launch,"Fast clean retry")
	var pilot = load("res://production/tools/summit_pilot.gd").new()
	for k in 3000:
		app.fixed_inputs = pilot.input(r) if app.count<=0. else {"nitro":app.count<.57}
		app._process(1./30.)
		if app.state=="results": break
	check(app.state=="results" and r.tour.flags==7 and app.album.stars==3 and app.album.visits==1,"Three-star finish")
	check(app.album.new_hat==1 and app.album.gained==3 and app.album.open(1),"First award and next route")
	await _click("advance")
	check(app.game.tour.id==1 and app.game.forest and app.album.stars==3,"Play next stop")
	app.command("home")
	check(not app.tokens.visible and not app.oranges.visible,"Clear props")
	_key(KEY_Y)
	await _click("look",1)
	await _click("wear")
	check(app.rigs[2].hat.worn==1 and app.album.worn[2]==1,"Wear unlocked prize")
	_key(KEY_J)
	await _click("stop",1)
	await _click("tour_play")
	check(app.rigs[2].hat.worn==1,"Equipment follows car into race")
	app.command("home")
	await _click("car",0)
	check(app.rigs[2].hat.worn==0 and app.rigs[0].hat.worn==0,"Separate driver choice")
	await _click("events")
	await _click("relay")
	await _click("flavour",1)
	var chosen: int = app.gui.relay.choices[1]
	await _click("relay_play")
	check(app.game.relay.chosen==chosen and app.oranges.visible and app.tokens.visible and not app.gates.visible,"Relay launch")
	_key(KEY_P)
	await _click("ask_again")
	await _click("again")
	check(app.game.relay.chosen==chosen and app.game.relay.leg==1 and app.game.course.credit==0.,"Retry same recipe")
	pilot = load("res://production/tools/summit_pilot.gd").new()
	for j in 3200:
		app.fixed_inputs = pilot.input(app.game)
		app._process(1./30.)
		if app.state=="results": break
	check(app.state=="results" and app.game.relay.passed and app.game.relay.best==2400,"Relay fixed-step finish")
	await _click("again")
	check(app.gui.stage=="relay" and app.gui.relay.leg==2 and app.gui.relay.kept==chosen,"Next recipe screen")
	await _click("back")
	await _click("car",1)
	_key(KEY_K)
	check(app.gui.relay.leg==1,"Other driver's fresh start")
	_key(KEY_ESCAPE)
	await _click("car",0)
	_key(KEY_K)
	check(app.gui.relay.leg==2 and app.gui.relay.woods,"Resume second leg from garage")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	check(app.game.relay.leg==2 and app.game.forest and app.game.relay.cursor==1,"Relay from keyboard")
	app.fixed_inputs = {"brake":true}
	for j in 900:
		app._process(.1)
		if app.state=="results": break
	check(app.game.course.expired and not app.game.relay.passed,"Stop when timer reaches zero")
	_key(KEY_ENTER)
	check(app.gui.relay.best>=2400 and app.gui.relay.leg==1 and app.album.stars==3,"Keep best distance and previous tour stars")
	_key(KEY_ESCAPE)
	await _click("car",2)
	app.command("pace",0)
	_key(KEY_ENTER)
	pilot = load("res://production/tools/summit_pilot.gd").new()
	for j in 6200:
		app.fixed_inputs = pilot.input(app.game) if app.count<=0. else {"nitro":app.count<.49}
		app._process(1./30.)
		if app.state=="results": break
	check(app.state=="results" and app.game.rank==1 and app.game.suggested_pace()==1,"Earn the optional challenge")
	var record: float = app.gui.record
	await _click("ranking")
	check(app.gui.stage=="ranking" and app.game.rank==1,"Show complete results")
	await _click("back")
	check(app.gui.stage=="results" and app.gui.record==record,"Back to summary without changing the run")
	await _click("rematch")
	check(app.state=="race" and app.game.pace==1 and app.count<1.5 and app.gui._previous_best==record and record>0,"Challenge uses new pace and current PB")
	check(app.album.pace==1 and app.cfg.get_value(Album.GROUP,"pace",-1)==1,"New pace saved on explicit click")
	_key(KEY_BACKSPACE)
	check(app.game.pace==1 and app.game.suggested_pace()==-1,"Normal restart keeps opponents")
	app.queue_free()
	for i in 6: await process_frame
	print("Summit scene failures=",failures," touch=",touch," checks=",checks)
	quit(int(failures>0))

