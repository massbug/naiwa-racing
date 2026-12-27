extends RefCounted
## All queries work without a scene, camera or render-side contact update.
const Track = preload("res://race/track.gd")
const Ground = preload("res://landscape/contact.gd")
const NONE := 9999.0

static func init(c: Dictionary) -> void:
	c.merge({"lip":NONE,"rise":0.0,"run":0.0,"deck":0.0,"kick":0.0,"cushion":1.0,"route":0,"bridge_m":0.0,"ice_m":0.0,"cleared":false,"risk":false,"powder_hit":false,"root_jump":false,"ridge_landing":false},true)

static func sample(track,c: Dictionary) -> void:
	var s: float = c.s
	var u: float = c.u
	c.grade = track.pitch(s,c.alt)
	c.bank = 0.0
	c.deck = 0.0
	c.kick = 0.0
	c.lip = NONE
	c.cushion = 1.0
	c.surface = "road"
	c.grip = 1.0
	c.resist = 1.0
	if c.alt: return
	if track.forest:
		c.surface = "gravel"
		c.resist = 5.55 if c.idx==4 else 1.86
		c.grip = 0.91
		if Ground.timber(s):
			c.surface = "timber"
			c.grip = 1.04
			c.resist = 0.77
		else:
			var wet := Ground.wet_at(s,u)
			if wet>0.22:
				c.surface = "water" if wet>0.55 else "mud"
				c.resist += wet*(0.1 if c.idx==1 else 7.0 if c.idx==4 else 4.25)
				c.grip *= 1.04 if c.idx==1 else 1.0-wet*0.48
				c.cushion = 0.89
			elif absf(u)>track.half_width(s)-1.22:
				c.surface = "grass"
				c.grip = 0.74
				c.resist += 1.7
		if (s>=497 and s<524) or (s>=1503 and s<1530):
			_roots(c,s,u)
			return
		for lip in Track.TRAIL_LIPS:
			if s>lip[0]+6: continue
			if s>=lip[0]-32:
				c.deck = track.takeoff(s)
				if s<=lip[0]:
					c.lip = lip[0]
					c.rise = lip[1]
					c.run = lip[2]
					c.kick = 2*c.rise/c.run*clampf(1+(s-c.lip)/c.run,0,1)
			break
	else:
		if s>=472 and s<=1196:
			var dirt := smoothstep(472,512,s)*(1.0-smoothstep(1148,1196,s))
			c.resist += dirt*(4.7 if c.idx==4 else 0.72 if c.idx==0 else 1.06)
			c.grip -= dirt*0.14
			if dirt>0.5: c.surface = "gravel"
		if s>=ENTRY and s<=EXIT:
			_shelf(c,s,u)
			return
		for ramp in Track.JUMPS:
			if s>ramp[0]: continue
			if s>=ramp[0]-32 and absf(u-ramp[1])<=Track.RAMP_W*0.5+0.27:
				c.lip = ramp[0]
				c.rise = Track.RAMP_H
				c.run = Track.RAMP_LEN
				c.deck = c.rise*clampf(1+(s-c.lip)/c.run,0,1)
				c.kick = c.rise/c.run if c.deck>0 else 0.0
			break

# The shelf is continuous in s,u. No route switch, centreline snap or
# progress bonus. Its inside radius saves real metres at the same speed.
const ENTRY := 244.0
const EXIT := 396.0
const RIDGE := 307.0
const ROOTS := [[522.0,1.85],[1528.0,-1.85]]

static func extent(s: float) -> float:
	return 6.9+14.6*smoothstep(ENTRY,281,s)*(1-smoothstep(348,EXIT,s))

static func left(track,c: Dictionary) -> float:
	if c.alt: return -4.08+c.spec.width
	return c.spec.width-(track.half_width(c.s) if track.forest else extent(c.s))

static func right(track,c: Dictionary) -> float:
	return (4.08 if c.alt else track.half_width(c.s))-c.spec.width

static func lane(s: float) -> float:
	return 10.55+0.85*sin((s-277)*0.063)

static func ridge_factor(u: float) -> float:
	return smoothstep(13.0,15.1,-u)*(1-smoothstep(19.1,20.7,-u))

static func shelf(s: float,u: float) -> float:
	var snow := smoothstep(6.65,10.0,-u)
	var rise := smoothstep(ENTRY,271,s)*(1-smoothstep(357,EXIT,s))
	var deck := (0.22+0.20*sin((s-259)*0.059))*snow*rise
	var kicker := 1.46*ridge_factor(u)*pow(clampf((s-RIDGE+16)/16,0,1),2)*(1-smoothstep(RIDGE,RIDGE+5,s))
	var pile := 0.47*ridge_factor(u)*smoothstep(316,325,s)*(1-smoothstep(325,335,s))
	return deck+kicker+pile

static func kind(s: float,u: float) -> String:
	if -u<6.7: return "road"
	if s<270 or s>364: return "snow"
	if absf(-u-lane(s))<1.96: return "timber"
	if -u<13.6 or -u>19.6 or (s>312 and s<339): return "powder"
	if s<=291 or s>=339: return "ice"
	return "snow"

static func _shelf(c: Dictionary,s: float,u: float) -> void:
	if u>=-6.65: return
	c.deck = shelf(s,u)
	c.bank = atan((shelf(s,u+0.2)-shelf(s,u-0.2))*2.5)
	var k := ridge_factor(u)
	if k>0.22 and s<=RIDGE and s>=RIDGE-32:
		c.lip = RIDGE
		c.rise = shelf(RIDGE,u)
		c.run = 16.0
		c.kick = 2.92*k/16*clampf(1+(s-RIDGE)/16,0,1)
	var grad := (shelf(s+0.25,u)-shelf(s-0.25,u))*2
	c.grade = atan(tan(c.grade)+grad-c.kick)
	c.surface = kind(s,u)
	match c.surface:
		"ice":
			c.grip = 0.43 if c.idx!=1 else 0.66
			c.resist = 0.18
		"snow":
			c.grip = 0.87
			c.resist = 1.25
			c.cushion = 0.84
		"powder":
			c.grip = 0.63
			c.resist = 8.5 if c.idx!=4 else 14.0
			c.cushion = 0.54
		"timber":
			c.grip = 1.18
			c.resist = 0.36
			if absf(-u-lane(s))+c.spec.width>1.96:
				c.grip = 0.74
				c.resist = 5.3

static func root_height(s: float,u: float,root: Array) -> float:
	var x := clampf((s-root[0]+4)/4,0,1)
	return 0.29*x*x*(1-smoothstep(root[0],root[0]+1.5,s))*(1-smoothstep(0.44,0.86,absf(u-root[1])))

static func _roots(c: Dictionary,s: float,u: float) -> void:
	for root in ROOTS:
		if s<root[0]-25 or s>root[0]+1.5 or absf(u-root[1])>0.86: continue
		c.deck = root_height(s,u,root)
		if s<=root[0] and absf(u-root[1])<0.70:
			c.lip = root[0]
			c.run = 4.0
			c.rise = root_height(root[0],u,root)
			c.kick = c.rise*0.5*clampf(1+(s-c.lip)/4,0,1)
