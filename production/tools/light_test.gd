extends SceneTree

const Race = preload("res://race/race.gd")
const Run = Race.Run
const Lights = Run.LightRun
const Records = preload("res://runtime/records.gd")
const DT := 1./90.
var failures := 0
var starts := 0

func check(ok: bool,label: String):
	if not ok:
		push_error(label)
		failures += 1

func on_event(kind: String,c: Dictionary,_info):
	if not c.bot and kind=="boost": starts += 1

func hold():
	var r := Race.new()
	r.event.connect(on_event)
	for forest in [false,true]:
		for id in 5:
			starts = 0
			r.setup(id,forest,true)
			var pull := {"throttle":true,"nitro":true}
			for i in 2700: r.step(DT,pull)
			check(starts==1 and r.me.nitro_empty and not r.me.nitro and r.me.energy>50,"Held nitro")
			r.step(DT,{"throttle":true})
			for i in 90: r.step(DT,pull)
			check(starts==2,"Release and re-arm")
	r.setup(1,false,true)
	starts = 0
	for i in 120:
		r.step(DT,{"throttle":true,"brake":i>=20 and i<=80,"nitro":true})
	check(starts==1 and r.me.nitro,"Brake does not retrigger ignition")

func score():
	var r := Race.new()
	r.setup(1,false,true,123,Run.LIGHT)
	var c := r.me
	var lights := r.run.lights
	check(not r.use(c,true),"No second attack")
	var energy: float = c.energy
	for i in 3: r.step(DT,{"skill":true})
	check(lights.widened and c.energy<energy-39 and not r.use(c),"One purchase per gate")
	c.u = 3.
	c.s = lights.rows[0][0].s
	c.v = 39.
	lights.tick(r,c.s-.1,c.u,0,DT)
	check(lights.hits==1 and r.run.score==100 and not lights.widened,"Widening consumed on first row")
	c.u = -3.
	c.s = lights.rows[1][0].s
	lights.tick(r,c.s-.1,c.u,0,DT)
	check(lights.hits==1 and lights.streak==0 and lights.missed and r.run.score==100,"Miss breaks chain only")
	c.u = -3.2
	c.s = lights.rows[2][0].s
	lights.tick(r,c.s-.1,c.u,0,DT)
	check(lights.hits==1 and lights.index==3,"No gold from underneath")
	c.s = 314.
	c.u = -10.9
	c.v = 42.
	lights.tick(r,c.s-.2,c.u,.2,DT)
	check(lights.gold==1 and r.run.score==350,"Bridge and speed bonus")
	lights.tick(r,c.s,c.u,.2,DT)
	check(lights.hits==2 and r.run.score==350,"No double counting")
	c.energy = 20.
	check(not r.use(c),"Insufficient energy")
	check(Lights.tier(0)==0 and Lights.tier(2000)==1 and Lights.tier(3100)==2 and Lights.tier(4400)==3,"Medals")

func drive(woods: bool,id: int,try_gold: bool) -> int:
	var r := Race.new()
	r.setup(id,woods,true,1711,Run.LIGHT)
	var c := r.me
	var lights := r.run.lights
	for tick in 21600:
		var goal := 0.
		if lights.index<lights.rows.size():
			var row := lights.rows[lights.index]
			for gate: Lights.Gate in row:
				if gate.alt!=c.alt: continue
				goal = gate.u
				if not try_gold or goal< -7.:
					goal = row[0].u
					break
		if not woods and try_gold and c.s>1505 and c.s<r.FORK: goal = 4.6
		var feed: float = 0. if c.alt else r.track.curvature(c.s+7)*c.v*c.v*(.0037 if woods else .006)
		var steer := 0. if c.air else clampf((goal-c.u-c.vu*.27-c.yaw*2.7)*.35+feed,-1,1)
		r.step(DT,{"steer":steer,"throttle":true,"nitro":c.energy>48 or (c.nitro and c.energy>3)})
		if r.done: break
	print("woods=",woods," driver=",id," gold route=",try_gold," hits=",lights.hits," gold=",lights.gold," longest=",lights.longest," score=",r.run.score)
	check(c.finish>0 and r.run.valid and lights.index==lights.rows.size(),"Complete route")
	check(lights.hits>=24 and lights.hits<=42 and lights.longest>=4,"Gates reachable")
	if not woods: check(c.usedTunnel==try_gold,"Gallery branch")
	var cfg := ConfigFile.new()
	check(Records.finish(cfg,r) and Records.best(cfg,woods,Run.LIGHT)==r.run.score,"Record")
	check(not Records.finish(cfg,r) and Records.best(cfg,woods,Run.STYLE)==0 and Records.best(cfg,not woods,Run.LIGHT)==0,"Independent records")
	return r.run.score

func medals():
	var cfg := ConfigFile.new()
	var r := Race.new()
	for id in 5:
		r.setup(id,false,false)
		var c := r.me
		if id==4:
			c.dash = 1.
			r.event.emit("pass",c,null)
		else:
			var opponent: Dictionary = r.cars[(id+1)%5]
			r.event.emit("hit",opponent,{"kind":Run.TALENT_HITS[id],"owner":opponent})
			check(r.run.earned==0,"No medal for a rival")
			r.event.emit("hit",opponent,{"kind":Run.TALENT_HITS[id],"owner":c})
		check(r.run.earned==1,"Driver medal")
		r.run.splits = PackedFloat64Array([5.,10.,15.,20.,25.,30.,35.,40.,45.,50.,55.,61.])
		c.finish = 61.
		check(Records.finish(cfg,r) and not Records.finish(cfg,r),"Independent medals")
		r.setup(id,false,false)
		Records.load_run(cfg,r)
		check(r.run.collected==1 and Records.medals(cfg,true,id)==0,"Isolated course medals")
		r.me.usedTunnel = true
		r.me.s = Race.Track.EXIT
		r.run.furthest = r.me.s
		r.run.tick(r,r.me.s,DT,0.,0.)
		check(r.run.earned==2,"Gallery medal")
		r.run.splits = PackedFloat64Array([5.,10.,15.,20.,25.,30.,35.,40.,45.,50.,55.,65.])
		r.me.finish = 65.
		check(Records.finish(cfg,r) and Records.medals(cfg,false,id)==3 and Records.best(cfg,false,Run.CLASSIC)==61.,"Slower run keeps medals and best time")
		r.setup(id,true,false)
		r.me.perfect = 1
		r.rank = 1
		r.me.finish = 62.
		r.run.tick(r,0.,DT,0.,0.)
		check(r.run.earned==6,"Landing and victory")
		r.me.out = true
		r.run.splits = PackedFloat64Array([5.,10.,15.,20.,25.,30.,35.,40.,45.,50.,55.,62.])
		check(not Records.finish(cfg,r) and Records.medals(cfg,true,id)==0,"Retirements give no medals")

func _initialize():
	medals()
	hold()
	score()
	for woods in [false,true]:
		var best := 0
		for id in 5:
			best = maxi(best,drive(woods,id,true))
			if not woods: drive(false,id,false)
		check(Lights.tier(best,Run.LAPS)==3,"Gold attainable")
	print("Light checks failures=",failures)
	quit(1 if failures else 0)
