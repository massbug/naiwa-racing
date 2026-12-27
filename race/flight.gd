extends RefCounted
## Ballistics in world height. Trick angles are unwrapped, in radians.
const Terrain = preload("res://race/terrain.gd")
const Handling = preload("res://race/handling.gd")
const PERFECT := 3
const CLEAN := 2
const ROUGH := 1
const WIPEOUT := 0

static func init(c: Dictionary) -> void:
	c.merge({"charge":0.0,"pop":0.0,"press":false,"charging":false,"timing":0.0,"lever":0.0,
		"air_lock":Vector2.ZERO,"center_time":Vector2.ZERO,"spin":0.0,"flip":0.0,"rates":Vector2.ZERO,"roll_angle":0.0,
		"attitude":0.0,"tricking":false,"landing":-1,"take_s":0.0,"air_distance":0.0,
		"turns":0,"flips":0,"bounce":false,"bounces":0,"good":0,"perfect":0,"jumps":0,
		"landing_s":0.0,"lift_speed":0.0,"launch_yaw":0.0})

static func can_charge(c: Dictionary) -> bool:
	return not c.press and not c.air and c.crash<=0 and c.drift<=0 and absf(c.lever)<0.42 and c.lip-c.s<=minf(31,c.v*0.85) and c.v>10

static func release_cue(c: Dictionary) -> bool:
	return c.charging and c.lip-c.s<c.v*0.22

# Brake ownership is latched on the down edge. Braking into the zone
# or initiating a drift first never turns into a jump charge.
static func prepare(c: Dictionary,brake: bool,steer: float,dt: float) -> bool:
	var gap: float = c.lip-c.s
	c.lever = steer
	if brake and can_charge(c):
		c.charging = true
		c.charge = 0.0
	c.press = brake
	if not c.charging: return brake
	if gap>32 or c.crash>0:
		c.charging = false
		c.charge = 0.0
		return brake
	if brake:
		c.charge = minf(1,c.charge+dt*3.65)
	else:
		var left: float = gap/maxf(c.v,1)
		c.pop = c.charge*(1.0-smoothstep(0.075,0.36,left))
		c.charging = false
		c.charge = 0.0
	return false

static func _launch(r,c: Dictionary,axes: Vector2,kick: float) -> void:
	c.air = true
	c.airtime = 0.0
	c.air_lock = axes
	c.center_time = Vector2.ZERO
	c.launch_yaw = c.yaw-c.travel
	c.rates = Vector2.ZERO
	c.spin = 0.0
	c.flip = 0.0
	c.roll_angle = clampf(-0.22*c.slide+0.09*c.skid,-0.26,0.26)
	c.tricking = false
	c.attitude = c.grade+atan(kick)
	c.take_s = c.s
	c.timing = c.pop
	c.lift_speed = clampf((c.v*kick*1.16+3.25*c.pop)*c.spec.jump,0.65,10.55)
	c.vy = c.v*(sin(c.grade) if r.forest else tan(c.grade))+c.lift_speed
	c.slope = c.attitude-c.grade
	c.pop = 0.0
	c.charging = false
	c.charge = 0.0
	c.bounce = false
	c.jumps += 1
	Handling.cancel_drift(c)
	c.impact = 0.0
	r.event.emit("fly",c,c.timing)

static func rotate(r,c: Dictionary,axes: Vector2,assist: int,dt: float) -> void:
	# Independent neutral gates allow W to stay held while starting a spin.
	var angle := Vector2(c.spin,c.flip)
	for i in 2:
		var a: float = axes[i]
		if absf(c.air_lock[i])>0.10:
			c.center_time[i] = c.center_time[i]+dt if absf(a)<0.16 else 0.0
			if c.center_time[i]>=0.043: c.air_lock[i] = 0.0
			a = 0.0
		if c.airtime<0.065 or c.bounce: a = 0
		var rate: float = c.rates[i]
		if absf(a)>0.24:
			c.tricking = true
			var target: float = signf(a)*smoothstep(0.21,0.94,absf(a))*c.spec.spin*(7.55 if i==0 else 7.02)
			rate = move_toward(rate,target,dt*42*c.spec.spin)
		else:
			rate *= exp(-dt*(7.5 if c.idx==3 else 11.5))
		angle[i] += rate*dt
		if absf(a)<=0.24 and assist<2:
			var offset := wrapf(angle[i],-PI,PI)
			if absf(offset)<(1.54 if assist==0 else 0.82):
				angle[i] -= offset*(1-exp(-dt*(10.0 if assist==0 else 4.4)))
		c.rates[i] = rate
	c.spin = angle.x
	c.flip = angle.y
	c.roll_angle = lerpf(c.roll_angle,clampf(-c.rates.x*0.04,-0.34,0.34),1-exp(-dt*6))
	c.launch_yaw = move_toward(c.launch_yaw,0.0,dt*(1.9 if assist==0 else 0.63 if assist==1 else 0.0))
	c.yaw = c.travel+c.launch_yaw+wrapf(c.spin,-PI,PI)
	c.attitude = lerpf(c.attitude,c.grade,1-exp(-dt*(5.4 if assist==0 else 2.9 if assist==1 else 0.0)))
	c.slope = c.attitude-r.track.pitch(c.s,c.alt)+c.flip

static func grade(c: Dictionary) -> int:
	var yaw_error := absf(angle_difference(c.travel,c.yaw))
	var pitch_error := absf(angle_difference(c.grade+atan(c.kick),c.attitude+c.flip))
	var roll_error := absf(angle_difference(c.bank,c.roll_angle))
	var error: float = (yaw_error*0.85+pitch_error+roll_error*0.8+0.023*absf(c.vu)+maxf(0,c.impact*c.cushion-11)*0.038+c.rates.length()*0.036)/c.spec.stable
	if error>1.07: return WIPEOUT
	if error>0.51: return ROUGH
	if error<0.21 and (c.timing>=0.67 or c.turns+c.flips>0): return PERFECT
	return CLEAN

static func s_in_runout(s: float,u: float) -> bool:
	return s>=339 and s<=364 and absf(u+15.0)<=2.0

static func _land(r,c: Dictionary) -> void:
	c.impact = clampf(c.v*(sin(c.grade) if r.forest else tan(c.grade))+c.vu*tan(c.bank)-c.vy,0,26)
	c.height = c.deck
	c.air_distance = c.s-c.take_s
	c.turns = floori((absf(c.spin)+0.38)/TAU)
	c.flips = floori((absf(c.flip)+0.38)/TAU)
	c.landing = grade(c)
	c.landing_s = c.s
	# The marked ice run-out only pays for an actual jump over the pile.
	if c.cleared and c.take_s<310 and s_in_runout(c.s,c.u) and c.landing>=CLEAN:
		c.boost = maxf(c.boost,0.65)
		c.energy = minf(100,c.energy+6)
		c.ridge_landing = true
	c.air = false
	c.land = 0.34
	c.flights += 1
	c.vy = 0.0
	match c.landing:
		PERFECT:
			c.good += 1
			c.perfect += 1
			c.energy = minf(100,c.energy+9)
			c.boost = maxf(c.boost,0.36)
		CLEAN:
			c.good += 1
		ROUGH:
			c.wobble = 0.63
			c.v *= 0.86
			c.vu += signf(c.yaw-c.travel)*2.9
		WIPEOUT:
			Handling.crash(r,c,c.yaw)
	c.yaw = clampf(c.travel,-0.28,0.28)
	c.omega = 0.0
	c.slope = 0.0
	c.roll_angle = 0.0
	if r.tour and not c.bot and c.landing>=CLEAN: r.tour.spins += c.turns+c.flips
	if r.caps and not r.exhibition: r.Caps.skill("land",c)
	r.event.emit("land",c,c.landing)
	# Exactly one secondary arc per deliberate pop or well aligned impact.
	if c.idx==3 and c.landing>=CLEAN and c.impact>5.2 and not c.bounce and c.timing>0.25:
		c.bounce = true
		c.bounces += 1
		c.air = true
		c.airtime = 0.0
		c.take_s = c.s
		c.timing = 0.0
		c.spin = 0.0
		c.flip = 0.0
		c.tricking = false
		c.rates = Vector2.ZERO
		c.launch_yaw = 0.0
		c.attitude = c.grade
		c.vy = c.v*(sin(c.grade) if r.forest else tan(c.grade))+minf(3.4,c.impact*0.32)
		r.event.emit("fly",c,0.0)

static func tick(r,c: Dictionary,old: float,axes: Vector2,dt: float) -> void:
	var lip: float = c.lip
	var kick: float = c.kick
	var rise: float = c.rise
	var approach: float = c.grade
	var was_on: bool = c.deck>0.0 and lip!=Terrain.NONE and kick>0.02
	Terrain.sample(r.track,c)
	if c.air:
		var gravity := 11.65 if r.forest else 16.0
		c.airtime += dt
		c.height += dt*(c.vy-gravity*dt*0.5)+r.track.height(old)-r.track.height(c.s)
		c.vy -= gravity*dt
		rotate(r,c,axes,0 if c.bot else r.assist,dt)
		if c.height<=c.deck:
			_land(r,c)
	elif lip!=Terrain.NONE and old<=lip and c.s>lip:
		# Never use the steep back of the ridge as the departure normal.
		c.grade = approach
		c.height = rise
		if lip==Terrain.RIDGE: c.risk = true
		c.root_jump = r.forest and c.run==4.0
		_launch(r,c,axes,kick)
	elif was_on and c.deck<=0.0 and c.height>0.08:
		c.pop = 0.0
		_launch(r,c,axes,0.01)
	else:
		if c.lip==Terrain.NONE: c.pop = 0.0
		c.height = c.deck
		c.slope = c.grade-r.track.pitch(c.s,c.alt)+atan(c.kick)
