extends RefCounted
## Nine authored in-engine exhibition clips. Cars follow specified marks
## while effects, hit resolution, and vehicle rigs use the live game path.

signal cut(index:int)

const Race = preload("res://race/race.gd")
const Track = preload("res://race/track.gd")
# Seconds, featured driver, start, speed, [driver, lane, stagger], forest, evening.
# Keep all approach marks clear of jump lips. The timeline and hit cues
# stay independent of the frame rate and of the player's selected track.
const CLIPS := [
	[2.3,2,0,9,[[3,5,0],[4,2.5,0],[2,0,0],[0,-2.5,0],[1,-5,0]],false,false],
	[2.8,0,55,37,[[0,1.28,0],[1,-1.25,1]],false,false],
	[4.9,1,88,14,[[1,0,0],[0,1.15,12]],false,false],
	[2.9,2,251,22,[[2,0.5,0],[3,-1.2,7]],true,false],
	[3.3,3,1714,22,[[2,-2.0,-3],[3,0.1,0]],true,false],
	[2.9,0,1270,35,[[0,-0.3,0],[3,1.1,-16],[2,-1.2,-16]],false,true],
	[4.1,0,442,17,[[0,0.38,0],[2,-0.78,-4]],true,true],
	[2.5,4,Track.GATE-31,45,[[4,0,0]],false,false],
	[2.3,4,2313,45,[[4,-0.35,0],[2,1.45,-18]],false,true]
]

var race := Race.new()
var shot: Dictionary
var index := -1
var t := 0.0
var time := 0.0
var length := 0.0
var done := false
var evening := false
var _duration := 0.0
var _previous := 0.0


func _init() -> void:
	for clip in CLIPS:
		length += clip[0]
	_next()


func _next() -> void:
	if index+1>=CLIPS.size():
		done = true
		time = length
		return
	index += 1
	t = 0.0
	_previous = 0.0
	var clip: Array = CLIPS[index]
	_duration = clip[0]
	race.setup(clip[1],clip[5],false,647)
	evening = clip[6]
	race.exhibition = true
	race.laps = 1
	for c in race.cars:
		c.off = true
		c.out = true
		c.cd = 0.0
	for slot in clip[4]:
		var c := race.cars[slot[0]]
		c.off = false
		c.out = false
		c.u = float(slot[1])
		c.gap = float(slot[2])
		c.alt = index==7
	_play(0.0)
	cut.emit(index)


func step(dt:float) -> void:
	var left := dt
	while left>0.0000001 and not done:
		var tick := minf(left,1.0/90.0)
		left -= tick
		if t+tick>=_duration-0.0000001:
			var carry := t+tick-_duration
			time += _duration-t
			_next()
			tick = maxf(0,carry)
			if done:
				return
		_previous = t
		t += tick
		time += tick
		_play(tick)


func _eye(c:Dictionary, advance:float, side:float, height:float, target:float, lens:float, lead:float=0.0, lane:float=0.0) -> void:
	shot = {"s":c.s,"u":c.u+lane,"a":advance,"x":side,"h":height,"y":target,
		"alt":c.alt,"lead":lead,"fov":lens,"line":index==0,
		"focus":Vector3(side,advance-lead,height-target).length()}


func aim(camera:Camera3D, aspect:float) -> float:
	var aspect_safe := maxf(0.20,aspect)
	var eye := race.track.pose(shot.s+shot.a,shot.u+shot.x,shot.alt,shot.h)
	var look := race.track.pose(shot.s+shot.lead,shot.u,shot.alt,shot.y)
	camera.global_position = eye
	camera.look_at(look,Vector3.UP)
	var width := 1.64 if shot.fov==34 else 1.36
	var aperture := tan(deg_to_rad(shot.fov)*0.5)*maxf(1,width/aspect_safe)
	if shot.line:
		aperture = 0.266/minf(aspect_safe,2.36)
	camera.fov = minf(145,rad_to_deg(2.0*atan(aperture)))
	return eye.distance_to(look)


func _cue(c:Dictionary, at:float,alt:bool=false) -> void:
	if t>=at and _previous<at:
		race.use(c,alt)


func _play(dt:float) -> void:
	var me := race.me
	var boat := race.cars[1]
	var mouse := race.cars[0]
	var frog := race.cars[2]
	var soy := race.cars[3]
	var age := t/_duration
	var speed: float = CLIPS[index][3]
	var s: float = CLIPS[index][2]+t*speed
	race.time = t
	for c in race.cars:
		if c.off or c.out:
			continue
		for key in Race.DECAY:
			c[key] = maxf(0.0,c[key]-dt)
		c.s = s+c.gap
		c.v = speed
		c.steer = sin(t*2.1+c.idx)*0.073
		if index==3 and c.idx==3:
			c.s += 2.15*t
		if index==1 and c.idx==0:
			c.s += smoothstep(0.58,2.74,t)*5.3
		if index==3 and c.idx==2 and t>2.06:
			c.nitro = true
			c.s += 3*smoothstep(2.06,3,t)
		if index==4 and c.idx==3:
			c.dmg = maxi(c.dmg,2)
		if index==5 and c.idx==0:
			c.s += 4*t
		if index==6 and c.idx==2:
			c.u=-.78-1.51*smoothstep(2.15,2.89,t)
		if index==6 and c.idx==0:
			c.dmg = maxi(c.dmg,1)
		if index==8 and c.idx==2:
			c.s += t*4
	match index:
		0:
			_eye(frog,24.4-1.87*age,-0.18+0.6*age,0.804+0.13*age,1.256,16.94)
		1:
			_cue(mouse,0.75)
			_eye(mouse,4.9,-3.74+1.36*age,1.64,1.25,39,-0.6,-0.82)
		2:
			_cue(boat,0.22)
			_cue(mouse,0.84)
			if t<1.04:
				_eye(boat,4.41,3.93+0.48*t,1.67,1.27,32,0.45)
			elif t<1.58:
				_eye(mouse,2.91,-3.88,1.73,1.43,33)
			elif t<3.3:
				_eye(boat,10.64+2*smoothstep(1.84,3.3,t),-1.36,1.45,1.22,32)
			else:
				_eye(boat,5.35-0.71*smoothstep(3.3,4.9,t),-0.43,1.17,0.86,29)
		3:
			_cue(soy,0.49)
			_eye(frog,3.86-1.34*age,-3.17+0.35*age,1.58,1.32,43,-0.28)
		4:
			_cue(frog,0.56)
			if t<1.09:
				_eye(frog,-4.15+0.66*age,2.62,1.83,1.21,46,2.37,0.71)
			else:
				_eye(soy,6.69+0.39*t,2.2+0.54*age,1.19,0.99,34,0,-0.58)
		5:
			_cue(mouse,0.6,true)
			if t<0.85:
				_eye(mouse,-5.3,-0.65,0.94,1.06,39)
			elif t<1.41:
				_eye(frog,-7.81,1.1,2.24,1.15,42,2,1.1)
			else:
				_eye(frog,9.02,2.11,1.17,1.24,37,1,1.38)
		6:
			_cue(frog,0.61,true)
			if t<0.84:
				_eye(frog,2.82,3.45,1.47,1.38,37)
			elif t<1.98:
				_eye(mouse,5.28,-3.03,2.13,1.53,42,-1.17)
			else:
				var fall:=smoothstep(2.37,3.17,t)
				var watch:=smoothstep(3.15,4.1,t)
				_eye(mouse,6.51+.91*fall-.62*watch,-1.69+.86*fall,1.72-.48*fall,1.49-.64*fall,40-4.8*watch,1.6*fall,0.45)
		7:
			_cue(me,0.5)
			if not race.open and me.s>Track.GATE:
				race.open = true
				race.event.emit("gate",me,null)
			_eye(me,-5.38-1.5*age,-1.03+age,1.28+.76*age,1,52+7*age,1.6)
		8:
			_eye(me,6.89,1.34-age*2.5,1,1.08,31)
	race.duel.tick(race,dt)
	race.sync_drives()
	for c in race.cars:
		c.drive.jet = c.nitro
		c.drive.throttle = 0.0 if c.out else 0.58
