extends RefCounted
## Shared arcade interaction rules. A volley has one group ID so it cannot
## take several durability segments from the same vehicle in a single burst.

const Track = preload("res://race/track.gd")
const MOVES := ["stone","pair","soda","balloon","dash"]
const COUNT := {"pair":5,"balloon":13,"stone":1,"soda":4}
const DELAY := {"stone":0.23,"pair":0.055,"balloon":0.08,"soda":0.16}
const SALVO := {"pair":1.86,"balloon":1.19,"stone":0.83,"soda":1.01}


static func _live(a: Dictionary,b: Dictionary) -> bool:
	return a.idx!=b.idx and a.lap==b.lap and not b.out and not b.finish and a.alt==b.alt


func opponent(r,c: Dictionary,kind: String) -> Dictionary:
	var best := {}
	var dist := INF
	for o in r.cars:
		if not _live(c,o) or (c.bot and not r.exhibition and o.protection>1.5):
			continue
		var gap: float = o.s-c.s
		var side := absf(o.u-c.u)
		if kind=="rope" and (gap<1 or gap>26 or side>6):
			continue
		if kind=="pair" and (gap<1.2 or gap>65 or side>3.9+gap*0.16):
			continue
		if kind=="balloon" and absf(gap)>42:
			continue
		if absf(gap)>(44 if kind=="stone" else 46):
			continue
		var cost := absf(gap)+side*0.93
		if kind=="stone" and o.idx==1 and o.salvo>0:
			cost -= 45
		if cost<dist:
			best = o
			dist = cost
	return best


func _item(r,c: Dictionary,kind: String,duration: float,fields: Dictionary) -> Dictionary:
	r.n += 1
	var p := {
		"kind":kind, "n":r.n, "owner":c, "s":c.s, "u":c.u, "h":1+c.height, "alt":c.alt,
		"total":duration, "life":duration, "affected":[], "side":1, "dir":1,
		"stopped":false, "struck":false, "density":0.0
	}
	p.merge(fields,true)
	r.items.append(p)
	return p


func retire(r,c: Dictionary,cause: String) -> void:
	if c.out or c.finish:
		return
	c.dmg = 4
	c.out = true
	c.v = 0.0
	c.nitro = false
	c.boost = 0.0
	c.shield = 0.0
	c.salvo = 0.0
	c.jam = 0.0
	c.outAt = r.time
	c.cause = cause
	c.height = 0.0
	c.air = false
	c.slope = 0.0
	c.hit = 0.0
	c.cast = 0.0
	r.event.emit("out",c,cause)
	if c.bot:
		r.note(c.cfg.name+"　退赛")


func _contact(r,c: Dictionary,p: Dictionary) -> void:
	var o: Dictionary = p.owner
	var k: String = p.kind
	if not _live(o,c) or c.jam>0:
		return
	if c.shield>0 or (k=="balloon" and c.idx==2 and c.umbrella<=0):
		if k=="balloon" and c.idx==2 and c.shield==0:
			c.shield = 1.68
			c.umbrella = 7.0
		if not p.stopped and c.splash<=0:
			r.event.emit("block",c,p)
			if not c.bot:
				r.note("雨伞格挡" if c.idx==2 else "避开干扰")
		p.stopped = true
		c.splash = 0.14
		return
	if k=="smoke":
		c.smoked = 1.28
		c.boost = 0.0
		c.v *= 0.71
		r.event.emit("fog",c,p)
		return
	if k=="stone" and c.idx==1 and c.salvo>0 and o.s>c.s and not o.out and (not o.bot or r.exhibition or c.dmg>=2):
		c.salvo = 0.0
		c.jam = 0.63
		c.stun = 0.65
		r.event.emit("jam",c,p)
		r.note("奶鼠反击　船炮失灵")
		return
	if c.protection>0 or c.lastGroup==p.group:
		return
	c.lastGroup = p.group
	c.hit = 0.68
	c.protection = 5.0
	c.stun = 0.54 if k=="stone" else 0.82
	c.dmg += 1
	c.boost = 0.0
	var impulse: float = (0.64 if c.idx==3 else 1.0)/sqrt(c.spec.mass)
	c.v *= 1.0-(0.53 if k=="rope" else 0.33)*impulse
	c.vu += (-2.8 if c.u>0 else 2.8)*impulse
	c.shock = minf(1,impulse)
	c.omega += signf(c.vu)*impulse
	r.event.emit("hit",c,p)
	if k=="rope":
		c.snag = 1.04
		c.stun = 1.08
		c.hooked = o.idx
		c.hurl = c.dmg>=4 or (c.idx==0 and c.dmg>=2)
	elif c.dmg>=4 or (c.idx==3 and k=="soda" and c.dmg>=3):
		retire(r,c,k)
		return
	if not c.bot:
		r.note(o.cfg.name+"　"+("套索" if k=="rope" else o.cfg.skill)+"命中")
	elif not o.bot:
		r.note("命中　"+c.cfg.name)


func activate(r,c: Dictionary,alt: bool=false) -> bool:
	var boat: Dictionary = r.cars[1]
	var counter: bool = c.idx==0 and not alt and boat.lap==c.lap and boat.salvo>0 and not boat.out and boat.s<c.s
	if c.crash>0 or c.out or c.finish or c.jam>0 or (c.stun>0 and not counter):
		return false
	if (alt and (c.second>0 or c.cfg.alt=="")) or (not alt and c.cd>0):
		return false
	var k: String = ("smoke" if c.idx==0 else "rope") if alt else MOVES[c.idx]
	var foe := opponent(r,c,k)
	if not foe.is_empty() and not r.exhibition:
		foe.warn = 0.76
	if k=="rope" and foe.is_empty():
		if not c.bot and not c.missed:
			r.note("套索　靠近前车后再试")
			c.missed = 0.7
		return false
	if alt:
		c.second = c.cfg.cool*(1.43 if c.bot else 1.0)
	else:
		c.cd = c.cfg.cd*(1.37+r.random()*0.38 if c.bot else 1.0)
	if k=="dash":
		c.shield = 2.55
		c.boost = maxf(1.4,c.boost)
		c.dash = 2.25
	elif k=="smoke":
		r.n += 1
		_item(r,c,k,4.5,{"s":c.s-1.32,"h":0.78,"group":r.n})
		c.hatch = 0.8
	elif k=="rope":
		c.cast = 1.68
		r.n += 1
		_item(r,c,k,1.68,{"foe":foe,"group":r.n})
	else:
		r.n += 1
		c.salvo = SALVO[k]
		# IDs in car state keep a pair of rivals from forming a reference cycle.
		c.volley = {"k":k,"foe":foe.get("idx",-1),"start":r.time,"left":COUNT[k],"next":r.time+DELAY[k],"group":r.n}
		c.side = -1 if not foe.is_empty() and foe.u<c.u else 1
		c.back = not foe.is_empty() and foe.s<c.s
	r.event.emit("skill",c,k)
	return true


func _launch(r,c: Dictionary) -> void:
	var a: Dictionary = c.volley
	var k: String = a.k
	var t: Dictionary = r.cars[a.foe] if a.foe>=0 else {}
	var locked := not t.is_empty() and _live(c,t)
	var dist: float = t.s-c.s if locked else (16.0 if k=="soda" else 29.0)
	var duration := clampf(0.26+absf(dist)*0.009,0.30,0.76)
	if k=="pair":
		duration = clampf(absf(dist)/65,0.10,1.0)
	elif k=="stone":
		duration = clampf(absf(dist)/47,0.17,0.75)
	var ends: float = t.s+t.v*duration if locked else c.s+dist+c.v*duration
	var endu: float = t.u+clampf(t.vu*duration*0.46,-1.7,1.7) if locked else c.u
	endu += clampf(c.skid*absf(dist)*0.12,-1.45,1.45)
	var offset := 1.57 if k=="pair" else (0.43 if k=="stone" else 0.7)
	var dir := -1 if dist<0 else 1
	a.left -= 1
	for side in ([-1,1] if k=="pair" else [1 if a.left%2 else -1]):
		var sx: float = c.u+(side*0.354 if k=="pair" else (c.side*0.48 if k=="stone" else side*0.47))
		var h0: float = c.height+(1.55 if k=="pair" else (1.79 if k=="stone" else 1.49))
		var miss := sin(a.group*5+1.5)*1.38 if c.bot and not r.exhibition else 0.0
		var variance := 0.0
		var arc := 0.043
		match k:
			"pair":
				variance = side*0.22
			"balloon":
				variance = sin(a.left*1.81)*1.23
				arc = 0.89+0.6*sin(a.left)
			"stone":
				arc = 0.14
			"soda":
				variance = side*0.57
				arc = 1.48
		var max_u: float = 3.45 if c.alt else r.track.half_width(ends)-0.1
		var hy: float = (t.height if locked else 0.0)+(1.53 if k=="stone" and locked and t.idx==1 else (0.92 if k=="pair" else 1.14))
		var p := _item(r,c,k,duration,{
			"s":c.s+offset*dir, "u":sx, "h":h0, "s0":c.s+offset*dir, "x0":sx, "h0":h0,
			"sx":ends, "ux":clampf(endu+variance+miss,-max_u if r.forest or c.alt else -r.Terrain.extent(ends),max_u),
			"hy":hy, "arc":arc, "group":a.group, "side":side, "dir":dir
		})
		r.event.emit("launch",c,p)
	a.next += 0.204 if k=="pair" else (0.127 if k=="soda" else 0.068)


func rival_action(r,c: Dictionary,dt: float) -> void:
	if (c.stun>0 and c.idx!=0) or c.jam>0 or c.crash>0 or c.warn>0 and c.idx!=0:
		return
	var mouse: bool = c.idx==0
	if mouse and c.second==0:
		for o in r.cars:
			if _live(c,o) and o.s>c.s-45 and o.s<c.s-1:
				if r.random()<dt*1.4:
					activate(r,c,true)
				break
	if c.idx==2 and c.second==0 and r.time>16 and not opponent(r,c,"rope").is_empty() and r.random()<dt*0.32:
		activate(r,c,true)
		return
	if c.cd>0 or c.cast>0:
		return
	if c.idx==1 and _live(c,r.cars[0]) and r.cars[0].cd<0.85 and r.cars[0].s>c.s and r.cars[0].s<c.s+39:
		# Wait out the slingshot window instead of feeding a counter.
		return
	if c.idx==4:
		if not r.forest and c.s>Track.FORK-160 and c.s<Track.FORK-75:
			return
		if (c.s>Track.FORK-75 and c.s<Track.GATE) or r.random()<dt*0.7:
			activate(r,c)
	else:
		var foe := opponent(r,c,MOVES[c.idx])
		if not foe.is_empty() and foe.protection<0.32 and foe.warn<=0 and r.random()<dt*(1.3 if mouse and foe.salvo>0 else 0.20):
			activate(r,c)


func tick(r,dt: float) -> void:
	for c in r.cars:
		if c.out or c.finish:
			continue
		if c.jam>0:
			c.jam = maxf(0,c.jam-dt)
			if not c.jam:
				retire(r,c,"backfire")
				continue
		if c.snag>0:
			c.snag = maxf(0,c.snag-dt)
			if not c.snag and c.hurl:
				retire(r,c,"rope")
				continue
		if c.salvo>0 and c.volley.get("left",0)>0 and r.time>=c.volley.next:
			_launch(r,c)
		if c.smoked>0:
			c.v = minf(c.v,26.5)
		if c.idx==4 and c.dash>0 and not r.forest and not c.alt and c.s>Track.FORK-78 and c.s<Track.FORK:
			c.vu += clampf(4.55-c.u,-1,1)*dt*46
	var i := 0
	while i<r.items.size():
		var p: Dictionary = r.items[i]
		p.life = maxf(0,p.life-dt)
		var c: Dictionary = p.owner
		var age: float = p.total-p.life
		match p.kind:
			"smoke","spill":
				_area(r,c,p,age,dt)
			"rope":
				_rope(r,c,p,age)
			_:
				_flight(r,c,p,age/p.total)
		if p.life<=0:
			r.items.remove_at(i)
		else:
			i += 1


func _area(r,c: Dictionary,p: Dictionary,age: float,dt: float) -> void:
	var smoke: bool = p.kind=="smoke"
	if smoke:
		p.s += dt*3.4
		p.h = 0.19+0.8*(1.0-Track.blend_step(0,0.36,age))
		p.density = Track.blend_step(0.13,0.57,age)*Track.blend_step(0,0.82,p.life)
		if p.density<=0.18:
			return
	for o in r.cars:
		if not _live(c,o) or p.alt!=o.alt or o.idx in p.affected:
			continue
		if absf(o.u-p.u)>=(4.8 if smoke else 1.44) or absf(o.s-p.s)>=(4.0 if smoke else 1.45) or o.height>=(2.0 if smoke else 0.52):
			continue
		p.affected.append(o.idx)
		if smoke:
			_contact(r,o,p)
		else:
			var splash := p.duplicate()
			splash.kind = "soda"
			_contact(r,o,splash)


func _rope(r,c: Dictionary,p: Dictionary,age: float) -> void:
	var foe: Dictionary = p.foe
	if not _live(c,foe) or c.finish or c.out or c.alt!=p.alt:
		p.life = 0.0
		return
	var reach := Track.blend_step(0.27,0.64,age)
	p.s = lerpf(c.s,foe.s,reach)
	p.u = lerpf(c.u,foe.u,reach)
	p.h = 1.46+lerpf(c.height,foe.height,reach)+0.62*sin(reach*PI)
	if not p.struck and age>0.64:
		p.struck = true
		if absf(foe.u-c.u)<6.8 and absf(foe.s-c.s)<33:
			_contact(r,foe,p)
		if not foe.snag:
			p.life = 0.0
			c.cast = 0.0


func _flight(r,c: Dictionary,p: Dictionary,f: float) -> void:
	p.s = lerpf(p.s0,p.sx,f)
	p.u = lerpf(p.x0,p.ux,f)
	p.h = lerpf(p.h0,p.hy,f)+p.arc*sin(f*PI)
	if p.s>Track.L+2 or (p.alt and p.s>Track.EXIT):
		p.life = 0.0
		return
	if p.kind=="balloon":
		var frog: Dictionary = r.cars[2]
		if _live(c,frog) and frog.alt==p.alt and absf(frog.s-p.s)<6.3 and absf(frog.u-p.u)<2.1 and not frog.umbrella and frog.shield<=0:
			frog.umbrella = 7.0
			frog.shield = 1.71
			frog.umbrellaDir = p.dir
	for o in r.cars:
		if not _live(c,o) or o.alt!=p.alt or absf(o.s-p.s)>1.43 or absf(o.u-p.u)>1.12 or absf(p.h-o.height-1.16)>1.04:
			continue
		if o.idx==2 and p.kind=="balloon" and o.shield<=0 and o.umbrella==0:
			o.umbrella = 7.0
			o.shield = 1.66
			o.umbrellaDir = p.dir
		if p.kind=="balloon" and o.idx==2 and o.shield>0:
			p.h = 1.62+o.height+0.38*sin(3.89*p.n)
			p.u = o.u+0.67*sin(p.n*2.34)
			p.s = o.s-p.dir*1.97
		_contact(r,o,p)
		p.life = 0.0
		break
	if p.life<=0:
		r.event.emit("splash",c,p)
		if p.kind=="soda":
			_item(r,c,"spill",2.65,{"s":p.s,"u":p.u,"h":0.019,"alt":p.alt,"group":p.group})
