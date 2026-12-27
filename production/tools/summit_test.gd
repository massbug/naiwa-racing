extends SceneTree
## Deterministic gameplay and record checks. Only writes to in-memory profiles.
const Race = preload("res://race/race.gd")
const Records = preload("res://runtime/records.gd")
const Album = preload("res://runtime/album.gd")
const Caps = Race.Caps
const Tour = Race.Tour
const Relay = Race.Relay
const STEP := 1./90.
var failures := 0
var checks := 0
var pilot

func check(ok: bool,label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	pilot = load("res://production/tools/summit_pilot.gd")
	_pickups()
	_hazards()
	_clock()
	_progress()
	_relay()
	_suggestions()
	_drives()
	print("Summit checks failures=",failures," checks=",checks)
	quit(int(failures>0))

func _pickups() -> void:
	var r := Race.new()
	r.setup(1,false,false)
	var c := r.me
	check(r.caps.coins==Caps.new(false,1456).coins,"Repeatable course")
	for woods in [false,true]:
		var set1 := Caps.new(woods,4551)
		var groups := {}
		var last := 0.
		for coin in set1.coins:
			check(coin.s>=last and coin.s<r.L,"Caps sorted before finish")
			groups[coin.series] = groups.get(coin.series,0) | (1<<coin.part)
			last = coin.s
		for group in groups:
			check(groups[group]==7,"Three distinct caps in each group")
	for driver in [c,r.cars[3]]:
		driver.s = 74.
		driver.u = 0.
		r.caps.cross(r,driver,48.,0.,0.)
		r.caps.cross(r,driver,48.,0.,0.)
		check(driver.caps==3 and driver.triples==1 and driver.foam==3,"Individual cursor, no double pickup")
	c.s = 113.
	c.u = 5.
	r.caps.cross(r,c,111.,2.4,0.)
	check(c.caps==4,"Interpolated lateral position")
	c.s = 136.
	c.u = 3.72
	r.caps.cross(r,c,113.,3.72,0.)
	check(c.foam==Caps.FULL,"A full can never overflows")
	c.air = true
	Caps.ignite(r,c,true,false)
	check(c.buffer and c.pops==0,"Air input buffered")
	c.air = false
	Caps.ignite(r,c,false,true)
	check(c.buffer and c.pops==0,"Wait through brake")
	Caps.ignite(r,c,false,false)
	check(not c.buffer and c.pops==1 and c.foam==0 and c.shield>1. and c.overdrive==c.shield,"One shielded release")
	var shot := {"kind":"smoke","owner":r.cars[0],"stopped":false}
	r.duel._contact(r,c,shot)
	check(shot.stopped and c.smoked<=0,"Burst blocks smoke")
	Caps.charge(c,15)
	Caps.ignite(r,c,true,false)
	check(c.pops==1 and c.foam==6,"Cannot refresh an active burst")
	for air in [false,true]:
		r.setup(2,false,false)
		c = r.me
		c.s = 214.
		c.u = -3.22
		c.air = air
		c.height = 3. if air else 0.
		r.caps.cross(r,c,212.,c.u,c.height)
		check(c.caps==(3 if air else 0) and c.stars==int(air),"Aerial star requires airtime")
	for alt in [false,true]:
		r.setup(2,false,false)
		c = r.me
		c.alt = alt
		c.u = 1.2
		c.s = 1746.
		r.caps.cross(r,c,1724.,c.u,0.)
		check(c.caps==(3 if alt else 0),"Tunnel pickups cannot leak into mountain road")
	for id in [0,2]:
		r.setup(2,false,false)
		r.leaders[0] = r.cars[3]
		r.cars[3].s = 158.
		c = r.cars[id]
		c.s = 74.
		c.u = 0.
		r.caps.cross(r,c,44.,0.,0.)
		check(c.caps==3 and c.foam==Caps.FULL,"Catch-up rule shared with rivals")
	r.setup(2,false,false,99,0,0)
	c = r.me
	check(r.use(c) and not r.use(c) and c.magnet>2. and c.energy==30.,"Magnet cost and cooldown")
	c.s = 74.
	c.u = 4.4
	r.caps.cross(r,c,52.,c.u,0.)
	check(c.caps==3 and c.triples==1,"Magnet reaches nearby caps")
	for mode in [r.Run.TIME,r.Run.FREE,r.Run.STYLE,r.Run.LIGHT]:
		r.setup(1,false,false,99,mode)
		check(not r.caps and not r.tour,"Preserve solo mode %s"%mode)

func _hazards() -> void:
	for action in ["clear","smash","hit","jump"]:
		var r := Race.new()
		r.setup(2,false,false,12,0,2)
		var v := r.tour
		var c := r.me
		var b := v.fruit[0]
		c.v = 30.
		c.s = b.s+.2
		c.u = Tour.lane(b,0.)+(4. if action=="clear" else 0.)
		c.shield = 1. if action=="smash" else 0.
		c.height = 4. if action=="jump" else 0.
		v.roll(r,c,b.s-.2,c.u,c.height,STEP)
		v.roll(r,c,b.s-.2,c.u,c.height,STEP)
		check(c.orb==1 and c.safe==int(action!="hit"),"Orange collision only once "+action)
		check((c.v<30.)==(action=="hit"),"Only unprotected impact slows")
		check(c.smash==int(action=="smash") and c.foam==3*c.smash,"Orange reward "+action)

func _clock() -> void:
	for late in [false,true]:
		var r := Race.new()
		r.setup(2,true,false,345,0,4)
		var c := r.me
		r.tour.left = STEP*.5
		r.time = r.tour.level.clock-r.tour.left
		c.s = 53.-(.29 if late else .04)
		r.run.furthest = c.s
		c.v = 32.
		c.u = 0.
		r.Terrain.sample(r.track,c)
		r.step(STEP,{"throttle":true})
		check(r.done==late and r.tour.expired==late and c.caps==int(not late),"Pickup before or after expiry")
		if late: check(not r.tour.flags and not c.finish,"No points on timeout")
		else: check(r.tour.left>.68 and r.tour.left<.7,"Remainder of split tick consumed")
	var stall := Race.new()
	stall.setup(0,false,false,345,0,8)
	for i in 3600: stall.step(STEP,{"brake":true})
	check(stall.done and stall.tour.expired and not stall.tour.flags and stall.me.s<53,"Full timeout")

func _progress() -> void:
	var b := Album.new()
	var cfg := ConfigFile.new()
	b.load_from(cfg)
	check(b.open(0) and not b.open(1) and not b.open(-1) and not b.open(12),"First stop only")
	check(not b.owns(1) and not b.wear(cfg,0,1) and not b.wear(cfg,-1,0),"Locked prizes")
	for item in [[1,7],[0,3],[0,5],[0,5]]:
		var r := Race.new()
		r.setup(2,false,false,999,0,item[0])
		r.tour.flags = item[1]
		r.done = true
		r.me.finish = 54.-item[1]
		check(not b.score_run(cfg,r),"Checkpoints required")
		r.run.splits = PackedFloat64Array([8.,16.,24.,32.,40.,r.me.finish])
		r.run.valid = false
		check(not b.score_run(cfg,r),"Rejected invalid run")
		r.run.valid = true
		check(b.score_run(cfg,r)==(item[0]==0),"Only score open stops")
		check(not b.score_run(cfg,r),"Idempotent scoring")
	check(b.visits==3 and b.flags[0]==7 and b.stars==3 and b.best[0]==49.,"Stars merge across retries")
	check(b.owns(1) and not b.owns(2) and b.wear(cfg,2,1),"First finish prize")
	cfg.set_value(Album.GROUP,"hat_0",6)
	cfg.set_value(Album.GROUP,"pace",7)
	cfg.set_value(Album.GROUP,"stop_4",6)
	var restored := Album.new()
	restored.load_from(cfg)
	check(restored.stars==3 and restored.pace==2 and restored.worn[0]==0 and restored.worn[2]==1,"Ignore invalid equipment and orphan stars")

func _suggestions() -> void:
	var r := Race.new()
	for field in 3:
		r.pace = field
		r.setup(0,false,false,13,0)
		check(r.suggested_pace()==-1,"No offers before racing")
		r.done = true
		r.rank = 1
		check(r.suggested_pace()==(field+1 if field<2 else -1),"Win offer")
		r.rank = 2
		check(r.suggested_pace()==-1,"Keep a close race")
		r.rank = 5
		check(r.suggested_pace()==field-1,"Gentler option in last place")
	for mode in [1,2,3,4,5]:
		r.setup(0,false,false,13,mode)
		r.done = true
		check(r.suggested_pace()==-1,"No change to other disciplines")
	r.setup(0,false,false,13,0,7)
	r.done = true
	check(r.suggested_pace()==-1,"Tour has a fixed field")

func _drives() -> void:
	var cfg := ConfigFile.new()
	var b := Album.new()
	var grid := PackedInt32Array([3,2,4,1,0,5])
	cfg.set_value(Records.GROUP,"pass_time",61.12)
	cfg.set_value(Records.GROUP,"pass_time_splits",PackedFloat64Array([10.,20.,30.,40.,50.,61.12]))
	cfg.set_value(Records.GROUP,"pass_time_ghost",PackedVector3Array([Vector3.ONE,Vector3.ZERO]).to_byte_array())
	var trial := Race.new()
	trial.setup(2,false,true)
	Records.load_run(cfg,trial)
	check(Records.best(cfg,false,Race.Run.TIME)==0. and trial.run.reference.is_empty() and trial.run.ghost.is_empty(),"Ignore single-descent time, splits and ghost in a two-descent trial")
	cfg.set_value(Records.GROUP,Records.key(false,Race.Run.TIME),122.37)
	cfg.set_value(Records.GROUP,"pass_cup_grid_2",grid)
	b.load_from(cfg)
	var rewards := []
	for i in Tour.STOPS.size():
		var r := Race.new()
		var controls = pilot.new()
		r.setup(2,not Tour.STOPS[i].woods,false,9908,r.Run.TIME,i)
		var c := r.me
		if r.caps: c.launch = 1.
		check(b.open(i) and r.forest==Tour.STOPS[i].woods and not r.cup,"Route selection %d"%i)
		for tick in 3900:
			var keys: Dictionary = controls.input(r)
			for sub in 3: r.step(STEP,keys)
			if r.done: break
		r.settle_results()
		check(r.done and r.run.valid and c.finish>0. and r.tour.flags==7,"Three goals reachable at stop %d"%(i+1))
		check(not Records.finish(cfg,r),"Tour never submits to classic tables")
		check(b.score_run(cfg,r) and b.gained==3,"Score at stop %d"%(i+1))
		if b.new_hat>0: rewards.append(b.new_hat)
		print("Stop %02d, %.2fs, goals %d, stars %d, caps %d, pops %d, new prize %d"%[i+1,c.finish,r.tour.flags,b.stars,c.caps,c.pops,b.new_hat])
	check(rewards==[1,2,3,4,5,6] and b.stars==36 and b.next_hat()==-1,"All six rewards exactly once")
	for id in 5: check(b.wear(cfg,id,id+2),"Equip prize per driver")
	var saved := ConfigFile.new()
	check(saved.parse(cfg.encode_to_text())==OK,"Profile decode")
	var copy := Album.new()
	copy.load_from(saved)
	check(copy.worn==b.worn and copy.stars==36 and copy.visits==12 and copy.flags==b.flags and copy.best==b.best,"Restore stars, visits, times and outfits")
	check(Records.pending(saved,false,2)==grid and saved.get_value(Records.GROUP,"pass_time")==61.12 and Records.best(saved,false,Race.Run.TIME)==122.37,"Old cup and both time records untouched")


func _relay() -> void:
	var cfg := ConfigFile.new()
	var b := Album.new()
	b.load_from(cfg)
	var grid := PackedInt32Array([4,0,1,2,3,5])
	cfg.set_value(Records.GROUP,"trail_cup_grid_2",grid)
	cfg.set_value(Records.GROUP,"pass_style",2301.)
	cfg.set_value(Records.GROUP,Records.key(false,Race.Run.STYLE),4302.)
	var tested := {}
	for session in 44:
		var offer := Relay.new()
		offer.load_from(cfg,2,false,session)
		check(offer.choices[0]!=offer.choices[1],"No duplicate flavours")
		var flavour := offer.choices[0]
		if tested.has(flavour): continue
		tested[flavour] = true
		var game := Race.new()
		game.setup(2,false,false,99,-1,-1,offer)
		var c := game.me
		match flavour:
			Relay.BERRY:
				c.u = 2.51
				c.s = 54.
				game.caps.cross(game,c,51.,c.u,0.)
				check(c.caps==1 and game.use(c) and c.cd==4.,"Berry pickup radius and cooling")
			Relay.LEMON:
				c.foam = 6
				Caps.ignite(game,c,true,false)
				check(c.overdrive==Caps.DURATION+.6 and c.overdrive==c.shield,"Lemon protection")
			Relay.CITRUS:
				var orange := game.course.fruit[0]
				c.s = orange.s+.2
				c.u = Tour.lane(orange,0.)
				game.course.roll(game,c,orange.s-.2,c.u,0.,STEP)
				check(c.smash==1 and game.course.credit==1. and not c.stun,"Orange turns impact into extra time")
			Relay.BLUE:
				c.air = true
				c.height = 2.
				c.u = -3.22
				c.s = 214.
				game.caps.cross(game,c,212.,c.u,2.)
				check(c.stars==1 and c.foam==Caps.FULL and game.course.credit==1.6,"Blueberry star")
			Relay.MINT:
				c.s = 74.
				c.u = 0.
				game.caps.cross(game,c,52.,0.,0.)
				check(c.triples==1 and game.course.credit==.7,"Mint trio")
			Relay.COFFEE:
				c.foam = 6
				Caps.ignite(game,c,true,false)
				check(c.energy==70. and game.course.credit==.9,"Coffee charge")
	check(tested.size()==6,"All recipes reachable")
	var previous := -1
	for i in 3:
		var leg := Relay.new()
		leg.load_from(cfg,2,false,39020+i)
		check(leg.leg==i+1 and leg.woods==bool(i%2) and leg.session==39020,"Save leg and swap course")
		check(leg.kept==previous and not previous in leg.choices,"Retain previous flavour and offer two new choices")
		var r := Race.new()
		r.setup(2,true,false,222,Race.Run.CUP,-1,leg)
		check(r.solo and not r.cup and not r.tour and r.caps and r.course==leg.course,"Separate race data")
		var obstacles := r.course.fruit.duplicate(true)
		r.setup(2,true,false,112,Race.Run.CUP,-1,leg)
		check(obstacles==r.course.fruit,"Repeatable retry")
		previous = leg.chosen
		var controls = pilot.new()
		for k in 3200:
			var keys: Dictionary = {"brake":true} if i==2 else controls.input(r)
			for sub in 3: r.step(STEP,keys)
			if r.done: break
		check(leg.settle(cfg,r) and not leg.settle(cfg,r),"Exactly one settlement per relay leg")
		check(not Records.finish(cfg,r) and b.score_run(cfg,r)==(i<2),"Independent relay scoring")
		check(leg.passed==(i<2) and r.course.expired==(i==2),"Finish and timeout")
		if i==0:
			var other := Relay.new()
			other.load_from(cfg,1,true,1234)
			check(other.leg==1 and other.best==0 and other.woods,"Resume keyed by driver")
		if i>0: check(leg.bank==Relay.BANK and leg.best>=i*r.L,"Bank limit and high score")
		var save := cfg.encode_to_text()
		cfg = ConfigFile.new()
		check(cfg.parse(save)==OK,"Restore relay after relaunch")
	var fresh := Relay.new()
	fresh.load_from(cfg,2,false,32324)
	check(fresh.leg==1 and fresh.kept==-1 and fresh.best>=2*Race.L,"Only relay checkpoint expires")
	check(b.visits==2 and b.stars==0 and Records.pending(cfg,true,2)==grid and Records.best(cfg,false,Race.Run.STYLE)==4302. and cfg.get_value(Records.GROUP,"pass_style")==2301.,"Keep tour, cup and both style records separate")
	cfg.set_value(Relay.GROUP,Relay.key(2),PackedInt32Array([12,0,2,99,60000]))
	fresh.load_from(cfg,2,false,1011)
	check(fresh.leg==1 and fresh.session==1011,"Corrupt checkpoint ignored")

