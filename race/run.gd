extends RefCounted
## A run belongs to one player. All distances, timers, splits and points
## advance on the fixed simulation clock, including in headless play.
const CLASSIC := 0
const TIME := 1
const FREE := 2
const STYLE := 3
const LIGHT := 4
const CUP := 5
const LAPS := 2
const LightRun = preload("res://race/light_run.gd")
var lights: LightRun
const SNOW := [112,212,455,530,994,1330,1500,1840,2180]
const TRAIL := [90,313,465,564,811,1093,1344,1463,1584,1854,2147]
const GATES := [400,800,1200,1600,2000,2400]
const NAMES := ["五人竞速","计时挑战","自由速降","特技挑战","追光挑战","双峰杯"]

# Three independent medals per driver and course. A finished race can
# add to previous runs even when the clock is slower than the record.
const TALENTS := ["弹弓命中","船炮命中","套索命中","水球命中","冲刺超车"]
const TALENT_HITS := ["stone","pair","rope","balloon"]
var earned := 0
var announced := 0
var medal_time := 0.
var medal_text := ""
var collected := 0

static func targets(id: int,woods: bool) -> Array:
	return [TALENTS[id],"完美落地" if woods else "穿过隧道","夺冠"]

func challenge(kind: String,c: Dictionary,info: Variant,player: int) -> void:
	if c.bot:
		if kind in ["hit","jam"] and player<TALENT_HITS.size() and info.owner.idx==player and info.kind==TALENT_HITS[player]:
			earned |= 1
	elif kind=="pass" and player==4 and c.dash>0:
		earned |= 1

var mode := CLASSIC
var score := 0
var pending := 0
var combo := 0
var longest := 0
var timeout := 0.0
var last_action := ""
var last_s := -10.0
var repeats := 0
var action_text := ""
var action_time := 0.0
var furthest := 0.0
var valid := true
var splits := PackedFloat64Array()
var reference := PackedFloat64Array()
var split_text := ""
var split_time := 0.0
var checkpoint := 0
var spawn := {}
var spawn_time := 0.0
var spawn_score := 0
var next_mark := 0
var last_pass := -100.0
var previous_side := 0.0
const TRACE_HZ := 10
const MAX_TRACE := 2*TRACE_HZ*180*LAPS
var trace := PackedVector3Array()
var ghost := PackedVector3Array()
var ghost_driver := 0
var peak := 0.0
var longest_air := 0.0

func multiplier() -> float:
	return 1.0+0.4*maxi(0,combo-1)

func _cash() -> void:
	score += pending
	pending = 0
	combo = 0
	timeout = 0.0

func next_lap(r) -> void:
	var c: Dictionary = r.me
	_cash()
	furthest = c.s
	last_s -= r.L
	last_pass -= r.L
	last_action = ""
	previous_side = 0.
	action_time = 0.
	split_time = 0.
	if lights:
		lights.index = 0
		lights.widened = false
		lights.remaining = 0.
	if mode==FREE:
		next_mark = 0
		checkpoint = r.L
		spawn = c.duplicate(true)
		spawn_time = r.time
		spawn_score = score

func _award(c: Dictionary,label: String,value: int) -> void:
	if lights or not valid or c.out or c.v<9 or c.crash>0 or c.s<furthest-0.02 or c.s-last_s<6 or c.s>furthest+1.1:
		return
	repeats = mini(3,repeats+1) if last_action==label else 0
	last_action = label
	last_s = c.s
	combo = mini(5,combo+1)
	longest = maxi(combo,longest)
	pending += roundi(value*multiplier()/(1.0+repeats*0.65))
	timeout = 3.1
	action_text = label
	action_time = 1.12

func action(kind: String,c: Dictionary,_data: Variant,assist: int) -> void:
	match kind:
		"tumble":
			pending = 0
			combo = 0
			timeout = 0
			action_time = 0
		"save":
			_award(c,"救车",95)
		"drift":
			var chain: bool = c.link>0 or (previous_side*c.drift_dir<0 and timeout>0)
			var label := "连续漂移" if chain else "长漂移" if c.drift>0.76 else "漂移出弯"
			_award(c,label,roundi(60+minf(160,c.arc*460)+(60 if chain else 0)))
			previous_side = c.drift_dir
		"land":
			longest_air = maxf(longest_air,c.airtime)
			if c.landing<2:
				if c.landing==1:
					action_text = "落地失衡　反打救车"
					action_time = 0.82
				return
			if c.bounce:
				_award(c,"水球回弹",55)
				return
			var reward := 0
			var title := ""
			if c.turns+c.flips:
				title = "组合旋转" if c.turns*c.flips else "水平旋转" if c.turns else "前空翻" if c.flip<0 else "后空翻"
				reward = roundi((c.turns*130+c.flips*165+mini(c.turns,c.flips)*110)*(1.0+assist*0.2))
			if c.ridge_landing and c.take_s<310:
				title = "飞越雪脊" if title=="" else "雪脊 "+title
				reward += 220
			if c.air_distance>53 and c.timing>0.3:
				if title=="": title = "长距离飞跃"
				reward += 65
			if c.landing==3:
				title = title+"  完美落地" if title!="" else "完美落地"
				reward += 100
			if reward>0: _award(c,title,reward)

func tick(r,old: float,dt: float,old_u: float,old_height: float) -> void:
	var c: Dictionary = r.me
	peak = maxf(peak,c.v)
	action_time = maxf(0,action_time-dt)
	split_time = maxf(0,split_time-dt)
	if timeout>0 and not c.air:
		timeout -= dt
		if timeout<=0: _cash()
	if absf(old-furthest)>0.03 or c.s<old or c.s-old>100*dt+0.01:
		valid = false
		combo = 0
		pending = 0
	furthest = maxf(furthest,c.s)
	if valid and not c.out:
		if mode in [CLASSIC,CUP]:
			if (r.forest and c.perfect>0) or (not r.forest and c.usedTunnel and c.s>=r.EXIT): earned |= 2
			if c.finish and r.rank==1: earned |= 4
			medal_time = maxf(0.,medal_time-dt)
			var fresh := earned & ~(collected|announced)
			if fresh and medal_time<=0.:
				var i := 0 if fresh&1 else 1 if fresh&2 else 2
				medal_text = "达成   "+targets(r.player,r.forest)[i]
				medal_time = 1.35
				announced |= 1<<i
		if lights: lights.tick(r,old,old_u,old_height,dt)
		if mode==TIME and trace.size()<MAX_TRACE and r.time*TRACE_HZ>=trace.size()*0.5:
			trace.append(r.track.pose(c.s,c.u,c.alt,c.height))
			trace.append(r.track.rotation(c.s,c.alt)+Vector3(c.slope,-c.yaw,c.roll_angle))
		if mode==FREE:
			var marks: Array = TRAIL if r.forest else SNOW
			if next_mark<marks.size() and c.s>=marks[next_mark] and not c.air and c.crash<=0 and c.wobble<=0 and not c.alt and c.v>8 and c.drift<=0 and not c.rumble:
				checkpoint = (c.lap-1)*r.L+marks[next_mark]
				next_mark += 1
				spawn = c.duplicate(true)
				spawn_time = r.time
				spawn_score = score
		var gate: int = splits.size()-(c.lap-1)*GATES.size()
		if gate>=0 and gate<GATES.size() and c.s>=GATES[gate]:
			var mark: float = GATES[gate]
			var t: float = r.time-dt+dt*clampf((mark-old)/maxf(0.00001,c.s-old),0,1)
			if c.finish: t = c.finish
			splits.append(t)
			split_text = "%d M   %.2f s"%[mark+(c.lap-1)*r.L,t]
			if reference.size()>=splits.size():
				split_text += "   %+.2f s"%(t-reference[splits.size()-1])
			split_time = 1.85
		if not r.forest and old<366 and c.s>=366 and c.bridge_m>50 and not c.risk and not c.rumble:
			_award(c,"木桥穿行",130)
		if not r.solo and r.rank<c.prev_rank and c.s-last_pass>50:
			for o in r.cars:
				if o.bot and not o.out and o.lap==c.lap and o.alt==c.alt and absf(c.s-o.s)<2 and absf(c.u-o.u)<2.65:
					_award(c,"贴身超车",90)
					last_pass = c.s
					break
		c.prev_rank = r.rank
	if c.finish: _cash()
	if c.out:
		combo = 0
		pending = 0

func retry(r) -> bool:
	if mode!=FREE or spawn.is_empty(): return false
	var c: Dictionary = r.me
	c.merge(spawn.duplicate(true),true)
	c.press = false
	c.charging = false
	c.charge = 0.0
	c.pop = 0.0
	c.s = spawn.s
	r.time = spawn_time
	r.done = false
	r.open = false
	r.hint = c.s>=r.FORK-185
	r.items.clear()
	score = spawn_score
	combo = 0
	pending = 0
	timeout = 0
	furthest = c.s
	last_s = c.s
	last_action = ""
	split_time = 0
	action_text = "重试   %d M"%checkpoint
	action_time = 0.8
	var offset: int = (c.lap-1)*GATES.size()
	while splits.size()>offset and GATES[splits.size()-1-offset]>c.s:
		splits.resize(splits.size()-1)
	return true
