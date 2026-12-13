extends RefCounted
## Fixed-step downhill simulation. Inputs are actions, never screen coordinates.
## Each instance owns its route, deterministic RNG and transient race effects.

signal event(kind: String, car: Dictionary, info: Variant)

const Track = preload("res://race/track.gd")
const Duel = preload("res://race/duel.gd")
const LINE_UP := [3,4,1,0,2]
const START := [-2.6,0.0,-5.2,5.2,2.6]
const DECAY := ["cd","second","salvo","smoked","cast","hatch","dash","umbrella","missed","splash","boost","hit","shield","stun","rumble"]
const L := Track.L
const FORK := Track.FORK
const GATE := Track.GATE
const EXIT := Track.EXIT
const DRIVERS := [
	{"alt":"烟幕","cool":9,"name":"奶鼠","vehicle":"铁罐车","skill":"弹弓","icon":"cloud","color":"#a68c5e","cd":3.8,"speed":32.8,"desc":"弹弓自动找附近对手。领先奶粉时，趁木船齐射反击可引发炸膛。次动作向身后放烟，迫使后车减速。"},
	{"alt":"","cool":0,"name":"奶粉","vehicle":"海盗船","skill":"双炮齐射","icon":"wave","color":"#a7787b","cd":4.5,"speed":32.6,"desc":"朝前方连续打出五轮双炮，击中使对手失速。小心奶鼠在前方回击。"},
	{"alt":"套索","cool":10,"name":"奶蛙","vehicle":"购物车","skill":"抛掷汽水","icon":"can","color":"#a97a4b","cd":5.5,"speed":32.1,"desc":"扔出四罐汽水，路面留下湿滑痕迹。遭遇水球自动撑伞。次动作套住 26 米内的前车，可将受损的奶鼠甩出铁罐。"},
	{"alt":"","cool":0,"name":"豆奶","vehicle":"水球车","skill":"水球连发","icon":"bubble","color":"#7d938c","cd":4.7,"speed":32.5,"desc":"向前方泼出一串水球，覆盖多个车位。注意奶蛙的伞和地上的汽水。"},
	{"alt":"","cool":0,"name":"奶蛋","vehicle":"轮椅","skill":"破门冲刺","icon":"shield","color":"#888472","cd":8,"speed":32.4,"desc":"短暂加速并抵御干扰。在雪岭公路岔路前 78 米内启动，轮椅会向右侧隧道靠拢。"}
]

var track := Track.new()
var duel := Duel.new()
var player := 1
var forest := false
var solo := false
var exhibition := false
var time := 0.0
var cars: Array[Dictionary] = []
var me: Dictionary
var leaders: Array[Dictionary] = []
var rank := 1
var items: Array[Dictionary] = []
var done := false
var open := false
var hint := false
var n := 0
var _state := 1456


func random() -> float:
	_state = (_state*1664525+1013904223)&0xffffffff
	return _state/4294967296.0


func setup(selected: int, in_forest: bool, time_trial: bool, race_seed: int=1456) -> void:
	player = clampi(selected,0,4)
	forest = in_forest
	solo = time_trial
	exhibition = false
	_state = race_seed & 0xffffffff
	time = 0.0
	n = 0
	done = false
	open = false
	hint = false
	track.setup(forest)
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
			"idx":idx, "cfg":DRIVERS[idx], "bot":bot, "s":-500.0 if solo and bot else 0.0,
			"u":0.0 if solo else START[idx], "v":0.0, "vu":0.0, "steer":0.0, "alt":false,
			"drive":drive, "boost":0.0, "shield":0.0, "stun":0.0, "cd":3.0+idx*0.78 if bot else 0.0,
			"hit":0.0, "dmg":0, "energy":55.0, "slip":0.0, "nitro":false, "salvo":0.0,
			"snag":0.0, "smoked":0.0, "cast":0.0, "hatch":0.0, "second":0.0, "jam":0.0,
			"dash":0.0, "umbrella":0.0, "umbrellaDir":1, "missed":0.0, "splash":0.0, "height":0.0,
			"air":false, "vy":0.0, "slope":0.0, "land":0.0, "drift":0.0, "slide":0.0,
			"airtime":0.0, "flights":0, "impact":0.0, "target":START[idx], "next":1.7+random()*2.3,
			"pass":0.0, "finish":0.0, "out":solo and bot, "off":solo and bot, "wall":0.0,
			"rumble":0.0, "ai":0.915+0.034*random(), "wantsTunnel":idx==4 or random()<0.13,
			"tryNitro":2.8+random()*3.0, "usedTunnel":false, "burst":0.0, "side":1,
			"back":false, "hurl":false, "hooked":-1, "outAt":0.0, "cause":"",
			"lastGroup":-1, "volley":{}
		}
		cars.append(car)
		if not solo or not bot:
			leaders.append(car)
	me = cars[player]
	rank = 1 if solo else player+1


func note(text: String) -> void:
	event.emit("note",me,text)


func use(car: Dictionary, second: bool=false) -> bool:
	return duel.activate(self,car,second)


static func _before(a: Dictionary,b: Dictionary) -> bool:
	if a.out or b.out:
		return a.s>b.s if a.out and b.out else b.out
	if a.finish or b.finish:
		return (a.finish if a.finish else INF)<(b.finish if b.finish else INF)
	return a.idx<b.idx if a.s==b.s else a.s>b.s


func _bot(c: Dictionary,dt: float) -> Dictionary:
	if time>c.next:
		c.next = time+1.45+random()*2.85
		c.target = (random()-0.5)*(4.38 if forest else (4.4 if c.alt else 10.0))
		if c.idx==1 or c.idx==3:
			for i in range(leaders.size()-1,-1,-1):
				var rival := leaders[i]
				if not rival.out and rival.alt==c.alt and rival.s>c.s+4 and rival.s<c.s+48:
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
	if not forest and not c.alt and c.s>FORK-78 and c.s<FORK:
		goal = 4.6 if c.wantsTunnel else minf(goal,0)
	if c.alt and c.s>EXIT-44:
		goal = -1.3
	for o in cars:
		if o.out or o.idx==c.idx or o.alt!=c.alt or o.finish:
			continue
		var gap: float = o.s-c.s
		if gap>1 and gap<9 and absf(c.u-o.u)<1.95 and c.v>o.v and absf(c.s-FORK)>40:
			goal = o.u+(-2.7 if o.u>0 else 2.7)
	if forest:
		var available := track.half_width(c.s+20)-1.08
		goal = clampf(goal,-available,available)
		if c.s<78:
			goal = lerpf(START[c.idx],goal,Track.blend_step(8,64,c.s))
	duel.rival_action(self,c,dt)
	if time>c.tryNitro and c.energy>23 and c.boost<=0:
		c.tryNitro = time+6+random()*5
		c.burst = time+1.25
	var steer: float = (goal-c.u)*(0.49 if forest else 0.31)
	if forest:
		steer += track.curvature(c.s+3)*11.7
	return {"steer":clampf(steer,-0.86,0.86),"nitro":time<c.burst,"throttle":true,"brake":false}


func step(dt: float, keys: Dictionary) -> void:
	if done or dt<=0.0:
		return
	time += dt
	if time==dt:
		event.emit("go",me,null)
	for c in cars:
		if c.out or c.finish:
			continue
		for key in DECAY:
			c[key] = maxf(0.0,c[key]-dt)
		if c.bot:
			_move(c,dt,_bot(c,dt))
		else:
			if keys.get("skill",false):
				use(c)
			if keys.get("alt",false):
				use(c,true)
			_move(c,dt,keys)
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
	done = me.out or me.finish>0.0


func sync_drives() -> void:
	for c in cars:
		for key in ["salvo","cast","hatch","side","back","shield","dmg","jam","snag","hit","impact","steer","slide","air","land"]:
			c.drive[key] = c[key]
		c.drive.speed = c.v


func _move(c: Dictionary, dt: float, keys: Dictionary) -> void:
	var steer := clampf(keys.get("steer",0.0),-1.0,1.0)
	var throttle: bool = keys.get("throttle",false)
	var brake: bool = keys.get("brake",false)
	var draft := false
	for o in cars:
		if o.idx!=c.idx and o.alt==c.alt and not o.out and not o.finish and o.s>c.s+2.5 and o.s<c.s+16 and absf(o.u-c.u)<1.7:
			draft = true
			break
	c.slip = clampf(c.slip+(1.0 if draft else -1.6)*dt,0,1)
	var nitro: bool = keys.get("nitro",false) and c.energy>(0 if c.nitro else 3) and c.stun<=0 and not brake
	if nitro and not c.nitro:
		event.emit("boost",c,null)
	c.nitro = nitro
	c.energy = clampf(c.energy+dt*(-31 if nitro else 4.4+c.slip*16),0,100)

	var curve := 0.0 if c.alt else track.curvature(c.s)
	var slope := track.pitch(c.s,c.alt)
	var sliding: bool = brake and absf(steer)>0.2 and c.stun<=0 and c.v>17 and c.height<=0.01
	if sliding:
		c.drift = minf(c.drift+dt,1.4)
	elif c.drift>0:
		if c.drift>0.38 and not c.rumble:
			c.energy = minf(c.energy+12*c.drift,100)
			c.boost = maxf(c.boost,minf(1.4,0.45+c.drift*0.85))
			event.emit("drift",c,null)
		c.drift = 0.0
	c.slide = lerpf(c.slide,steer if sliding else 0.0,1.0-exp(-dt*5.5))
	var target: float = c.cfg.speed if throttle else 29.15
	if c.bot:
		var lead: float = 0.0
		for other in leaders:
			if not other.out:
				lead = other.s
				break
		var catchup := clampf((lead-c.s)/90,0,1)
		target = target*c.ai+catchup*3.72+sin(time*0.66+c.idx*2)+0.7
	target += c.slip*2.4-absf(curve)*87+clampf(-slope*27,-3,10)
	var boosted: bool = c.boost>0 or nitro
	if boosted:
		target += 15.0 if c.boost>0 and nitro else 11.9
	if forest:
		target -= clampf(absf(curve)/0.024,0,1)*(4.3 if throttle else 3.1)
		target += clampf(curve*c.u*40,-1.25,1.25)
		if c.bot:
			target += 0.39*sin(c.idx+time*0.7)
		target = minf(52,target)
	if c.stun>0:
		target *= 0.59
	if brake:
		target = 24.5 if sliding else 9.0
	if c.air:
		target = c.v+0.44
	var before: float = c.v
	var gain := 4.0 if brake else (4.8 if boosted else 2.15)
	c.v += clampf((target-c.v)*dt*gain,-(28 if brake else 19)*dt,(24 if boosted else 10.25+c.idx*0.24)*dt)
	c.steer = lerpf(c.steer,steer,1.0-exp(-dt*9))

	var drive: Dictionary = c.drive
	drive.throttle = lerpf(drive.throttle,1.0 if throttle and not brake else 0.0,1.0-exp(-dt*11))
	drive.brake = lerpf(drive.brake,1.0 if brake else 0.0,1.0-exp(-dt*16))
	drive.boost = lerpf(drive.boost,1.0 if boosted else 0.0,1.0-exp(-dt*9))
	drive.accel = lerpf(drive.accel,clampf((c.v-before)/(dt*20),-1,1),1.0-exp(-dt*7))
	var outward: float = curve*c.v*c.v*(0.089 if forest else 0.17)
	var authority := 1.0
	if c.stun>0:
		authority = 0.48
	elif sliding:
		authority = 0.63
	elif c.air:
		authority = 0.22 if forest else 0.69
	var control: float = c.steer*clampf(c.v*0.48,0,7.82 if forest else 10.2)*authority
	var damping := 4.5 if sliding else ((2.47 if forest else 3.5) if c.air else 8.0)
	c.vu = lerpf(c.vu,control-outward,1.0-exp(-dt*damping))
	c.u += c.vu*dt
	var old: float = c.s
	c.s += c.v*dt/(track.dz(c.s) if c.alt else 1.0)
	c.land = maxf(0,c.land-dt)
	_jump(c,old,dt,slope)
	_road(c,old,dt)


func _jump(c: Dictionary, old: float, dt: float, slope: float) -> void:
	if c.air:
		# Integrate in world height. The road continues to fall under the car.
		var gravity := 11.65 if forest else 16.0
		c.airtime += dt
		c.height += dt*(c.vy-gravity*dt*(0.5 if forest else 1.0))+track.height(old)-track.height(c.s)
		c.vy -= gravity*dt
		if forest:
			c.slope = clampf(atan2(c.vy,maxf(1,c.v*cos(slope)))-track.pitch(c.s),-0.205,0.231)
		else:
			c.slope = clampf(atan2(c.vy,c.v)-slope,-0.21,0.22)
		var ground := track.takeoff(c.s)
		if c.height<=ground:
			c.impact = clampf(c.v*sin(track.pitch(c.s))-c.vy,2,15)
			c.height = ground
			c.vy = 0.0
			c.slope = 0.0
			c.air = false
			c.land = 0.34
			c.flights += 1
			c.boost = maxf(c.boost,0.82 if forest else 0.93)
			c.energy = minf(100,c.energy+15)
			event.emit("land",c,null)
	elif forest:
		c.height = 0.0
		c.slope = 0.0
		for lip in Track.TRAIL_LIPS:
			if old>=lip[0] or c.s<lip[0]-lip[2]:
				continue
			var progress := clampf(1.0+(c.s-lip[0])/lip[2],0,1)
			c.height = lip[1]*progress*progress
			var kick: float = 2*lip[1]/lip[2]*progress
			c.slope = atan2(sin(slope)+kick,cos(slope))-slope
			if c.s>=lip[0]:
				c.height = lip[1]
				c.vy = c.v*sin(slope)+clampf(c.v*kick,2.2,7.45)
				c.air = true
				c.airtime = 0.0
				c.impact = 0.0
				event.emit("fly",c,null)
			break
	elif not c.alt:
		var deck := 0.0
		for ramp in Track.JUMPS:
			if c.s<ramp[0]-Track.RAMP_LEN or old>=ramp[0] or absf(c.u-ramp[1])>Track.RAMP_W*0.5+0.44:
				continue
			var h := clampf(1+(c.s-ramp[0])/Track.RAMP_LEN,0,1)*Track.RAMP_H
			deck = minf(h,c.height+dt*9)
			c.slope = atan(Track.RAMP_H/Track.RAMP_LEN)
			if c.s>=ramp[0]:
				c.air = true
				c.airtime = 0.0
				c.vy = c.v*tan(slope)+maxf(4.3,c.v*0.174)
				event.emit("fly",c,null)
			break
		if deck==0 and c.height>0:
			c.air = true
			c.vy = c.v*tan(slope)+0.32
			c.airtime = 0.0
		else:
			c.height = deck
			if deck==0:
				c.slope = 0.0


func _road(c: Dictionary, old: float, dt: float) -> void:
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
		if not open:
			event.emit("gate",c,null)
			open = true
		c.boost = 1.0
	if c.alt and old<EXIT and c.s>=EXIT:
		c.alt = false
		c.u = clampf(c.u+5,-5.85,5.85)
		c.target = 2.0
		if not c.bot:
			note("驶出隧道")
	var edge := 3.25 if c.alt else track.half_width(c.s)-0.84
	if absf(c.u)>edge:
		c.drift = 0.0
		if not c.rumble and absf(c.vu)>1.65:
			event.emit("wall",c,null)
			c.v *= 0.86
			c.rumble = 0.63
		c.u = signf(c.u)*edge
		c.vu = -signf(c.u)*(1.62 if forest else 1.25)
		c.v = maxf(c.v-dt*12,0)
	if not forest:
		for pad in (Track.TUNNEL_STRIPS if c.alt else Track.STRIPS):
			if c.height<0.34 and old<=pad[0] and pad[0]<c.s and absf(c.u-pad[1])<1.88:
				c.boost = maxf(c.boost,1.13)
				c.energy = minf(100,c.energy+16)
				event.emit("strip",c,null)
	if old<L and c.s>=L:
		c.finish = time-dt+dt*(L-old)/(c.s-old)
		c.s = float(L)
		event.emit("line",c,null)


func _contacts() -> void:
	for i in cars.size():
		var a := cars[i]
		if a.out or a.finish:
			continue
		for j in range(i+1,cars.size()):
			var b := cars[j]
			if b.out or b.finish or a.alt!=b.alt or absf(a.height-b.height)>1.6:
				continue
			var x: float = b.u-a.u
			var z: float = b.s-a.s
			if absf(x)>=1.76 or absf(z)>=2.42:
				continue
			var push := 1.76-absf(x)
			var side := -1.0 if x<0 else 1.0
			if 2.42-absf(z)<push and absf(z)>1.4:
				var rear := a if z>0 else b
				var front := b if z>0 else a
				rear.v = minf(rear.v,front.v*0.994)
				rear.s = front.s-2.42
			else:
				var edge := 3.23 if a.alt else (minf(track.half_width(a.s),track.half_width(b.s))-0.84 if forest else 6.05)
				a.u = clampf(a.u-push*0.51*side,-edge,edge)
				b.u = clampf(b.u+push*0.51*side,-edge,edge)
				a.vu -= side*push*7
				b.vu += side*push*7


func settle_results() -> void:
	# Finish the other drivers in the same simulation without playing their
	# events on the results screen or advancing the visible player's clock.
	if not done or solo:
		return
	var finish_time := time
	var blocked := is_blocking_signals()
	set_block_signals(true)
	for _tick in 10800:
		var unfinished := false
		for c in cars:
			if not c.finish and not c.out:
				unfinished = true
				break
		if not unfinished:
			break
		done = false
		step(1.0/90.0,{})
	time = finish_time
	done = true
	items.clear()
	set_block_signals(blocked)
