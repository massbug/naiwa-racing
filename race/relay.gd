extends RefCounted
## One leg of the solo relay. Only a completed leg can create a checkpoint.
## A checkpoint contains the next course, drink, bank and deterministic seed.
const Tour = preload("res://race/tour.gd")
const Track = preload("res://race/track.gd")
const Caps = preload("res://race/caps.gd")
const GROUP := "relay_v1"
const BANK := 12.
enum { BERRY, LEMON, CITRUS, BLUE, MINT, COFFEE }
const FLAVOURS := [
	["草莓磁铁","瓶盖吸附范围增加 1.4 米","磁铁技能的冷却缩短到 4 秒","magnet"],
	["柠檬气泡","每次开罐冲刺多持续 0.6 秒","防护也会一起延长","bolt"],
	["橙子护盾","直接撞碎滚动的橙子","每撞碎一个再加 1 秒","shield"],
	["蓝莓飞跃","摘到星盖，立刻充满一罐","每枚星盖额外加 1.6 秒","flight"],
	["薄荷三连","每吃完整组瓶盖多加 0.7 秒","跳台的星盖也能凑成一组","flag"],
	["咖啡快充","每次开罐额外加 0.9 秒","同时补充 15 点氮气","can"]
]
const TINT := [Color("ff9da9"),Color("ffdb43"),Color("ff984a"),Color("73ccff"),Color("49f2ca"),Color("f1bb95")]
var driver: int
var session: int
var leg := 1
var woods: bool
var bank := 0.
var kept := -1
var choices := PackedInt32Array()
var cursor := 0
var chosen := -1
var best := 0
var record := false
var start_time := 0.
var extra := .6
var distance := 0
var passed := false
var settled := false
var seconds := 0.
var flash := 0.
var course: Tour

static func key(id: int) -> String:
	return "next_%d"%id

static func personal(cfg: ConfigFile,id: int) -> int:
	return maxi(0,int(cfg.get_value(GROUP,"best_%d"%id,0)))

func load_from(cfg: ConfigFile,id: int,forest: bool,seed_id: int) -> void:
	driver = id
	woods = forest
	session = seed_id&0x7fffffff
	best = personal(cfg,driver)
	leg = 1
	kept = -1
	bank = 0.
	cursor = 0
	var saved = cfg.get_value(GROUP,key(driver),PackedInt32Array())
	if saved is PackedInt32Array and saved.size()==5 and saved[0]>=0 and saved[1] in [0,1] and saved[2]>=2 and saved[2]<100000 and saved[3]>=0 and saved[3]<FLAVOURS.size() and saved[4]>=0 and saved[4]<=int(BANK*100):
		session = saved[0]
		woods = bool(saved[1])
		leg = saved[2]
		kept = saved[3]
		bank = saved[4]*.01
	start_time = (43. if leg==1 else maxf(14.,28.-1.78*(leg-2)))+(6. if woods else 0.)+bank
	extra = .6 if leg==1 else .5 if leg<4 else .4 if leg<6 else .3 if leg<9 else .2
	# Offers are stable across menu changes and relaunches. The retained
	# ingredient never appears as a duplicate choice.
	var deck := [BERRY,LEMON,CITRUS,BLUE,MINT,COFFEE]
	deck.erase(kept)
	var deck_rng := RandomNumberGenerator.new()
	deck_rng.seed = course_seed()
	choices.clear()
	for i in 2:
		var j := deck_rng.randi_range(0,deck.size()-1)
		choices.append(deck.pop_at(j))

func course_seed() -> int:
	return (session+leg*98731)&0x7fffffff

func has(flavour: int) -> bool:
	return kept==flavour or chosen==flavour

func begin(choice: int) -> void:
	cursor = clampi(choice,0,1)
	chosen = choices[cursor]
	settled = false
	passed = false
	record = false
	seconds = 0.
	flash = 0.
	distance = (leg-1)*Track.L
	# Use the tour's continuous collisions and exact timer, with an independent
	# obstacle pattern. Never mutate the shared station definitions.
	course = Tour.new(1 if woods else 0)
	course.level = {"woods":woods,"clock":start_time,"fruit":1 if leg==1 else 2,"name":"续杯接力"}
	course.timed = true
	course.night = leg%3==0
	course.left = start_time
	course.extra = extra
	var rng := RandomNumberGenerator.new()
	rng.seed = course_seed()
	var marks: Array = Tour.WOODS if woods else Tour.SNOW
	for i in marks.size():
		if leg==1 and i%3==1: continue
		var d: int = marks[i]+rng.randi_range(-9,9)
		course._ball(d,i,false)
		if not woods and d>1660 and d<2170: course._ball(d+11,i,true)
	for ball in course.fruit:
		ball.phase += rng.randf_range(0.,TAU)
		ball.rate *= 1.+minf(.41,.061*(leg-1))

func apply(c: Dictionary) -> void:
	if has(BERRY): c.magnet_cd = 4.
	if has(LEMON): c.can_time += .6

func bonus(value: float) -> void:
	course.credit += value
	seconds = value
	flash = .82

func action(kind: String,c: Dictionary,info) -> void:
	match kind:
		"cap":
			if info.star and has(BLUE):
				c.foam = Caps.FULL
				bonus(1.6)
		"pop":
			if has(COFFEE):
				c.energy = minf(100.,c.energy+15.)
				bonus(.9)
		"triple":
			if has(MINT): bonus(.7)
		"smash":
			if has(CITRUS): bonus(1.)

func update(c: Dictionary,dt: float) -> void:
	flash = maxf(0.,flash-dt)
	distance = (leg-1)*Track.L+floori(c.s)

func settle(cfg: ConfigFile,r) -> bool:
	if settled or not r.done or not r.run.valid or r.me.out: return false
	passed = r.me.finish>0. and not course.expired and r.run.splits.size()==r.Run.GATES.size()
	if not passed and not course.expired: return false
	settled = true
	if distance>best:
		best = distance
		record = true
		cfg.set_value(GROUP,"best_%d"%driver,best)
	if passed:
		var reserve := roundi(minf(course.left,BANK)*100.)
		cfg.set_value(GROUP,key(driver),PackedInt32Array([session,int(not woods),leg+1,chosen,reserve]))
	elif cfg.has_section_key(GROUP,key(driver)):
		cfg.erase_section_key(GROUP,key(driver))
	return true
