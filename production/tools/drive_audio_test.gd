extends SceneTree
## Count event attacks through the real suspension and mixer input path.
## No speakers or existing user settings are involved.
const Race = preload("res://race/race.gd")
const Ground = preload("res://landscape/contact.gd")

class Probe extends "res://ui/audio.gd":
	var played := {}
	var gain := {}
	var pitch := {}
	func _play(clip: String,_volume: float,_rate:=1.,_side:=0.,_dry:=false) -> void:
		played[clip] = played.get(clip,0)+1
		gain[clip] = _volume
		pitch[clip] = _rate

var r := Race.new()
var mix := Probe.new()
var failures := 0

func _init(): call_deferred("run")

func check(ok: bool,label: String):
	if not ok:
		push_error(label)
		failures += 1

func on_event(kind: String,c: Dictionary,info: Variant):
	mix.event(kind,c,info,r)

func run():
	root.add_child(mix)
	if mix.beds.is_empty(): mix._setup_audio()
	mix.set_process(false)
	check(mix.score_bus()!=mix._master and mix.score_bus()!=mix._field,"Separate music filter")
	r.event.connect(on_event)
	for woods in [false,true]:
		for held in [false,true]:
			mix.drive(0,0,false,false,1.)
			mix.played.clear()
			r.setup(1,woods,true)
			var input := {"throttle":true,"nitro":held}
			for frame in 900:
				for step in 3: r.step(1./90.,input)
				Ground.update(r)
				mix.motion(r,1./30.)
				mix.drive(r.me.v,0.,r.me.nitro or r.me.boost>0.,woods,1./30.)
				if r.me.v>10. and mix._target[mix.LOAD]<=0.:
					check(false,"Load dropped out")
					break
				if not woods and not held and r.me.s<100.:
					check(mix.played.size()==1 and mix.played.has("go"),"Unprompted accent on flat road")
			var count: int = mix.played.get("boost",0)
			print("30 s forest=",woods," held=",held," ignition=",count," vent=",mix.played.get("vent",0))
			check(count==int(held) and not mix.played.has("vent"),"No repeated start or vent")
	for clip in ["load","surge"]:
		check(mix.Bank.LOOPS[clip].get_length()>8.,"Sustained "+clip)
	# The player holds one trigger. Rival drivers repeatedly interrupt
	# their own nitro while cornering. Only the player gets an ignition.
	mix.drive(0,0,false,false,1.)
	mix.played.clear()
	r.setup(2,true,false,1617,Race.Run.CUP)
	for step in 2700:
		r.step(1./90.,{"throttle":true,"nitro":true})
	check(mix.played.get("boost",0)==1,"Rival throttle changes cannot retrigger boost sound")
	var count_before: int = mix.played.get("boost",0)
	for kind in ["armed","sling","draft_pass"]:
		mix.event(kind,r.me,0,r)
	check(mix.played.get("boost",0)==count_before,"Wake uses continuous sound")
	# Traverse a real double flag, a retry, the opposite bank and a
	# gallery ring. A rewind cannot leave the monotone scan ahead of us.
	var bike={"s":43.,"u":5.9,"v":48.,"alt":false,"height":.0}
	mix._air_side=.0
	mix._fly_by(bike,false)
	check(mix._shift>0.,"Aperture rises before a mast")
	bike.s=49.
	mix._air_side=.0
	mix._fly_by(bike,false)
	check(mix._rush>.58 and mix._air_side>.10,"Pass the right flag")
	bike.s=2325.
	mix._fly_by(bike,false)
	bike.s=51.
	bike.u=-5.9
	mix._air_side=.0
	mix._fly_by(bike,false)
	check(mix._shift<0. and mix._air_side<-.09,"Return to the left pair")
	bike.alt=true
	bike.s=1697.
	mix._tunnel=1.
	mix._fly_by(bike,false)
	check(mix._rush>.4,"Pressure in the gallery")
	bike.height=8.
	mix._fly_by(bike,false)
	check(mix._rush==0. and mix._shift==0.,"Clear approach once in flight")
	# Separate the ramp hit from a water balloon's secondary arc. An
	# equidistant, heavier impact should have a louder, deeper report.
	r.setup(3,true,true)
	var c := r.me
	c.lift_speed = 2.
	mix.event("fly",c,0.,r)
	var lip:float = mix.gain["lip"]
	var air:float = mix.gain["fly"]
	c.lift_speed = 10.
	mix.event("fly",c,0.,r)
	check(mix.gain["lip"]>lip and mix.gain["fly"]>air,"Jump follows ramp energy")
	var hits:int = mix.played["lip"]
	c.bounce = true
	c.impact = 7.
	mix.event("fly",c,0.,r)
	check(mix.played["lip"]==hits and mix.gain["fly"]<air,"Rebound has no second ramp")
	c.bounce = false
	c.impact = 3.
	var same_take := mix._rng.state
	mix.event("land",c,0,r)
	var gain:float = mix.gain["land_dirt"]
	var pitch:float = mix.pitch["land_dirt"]
	c.impact = 20.
	mix._rng.state = same_take
	mix.event("land",c,0,r)
	check(mix.gain["land_dirt"]>1.8*gain and mix.pitch["land_dirt"]<pitch,"Land by vertical speed")
	var dip := mix.score_mix(1./60.,false)
	check(dip<.6 and dip>.5,"Hard landing makes room for the tyres")
	for i in 60: mix.score_mix(1./60.,false)
	check(mix.score_mix(0.,false)>.999,"Music recovers after impact")
	mix.levels.set_level(mix.levels.TIRES,0)
	mix.event("land",c,0,r)
	check(mix.score_mix(0.,false)>.999,"Muted landing leaves music alone")
	mix.levels.reset()
	# Drive across the four adjacent materials at the same station.
	r.setup(2,false,true)
	c = r.me
	c.s = 284.
	c.v = 29.
	for pair in [[0.,mix.ROAD],[-10.8,mix.WOOD],[-13.4,mix.POWDER],[-17.,mix.ICE]]:
		c.u = pair[0]
		r.Terrain.sample(r.track,c)
		Ground.update(r)
		mix.motion(r,1./60.)
		mix.drive(c.v,0.,false,false,1./60.)
		for index in [mix.ROAD,mix.WOOD,mix.POWDER,mix.ICE,mix.MUD]:
			check((mix._target[index]>0.)==(index==pair[1]),"Wrong contact layer on "+c.surface)
	mix.played.clear()
	mix.event("snow",c,null,r)
	check(mix.played.get("snow_hit",0)==1 and not mix.played.has("stones"),"Snow bank impact")
	c.air = true
	c.airtime = .8
	c.height = 5.
	mix.motion(r,1./60.)
	mix.drive(c.v,0.,false,false,1./60.)
	check(mix._target[mix.ICE]==0.,"Ice contact stops in the air")
	mix.score_mix(.5,false)
	check(mix._score_tone.cutoff_hz<5600.,"Long jump filters music")
	c.bounce = true
	mix.motion(r,1./60.)
	mix.score_mix(.5,false)
	check(mix._score_tone.cutoff_hz>18000.,"Rebound leaves the record open")
	mix.levels.set_level(mix.levels.TIRES,0)
	check(mix.levels.one_shot("snow_hit")==0. and mix.levels.one_shot("star_pick")>0.,"Independent tyre trim")
	mix.levels.set_level(mix.levels.PLACE,0)
	check(mix.levels.one_shot("cheer")==0. and mix.levels.one_shot("applause")==0.,"Crowd follows place trim")
	mix.free()
	print("Driving audio failures=",failures)
	quit(1 if failures else 0)
