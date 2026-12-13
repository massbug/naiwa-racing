extends SceneTree
## Optional: godot --headless --path . --script res://race/check.gd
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
	_abilities()
	_exhibition()
	_inputs()
	for course in [false,true]:
		for solo in [true,false]:
			for driver in 5:
				_simulate(course,solo,driver)
	print("20 race scenarios, controls and abilities. Failures: ",failures)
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
	_check(race.me.boost>0 and events.get("drift3",0)==1,"Drift release")
	var energy: float = race.me.energy
	_tick(10,{"throttle":true,"nitro":true})
	_check(race.me.nitro and race.me.energy<energy and events.get("boost3",0)==1,"Boost")


func _simulate(wood:bool,solo:bool,idx:int) -> void:
	race.setup(idx,wood,solo,6788+idx*7)
	events.clear()
	_check(race.track.vertical_drop==(655 if wood else 349),"Elevation range")
	var c := race.me
	var max_height := 0.0
	for frame in 12600:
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
		var steer := clampf((goal-c.u)*0.66,-1,1)
		race.step(DT,{"steer":steer,"throttle":true,"skill":not solo and c.s>90,"alt":not solo and c.s>140,
			"nitro":c.energy>48 or (c.nitro and c.energy>3)})
		for other in race.cars:
			if not is_finite(other.s+other.u+other.v+other.vu+other.height) or other.height<0 or (wood and other.alt):
				_check(false,"Invalid vehicle state")
				return
		max_height = maxf(max_height,c.height)
		if race.done:
			break
	_check(race.done and (c.out or c.finish>0),"Race must terminate")
	_check(race.leaders.size()==(1 if solo else 5) and race.leaders[race.rank-1].idx==idx,"Classification")
	_check(not solo or (not c.out and c.finish>0 and c.s==Race.L),"Solo finish")
	if not c.out:
		_check(c.flights==events.get("fly"+str(idx),0) and c.flights==events.get("land"+str(idx),0),"Jump sequence")
		if wood:
			_check(c.flights==9,"Missing forest jump")
		elif solo:
			_check(c.flights>=4 and c.usedTunnel and not c.alt,"Ramps, fork, and tunnel exit")
	if solo:
		_check(max_height>1.2,"Suspension did not clear the trail")
	print("forest=",wood," solo=",solo," id=",idx," time=",snappedf(race.time,0.01),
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
		events.clear()
		reel.race.event.connect(_record)
		reel.race.event.connect(func(kind, _car, data):
			if kind=="out":
				causes.append(data)
		)
		for frame in 3000:
			reel.step(dt)
			if reel.done:
				break
		_check(reel.done and is_equal_approx(reel.time,28.0),"Exhibition length")
		_check(causes==["backfire","soda","rope"] and events.has("block2") and events.has("gate4"),"Directed interactions")
