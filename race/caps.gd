extends RefCounted
## Immutable pickup layout. Every driver crosses the same planes once. The
## cursor, progress within a string and boost charge belong to the driver.
const Track = preload("res://race/track.gd")
const Terrain = preload("res://race/terrain.gd")
const FULL := 6
const DURATION := 1.45
const LIMIT := 63.0
var coins: Array[Dictionary] = []
var forest: bool
var _state: int
var _series := 0

func _init(woods: bool,seed_id: int) -> void:
	forest = woods
	_state = seed_id & 0xffffffff
	_line(53,0)
	if forest:
		var sides := [1,-1,1,1,-1,1,-1,-1,1]
		var between := [265,480,735,1004,1276,1503,1764,2056,2338]
		for i in Track.TRAIL_LIPS.size():
			var side: int = sides[i]
			_jump(Track.TRAIL_LIPS[i][0],side*1.54)
			_line(between[i],_side(-1.68*side))
	else:
		_line(112,3.72)
		_jump(196,-3.22)
		_jump(307,-16.6)
		_line(299,-10.9)
		_line(327,1.32)
		_line(411,_side(-3.82))
		_line(490,3.95)
		_jump(594,3.34)
		_line(700,_side(3.6))
		_line(818,-3.5)
		_line(932,_side(3.26))
		_jump(1072,2.86)
		_line(1149,-4.2)
		_line(1250,_side(3.88))
		_jump(1408,-3.4)
		_line(1501,-3.78)
		_line(1566,4.55)
		_line(1666,-2.1)
		_line(1725,1.2,true)
		_line(1780,_side(3.84))
		_line(1858,-1.72,true)
		_jump(1908,3.34)
		_line(1973,_side(-3.82))
		_line(1993,1.64,true)
		_line(2093,-1.5,true)
		_line(2122,0)
		_jump(2240,-2.91)
		_line(2330,_side(3.53))
	coins.sort_custom(func(a,b): return a.s < b.s)

func _side(u: float) -> float:
	_state = (_state*1664525+1013904223)&0xffffffff
	return -u if _state>>30==0 else u

func _place(s: float,u: float,h: float,star: bool,alt: bool,part: int) -> void:
	coins.append({"s":s,"u":u,"height":h,"star":star,"alt":alt,"series":_series,"part":part})

func _line(s: float,u: float,alt: bool=false) -> void:
	for i in 3:
		var d := s+10*i
		var h := Terrain.shelf(d,u) if not forest and u< -7 else 0.
		_place(d,u,1.08+h,false,alt,i)
	_series += 1

func _jump(lip: float,u: float) -> void:
	var h := 0.34 if lip==Terrain.RIDGE else 0.
	_place(lip-21,u,1.1+h,false,false,0)
	_place(lip-10,u,1.32+h,false,false,1)
	_place(lip+17,u,4.42 if forest else 4.0,true,false,2)
	_series += 1

static func init(c: Dictionary) -> void:
	c.merge({"coin":0,"string_id":-1,"string_n":0,"caps":0,"stars":0,"triples":0,
		"foam":0,"overdrive":0.0,"can_time":DURATION,"magnet_cd":6.,"pops":0,"buffer":false,"cap_flash":0.0,
		"cap_trio":0.0,"cap_star":0.0,"cap_timer":0.0,"last_cap":-1})

static func charge(c: Dictionary,value: int) -> void:
	c.foam = mini(FULL,c.foam+value)
	c.cap_flash = 0.36

static func skill(kind: String,c: Dictionary) -> void:
	if kind=="drift" or kind=="draft_pass":
		charge(c,1)
	if kind=="land" and c.landing>=2 and not c.bounce:
		var gain: int = int(c.landing==3)+mini(3,c.turns+c.flips)
		if gain: charge(c,gain)

static func ignite(r,c: Dictionary,held: bool,braking: bool) -> void:
	if c.foam<FULL or c.overdrive>0: return
	if held: c.buffer = true
	if not c.buffer or braking or c.stun>0 or c.crash>0 or c.air or c.charging: return
	c.buffer = false
	c.foam = 0
	c.pops += 1
	c.overdrive = c.can_time
	c.shield = maxf(c.shield,c.can_time)
	c.smoked = 0.
	c.v = minf(LIMIT,c.v+5.)
	r.event.emit("pop",c,null)

func cross(r,c: Dictionary,old: float,old_u: float,old_h: float) -> void:
	if c.s<=old: return
	while c.coin<coins.size():
		var p := coins[c.coin]
		if p.s>c.s: return
		c.coin += 1
		if p.s<=old or c.alt!=p.alt or c.crash>0: continue
		var f: float = (p.s-old)/(c.s-old)
		var dx := absf(lerpf(old_u,c.u,f)-p.u)
		var reach := (1.21 if forest else 1.48)+(0.68 if p.star else 0.)
		if c.magnet>0: reach += 4.7
		if r.relay and r.relay.has(r.Relay.BERRY): reach += 1.4
		if dx>reach: continue
		if p.star:
			if not c.air or c.height<0.68: continue
		elif lerpf(old_h,c.height,f)>p.height+1.08:
			continue
		var value := 3 if p.star else 1
		c.caps += value
		c.last_cap = c.coin-1
		c.cap_timer = 0.46
		c.energy = minf(100,c.energy+2.5*value)
		if p.star:
			c.stars += 1
			c.cap_star = 0.9
		if c.string_id!=p.series:
			c.string_id = p.series
			c.string_n = 0
		c.string_n += 1
		charge(c,value)
		r.event.emit("cap",c,p)
		if c.string_n==3:
			c.triples += 1
			c.cap_trio = 0.84
			c.boost = maxf(c.boost,0.39)
			var gap: float = r.distance(r.leaders[0])-r.distance(c)
			if gap>58. and c.foam<FULL:
				charge(c,FULL)
				r.event.emit("refill",c,null)
			elif gap>36.:
				charge(c,1)
			r.event.emit("triple",c,p)

func next(c: Dictionary,distance: float) -> Dictionary:
	for i in range(c.coin,coins.size()):
		var p := coins[i]
		if p.s>c.s+distance: break
		if p.alt!=c.alt or p.s<=c.s or p.star: continue
		if p.u< -7 and c.u>=-7: continue
		return p
	return {}
