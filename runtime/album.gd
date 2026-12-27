extends RefCounted
## Only completed runs count. Star goals can be collected across retries.
## This section is independent of the six original modes and their ghosts.
const Tour = preload("res://race/tour.gd")
const GROUP := "summit_v1"
const LABELS := ["原装","樱桃汽水","橘子汽泡","螺旋桨帽","雪顶甜筒","星星海盗","山巅皇冠"]
const COSTS := [0,0,4,9,15,24,36]
var stars := 0
var visits := 0
var cursor := 0
var flags := PackedInt32Array()
var best := PackedFloat64Array()
var worn := PackedInt32Array([0,0,0,0,0])
var new_hat := -1
var gained := 0
var preview := 0
var pace := 1

static func count_bits(n: int) -> int:
	return (n&1)+((n>>1)&1)+((n>>2)&1)

func owns(hat: int) -> bool:
	if hat==0: return true
	return hat>0 and hat<COSTS.size() and visits>0 and stars>=COSTS[hat]

func next_hat() -> int:
	for i in range(1,COSTS.size()):
		if not owns(i): return i
	return -1

func open(id: int) -> bool:
	return id>=0 and id<Tour.STOPS.size() and (id==0 or bool(flags[id-1]&1))

func load_from(cfg: ConfigFile) -> void:
	stars = 0
	visits = maxi(0,int(cfg.get_value(GROUP,"finishes",0)))
	pace = clampi(int(cfg.get_value(GROUP,"pace",1)),0,2)
	flags.resize(Tour.STOPS.size())
	best.resize(flags.size())
	cursor = 0
	for i in flags.size():
		var mask := int(cfg.get_value(GROUP,"stop_%d"%i,0))&7
		flags[i] = mask if mask&1 else 0
		stars += count_bits(flags[i])
		best[i] = maxf(0.,float(cfg.get_value(GROUP,"pb_%d"%i,0.)))
		if open(i): cursor = i
	if stars>0: visits = maxi(1,visits)
	for i in 5:
		var choice := int(cfg.get_value(GROUP,"hat_%d"%i,0))
		worn[i] = choice if owns(choice) else 0

func wear(cfg: ConfigFile,driver: int,hat: int) -> bool:
	if driver<0 or driver>4 or not owns(hat): return false
	worn[driver] = hat
	cfg.set_value(GROUP,"hat_%d"%driver,hat)
	return true

func score_run(cfg: ConfigFile,r) -> bool:
	if r.album_recorded: return false
	new_hat = -1
	gained = 0
	if not r.done or not r.run.valid or r.me.out or r.me.finish<=0 or r.run.splits.size()!=r.Run.GATES.size()*r.laps: return false
	var offer := next_hat()
	if r.tour:
		var visit: Tour = r.tour
		var i := visit.id
		if not open(i) or not (visit.flags&1): return false
		visit.start_flags = flags[i]
		visit.previous = best[i]
		gained = count_bits(visit.flags & ~flags[i])
		stars += gained
		flags[i] |= visit.flags
		cursor = mini(i+1,Tour.STOPS.size()-1)
		cfg.set_value(GROUP,"stop_%d"%i,flags[i])
		if best[i]<=0 or r.me.finish<best[i]:
			best[i] = r.me.finish
			visit.record = true
			cfg.set_value(GROUP,"pb_%d"%i,best[i])
	r.album_recorded = true
	visits += 1
	cfg.set_value(GROUP,"finishes",visits)
	if offer>0 and owns(offer): new_hat = offer
	return true
