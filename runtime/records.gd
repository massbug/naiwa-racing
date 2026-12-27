extends RefCounted
## Keep legacy rally.cfg times intact. Different driving rules use new keys.
const Run = preload("res://race/run.gd")
const Cup = preload("res://race/cup.gd")
const GROUP := "descent_v1"

static func key(woods: bool,mode: int) -> String:
	var base: String = ("trail" if woods else "pass")+["_race","_time","_free","_style","_light","_cup"][mode]
	return base if mode==Run.CUP else base+"_x%d"%Run.LAPS

static func _medal_key(woods: bool,driver: int) -> String:
	# Driver achievements remain shared with single descents and cup stages.
	return ("trail" if woods else "pass")+"_race_medals_"+str(driver)

static func best(cfg: ConfigFile,woods: bool,mode: int) -> float:
	return float(cfg.get_value(GROUP,key(woods,mode),0.0))

static func medals(cfg: ConfigFile,woods: bool,driver: int) -> int:
	return int(cfg.get_value(GROUP,_medal_key(woods,driver),0))&7

static func pending(cfg: ConfigFile,woods: bool,driver: int) -> PackedInt32Array:
	var data = cfg.get_value(GROUP,key(woods,Run.CUP)+"_grid_"+str(driver),PackedInt32Array())
	return data if Cup.valid(data) else PackedInt32Array()

static func podium(cfg: ConfigFile,driver: int) -> int:
	return clampi(int(cfg.get_value(GROUP,"cup_place_"+str(driver),0)),0,5)

static func _cup(cfg: ConfigFile,r) -> bool:
	var cup: Cup = r.cup
	if cup.settled or not r.done or not r.run.valid: return false
	cup.update(r,true)
	var slot := key(cup.first_forest,Run.CUP)+"_grid_"+str(r.player)
	if cup.final:
		if cfg.has_section_key(GROUP,slot): cfg.erase_section_key(GROUP,slot)
		var old := podium(cfg,r.player)
		if (not old or cup.place<old) and cup.totals[r.player]>0:
			cfg.set_value(GROUP,"cup_place_"+str(r.player),cup.place)
		var points := cup.totals[r.player]
		if points>best(cfg,cup.first_forest,Run.CUP):
			cfg.set_value(GROUP,key(cup.first_forest,Run.CUP),points)
	else:
		cfg.set_value(GROUP,slot,cup.opener)
	return true

static func load_run(cfg: ConfigFile,r) -> void:
	if r.course: return
	if r.run.mode in [Run.CLASSIC,Run.CUP]: r.run.collected = medals(cfg,r.forest,r.player)
	var ref = cfg.get_value(GROUP,key(r.forest,r.run.mode)+"_splits",PackedFloat64Array())
	if ref is PackedFloat64Array: r.run.reference = ref
	if r.run.mode==Run.TIME:
		var name := key(r.forest,Run.TIME)
		var data = cfg.get_value(GROUP,name+"_ghost",PackedByteArray())
		if data is PackedByteArray and data.size()%24==0 and data.size()<=Run.MAX_TRACE*12:
			var poses: PackedVector3Array = data.to_vector3_array()
			for point in poses:
				if not point.is_finite(): return
			r.run.ghost = poses
			r.run.ghost_driver = clampi(cfg.get_value(GROUP,name+"_driver",0),0,4)

static func finish(cfg: ConfigFile,r) -> bool:
	if r.course: return false
	var mode: int = r.run.mode
	var changed := _cup(cfg,r) if mode==Run.CUP else false
	if mode==Run.FREE or not r.run.valid or r.me.out or r.me.finish<=0 or r.run.splits.size()!=Run.GATES.size()*r.laps: return changed
	var name := key(r.forest,mode)
	if mode in [Run.CLASSIC,Run.CUP]:
		var saved := medals(cfg,r.forest,r.player)
		if (r.run.earned|saved)!=saved:
			cfg.set_value(GROUP,_medal_key(r.forest,r.player),r.run.earned|saved)
			changed = true
	if mode==Run.CUP: return changed
	var prev := best(cfg,r.forest,mode)
	var points := mode in [Run.STYLE,Run.LIGHT]
	var value: float = r.run.score if points else r.me.finish
	if value<=0 or (prev>0 and (value<=prev if points else value>=prev)): return changed
	cfg.set_value(GROUP,name,value)
	if mode==Run.TIME:
		cfg.set_value(GROUP,name+"_ghost",r.run.trace.to_byte_array())
		cfg.set_value(GROUP,name+"_driver",r.player)
	if not points: cfg.set_value(GROUP,name+"_splits",r.run.splits)
	return true
