extends SceneTree
## Optional: godot --headless --audio-driver Dummy --path . --script res://race/check.gd
## Simulate both courses with fixed actions, without rendering or audio.

const Race = preload("res://race/race.gd")
const DT := 1.0/90.0
var race := Race.new()
var events := {}
var failures := 0


func _record(kind:String, who:Dictionary, _payload:Variant) -> void:
	var key := kind+str(who.idx)
	events[key] = events.get(key,0)+1


func _check(valid:bool, message:String) -> void:
	if not valid:
		push_error(message)
		failures += 1


func _init() -> void:
	race.event.connect(_record)
	# Local runs cover everything. CI distributes adjacent drivers across cores.
	var part := -1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--ci-race-part="):
			part = arg.get_slice("=",1).to_int()
	if part <= 0:
		_abilities()
		_exhibition()
		_inputs()
		_lap_transition()
	var scenario := 0
	for course in [false,true]:
		for solo in [true,false]:
			for driver in 5:
				if part < 0 or scenario % 4 == part:
					_simulate(course,solo,driver)
				scenario += 1
	if part < 0:
		print("20 race scenarios, controls and abilities. Failures: ",failures)
	else:
		print("Race part ",part,". Failures: ",failures)
	quit(1 if failures else 0)


func _setup_pair(a:int,b:int,gap:float) -> Dictionary:
	race.setup(a,false,false,451)
	for c in race.cars:
		c.cd = 0.0
		c.u = 0.0
		c.s = 250.0+gap if c.idx==b else 250.0
		c.v = 28.0
		c.bot = false
		c.out = c.idx!=a and c.idx!=b
	events.clear()
	return race.cars[b]


func _tick(steps:int,inp:Dictionary={"throttle":true}) -> void:
	for i in steps:
		race.step(DT,inp)


func _abilities() -> void:
	var rival := _setup_pair(1,0,13)
	_check(race.use(race.me),"Boat action")
	_tick(113)
	_check(events.get("launch1",0)==10 and rival.dmg==1,"Paired volley must debit once")
	_tick(60)
	_check(rival.hit==0 and rival.protection>0,"Hit animation expires during damage protection")
	rival = _setup_pair(0,1,-11)
	_check(race.use(rival),"Start rival action")
	_tick(40)
	_check(race.use(race.me),"Counter window")
	_tick(152)
	_check(rival.cause=="backfire" and rival.out and events.get("out1",0)==1,"Counter and retirement")
	rival = _setup_pair(0,2,-17)
	_check(race.use(race.me,true),"Smoke")
	_tick(81)
	_check(rival.smoked>0 and rival.dmg==0 and race.me.smoked==0,"Smoke should only obscure following rivals")
	rival = _setup_pair(2,0,7)
	rival.dmg = 1
	_check(race.use(race.me,true),"Rope")
	_tick(75)
	_check(rival.snag>0,"Tether contact")
	_tick(101)
	_check(rival.cause=="rope" and rival.out,"Tether retirement")
	rival = _setup_pair(2,3,10)
	rival.dmg = 2
	_check(race.use(race.me),"Soda")
	_tick(100)
	_check(rival.out and race.items.any(func(p): return p.kind=="spill"),"Soda spill and retirement")
	rival = _setup_pair(3,2,12)
	_check(race.use(race.me),"Balloons")
	_tick(120)
	_check(rival.dmg==0 and events.has("block2") and events.get("launch3",0)==13,"Umbrella block")
	rival = _setup_pair(3,4,10)
	_check(race.use(race.me),"Volley on unshielded target")
	_tick(120)
	_check(rival.dmg==1,"Balloon volley must debit once")
	race.setup(4,false,true,1)
	race.me.s = Race.FORK-60.0
	race.me.v = 34.0
	_check(race.use(race.me),"Wheelchair dash")
	_tick(310)
	_check(race.me.s>Race.GATE and race.me.alt and race.open and race.me.usedTunnel,"Tunnel assist and gate")


func _inputs() -> void:
	race.setup(3,false,true,15)
	events.clear()
	_tick(250)
	var before: float = race.me.v
	_tick(42,{"brake":true,"steer":1.0})
	_check(race.me.u>0 and race.me.v<before and race.me.drift>0.38,"Steer and slide")
	_tick(5)
	_check(race.me.boost==0 and not events.has("drift3"),"No payout on straight road")
	race.setup(3,false,true,15)
	race.me.s = 300.
	race.me.u = 3.
	race.me.v = 36.
	_tick(42,{"brake":true,"steer":-1.0})
	_tick(5)
	_check(race.me.boost>0 and events.get("drift3",0)==1,"Drift release on a real corner")
	var energy: float = race.me.energy
	_tick(10,{"throttle":true,"nitro":true})
	_check(race.me.nitro and race.me.energy<energy and events.get("boost3",0)==1,"Boost")


func _lap_transition() -> void:
	for mode in [Race.Run.CLASSIC,Race.Run.FREE,Race.Run.STYLE]:
		race.setup(2,false,false,451,mode)
		var car := race.me
		car.s = Race.L-.12
		car.v = 36.
		car.cd = 2.
		car.energy = 81.
		car.caps = 8
		car.coin = 22
		race.time = 48.
		race.run.furthest = car.s
		race.run.splits = PackedFloat64Array([8.,16.,24.,32.,40.])
		race.run.score = 150
		race.run.pending = 30
		_tick(1)
		_check(car.lap==2 and car.s>0. and car.s<1. and not race.done and not car.finish,"Carry first crossing overshoot")
		_check(car.first_time>48. and car.first_time<race.time and race.run.splits.size()==6 and race.run.splits[5]==car.first_time,"Interpolate the halfway split")
		_check(car.v>35. and car.cd>1.9 and car.energy>=81. and car.caps==8 and car.coin==0,"Keep momentum, cooldowns and inventory")
		_check(race.run.valid and race.run.score==180 and race.run.pending==0,"Bank the combo exactly once")
		if mode==Race.Run.FREE:
			_tick(20)
			_check(race.run.retry(race) and car.lap==2 and race.run.checkpoint==Race.L and car.s<1. and race.run.splits.size()==6,"Retry from second start")
			_tick(360)
			_check(race.run.valid and race.run.checkpoint>Race.L and race.run.retry(race) and car.lap==2,"Second descent checkpoints")
	var other := _setup_pair(2,0,0.)
	race.me.lap = 2
	race._contacts()
	_check(other.u==0. and race.me.u==0.,"No contact between descents")
	other.s += 8.
	_tick(4)
	_check(race.rank==1 and race.me.tow==-1 and race.duel.opponent(race,race.me,"rope").is_empty(),"Rank by total distance without drafting or targeting across descents")


func _simulate(wood:bool,solo:bool,idx:int) -> void:
	race.setup(idx,wood,solo,6788+idx*7)
	events.clear()
	_check(race.track.vertical_drop==(655 if wood else 349),"Elevation range")
	var c := race.me
	var max_height := 0.0
	var exposure := 0.0
	var speed_sum := 0.0
	for frame in 25200:
		var goal := 0.0
		if not wood:
			if c.s<242:
				goal = -3.23
			elif c.s<805:
				goal = 3.34
			elif c.s<1126:
				goal = 2.74
			elif c.s<1468:
				goal = -3.52
			else:
				goal = -1.1 if c.alt else 4.6
		# Anticipate steering lag. The old proportional-only controller
		# steered at the lane in midair, now a request for a spin.
		var feed: float = 0.0 if c.alt else race.track.curvature(c.s+7)*c.v*c.v*(0.0037 if wood else 0.006)
		var steer := 0.0 if c.air else clampf((goal-c.u-c.vu*0.27-c.yaw*2.7)*0.35+feed,-1,1)
		race.step(DT,{"steer":steer,"throttle":true,"skill":not solo and c.s>90,"alt":not solo and c.s>140,
			"nitro":c.energy>48 or (c.nitro and c.energy>3)})
		for other in race.cars:
			if not is_finite(other.s+other.u+other.v+other.vu+other.height) or other.height<0 or (wood and other.alt):
				_check(false,"Invalid vehicle state")
				return
		max_height = maxf(max_height,c.height)
		if c.air: exposure += DT
		speed_sum += c.v*DT
		if race.done:
			break
	_check(race.done and (c.out or c.finish>0),"Race must terminate")
	_check(race.leaders.size()==(1 if solo else 5) and race.leaders[race.rank-1].idx==idx,"Classification")
	_check(not solo or (not c.out and c.finish>0 and c.s==Race.L),"Solo finish")
	if not c.out:
		_check(c.lap==2 and c.first_time>0 and c.first_time<c.finish and race.run.valid and race.run.splits.size()==12,"Complete two descents")
		_check(events.get("lap"+str(idx),0)==1 and events.get("line"+str(idx),0)==1,"One transition and one finish")
		_check(c.flights==events.get("fly"+str(idx),0) and c.flights==events.get("land"+str(idx),0),"Jump sequence")
		if wood:
			_check(c.flights==9*race.laps,"Missing forest jump")
		elif solo:
			_check(c.flights>=4 and c.usedTunnel and not c.alt and events.get("gate"+str(idx),0)==2,"Ramps and a fresh tunnel gate on each descent")
	if solo:
		_check(c.good==c.flights and c.crashes==0,"Neutral-air solo run should land safely")
		_check(max_height>1.2,"Suspension did not clear the trail")
	print("forest=",wood," solo=",solo," id=",idx," time=",snappedf(race.time,0.01),
		" peak=",snappedf(race.run.peak,.01)," avg=",snappedf(speed_sum/race.time,.01),
		" air=",snappedf(exposure,.01)," height=",snappedf(max_height,.01)," safe=",c.good,
		" rank=",race.rank," flights=",c.flights," retired=",c.out)
	var stopped_clock := race.time
	var stopped_events := events.duplicate()
	race.settle_results()
	_check(race.time==stopped_clock and events==stopped_events,"Settlement should not play events or affect the timer")
	_check(race.leaders.all(func(o): return o.finish>0 or o.out),"Full results")


func _exhibition() -> void:
	for dt in [1.0/30.0,1.0/60.0,1.0/90.0,0.103]:
		var reel := preload("res://race/reel.gd").new()
		var causes := []
		var routes := {}
		var fastest := 0.
		var over_shoulder := 0.
		_check(reel.race.me.idx==2,"The exhibition opens on Naiwa")
		events.clear()
		reel.race.event.connect(_record)
		reel.race.event.connect(func(kind, _car, data):
			if kind=="out":
				causes.append(data)
		)
		for frame in 3000:
			routes[Vector2i(int(reel.race.forest),int(reel.evening))] = true
			fastest = maxf(fastest,reel.race.me.v)
			if reel.race.forest:
				var eye: Dictionary = reel.shot
				var half := reel.race.track.half_width(eye.s+eye.a)
				over_shoulder = maxf(over_shoulder,absf(eye.u+eye.x)-half)
			reel.step(dt)
			if reel.done:
				break
		_check(over_shoulder==0.,"Keep exhibition cameras inside the forest road")
		_check(routes.size()==4 and fastest>=40.,"Show both courses, times of day and the fast tracking shots")
		_check(reel.done and is_equal_approx(reel.time,28.0),"Exhibition length")
		_check(causes==["backfire","soda","rope"] and events.has("block2") and events.has("gate4"),"Directed interactions")
