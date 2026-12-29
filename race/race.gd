extends RefCounted
## Fixed-step downhill simulation. Inputs are actions, never screen coordinates.
## Each instance owns its route, deterministic RNG and transient race effects.

signal event(kind: String, car: Dictionary, info: Variant)

const Run = preload("res://race/run.gd")
var run := Run.new()
const Tutorial = preload("res://race/tutorial.gd")
var tutorial: Tutorial
var album_recorded := false
const Caps = preload("res://race/caps.gd")
var caps: Caps
const Tour = preload("res://race/tour.gd")
var tour: Tour
const Relay = preload("res://race/relay.gd")
var relay: Relay
var course: Tour
const Draft = preload("res://race/draft.gd")
const Cup = preload("res://race/cup.gd")
var cup: Cup
const Track = preload("res://race/track.gd")
const Handling = preload("res://race/handling.gd")
const Terrain = preload("res://race/terrain.gd")
const Flight = preload("res://race/flight.gd")
const Duel = preload("res://race/duel.gd")
const LINE_UP := [3,4,1,0,2]
const START := [-2.6,0.0,-5.2,5.2,2.6]
const DRIVE_FIELDS := ["salvo","cast","hatch","side","back","shield","dmg","jam","snag","hit","impact","steer","slide","air","land"]
const DECAY := ["drift_flash","cd","second","salvo","smoked","cast","hatch","dash","umbrella","missed","splash","boost","hit","protection","shield","stun","rumble","overdrive","cap_flash","cap_trio","cap_star","cap_timer","magnet","launch"]
const L := Track.L
const FORK := Track.FORK
const GATE := Track.GATE
const EXIT := Track.EXIT
const DRIVERS := [
	{"alt":"烟幕","cool":9,"name":"奶鼠","vehicle":"铁罐车","skill":"弹弓","icon":"sling","color":"#a68c5e","cd":3.8,"speed":32.8,"desc":"弹弓自动找附近对手。领先奶粉时，趁木船齐射反击可引发炸膛。次动作向身后放烟，迫使后车减速。"},
	{"alt":"","cool":0,"name":"奶粉","vehicle":"海盗船","skill":"双炮齐射","icon":"wave","color":"#a7787b","cd":4.5,"speed":32.6,"desc":"朝前方连续打出五轮双炮，击中使对手失速。小心奶鼠在前方回击。"},
	{"alt":"套索","cool":10,"name":"奶蛙","vehicle":"购物车","skill":"抛掷汽水","icon":"can","color":"#a97a4b","cd":5.5,"speed":32.1,"desc":"扔出四罐汽水，路面留下湿滑痕迹。遭遇水球自动撑伞。次动作套住 26 米内的前车，可将受损的奶鼠甩出铁罐。"},
	{"alt":"","cool":0,"name":"豆奶","vehicle":"水球车","skill":"水球连发","icon":"bubbles","color":"#7d938c","cd":4.7,"speed":32.5,"desc":"向前方泼出一串水球，覆盖多个车位。注意奶蛙的伞和地上的汽水。"},
	{"alt":"","cool":0,"name":"奶蛋","vehicle":"轮椅","skill":"破门冲刺","icon":"dash","color":"#888472","cd":8,"speed":32.4,"desc":"短暂加速并抵御干扰。在雪岭公路岔路前 78 米内启动，轮椅会向右侧隧道靠拢。"}
]

var track := Track.new()
var duel := Duel.new()
var remote_inputs := {}
var player := 1
var forest := false
var solo := false
var laps := 1
var assist := 0
const LEVELS := ["轻松","进阶","王牌"]
var pace := 1
var exhibition := false
var time := 0.0
var cars: Array[Dictionary] = []
var me: Dictionary
var leaders: Array[Dictionary] = []
var rank := 1
var items: Array[Dictionary] = []
var done := false
# The first driver through the tunnel opens it for that descent only.
var opened_laps := 0
var open: bool:
	get: return not me.is_empty() and (opened_laps & (1 << (me.lap-1)))!=0
	set(value):
		var bit: int = 1 << (me.lap-1)
		if value: opened_laps |= bit
		else: opened_laps &= ~bit
var hint := false
var n := 0
var _state := 1456
var _result_steps := 0


func _init() -> void:
	event.connect(_score_action)


func _score_action(kind: String,c: Dictionary,data: Variant) -> void:
	if exhibition: return
	if not solo: run.challenge(kind,c,data,player)
	if c.idx==player and not c.bot:
		run.action(kind,c,data,assist)
		if relay: relay.action(kind,c,data)


# Only offer a different field after a regular race. Cup grids and
# tour goals keep their own rules. Accepting is always optional.
func suggested_pace() -> int:
	if not done or course or run.mode!=Run.CLASSIC: return -1
	if rank==1 and not me.out and pace<LEVELS.size()-1: return pace+1
	if (me.out or rank>=4) and pace>0: return pace-1
	return -1


func random() -> float:
	_state = (_state*1664525+1013904223)&0xffffffff
	return _state/4294967296.0


func setup(selected: int, in_forest: bool, time_trial: bool, race_seed: int=1456,mode: int=-1,stop: int=-1,leg: Relay=null) -> void:
	tutorial = null
	relay = leg
	if relay:
		relay.begin(relay.cursor)
		in_forest = relay.woods
		mode = Run.STYLE
		race_seed = relay.course_seed()
	tour = Tour.new(stop) if not relay and stop>=0 and stop<Tour.STOPS.size() else null
	course = relay.course if relay else tour
	if tour:
		mode = tour.mode
		in_forest = tour.level.woods
		race_seed = 4634+stop*2053
		pace = tour.level.get("race",1)
	pace = clampi(pace,0,2)
	player = clampi(selected,0,4)
	forest = in_forest
	run = Run.new()
	album_recorded = false
	run.mode = mode if mode>=0 else int(time_trial)
	if run.mode==Run.LIGHT: run.lights = Run.LightRun.new(forest)
	solo = run.mode not in [Run.CLASSIC,Run.CUP]
	cup = Cup.new() if run.mode==Run.CUP else null
	laps = 1 if course or cup else Run.LAPS
	exhibition = false
	_state = race_seed & 0xffffffff
	_result_steps = 0
	time = 0.0
	n = 0
	done = false
	opened_laps = 0
	hint = false
	track.setup(forest)
	caps = Caps.new(forest,race_seed) if not solo or (course and course.has_caps) else null
	cars.clear()
	leaders.clear()
	items.clear()
	for idx in 5:
		var bot := idx != player
		var drive := {
			"throttle":0.0, "brake":0.0, "boost":0.0, "accel":0.0,
			"steer":0.0, "speed":0.0, "slide":0.0, "land":0.0, "air":false,
			"salvo":0.0, "cast":0.0, "hatch":0.0, "side":1, "back":false, "shield":0.0,
			"dmg":0, "jam":0.0, "snag":0.0, "hit":0.0, "dirt":forest, "impact":0.0
		}
		var car := {
			"lap":1, "first_time":0.0,
			"idx":idx, "prev_rank":1, "cfg":DRIVERS[idx], "bot":bot, "s":-500.0 if solo and bot else 0.0,
			"u":0.0 if solo else START[idx], "v":0.0, "vu":0.0, "steer":0.0, "alt":false,
			"drive":drive, "boost":0.0, "shield":0.0, "stun":0.0, "cd":3.0+idx*0.78 if bot else 0.0,
			"hit":0.0, "protection":0.0, "dmg":0, "energy":55.0, "slip":0.0, "nitro":false, "salvo":0.0,
			"snag":0.0, "smoked":0.0, "cast":0.0, "hatch":0.0, "second":0.0, "jam":0.0,
			"nitro_started":false, "nitro_empty":false,
			"dash":0.0, "umbrella":0.0, "umbrellaDir":1, "missed":0.0, "splash":0.0, "height":0.0,
			"air":false, "vy":0.0, "slope":0.0, "land":0.0, "drift":0.0, "slide":0.0,
			"airtime":0.0, "flights":0, "impact":0.0, "target":START[idx], "next":1.7+random()*2.3,
			"pass":0.0, "finish":0.0, "out":solo and bot, "off":solo and bot, "wall":0.0,
			"rumble":0.0, "ai":0.915+0.034*random(),"controls":{},"warn":0.0,"drift_until":0.0,"line_choice":0, "wantsTunnel":idx==4 or random()<0.13,
			"tryNitro":2.8+random()*3.0, "usedTunnel":false, "burst":0.0, "side":1,
			"back":false, "hurl":false, "hooked":-1, "outAt":0.0, "cause":"",
			"lastGroup":-1, "volley":{}, "orb":0, "smash":0, "safe":0, "magnet":0., "launch":0.
		}
		car.line_choice = [2,0,1,2,1][idx] if (race_seed+idx)%4 else 0
		Caps.init(car)
		car.tryNitro = 0.24+0.37*(car.tryNitro-2.8)+0.19*(idx%2)
		car.scout = (idx+race_seed)%5
		car.style = posmod(idx*3-race_seed,5)
		car.tryNitro += [1.04,0.14,-0.21][pace]+car.style*0.15
		# The fastest rivals follow the same pickup, launch and grip rules.
		# Rotate their seats every race, excluding the human driver.
		var seed_pos := posmod(idx-int(idx>player)+race_seed,4)
		car.pilot = bot and seed_pos<pace and not solo
		if car.pilot:
			car.tryNitro = .05+.18*seed_pos if pace==2 else .76
			car.wantsTunnel = not forest
			car.line_choice = 0
		elif not forest and pace==2 and car.style<3:
			car.wantsTunnel = true
		Draft.init(car)
		Handling.init(car)
		Terrain.init(car)
		Flight.init(car)
		cars.append(car)
		if not solo or not bot:
			leaders.append(car)
	me = cars[player]
	if relay: relay.apply(me)
	rank = 1 if solo else player+1


func note(text: String) -> void:
	event.emit("note",me,text)


func use(car: Dictionary, second: bool=false) -> bool:
	if run.mode==Run.FREE: return false
	if course and solo and caps:
		if second or car.bot or car.magnet>0 or car.cd>0 or car.energy<25: return false
		car.magnet = 2.7
		car.cd = car.magnet_cd
		car.energy -= 25.
		event.emit("magnet",car,null)
		return true
	if run.lights: return not second and not car.bot and run.lights.widen(car)
	return duel.activate(self,car,second)


# s is always a position on the physical mountain. Only race order, gaps and
# the progress bar use the distance travelled across both descents.
static func distance(c: Dictionary) -> float:
	return (c.lap-1)*L+c.s


static func _before(a: Dictionary,b: Dictionary) -> bool:
	if a.out or b.out:
		return distance(a)>distance(b) if a.out and b.out else b.out
	if a.finish or b.finish:
		return (a.finish if a.finish else INF)<(b.finish if b.finish else INF)
	if a.lap!=b.lap: return a.lap>b.lap
	return a.idx<b.idx if a.s==b.s else a.s>b.s


func _bot(c: Dictionary,dt: float) -> Dictionary:
	var input: Dictionary = c.controls
	if c.air:
		input.steer = 0.0
		input.brake = false
		input.nitro = false
		return input
	if time>c.next:
		c.next = time+1.45+random()*2.85
		c.target = (random()-0.5)*(4.38 if forest else (4.4 if c.alt else 10.0))
		if c.idx==1 or c.idx==3:
			for i in range(leaders.size()-1,-1,-1):
				var rival := leaders[i]
				if not rival.out and rival.lap==c.lap and rival.alt==c.alt and rival.s>c.s+4 and rival.s<c.s+48:
					if random()<0.8:
						c.target = rival.u
					break
		if not forest:
			for pad in (Track.TUNNEL_STRIPS if c.alt else Track.STRIPS):
				if pad[0]>c.s+19 and pad[0]<c.s+90:
					if random()<0.45:
						c.target = pad[1]
					break
	var goal: float = c.target
	var chase := distance(leaders[0])-distance(c)
	var pro: bool = c.pilot and not exhibition
	if caps and not exhibition:
		# Each rival varies the strings they follow. Backmarkers favour
		# the nearest fuel source. Speed, grip and pickups are shared.
		var p := caps.next(c,clampf(c.v*(1.7 if pro else 1.19+0.2*pace),48. if pro else 40.,90.))
		var aim: int = [0,2,4][pace]+int(c.style==0)-int(c.style>=3)
		if chase>52: aim += 1+pace
		if forest: aim += 1
		if pro: aim = 5 if pace==2 or chase>42 else 3 if forest else 2
		if not p.is_empty() and (p.series*3+c.scout)%5<aim:
			goal = p.u
		elif not forest and pace>0 and (pro or c.style<3 or chase>60 or pace==2):
			for pad in (Track.TUNNEL_STRIPS if c.alt else Track.STRIPS):
				if pad[0]>c.s and pad[0]<c.s+62:
					goal = pad[1]
					break
	if not forest and not c.alt and c.s>FORK-78 and c.s<FORK:
		goal = 4.6 if c.wantsTunnel else minf(goal,0)
	if c.alt and c.s>EXIT-44:
		goal = -1.3
	for o in cars:
		if o.out or o.idx==c.idx or o.lap!=c.lap or o.alt!=c.alt or o.finish:
			continue
		var gap: float = o.s-c.s
		if gap>1 and gap<9 and absf(c.u-o.u)<1.95 and c.v>o.v and absf(c.s-FORK)>40:
			goal = o.u+(-2.7 if o.u>0 else 2.7)
	# Break formation into the open lane, never overrule a route choice.
	if c.ready>0 and (forest or absf(c.s-FORK)>78 and absf(c.s-EXIT)>52):
		var front: Dictionary = cars[c.tow]
		goal = front.u+(-2.85 if front.u>0 else 2.85)
	if not forest and c.s>220 and c.s<Terrain.EXIT+9:
		if c.line_choice:
			var seek: float = -Terrain.lane(c.s+9) if c.line_choice==1 else -18.5
			goal = lerpf(-4.8,seek,smoothstep(232,256,c.s))
			goal = lerpf(goal,-2.6,smoothstep(325,368,c.s))
		else:
			goal = maxf(goal,-4.4)
	if not pro and c.warn>0 and c.lip-c.s>24 and (forest or c.s>400):
		goal = -2.2 if c.u>0 else 2.2
	if course and not course.fruit.is_empty(): goal = course.avoid(self,c,goal)
	if forest:
		var available := track.half_width(c.s+20)-1.08
		goal = clampf(goal,-available,available)
		if c.s<78:
			goal = lerpf(START[c.idx],goal,Track.blend_step(8,64,c.s))
	duel.rival_action(self,c,dt)
	if time>c.tryNitro and c.energy>20 and c.boost<=0 and c.overdrive<=0 and c.v<50:
		c.tryNitro = time+(.8 if pro and pace==2 else [6.25,3.65,2.1][pace]+random()*2.12)
		c.burst = time+minf(1.25+0.2*pace,c.energy/31.)
	var bend := 0.0 if c.alt else track.curvature(c.s+8)
	var ahead: float = goal-c.u-c.vu*(0.22+0.055*c.spec.mass)-c.yaw*2.7
	var feed: float = bend*c.v*c.v*(0.0039 if forest else 0.0067)/maxf(0.48,c.grip)
	var steer: float = clampf((ahead*0.32+feed)/c.spec.turn,-0.96,0.96)
	var severe: bool = absf(bend)*c.v*c.v>39*c.ai*c.grip
	if not pro and c.idx==2 and absf(bend)>0.009 and c.v>29 and c.s-c.last_drift>48 and c.drift==0 and time>c.drift_until+1.0:
		c.drift_until = time+0.41
	if not forest and c.line_choice==2 and c.s>284 and c.s<321 and c.u< -12.8:
		steer = clampf((-16.8-c.u-c.vu*0.33-c.yaw*2.4)*0.31+feed,-0.88,0.88)
	var prep: bool = c.lip-c.s<c.v*0.63 and c.lip-c.s>c.v*0.05 and c.idx in [0,3] and not pro
	if time<c.drift_until and not prep and c.grip>0.75:
		steer = clampf(steer+signf(bend)*0.34,-0.85,0.85)
		if c.drift>0.31: steer = -c.drift_dir*0.32
	if c.crash>0: steer = -c.tumble
	input.steer = steer
	input.throttle = true
	input.brake = prep or (time<c.drift_until and c.grip>0.75) or (severe and absf(steer)<0.21 and c.v>40)
	var pop_now: bool = c.foam>=Caps.FULL and (pro or pace==2 or pace==1 and (c.style<=2 or chase>40))
	if pro:
		input.brake = false
		input.nitro = pop_now or time<c.burst or (pace==2 or chase>42) and (c.energy>48 or c.nitro and c.energy>4)
	else:
		input.nitro = (time<c.burst or pop_now) and (not severe or chase>60) and c.grip>0.6
	return input


func step(dt: float, keys: Dictionary) -> void:
	if done or dt<=0.0:
		return
	# A cap crossed after the timer cannot resurrect a run. Split the
	# one step that straddles zero. A last-instant pickup can extend it.
	if course and course.timed and course.left>0. and course.left<dt-.00000001:
		var remaining := course.left
		step(remaining,keys)
		if not done: step(dt-remaining,keys)
		return
	var old: float = me.s
	var old_u: float = me.u
	var old_height: float = me.height
	var track_run: bool = not me.out and not me.finish
	time += dt
	if time==dt:
		event.emit("go",me,null)
		if caps and not exhibition:
			for c in leaders:
				if c.pilot and pace==2: c.launch = 1.26
				if c.launch>0:
					c.boost = .92
					c.v = 5.2
					event.emit("rocket",c,null)
	if not solo:
		for c in cars:
			if not c.out and not c.finish: Draft.tick(self,c,dt)
	for c in cars:
		if c.out or c.finish:
			continue
		for key in DECAY:
			c[key] = maxf(0.0,c[key]-dt)
		c.warn = maxf(0,c.warn-dt)
		if c.bot:
			_move(c,dt,_bot(c,dt))
		else:
			var controls: Dictionary = remote_inputs.get(c.idx,keys)
			if run.lights:
				var pressed: bool = controls.get("skill",false)
				if pressed and not run.lights.pressed: use(c)
				run.lights.pressed = pressed
			elif controls.get("skill",false):
				use(c)
			if controls.get("alt",false):
				use(c,true)
			_move(c,dt,controls)
			if remote_inputs.has(c.idx):
				for key in ["skill","alt","cancel_charge"]: controls[key] = false
	if not solo:
		_contacts()
	duel.tick(self,dt)
	sync_drives()
	if not forest and me.s>=FORK-185 and not hint:
		hint = true
		event.emit("hint",me,null)
	leaders.sort_custom(_before)
	var new_rank := 1
	for c in leaders:
		if c.idx==player:
			break
		new_rank += 1
	if time>3 and new_rank<rank:
		event.emit("pass",me,null)
	rank = new_rank
	if cup and cup.final: cup.update(self)
	if track_run: run.tick(self,old,dt,old_u,old_height)
	# Account for the crossing on the old road before resetting any cursors.
	# Each driver moves on independently, including remote players and bots.
	if laps>1:
		for c in leaders:
			if c.lap<laps and c.s>=L and not c.out: _next_lap(c)
	done = me.out or me.finish>0.0
	if track_run and course:
		course.step(self,dt)
		if relay: relay.update(me,dt)
		if done and tour: tour.evaluate(self)


func _next_lap(c: Dictionary) -> void:
	c.lap += 1
	c.s -= L
	c.last_drift -= L
	c.last_save -= L
	c.coin = 0
	c.last_cap = -1
	c.string_id = -1
	c.string_n = 0
	c.alt = false
	c.u = clampf(c.u,Terrain.left(track,c),Terrain.right(track,c))
	c.target = c.u
	c.next = time
	c.drift_until = 0.
	c.warn = 0.
	c.volley.clear()
	c.salvo = 0.
	c.cast = 0.
	Draft.clear(c)
	c.slip = 0.
	Terrain.init(c)
	Terrain.sample(track,c)
	# No tether or projectile may jump back up the mountain.
	for i in range(items.size()-1,-1,-1):
		var item := items[i]
		if item.owner.idx==c.idx or (item.has("foe") and item.foe.idx==c.idx):
			items.remove_at(i)
	if c.idx==player:
		hint = false
		run.next_lap(self)
	event.emit("lap",c,c.first_time)


func sync_drives() -> void:
	for c in cars:
		if c.off: continue
		for key in DRIVE_FIELDS:
			c.drive[key] = c[key]
		c.drive.speed = c.v


func _move(c: Dictionary, dt: float, keys: Dictionary) -> void:
	var steer := clampf(keys.get("steer",0.0),-1.0,1.0)
	var throttle: bool = keys.get("throttle",false)
	if keys.get("cancel_charge",false):
		c.charge = 0.0
		c.charging = false
		c.pop = 0.0
	var brake := Flight.prepare(c,keys.get("brake",false),steer,dt)
	var axes := Vector2(steer,clampf(keys.get("pitch",0.0),-1,1))
	# One ignition per press. Air and braking suspend the pull. Emptying the
	# tank ends it, even if the same frame also crosses a recharge strip.
	var held: bool = keys.get("nitro",false)
	if not held:
		c.nitro_started = false
		c.nitro_empty = false
	if caps and not exhibition: Caps.ignite(self,c,held,brake)
	var nitro: bool = held and c.overdrive<=0 and not c.nitro_empty and c.energy>(0 if c.nitro_started else 3) and c.stun<=0 and c.crash<=0 and not brake and not c.air
	if nitro and not c.nitro_started:
		c.nitro_started = true
		event.emit("boost",c,null)
	c.nitro = nitro
	c.energy = clampf(c.energy+dt*(-31 if nitro else 4.4+c.slip*16),0,100)
	if nitro and c.energy<=0: c.nitro_empty = true

	var curve := 0.0 if c.alt else track.curvature(c.s)
	if c.s==0: Terrain.sample(track,c)
	c.shock = maxf(0,c.shock-dt*2.3)
	var before: float = c.v
	var boosted: bool = c.boost>0 or nitro or c.overdrive>0
	if not c.air:
		Handling.ground(self,c,dt,steer,throttle,brake,curve)
	else:
		# Project the momentum onto the next tangent. A small lateral
		# assist keeps casual launches safe on the narrow, curved road.
		var rotation: float = curve*c.v*dt
		c.vu = clampf(c.vu-rotation*c.v*(0.14 if forest else 0.50 if c.risk and c.s<396 else 0.20),-14,14)
		c.v = maxf(0,c.v-c.spec.drag*c.v*c.v*dt*0.10)
		c.travel = atan2(c.vu,maxf(c.v,1))
		c.steer = move_toward(c.steer,0,dt*4)
		c.slide = move_toward(c.slide,0,dt*4)
	var drive: Dictionary = c.drive
	drive.throttle = lerpf(drive.throttle,1.0 if throttle and not brake else 0.0,1.0-exp(-dt*11))
	drive.brake = lerpf(drive.brake,1.0 if brake else 0.0,1.0-exp(-dt*16))
	drive.boost = lerpf(drive.boost,1.0 if boosted else 0.0,1.0-exp(-dt*9))
	drive.accel = lerpf(drive.accel,clampf((c.v-before)/(dt*20),-1,1),1.0-exp(-dt*7))
	var old: float = c.s
	var old_u: float = c.u
	var old_h: float = c.height
	Handling.advance(c,track,dt,curve)
	c.land = maxf(0,c.land-dt)
	Flight.tick(self,c,old,axes,dt)
	if caps and not exhibition: caps.cross(self,c,old,old_u,old_h)
	if course and not course.fruit.is_empty(): course.roll(self,c,old,old_u,old_h,dt)
	_road(c,old,dt)


func _road(c: Dictionary, old: float, dt: float) -> void:
	# Clear one damage segment for a clean sector exit, for all drivers.
	if not solo and c.dmg>0 and c.protection<=0 and c.crash<=0 and c.rumble<=0 and int(old/600)<int(c.s/600) and c.s<L:
		c.dmg -= 1
		if not c.bot: note("分段修复")
	if not forest and old<FORK and c.s>=FORK:
		if c.u>=2.12:
			c.alt = true
			c.usedTunnel = true
			c.u -= 5
			c.target = 0.0
			event.emit("fork",c,null)
			if not c.bot:
				note("近道　穿过木门")
		elif not c.bot:
			note("山道")
	if c.alt and old<GATE and c.s>=GATE:
		var bit: int = 1 << (c.lap-1)
		if not (opened_laps & bit):
			event.emit("gate",c,null)
			opened_laps |= bit
		c.boost = 1.0
	if c.alt and old<EXIT and c.s>=EXIT:
		c.alt = false
		c.u = clampf(c.u+5,-5.85,5.85)
		c.target = 2.0
		if not c.bot:
			note("驶出隧道")
	var lo := Terrain.left(track,c)
	var hi := Terrain.right(track,c)
	if not forest and c.s>=Terrain.ENTRY and c.s<=Terrain.EXIT:
		_cross_shelf(c,old)
	if c.u<lo and not forest and c.s>348 and c.s<Terrain.EXIT:
		# Oblique collision with the converging snow bank. Deflect the
		# momentum inwards once, rather than re-hitting a shrinking wall.
		var angle := atan((Terrain.extent(c.s-2)-Terrain.extent(c.s+2))*0.25)
		var normal_speed: float = c.v*sin(angle)-c.vu*cos(angle)
		if normal_speed>3.0 and c.rumble<=0:
			c.v -= minf(c.v*0.21,(normal_speed-3.0)*0.43)
			c.rumble = 0.58
			c.shock = 0.59
			event.emit("snow",c,null)
		c.vu = minf(14,maxf(c.vu,c.v*sin(angle)+1.1))
		c.u = lo
	elif c.u<lo or c.u>hi:
		Handling.cancel_drift(c)
		if not c.rumble and absf(c.vu)>1.65:
			c.shock = minf(1,absf(c.vu)*0.12)
			if absf(c.vu)>11.5*c.spec.stable and not c.air and c.v>32:
				Handling.crash(self,c,c.vu)
			c.omega = -signf(c.u)*1.25
			c.yaw *= 0.28
			event.emit("wall",c,null)
			c.v *= 0.86
			c.rumble = 0.63
		c.u = clampf(c.u,lo,hi)
		c.vu = -signf(c.u)*(1.62 if forest else 1.25)
		c.v = maxf(c.v-dt*12,0)
	if not forest:
		for pad in (Track.TUNNEL_STRIPS if c.alt else Track.STRIPS):
			if c.height<0.34 and old<=pad[0] and pad[0]<c.s and absf(c.u-pad[1])<1.88:
				c.boost = maxf(c.boost,1.13)
				c.energy = minf(100,c.energy+16)
				event.emit("strip",c,null)
	if old<L and c.s>=L:
		var crossing: float = time-dt+dt*(L-old)/(c.s-old)
		if c.lap<laps:
			c.first_time = crossing
			return
		c.finish = crossing
		c.s = float(L)
		event.emit("line",c,null)


func _cross_shelf(c: Dictionary,old: float) -> void:
	if c.u< -7:
		if c.route==0: c.route = 1
		if not c.air:
			if c.surface=="timber": c.bridge_m += c.s-old
			if c.surface=="ice": c.ice_m += c.s-old
			if c.u< -14 and c.s>=316 and c.s<=333 and not c.powder_hit:
				c.v *= 0.78
				c.powder_hit = true
				c.shock = 0.64
				event.emit("snow",c,null)
		if c.bridge_m>23: c.route = 2
		if c.risk or c.ice_m>9: c.route = 3
	if old<339 and c.s>=339 and c.risk and c.air and c.u< -12:
		c.cleared = true


func _contacts() -> void:
	for i in cars.size():
		var a := cars[i]
		if a.out or a.finish:
			continue
		for j in range(i+1,cars.size()):
			var b := cars[j]
			if b.out or b.finish or a.lap!=b.lap or a.alt!=b.alt or absf(a.height-b.height)>1.6:
				continue
			var x: float = b.u-a.u
			var z: float = b.s-a.s
			var width: float = a.spec.width+b.spec.width
			if absf(x)>=width or absf(z)>=2.42:
				continue
			var push := width-absf(x)
			var side := -1.0 if x<0 else 1.0
			var total: float = a.spec.mass+b.spec.mass
			if 2.42-absf(z)<push and absf(z)>1.4:
				var rear := a if z>0 else b
				var front := b if z>0 else a
				var closing := maxf(0,rear.v-front.v)
				rear.v -= closing*front.spec.mass/total*1.12
				front.v = minf(maxf(56,front.v),front.v+closing*rear.spec.mass/total*0.88)
				# Never move s back through a gate or a jump.
				if closing>4:
					rear.shock = minf(1,closing/12)
					front.shock = minf(1,closing/16)
					event.emit("bump",rear,closing)
			else:
				var speed := maxf(0,side*(a.vu-b.vu))
				_shove(a,-side,push,speed,b.spec.mass/total)
				_shove(b,side,push,speed,a.spec.mass/total)
				if speed>3: event.emit("bump",b if a.bot else a,speed)


func _shove(c: Dictionary,side: float,push: float,speed: float,share: float) -> void:
	c.u = clampf(c.u+side*push*share,Terrain.left(track,c),Terrain.right(track,c))
	var impulse := share*(speed*1.22+push*1.8)
	if c.idx==3: impulse *= 0.72
	c.vu = clampf(c.vu+side*impulse,-14,14)
	if speed<2: return
	c.omega += side*impulse*0.27
	c.shock = minf(1,impulse*0.13)
	if impulse>4.1*c.spec.stable: c.wobble = 0.52
	if impulse>(8.2 if c.idx==4 else 10.3)*c.spec.stable and not c.air:
		Handling.crash(self,c,side)


func copy_for_results(source) -> void:
	# The finish camera keeps the live poses. Only active combat and driving
	# state need a private copy. The track is read-only during the finish.
	track = source.track
	laps = source.laps
	caps = source.caps
	tour = Tour.new(source.tour.id) if source.tour else null
	course = tour
	pace = source.pace
	exhibition = source.exhibition
	forest = source.forest
	player = source.player
	time = source.time
	_state = source._state
	n = source.n
	opened_laps = source.opened_laps
	hint = source.hint
	rank = source.rank
	done = true
	cars = source.cars.duplicate(true)
	me = cars[player]
	for c in source.leaders: leaders.append(cars[c.idx])
	for p in source.items:
		var item: Dictionary = p.duplicate()
		item.affected = p.affected.duplicate()
		item.owner = cars[p.owner.idx]
		if p.has("foe"): item.foe = cars[p.foe.idx]
		items.append(item)
	set_block_signals(true)


# Music and the finish overlay share one outcome classification.
func outcome() -> int:
	if me.out: return -1
	if relay: return 1 if me.finish>0. and not course.expired else -1
	if tour: return 1 if tour.flags else -1
	if cup and cup.final: return 1 if cup.place==1 and cup.totals[player]>0 else 0
	if not solo: return 1 if rank==1 else 0
	if run.lights: return 1 if Run.LightRun.tier(run.score,laps)>0 else -1
	return 1 if me.finish>0. else 0


func advance_results(budget_us: int,max_steps: int=-1) -> bool:
	# Yield only between fixed steps. A zero budget runs synchronously for
	# off-line tests, with identical RNG order and gate interpolation.
	var until := Time.get_ticks_usec()+budget_us
	var end_step := _result_steps+max_steps
	while _result_steps<10800*laps:
		if max_steps>=0 and _result_steps>=end_step: return false
		var unfinished := false
		for c in cars:
			if not c.finish and not c.out:
				unfinished = true
				break
		if not unfinished:
			break
		done = false
		step(1.0/90.0,{})
		_result_steps += 1
		if budget_us and Time.get_ticks_usec()>=until: return false
	done = true
	items.clear()
	return true


func settle_results() -> void:
	if not done or solo: return
	var finish_time := time
	var blocked := is_blocking_signals()
	set_block_signals(true)
	advance_results(0)
	time = finish_time
	set_block_signals(blocked)
