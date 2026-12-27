extends RefCounted
## Short, repeatable routes. A stop has its own seed and rules. It never
## sends a modified run to the normal leaderboards or to the cup grid.
const Run = preload("res://race/run.gd")
const Caps = preload("res://race/caps.gd")
const STOPS := [
	{"name":"开罐出发","woods":false,"tip":"吃一整排瓶盖，集满 6 枚后按氮气。","goals":[["caps",18],["pops",4]]},
	{"name":"飞越树梢","woods":true,"tip":"对准坡顶的蓝星起跳，空中松开方向，平稳落地。","goals":[["good",6],["stars",4]]},
	{"name":"橙子大作战","woods":false,"tip":"避开滚动的橙子，或开罐冲过去，撞碎还能充能。","fruit":1,"goals":[["safe",6],["smash",2]]},
	{"name":"全员集结","woods":false,"tip":"跟车蓄满尾流，向侧面切出。抓住机会反超。","race":0,"goals":[["place",3],["time",51]]},
	{"name":"林间续杯","woods":true,"tip":"时间用完前冲线。每枚瓶盖加 0.7 秒，星盖加 2.1 秒。","clock":49.,"goals":[["trios",6],["left",12]]},
	{"name":"星光公路","woods":false,"tip":"蓝门保连击，金门得高分。技能键消耗能量扩宽下一道门。","light":true,"night":true,"goals":[["streak",8],["light",3100]]},
	{"name":"雪脊起舞","woods":false,"tip":"过弯按住刹车漂移，出弯松开。连做动作让分数翻倍。","style":true,"goals":[["drifts",2],["score",530]]},
	{"name":"果林乱斗","woods":true,"tip":"在车群中避开橙子。留一罐冲刺给最挤的路段。","fruit":2,"race":0,"goals":[["safe",7],["place",2]]},
	{"name":"最后一口","woods":false,"tip":"每枚盖加 0.7 秒。拿下跳台星盖，右侧木门可抄近道。","clock":35.,"night":true,"goals":[["tunnel",1],["left",14]]},
	{"name":"云端翻转","woods":true,"tip":"腾空后再拨方向转体。转满一圈前松手，让车身回正。","style":true,"goals":[["spins",1],["score",710]]},
	{"name":"萤火晚会","woods":true,"tip":"跳台对准空中金门，连续穿过 10 道门。","light":true,"night":true,"goals":[["streak",10],["light",3700]]},
	{"name":"山巅派对","woods":false,"tip":"抢进前三，向冠军发起冲击。开罐能挡攻击，也能撞橙子。","fruit":2,"race":1,"night":true,"goals":[["place",3],["place",1]]}
]
const SNOW := [143,368,543,783,974,1227,1350,1533,1712,1822,2009,2177,2343]
const WOODS := [116,302,522,775,1047,1337,1532,1821,2085,2310]
const RADIUS := 1.16
const EXTRA := .7
var id: int
var level: Dictionary
var mode: int
var night: bool
var has_caps: bool
var timed: bool
var left: float
var extra := EXTRA
var credit := 0.
var expired := false
var spins := 0
var fruit: Array[Dictionary] = []
var start_flags := 0
var flags := 0
var previous := 0.
var record := false

func _init(index: int) -> void:
	id = clampi(index,0,STOPS.size()-1)
	level = STOPS[id]
	mode = Run.CLASSIC if level.has("race") else Run.LIGHT if level.has("light") else Run.STYLE
	has_caps = not level.has("light") and not level.has("style")
	night = level.get("night",false)
	timed = level.has("clock")
	left = level.get("clock",0.)
	if level.has("fruit"):
		var marks: Array = WOODS if level.woods else SNOW
		for i in marks.size():
			var d: int = marks[i]
			if level.fruit==1 and i%3==1: continue
			_ball(d,i,false)
			if not level.woods and d>=1670 and d<2200: _ball(d+10,i,true)

func _ball(s: int,index: int,alt: bool) -> void:
	fruit.append({"s":s,"alt":alt,"phase":index*1.67+id,"rate":.88+.125*(index%4)+.12*int(level.fruit),
		"range":2.14 if level.woods else 2.76 if alt else 5.05})

static func lane(ball: Dictionary,t: float) -> float:
	return ball.range*sin(ball.phase+ball.rate*t)

static func height(ball: Dictionary,t: float) -> float:
	var k := fposmod(ball.phase+t*1.14,1.)
	return RADIUS+1.44*k*(1.-k)

func avoid(r,c: Dictionary,goal: float) -> float:
	if c.orb>=fruit.size() or c.shield>.35 or c.overdrive>0: return goal
	var ball := fruit[c.orb]
	if ball.alt!=c.alt or ball.s>c.s+47: return goal
	var target := lane(ball,r.time+(ball.s-c.s)/maxf(12.,c.v))
	if absf(target-goal)>2.45: return goal
	return target+(-2.85 if target>0 else 2.85)

func roll(r,c: Dictionary,old: float,old_u: float,old_h: float,dt: float) -> void:
	while c.orb<fruit.size():
		var ball := fruit[c.orb]
		if ball.s>c.s: break
		c.orb += 1
		if ball.alt!=c.alt or old>=ball.s: continue
		var f: float = (ball.s-old)/(c.s-old)
		var t: float = r.time-dt*(1.-f)
		var side := lerpf(old_u,c.u,f)-lane(ball,t)
		var up := lerpf(old_h,c.height,f)
		if absf(side)>RADIUS+.68*c.spec.width or up>height(ball,t)+RADIUS*.7:
			c.safe += 1
			r.event.emit("dodge",c,ball)
			continue
		if c.shield>0. or c.overdrive>0. or (r.relay and r.relay.has(r.Relay.CITRUS)):
			c.safe += 1
			c.smash += 1
			Caps.charge(c,3)
			c.boost = maxf(c.boost,.84)
			r.event.emit("smash",c,ball)
		else:
			c.v *= .77
			c.vu = clampf(c.vu+(4.15 if side>0 else -4.15),-10.,10.)
			c.shock = .61
			c.wobble = .31
			c.stun = maxf(.22,c.stun)
			r.event.emit("orange",c,ball)

func step(r,_dt: float) -> void:
	if not timed: return
	var t: float = r.me.finish if r.me.finish else r.time
	left = maxf(0.,level.clock+credit+extra*r.me.caps-t)
	if left<.00000001 and not r.me.out and not r.me.finish:
		expired = true
		r.done = true

func goal(i: int) -> Array:
	return ["line",1] if i==0 else level.goals[i-1]

func value(r,key: String) -> float:
	var c: Dictionary = r.me
	match key:
		"line": return float(c.finish>0 and not expired and not c.out)
		"place": return r.rank
		"left": return left
		"time": return c.finish if c.finish>0 else r.time
		"streak": return r.run.lights.longest
		"spins": return spins
		"tunnel": return float(c.usedTunnel and c.s>=r.EXIT)
		"score","light": return r.run.score+r.run.pending
		"trios": return c.triples
	return float(c[key])

func reached(r,i: int) -> bool:
	var g := goal(i)
	if g[0] in ["time","place"]: return value(r,"line")>0 and value(r,g[0])<=g[1]
	return value(r,g[0])>=g[1]

func evaluate(r) -> void:
	flags = 0
	if not r.done or not r.run.valid or not reached(r,0) or r.run.splits.size()!=Run.GATES.size(): return
	for i in 3:
		if reached(r,i): flags |= 1<<i

static func label(index: int,i: int) -> String:
	var stop: Dictionary = STOPS[index]
	if i==0: return "限时冲线" if stop.has("clock") else "完成比赛"
	var g: Array = stop.goals[i-1]
	var n: int = g[1]
	match g[0]:
		"caps": return "收集 %d 枚瓶盖"%n
		"good": return "稳稳落地 %d 次"%n
		"stars": return "摘到 %d 枚星盖"%n
		"pops": return "开罐冲刺 %d 次"%n
		"trios": return "收齐 %d 组瓶盖"%n
		"safe": return "安全通过 %d 个橙子"%n
		"smash": return "撞碎 %d 个橙子"%n
		"time": return "%d 秒内冲线"%n
		"place": return "夺得冠军" if n==1 else "进入前 %d 名"%n
		"left": return "冲线剩余 %d 秒"%n
		"streak": return "连续穿门 %d 次"%n
		"drifts": return "漂移加速 %d 次"%n
		"spins": return "空中转满一圈落地"
		"tunnel": return "穿过右侧隧道"
		"score","light": return "拿下 %d 分"%n
	return ""

func progress(r,i: int) -> String:
	var g := goal(i)
	var n := value(r,g[0])
	match g[0]:
		"place": return "第 %d"%int(n)
		"time": return "%.1f s"%n
		"left": return "%.1f s"%left
		"tunnel": return "%d / 1"%int(n)
	return "%d / %d"%[int(n),g[1]]
