extends RefCounted
## Follow one car, then steer out of its wake. All distances are measured
## before anyone moves this tick, so slot order cannot award a pass.
const FILL := .72
const WINDOW := 1.05
const BURST := 1.08
const CHASE := 2.1
const LOCK := 4.5

static func init(c: Dictionary) -> void:
	c.merge({"tow":-1,"wake":0.,"ready":0.,"pull_side":0.,"chase":0.,"lockout":0.,
		"sling":0.,"drafts":0,"passes":0,"reward":0.,"repair":false})

static func clear(c: Dictionary) -> void:
	c.tow = -1
	c.wake = 0.
	c.ready = 0.
	c.chase = 0.
	c.pull_side = 0.

static func tick(r,c: Dictionary,dt: float) -> void:
	c.lockout = maxf(0.,c.lockout-dt)
	c.sling = maxf(0.,c.sling-dt)
	c.reward = maxf(0.,c.reward-dt)
	var target: Dictionary
	var gap := 20.
	var valid: bool = not c.air and c.v>=12 and c.crash<=0 and c.rumble<=0 and c.stun<=0 and c.snag<=0 and c.jam<=0
	if valid:
		for other in r.cars:
			if other.idx==c.idx or other.lap!=c.lap or other.alt!=c.alt or other.out or other.finish or other.air: continue
			var d: float = other.s-c.s
			if d>=2.35 and d<gap and absf(other.u-c.u)<1.7:
				target = other
				gap = d
	c.slip = clampf(c.slip+(-1.6 if target.is_empty() else 1.)*dt,0.,1.)
	if c.tow>=0:
		var front: Dictionary = r.cars[c.tow]
		if not valid or front.lap!=c.lap or front.alt!=c.alt or front.out or front.finish or front.air:
			clear(c)
			c.sling = 0.
			return
		var offset: float = c.u-front.u
		var distance: float = front.s-c.s
		if c.chase>0:
			c.chase = maxf(0.,c.chase-dt)
			if distance<0 and absf(offset)>=c.spec.width+front.spec.width-.001:
				c.passes += 1
				c.repair = c.dmg>0
				if c.repair: c.dmg -= 1
				else: c.energy = minf(100.,c.energy+15.)
				c.reward = 1.3
				if r.caps and not r.exhibition: r.Caps.skill("draft_pass",c)
				r.event.emit("draft_pass",c,front.idx)
				clear(c)
			elif c.chase<=0 or distance<0: clear(c)
			return
		if c.ready>0:
			if distance<0 or distance>24:
				clear(c)
				return
			# A rival veering away cannot launch a driver holding straight.
			if absf(c.lever)>.15: c.pull_side = signf(c.lever)*.32
			else: c.pull_side = move_toward(c.pull_side,0.,dt)
			if offset*c.pull_side>0 and absf(offset)>=1.66 and c.vu*signf(offset)>1.0 and not c.press:
				c.chase = CHASE
				c.lockout = LOCK
				c.drafts += 1
				c.sling = BURST
				c.boost = maxf(c.boost,BURST)
				c.ready = 0.
				c.wake = 0.
				r.event.emit("sling",c,front.idx)
			elif absf(offset)<1.7 and distance<20:
				c.ready = WINDOW
			else:
				c.ready = maxf(0.,c.ready-dt)
				if c.ready<=0: clear(c)
			return
	if c.lockout>0 or not valid: return
	if target.is_empty():
		c.wake = maxf(0.,c.wake-dt*2.)
		if c.wake<=0: clear(c)
		return
	if target.idx!=c.tow:
		clear(c)
		c.tow = target.idx
	c.wake = minf(1.,c.wake+dt/FILL)
	if c.wake>=1.:
		c.ready = WINDOW
		r.event.emit("armed",c,c.tow)
