extends RefCounted
## A short solo lesson on the starting straight. Only the requested action
## is armed, so an early skill press cannot spend the next lesson's cooldown.
enum { GAS, LEFT, RIGHT, BRAKE, BOOST, SKILL, DONE }
const HOLD := [1.05, .26, .26, .40, .65, 0.]
const CONTROL := ["gas", "stick", "stick", "brake", "nitro", "skill"]
var step := GAS
var progress := 0.
var waiting := true
var release_skill := false
var _coast := 0.

func tick(r, dt: float, keys: Dictionary) -> bool:
	var c: Dictionary = r.me
	if step == DONE:
		# Let the volley and its sound play out while the car comes to rest.
		r.step(dt, {"brake": true})
		return false

	var throttle: bool = keys.get("throttle", false)
	var brake: bool = keys.get("brake", false)
	var steer: float = keys.get("steer", 0.)
	var active := false
	match step:
		GAS: active = throttle and not brake
		LEFT: active = steer < -.18
		RIGHT: active = steer > .18
		BRAKE: active = brake
		BOOST: active = not brake and keys.get("nitro", false)
		SKILL:
			if not keys.get("skill", false): release_skill = false
			active = not release_skill and keys.get("skill", false)

	# Allow a short run-out between actions, then hold the simulation in
	# place for as long as it takes to read. No accumulated catch-up ticks.
	waiting = not active and _coast <= 0.
	if waiting: return false
	if not active: _coast -= dt
	var controls := {
		"throttle": throttle,
		"steer": steer if step in [LEFT, RIGHT] and active else 0.,
		"brake": brake and step in [BRAKE, BOOST],
		"nitro": step == BOOST and active,
		"skill": step == SKILL and active
	}
	# Keep the first turns below drift speed. Braking should slow the car
	# even if the player is still holding a direction or the accelerator.
	if step <= BRAKE: c.v = minf(c.v, 12.)
	r.step(dt, controls)
	if not active or (step == BOOST and not c.nitro): return false
	if step == SKILL:
		if c.cd <= 0.: return false
	else:
		progress += dt / HOLD[step]
		if progress < 1.: return false
	step += 1
	# A held button must not hide the last prompt before its first draw.
	release_skill = step == SKILL and keys.get("skill", false)
	progress = 0.
	_coast = .8 if step in [BOOST, SKILL] else 1.1
	return true
