extends SceneTree
## Deterministic five-AI races with live contact and combat. Uses no player profile.
const Race = preload("res://race/race.gd")
const DT := 1.0/90.0
var r := Race.new()
var failures := 0
var ticks := 0
var max_items := 0
var baseline := 0
var growth := 0
var starts := 0
var finishes := 0
var routes := [0,0,0,0]
var crashes := 0
var drifts := 0
var airborne := 0
var landed := 0
var good := 0
var peak := 0.0
var duration := 0.0
var by_car := [0,0,0,0,0]
var saves := 0

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var rounds := clampi(int(args[0]),1,100) if args.size() else 3
	var start := Time.get_ticks_usec()
	for n in rounds:
		for forest in [false,true]:
			r.setup(2,forest,false,5105+71*n)
			r.me.bot = true
			var active := 5
			var old := PackedFloat64Array([0.,0.,0.,0.,0.])
			for t in 14400:
				# Keep driving the other four even if the designated car retired.
				r.done = false
				r.step(DT,{})
				ticks += 1
				max_items = maxi(max_items,r.items.size())
				active = 0
				for c in r.cars:
					if c.air: airborne += 1
					if c.out or c.finish: continue
					if not is_finite(c.s+c.v+c.vu+c.yaw+c.spin+c.flip+c.height+c.u+c.omega) or c.s<old[c.idx] or c.height<0 or c.u<Race.Terrain.left(r.track,c)-0.02 or c.u>Race.Terrain.right(r.track,c)+0.02:
						push_error("Invalid state %d s=%.3f u=%.3f"%( [c.idx,c.s,c.u] ))
						quit(1)
						return
					old[c.idx] = c.s
					peak = maxf(peak,c.v)
					active += 1
				if not active: break
			if active: failures += 1
			var times: Array = []
			for c in r.cars:
				starts += 1
				drifts += c.drifts
				crashes += c.crashes
				saves += c.saves
				landed += c.flights
				good += c.good
				if not forest: routes[c.route] += 1
				if c.finish:
					duration += c.finish
					finishes += 1
					by_car[c.idx] += 1
				times.append(snappedf(c.finish,.01) if c.finish else c.cause)
			print("seed=",5105+71*n," forest=",forest," times=",times)
			if n==0 and forest: baseline = OS.get_static_memory_usage()
			if n>0: growth = maxi(growth,OS.get_static_memory_usage()-baseline)
	var ms := (Time.get_ticks_usec()-start)*.001
	print("AI finishes=",finishes,"/",starts," by_car=",by_car," stuck=",failures," routes=",routes," mean_s=%.2f peak_m/s=%.2f"%[duration/maxi(1,finishes),peak])
	print("clean_or_perfect=",good,"/",landed," air_s=%.2f"%(airborne*DT/maxi(1,landed))," drift=",drifts," crashes=",crashes," saves=",saves)
	print("ticks=",ticks," wall_ms=",roundi(ms)," us/tick=%.2f"%(ms*1000/ticks)," memory_growth_bytes=",growth," items_peak=",max_items)
	quit(1 if failures or growth>2000000 or max_items>150 or by_car.min()==0 else 0)
