extends RefCounted
## A course-following controller for repeatable simulations. It only returns
## player inputs at 30 Hz. It never edits physics, scores or progress.
var drift_to := 0.
var drift_sign := 0.

func input(r,skill:=true) -> Dictionary:
	var c: Dictionary = r.me
	var goal := 0.
	var hold := false
	var k := 0. if c.alt else float(r.track.curvature(c.s+7))
	var feed: float = k*c.v*c.v*(.0037 if r.forest else .006)
	var boost: bool = c.foam>=6 or c.energy>48 or c.nitro and c.energy>4
	var fire: bool = r.time>3.2 and skill
	if r.caps:
		var item: Dictionary = r.caps.next(c,clampf(c.v*1.6,48.,92.))
		if item: goal = item.u
		if r.course and c.orb<r.course.fruit.size():
			var ball: Dictionary = r.course.fruit[c.orb]
			var gap: float = ball.s-c.s
			if gap<91 and c.foam>=6: boost = gap<48
			if gap<47 and ball.alt==c.alt:
				if c.shield>.48 or c.foam>=6:
					goal = r.course.lane(ball,r.time+gap/maxf(15,c.v))
				else:
					goal = r.course.avoid(r,c,goal)
		if not r.forest and c.s>1515 and c.s<1590: goal = 4.6
		if r.solo: fire = skill and c.energy>33 and item and absf(c.u-goal)>2.25 and item.s-c.s<19
	elif r.run.lights:
		var lights = r.run.lights
		if lights.index<lights.rows.size():
			for g in lights.rows[lights.index]:
				if g.alt==c.alt and g.u> -7: goal = g.u
		fire = fmod(r.time,2.5)<.11 and c.energy>59
	else:
		if not r.forest:
			for jump in r.Track.JUMPS:
				if jump[0]>c.s:
					goal = jump[1]
					break
		if c.lip-c.s<minf(28,c.v*.8) and c.lip-c.s>c.v*.055: hold = true
	var steer := 0. if c.air else clampf((goal-c.u-c.vu*.28-c.yaw*2.83)*.35+feed,-1,1)
	if r.tour and r.tour.id==6 and not c.air:
		if absf(k)>.006 and c.v>24 and not hold and c.lip-c.s>52 and r.time>drift_to+1.6 and absf(c.u)<4.8:
			drift_sign = signf(k)
			drift_to = r.time+.51
		if r.time<drift_to:
			hold = true
			steer = drift_sign*(.81 if drift_to-r.time>.08 else -.65)
	if not r.caps and not r.run.lights and c.air and c.airtime>.095 and absf(c.spin)<5.73 and not c.bounce:
		steer = 1.
	var second: bool = not r.solo and r.time>6. and c.second<=0. and (c.idx==0 or c.idx==2 and not r.duel.opponent(r,c,"rope").is_empty())
	return {"steer":steer,"throttle":true,"brake":hold,"nitro":boost,"skill":fire,"alt":second}
