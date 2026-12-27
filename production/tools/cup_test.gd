extends SceneTree
## Target acquisition, trigger, scoring, tie break and two real races in
## each order. Runs without a renderer or a real player profile.
const Race = preload("res://race/race.gd")
const Draft = Race.Draft
const Cup = Race.Cup
const Run = Race.Run
const Records = preload("res://runtime/records.gd")
const DT := 1./90.
var errors := 0
var checks := 0

func check(ok: bool,label: String):
	checks += 1
	if not ok:
		push_error(label)
		errors += 1

func draft():
	var r := Race.new()
	r.setup(2,false,false)
	var c := r.me
	var lead := r.cars[0]
	c.u = 0.
	c.v = 30.
	lead.s = 8.
	lead.u = 0.
	for i in 60: Draft.tick(r,c,DT)
	check(not c.ready and c.wake>.8,"Follow before pulling out")
	for i in 10: Draft.tick(r,c,DT)
	check(c.ready>0 and c.tow==0,"Ready on one target")
	lead.u = 2.5
	for i in 15: Draft.tick(r,c,DT)
	check(c.boost==0,"The other driver's move cannot activate a boost")
	lead.alt = true
	Draft.tick(r,c,DT)
	check(c.tow==-1 and c.wake==0,"No wake through a tunnel wall")
	lead.alt = false
	for dmg in [1,0]:
		c.u = 0.
		c.lever = 0.
		c.vu = 0.
		lead.s = 8.
		lead.u = 0.
		c.energy = 31.
		c.dmg = dmg
		for i in 70: Draft.tick(r,c,DT)
		c.lever = -.9
		c.vu = -3.
		c.u = -2.
		Draft.tick(r,c,DT)
		check(c.sling>1 and c.chase>0 and c.boost>0 and not c.nitro_started,"Pull-out without nitro")
		lead.s = -.1
		Draft.tick(r,c,DT)
		check(c.reward>0 and c.dmg==0 and c.energy==(31. if dmg else 46.),"Award once on crossing")
		lead.s = 6.
		c.u = 0.
		for i in 180: Draft.tick(r,c,DT)
		check(not c.ready and c.tow==-1,"Lockout")
		for i in 240: Draft.tick(r,c,DT)
	check(c.drafts==2 and c.passes==2,"No double counts")
	lead.out = true
	Draft.tick(r,c,DT)
	check(not c.ready and c.passes==2,"No credit when a rival retires")

func scoring():
	var cfg := ConfigFile.new()
	var r := Race.new()
	r.setup(2,false,false,19,Run.CUP)
	r.cup.grid(r,false,PackedInt32Array())
	for c in r.cars: c.finish = 60.+c.idx
	r.me.out = true
	r.me.finish = 0.
	r.done = true
	r.leaders.sort_custom(Race._before)
	check(Records.finish(cfg,r) and r.cup.totals[2]==0,"Retirement scores zero")
	check(not Records.finish(cfg,r),"Finish is idempotent")
	var data := Records.pending(cfg,false,2)
	check(Cup.valid(data) and data[5]==4 and data[4]==2,"Retired last")
	check(Records.pending(cfg,true,2).is_empty() and Records.pending(cfg,false,1).is_empty(),"Slot scoped to driver and opener")
	check(not Cup.valid(PackedInt32Array([0,0,1,2,3,4])) and not Cup.valid([1,2]),"Ignore malformed save")
	r.setup(1,true,false,19,Run.CUP)
	r.cup.grid(r,false,PackedInt32Array([0,1,2,3,4,5]))
	check(r.me.s==3. and r.rank==4 and r.leaders[0].idx==4,"Reverse grid")
	r.leaders.assign([r.cars[1],r.cars[0],r.cars[2],r.cars[3],r.cars[4]])
	r.cup.update(r)
	check(r.cup.place==1 and r.cup.totals[1]==17 and r.cup.totals[0]==17,"Tied on points, winner of final takes cup")
	r.me.out = true
	r.leaders.sort_custom(Race._before)
	r.cup.update(r)
	check(r.cup.totals[1]==7 and r.cup.place!=1,"Live classification reacts to retirement")

func race_pair(first: bool):
	var cfg := ConfigFile.new()
	var r := Race.new()
	for leg in 2:
		var pending := Records.pending(cfg,first,2)
		r.setup(2,first if pending.is_empty() else not first,false,1617,Run.CUP)
		r.cup.grid(r,first,pending)
		Records.load_run(cfg,r)
		check(r.cup.final==(leg==1) and not r.solo and r.forest==(first if leg==0 else not first),"Load correct course")
		for frame in 4200:
			var c := r.me
			var goal: float = 4. if not r.forest and c.s>1500 and c.s<1590 else 0.
			if c.tow>=0:
				var car := r.cars[c.tow]
				goal = car.u
				if c.ready or c.chase: goal += -2.8 if car.u>0 else 2.8
			elif r.rank>1 and not c.alt:
				var front := r.leaders[r.rank-2]
				if front.s-c.s<31: goal = front.u
			if r.forest: goal = clampf(goal,-2.17,2.17)
			var feed: float = 0. if c.alt else r.track.curvature(c.s+7)*c.v*c.v*(.0037 if r.forest else .006)
			var steer := 0. if c.air else clampf((goal-c.u-c.vu*.27-c.yaw*2.7)*.35+feed,-1,1)
			var keys := {"throttle":true,"nitro":fmod(r.time,8.)>4.,"steer":steer,"skill":r.time>6.}
			for j in 3: r.step(DT,keys)
			if r.done: break
		check(r.done and r.run.valid,"Run valid from staggered grid")
		r.settle_results()
		check(Records.finish(cfg,r) and r.cup.settled,"Save stage result")
		check(Records.best(cfg,r.forest,Run.CLASSIC)==0,"Never overwrite classic times")
		if r.me.finish: check(Records.medals(cfg,r.forest,r.player)==r.run.earned,"Shared driver goals")
		print("Cup woods=",r.forest," leg=",leg+1," place=",r.rank," points=",r.cup.totals," passes=",r.me.passes)
		var restored := ConfigFile.new()
		check(restored.parse(cfg.encode_to_text())==OK,"Round-trip profile")
		cfg = restored
	check(Records.pending(cfg,first,2).is_empty(),"Clear progress on final")
	check(Records.best(cfg,first,Run.CUP)==r.cup.totals[2],"Save total")
	check(Records.podium(cfg,2)==r.cup.place or r.cup.totals[2]==0,"Retain best finish")

func _init():
	draft()
	scoring()
	race_pair(false)
	race_pair(true)
	print("Cup checks failures=",errors," checks=",checks)
	quit(1 if errors else 0)
