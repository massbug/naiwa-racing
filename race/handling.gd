extends RefCounted
## Local tangent frame. v is the travel speed, vu the rightward one.
## Yaw, angular velocity, travel angle and tyre slip are separate states.
const SPEC := [
	# mass, footprint and forces are tuned relative to the cart.
	{"mass":0.72,"width":0.67,"engine":9.6,"drag":0.0067,"turn":1.20,"response":14.0,"grip":1.06,"tail":0.94,"stable":0.88,"spin":1.22,"jump":1.03,"recovery":0.62,"roll":0.97},
	{"mass":1.68,"width":1.02,"engine":7.5,"drag":0.0047,"turn":0.82,"response":7.5,"grip":1.03,"tail":0.82,"stable":1.28,"spin":0.82,"jump":0.90,"recovery":0.96,"roll":1.14},
	{"mass":1.00,"width":0.84,"engine":8.7,"drag":0.0056,"turn":1.11,"response":11.8,"grip":0.91,"tail":1.40,"stable":0.90,"spin":1.05,"jump":1.01,"recovery":0.78,"roll":1.02},
	{"mass":0.89,"width":0.89,"engine":8.4,"drag":0.0061,"turn":0.94,"response":9.3,"grip":1.01,"tail":0.98,"stable":1.12,"spin":1.13,"jump":1.18,"recovery":0.73,"roll":1.07},
	{"mass":0.84,"width":0.73,"engine":8.6,"drag":0.0052,"turn":1.00,"response":13.2,"grip":1.17,"tail":0.79,"stable":1.01,"spin":0.97,"jump":0.96,"recovery":0.82,"roll":0.58}
]

# Cumulative swept angle and minimum hold time. Steering alone earns no charge.
const ARC := [0.,.027,.103,.209]
const HOLD := [0.,.30,.55,.82]
const TINT := [Color("ffdb87"),Color("47caff"),Color("ff9134"),Color("cc7aff")]
const BOOST := [0.,.40,.67,.96]
const REFILL := [0.,4.,7.,11.]

static func init(c: Dictionary) -> void:
	c.merge({"spec":SPEC[c.idx],"yaw":0.0,"omega":0.0,"travel":0.0,"skid":0.0,"load":0.0,
		"grip":1.0,"resist":1.0,"surface":"road","grade":0.0,"bank":0.0,
		"tier":0,"release_tier":0,"drift_flash":0.,"link":0,"reverse_hold":0.,
		"drift_dir":0.0,"arc":0.0,"strain":0.0,"wobble":0.0,"crash":0.0,"tumble":1.0,
		"shock":0.0,"crashes":0,"saves":0,"drifts":0,"last_drift":-50.0,"last_save":-50.0})

static func cancel_drift(c: Dictionary) -> void:
	c.drift = 0.
	c.tier = 0
	c.reverse_hold = 0.
	c.link = 0
	c.arc = 0.

static func progress(c: Dictionary) -> float:
	if c.tier==3: return 1.
	var i: int = c.tier
	var angle := inverse_lerp(ARC[i],ARC[i+1],c.arc)
	var duration := inverse_lerp(HOLD[i],HOLD[i+1],c.drift)
	return (i+clampf(minf(angle,duration),0.,1.))/3.

static func crash(r,c: Dictionary,side: float) -> void:
	if c.crash>0: return
	c.crash = c.spec.recovery
	c.crashes += 1
	c.tumble = -1.0 if side<0 else 1.0
	c.v *= 0.46
	c.vu = clampf(c.vu*0.36,-4,4)
	c.shock = 1.0
	c.boost = 0.0
	cancel_drift(c)
	c.strain = 0.0
	c.wobble = 0.0
	r.event.emit("tumble",c,null)

static func _drift(r,c: Dictionary,steer: float,brake: bool,k: float,dt: float) -> void:
	var entering: bool = absf(steer)>0.24 and c.v>15.0
	var hold: bool = brake and c.stun<=0 and c.rumble<=0 and c.crash<=0 and (entering or (c.drift>0 and c.v>12))
	if hold:
		if c.drift==0:
			c.drift_dir = signf(steer)
			c.arc = 0.
		c.drift += dt
		# A quick opposite input is a recovery. A sustained input into
		# the next bend transfers the slide without cashing it out twice.
		var reverse: bool = steer*c.drift_dir<-.34 and k*c.drift_dir<-.0015
		c.reverse_hold = c.reverse_hold+dt if reverse else 0.
		if c.reverse_hold>=.10:
			c.drift_dir = signf(steer)
			c.reverse_hold = 0.
			c.strain *= .42
			if c.tier>0: c.link += 1
		if c.skid*c.drift_dir>.075 and k*c.drift_dir>.002:
			c.arc += absf(k)*c.v*dt*clampf(absf(c.skid)*5,.3,1.15)
		if c.s-c.last_drift>29. and c.tier<3 and c.drift>=HOLD[c.tier+1] and c.arc>=ARC[c.tier+1]:
			c.tier += 1
			r.event.emit("drift_stage",c,c.tier)
	elif c.drift>0:
		if not brake and c.tier>0 and c.v>12 and c.rumble<=0 and c.strain<.91 and c.stun<=0 and c.crash<=0:
			var scale := 1.32 if c.idx==2 else 1.
			c.energy = minf(c.energy+REFILL[c.tier]*scale,100)
			c.boost = maxf(c.boost,BOOST[c.tier]*scale)
			c.release_tier = c.tier
			c.drift_flash = .39
			c.last_drift = c.s
			c.drifts += 1
			if r.caps and not r.exhibition: r.Caps.skill("drift",c)
			r.event.emit("drift",c,c.arc)
		cancel_drift(c)
	c.slide = lerpf(c.slide,c.drift_dir if c.drift>0 else 0.0,1.0-exp(-dt*(10.5 if c.drift>0 else 8.8)))

static func ground(r,c: Dictionary,dt: float,steer: float,throttle: bool,brake: bool,k: float) -> void:
	var p: Dictionary = c.spec
	var fast := smoothstep(26,50,c.v)
	var correcting: bool = steer*c.yaw< -0.04 or (c.wobble>0 and steer*c.vu< -0.3)
	if c.crash>0:
		c.crash = maxf(0,c.crash-dt*(1.7 if absf(steer)>0.35 or brake else 1.0))
		c.yaw = move_toward(c.yaw,0,dt*2.7)
		c.omega = 0.0
		c.vu *= exp(-dt*5)
		c.steer = 0.0
		return
	_drift(r,c,steer,brake,k,dt)
	var sliding: bool = c.drift>0
	var counter: bool = sliding and c.drift_dir*steer< -0.16
	var grip := clampf(c.grip*p.grip*(1.0-0.16*fast/p.stable-0.09*absf(c.load)),0.24,1.42)
	var response: float = p.response*(1.0-0.19*fast)/sqrt(p.mass)
	c.steer = lerpf(c.steer,steer,1-exp(-dt*p.response*1.45))
	var lock: float = (0.29 if r.forest else 0.36)*p.turn/(1+fast*0.36)
	var goal: float = c.steer*lock*(0.49 if c.stun>0 else 1.0)
	if sliding:
		goal += c.slide*p.tail*(0.095 if counter else 0.32)
	if correcting:
		response *= 1.21
		grip *= 1.19
	var torque: float = (goal-c.yaw)*response*response-1.87*response*c.omega
	c.omega = clampf(c.omega+torque*dt,-3.6,3.6)
	c.yaw = clampf(c.yaw+c.omega*dt,-0.97,0.97)
	c.travel = atan2(c.vu,maxf(1,c.v))
	c.skid = c.yaw-c.travel
	# Finite tyre response, outward force in a rotating road frame and
	# lateral gravity. A reduced road rotation helps on the narrow trail.
	var traction := grip*(2.15 if sliding and not counter else 9.4)
	var lateral := sin(c.skid)*minf(c.v,32.0)*traction
	var limit: float = (30.0 if sliding else 68.0)*grip/sqrt(p.mass)
	var outward: float = k*c.v*c.v*(0.29 if r.forest else 0.56)
	c.vu += (clampf(lateral,-limit,limit)-outward-9.8*sin(c.bank))*dt
	c.vu = clampf(c.vu,-14,14)
	var old_strain: float = c.strain
	if sliding and not counter and absf(c.skid)>0.23:
		c.strain += dt*absf(c.skid)*(1.34+fast)*p.tail/grip
	else:
		c.strain = maxf(0,c.strain-dt*(3.4 if correcting else 1.15))
	if correcting and (old_strain>0.46 or c.wobble>0.1):
		# A correction always helps. Only a real bend or a hard impact
		# earns points, even when repeatedly flicking the stick on a straight.
		var credit: bool = c.wobble>0.1 or (sliding and c.arc>0.027)
		c.wobble = 0.0
		c.strain *= 0.28
		if credit and c.s-c.last_save>35:
			c.last_save = c.s
			c.saves += 1
			r.event.emit("save",c,null)
	if c.strain>1.08:
		crash(r,c,c.yaw)
		return
	if c.wobble>0:
		c.vu += sin(c.wobble*19)*dt*13
		c.wobble = maxf(0,c.wobble-dt)
	var powered: bool = throttle or sliding or c.charging
	var force: float = p.engine*(1.0 if powered else 0.60)
	var rolling: float = p.roll
	if c.idx==4 and c.surface in ["gravel","grass","mud","water","powder"]:
		rolling = 1.03
	elif c.idx==3 and c.surface in ["gravel","grass"]:
		rolling = 0.64
	var resistance: float = c.resist*rolling+p.drag*c.v*c.v
	if r.caps:
		# Trail tyres in the rally set keep the chair competitive on dirt.
		if r.forest and c.idx==4 and c.surface not in ["timber","road"]: resistance -= 2.53
		if c.idx==1 and powered: force += 0.85
	var corner: float = absf(k)*c.v*c.v*(0.19 if r.forest else 0.12)
	var scrub: float = absf(c.skid)*c.v*(0.22 if sliding else 0.33)
	var accel: float = force-resistance-14.8*sin(c.grade)-corner-scrub+c.slip*1.65
	if c.overdrive>0:
		accel += 21.0
	elif c.boost>0 or c.nitro:
		accel += (18.5 if c.boost>0 and c.nitro else 13.5)/sqrt(p.mass)
	# Low gear can always climb out of soft snow once the brake is off.
	if powered and not brake and c.v<9: accel = maxf(accel,3.6)
	if c.stun>0: accel -= 10.0
	if brake:
		accel -= (3.9 if sliding and c.tier>0 else 4.8 if sliding else 21.0)/sqrt(p.mass)
	c.load = lerpf(c.load,clampf(accel/17,-1,1),1-exp(-dt*6))
	var top: float = r.Caps.LIMIT if c.overdrive>0 else maxf(56.,c.v-9.*dt)
	c.v = clampf(c.v+dt*accel,0.0,top)

static func advance(c: Dictionary,track,dt: float,k: float) -> void:
	# Parallel curves have a different arc length. Lateral travel also
	# consumes forward momentum, even when the throttle stays pinned.
	var metric: float = track.dz(c.s) if c.alt else 1.0-k*c.u
	c.s += dt*c.v*cos(c.travel)/maxf(0.60,metric)
	c.u += dt*c.vu
