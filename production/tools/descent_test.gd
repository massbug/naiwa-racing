extends SceneTree
## Headless deterministic physics checks. The UI and record profile are not required.
const Race = preload("res://race/race.gd")
const Terrain = Race.Terrain
const Run = Race.Run
const Records = preload("res://runtime/records.gd")
const DT := 1.0/90.0
var r := Race.new()
var tests := 0
var errors := 0

func check(ok: bool,label: String) -> void:
	tests += 1
	if not ok:
		push_error(label)
		errors += 1

func reset(id: int,s:=0.0,u:=0.0,v:=36.0,forest:=false,mode:=1) -> Dictionary:
	r.setup(id,forest,true,3456,mode)
	r.assist = 0
	var c := r.me
	c.s = s
	c.u = u
	c.v = v
	r.run.furthest = s
	Terrain.sample(r.track,c)
	return c

func steps(n: int,a: Dictionary) -> void:
	for i in n: r.step(DT,a)

func controls() -> void:
	var starts := []
	for i in 5:
		var c := reset(i,0,0,0)
		steps(90,{"throttle":true})
		starts.append(snappedf(c.v,0.01))
	print("1 second speed: ",starts)
	check(starts[0]-starts[1]>1.5 and starts[4]>starts[2] and starts[2]>starts[3],"Distinct acceleration")
	var car := reset(2,0,0,30)
	steps(45,{"throttle":true})
	var level: float = car.v
	car = reset(2,257,0,30)
	steps(45,{"throttle":true})
	check(car.v>level+1.5,"Downhill force")
	car = reset(2,280,-17)
	var icy: float = car.grip
	var glide: float = car.resist
	car = reset(2,325,-17)
	check(car.grip>icy and car.resist>glide+5 and car.cushion<0.65,"Powder, cushion and ice")
	car = reset(2,310,-Terrain.lane(310))
	check(car.surface=="timber" and car.grip>1,"Narrow board track")
	car = reset(1,306,0,34,true)
	check(car.surface=="timber","Forest bridge")
	var found := false
	for m in range(81,800):
		car.s = float(m)
		Terrain.sample(r.track,car)
		if car.surface=="water":
			var boat: float = car.resist
			var chair := reset(4,m,0,34,true)
			found = chair.resist>boat+2 and chair.grip<car.grip
			break
	check(found,"Surveyed wet surface favours the boat")
	car = reset(2,0,0,42)
	steps(25,{"steer":0.89})
	var lane: float = car.u
	var yaw: float = car.yaw
	steps(5,{})
	check(car.u>lane and car.vu>1 and car.yaw>0.12 and absf(car.travel-yaw)>0.01,"Coasting inertia")
	car = reset(2,298,4,41)
	steps(53,{"brake":true,"steer":-1.0})
	var slip := absf(car.skid)
	check(car.drift>.5 and car.strain>.46 and car.arc>.09,"Hold a drift")
	steps(15,{"brake":true,"steer":1.0})
	check(car.saves==1 and absf(car.skid)<slip and car.strain<.4,"Countersteer")
	steps(5,{"throttle":true})
	check(car.drift==0 and car.drifts==1 and car.boost>0 and r.run.pending>0,"Exit reward")
	car = reset(2,298,4,41)
	steps(85,{"brake":true,"steer":-1.0})
	check(car.crash>0 and car.crashes==1,"Over-rotation")
	steps(50,{"steer":1.0})
	check(car.crash==0 and car.v>5,"Quick recovery")
	car = reset(2,0,0,26)
	steps(50,{"brake":true,"steer":.9})
	steps(3,{})
	check(car.drifts==0 and car.boost==0 and r.run.pending==0 and car.flights==0,"No flat-ground rewards")
	car = reset(2,0,-3,41)
	steps(53,{"brake":true,"steer":1.0})
	var strain: float = car.strain
	steps(11,{"brake":true,"steer":-1.0})
	steps(2,{})
	check(strain>.46 and car.strain<strain and car.saves==0 and r.run.pending==0,"No countersteer farming on straights")
	var light := reset(0)
	var heavy := r.cars[1]
	r._shove(light,-1,0.3,7,heavy.spec.mass/(light.spec.mass+heavy.spec.mass))
	r._shove(heavy,1,0.3,7,light.spec.mass/(light.spec.mass+heavy.spec.mass))
	check(absf(light.vu)>2*absf(heavy.vu),"Momentum by mass")

func jump(id: int,release: float,action:=0.0,residual:=false,assist:=0,axis:=Vector2.ONE) -> Dictionary:
	var c := reset(id,158,-3.22,36)
	r.assist = assist
	for frame in 450:
		var input := axis*float(c.air and c.airtime>.08 and c.airtime<action)
		if residual: input = Vector2(.26 if c.s>194 else 0,-1)
		r.step(DT,{"throttle":true,"brake":c.s>=169 and c.s<release,"steer":input.x,"pitch":input.y})
		if c.flights and not c.air: break
	return c

func airtime() -> void:
	var pedal := reset(2,160,-3.22)
	steps(29,{"brake":true})
	check(pedal.s>168 and not pedal.charging and not Race.Flight.can_charge(pedal) and pedal.v<32,"Braking into zone stays braking")
	pedal = reset(2,174,-3.22)
	steps(3,{"brake":true,"steer":.65})
	check(pedal.drift>0 and not pedal.charging and not Race.Flight.can_charge(pedal),"Drift wins when steering onto ramp")
	pedal = reset(2,174,-3.22)
	steps(39,{"brake":true})
	check(pedal.charging and Race.Flight.release_cue(pedal),"Release cue on approach")
	steps(1,{"cancel_charge":true})
	check(not pedal.charging and pedal.pop==0,"Interrupted touch never triggers a pop")
	var base := jump(2,0)
	var early := jump(2,187)
	var late := jump(2,199)
	var top := jump(2,194)
	print("196 m ramp distances auto / early / on lip / held: ",[base.air_distance,early.air_distance,top.air_distance,late.air_distance])
	check(base.flights==1 and base.landing==2 and base.boost==0,"Auto launch and no free boost")
	check(top.air_distance>early.air_distance+3 and early.air_distance>late.air_distance+1 and top.timing>.9,"Release window")
	check(top.landing==3 and top.boost>0 and top.energy>base.energy,"Precision landing")
	var combo := jump(2,194,.80)
	check(combo.turns==1 and combo.flips==1 and combo.landing==3 and combo.rates.length()<.05 and r.run.pending>400,"Spin + flip, centre and score")
	var forward := jump(2,194,.80,false,0,Vector2.UP)
	check(forward.flip<0 and forward.flips==1 and forward.landing==3,"Forward flip")
	var broken := jump(2,194,.42)
	check(broken.landing==0 and broken.crash>0 and broken.v<base.v*.6 and r.run.pending==0,"Half rotation crash")
	var residual := jump(2,0,0,true)
	check(not residual.tricking and residual.landing==2 and residual.flips==0,"Launch neutral gates")
	var ball := jump(3,194)
	steps(85,{"throttle":true})
	check(ball.bounces==1 and ball.flights==2 and not ball.air,"Bounded water rebound")
	var c := reset(2)
	c.grade = -0.46
	c.attitude = c.grade
	c.timing = 1.0
	check(Race.Flight.grade(c)==3,"Aligned on steep grade")
	c.attitude = 0.1
	check(Race.Flight.grade(c)==1,"Rough relative to slope")
	c.roll_angle = 1.1
	check(Race.Flight.grade(c)==0,"Bank and roll")
	var neutral := jump(2,194,.69,false,0,Vector2.RIGHT)
	var weak := jump(2,194,.69,false,1,Vector2.RIGHT)
	var manual := jump(2,194,.69,false,2,Vector2.RIGHT)
	check(absf(neutral.spin-TAU)<absf(weak.spin-TAU) and absf(weak.spin-TAU)<=absf(manual.spin-TAU),"Assistance strength")
	c = reset(0,514,1.85,31,true)
	steps(38,{"throttle":true})
	check(c.root_jump and c.air and c.height>0.25,"Forest root launch")

func lines() -> void:
	var durations := []
	for line in 3:
		var c := reset(0,212,-3)
		c.bot = true
		c.line_choice = line
		c.tryNitro = 10000.
		c.cd = 10000.
		c.next = 10000.
		c.target = -3.
		var min_u := 0.0
		var legal := true
		for t in 800:
			var old: float = c.s
			r.step(DT,{})
			min_u = minf(min_u,c.u)
			if c.s<old or c.s-old>1 or c.u<Terrain.left(r.track,c)-.001: legal = false
			if c.s>410: break
		durations.append(snappedf(r.time,.01))
		check(legal and c.s>410 and absf(c.u)<6.3 and r.run.valid and r.rank==1,"Merge %d"%line)
		if line==0: check(min_u> -6 and c.route==0,"Safe road")
		if line==1: check(min_u< -9 and c.bridge_m>50 and c.route==2,"Bridge route")
		if line==2: check(min_u< -15 and c.risk and c.cleared and c.route==3,"Ridge jump and landing")
	print("212-410 m, tin: main / bridge / ridge ",durations)
	check(durations[2]+.1<durations[0],"Real shorter line")
	var c := reset(2,0,0,0,false,Run.FREE)
	steps(830,{"throttle":true})
	check(r.run.checkpoint==212 and r.solo and not r.use(c),"Approach checkpoint, free ride")
	var mark: float = r.run.spawn.s
	r.run.score += 320
	check(r.run.retry(r) and c.s==mark and r.run.score==r.run.spawn_score and r.run.pending==0,"Practice rollback")
	steps(170,{"throttle":true})
	check(r.run.retry(r) and c.s==mark and r.run.valid,"Same section twice")
	c.s += 82
	steps(1,{})
	check(not r.run.valid,"No teleport")
	c = reset(2,0,0,27)
	steps(30,{"throttle":true})
	c.s -= 5
	steps(1,{})
	check(not r.run.valid,"No reverse farming")

func ridge_run() -> void:
	# Driver controls only. Start at the grid, carry a natural first jump
	# onto the ice, countersteer, pop off the ridge and spin over the snow.
	var c := reset(2,0,0,0,false,Run.FREE)
	for attempt in 2:
		if attempt:
			check(r.run.checkpoint==212 and r.run.retry(r),"Retry from the first safe landing")
		for tick in 1500:
			var steer := 0.0
			if c.s<159: steer = clampf((-3.22-c.u-c.vu*.28)*.41,-1,1)
			elif c.air:
				if c.take_s>300 and c.airtime>.08 and c.airtime<.80: steer = 1.0
			elif c.s>222 and c.s<291: steer = -1.0
			elif (c.s>=291 and c.s<300) or c.s>342: steer = 1.0
			r.step(DT,{"throttle":true,"brake":c.s>=300 and c.s<305,"steer":steer})
			if c.s>410: break
		check(c.s>410 and c.crashes==0 and c.ridge_landing and c.turns==1 and c.flights==2,"Playable cart ridge spin %d"%attempt)
		check(r.run.valid and r.run.pending==350 and r.run.score==0,"Ridge credit once per attempt")
	print("Cart ridge: landing %.2f m, spin %d, points after retry %d"%[c.landing_s,c.turns,r.run.pending])

func records() -> void:
	var c := reset(3,0,0,0,true,Run.TIME)
	var cfg := ConfigFile.new()
	cfg.set_value("records","trail_solo",9.2)
	for t in 25000:
		r.step(DT,{"throttle":true,"steer":clampf((-c.u-c.vu*.20)*.42,-1,1)})
		if r.done: break
	check(c.finish>0 and r.run.splits.size()==12 and r.run.valid,"All timing gates")
	check(Records.finish(cfg,r) and not Records.finish(cfg,r),"Only replace PB on improvement")
	var path := "user://descent-test-%d.cfg"%OS.get_process_id()
	check(cfg.save(path)==OK,"Write isolated test file")
	var disk := ConfigFile.new()
	check(disk.load(path)==OK and disk.get_value("records","trail_solo")==9.2,"Read and retain old times")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var time: float = c.finish
	reset(2,0,0,0,true,Run.TIME)
	Records.load_run(disk,r)
	check(Records.best(disk,true,Run.TIME)==time and r.run.reference.size()==12,"Time and split persistence")
	check(r.run.ghost.size()>800 and r.run.ghost_driver==3,"Ghost trace")
	r.run.mode = Run.STYLE
	r.run.score = 478
	r.me.finish = time
	r.run.splits = r.run.reference
	check(Records.finish(disk,r) and Records.best(disk,true,Run.STYLE)==478,"Independent style PB")
	r.run.score = 241
	check(not Records.finish(disk,r),"High score ordering")

func combo_rules() -> void:
	var c := reset(0,0,0,30,false,Run.STYLE)
	steps(30,{"throttle":true})
	r.run.action("save",c,null,0)
	var first := r.run.pending
	r.run.action("save",c,null,0)
	check(r.run.pending==first and r.run.combo==1,"No duplicate credit")
	steps(30,{"throttle":true})
	r.run.action("save",c,null,0)
	check(r.run.pending<first*2 and r.run.combo==2,"Repetition penalty")
	r.run.action("tumble",c,null,0)
	check(r.run.pending==0 and r.run.combo==0 and r.run.score==0,"Crash loses unbanked points")
	steps(30,{"throttle":true})
	r.run.action("save",c,null,0)
	steps(300,{"throttle":true})
	check(r.run.score>0 and r.run.combo==0,"Bank on timeout")

func standings() -> void:
	for forest in [false,true]:
		r.setup(0,forest,false)
		steps(900,{"throttle":true})
		r.duel.retire(r,r.me,"stone")
		r.done = true
		var frozen: float = r.cars[1].s
		var finish := Race.new()
		finish.copy_for_results(r)
		var slices := 0
		var peak_us := 0
		for i in 21601:
			var start := Time.get_ticks_usec()
			var complete := finish.advance_results(4166)
			peak_us = maxi(peak_us,Time.get_ticks_usec()-start)
			slices += 1
			if complete: break
		check(slices>1 and r.cars[1].s==frozen and finish.leaders.all(func(c): return c.finish or c.out),"Incremental classification")
		r.settle_results()
		for i in 5:
			var a := r.leaders[i]
			var b := finish.leaders[i]
			check(a.idx==b.idx and a.finish==b.finish and a.cause==b.cause,"Same results across slices")
		print("Early exit forest=",forest," slices=",slices," peak_us=",peak_us)

func _init() -> void:
	controls()
	airtime()
	lines()
	ridge_run()
	records()
	combo_rules()
	standings()
	print("Descent checks: ",tests," failures=",errors)
	quit(1 if errors else 0)
