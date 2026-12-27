extends RefCounted
## One decision per row, even where the mountain road and gallery split.
## Entries are metres, blue lane, optional gold lane, jump, gallery lane.
const PASS := [
	[74,0.], [136,3.3], [216,2.1,-3.2,true], [314,-2.,-10.9],
	[435,-3.7], [533,2.8], [616,-1.8,3.3,true], [739,3.7],
	[853,-3.2], [985,-2.5,3.9], [1094,-2.2,2.9,true], [1224,-3.7],
	[1335,1.9], [1430,2.2,-3.4,true], [1550,-2.4,4.6],
	[1710,-2.6,null,false,1.4], [1835,3.2,null,false,-1.7],
	[1930,-2.1,3.3,true,1.6], [2098,-3.3,null,false,-1.4],
	[2261,2.1,-2.9,true], [2354,.2]
]
const TRAIL := [
	[66,0.], [178,null,-1.1,true], [294,1.42], [413,null,1.2,true],
	[510,-1.45], [580,1.3], [649,null,-1.2,true], [783,1.4],
	[907,null,1.1,true], [1036,-1.35], [1185,null,-1.05,true],
	[1314,1.44], [1435,null,1.18,true], [1559,-1.25],
	[1674,null,-1.2,true], [1790,1.42], [1861,-1.32],
	[1939,null,1.22,true], [2082,-1.45], [2245,null,-1.2,true], [2352,.5]
]
const COST := 40
const TIERS := [2000,3100,4400]
const TITLES := ["追光完成","追光铜牌","追光银牌","追光金牌"]
const AIR_HEIGHT := 1.0

class Gate:
	var s: float
	var u: float
	var half: float
	var gold: bool
	var aerial: bool
	var alt: bool

	func _init(mark: float,lane: float,width: float,rare:=false,high:=false,cave:=false):
		s = mark
		u = lane
		half = width
		gold = rare
		aerial = high
		alt = cave

var rows: Array[Array] = []
var index := 0
var hits := 0
var gold := 0
var streak := 0
var longest := 0
var widened := false
var pressed := false
var extra: float
var feedback := ""
var remaining := 0.
var last_gold := false
var missed := false

func _init(woods: bool):
	extra = .92 if woods else 1.55
	for row in (TRAIL if woods else PASS):
		var gates: Array[Gate] = []
		if row[1]!=null:
			gates.append(Gate.new(row[0],row[1],1.52 if woods else 2.15))
		if row.size()>2 and row[2]!=null:
			gates.append(Gate.new(row[0],row[2],1.29 if woods else 1.55,true,row.size()>3 and row[3]))
		if row.size()>4:
			gates.append(Gate.new(row[0],row[4],1.37,true,false,true))
		rows.append(gates)

func width(gate: Gate) -> float:
	return gate.half+(extra if widened else 0.)

func widen(c: Dictionary) -> bool:
	if widened or index>=rows.size() or c.energy<COST or c.crash>0: return false
	c.energy -= COST
	widened = true
	return true

static func tier(points: int,laps:=1) -> int:
	for i in TIERS.size():
		if points<TIERS[i]*laps: return i
	return TIERS.size()

func tick(r,old: float,u: float,height: float,dt: float) -> void:
	remaining = maxf(0.,remaining-dt)
	if index>=rows.size(): return
	var gates := rows[index]
	var mark: float = gates[0].s
	var c: Dictionary = r.me
	if c.s<mark: return
	# Sample the actual crossing, not the pose at the next rendered frame.
	var fraction := clampf((mark-old)/maxf(.00001,c.s-old),0.,1.)
	var lane := lerpf(u,c.u,fraction)
	var high := lerpf(height,c.height,fraction)
	var found: Gate
	for gate: Gate in gates:
		if gate.alt!=c.alt or c.crash>0. or absf(lane-gate.u)>width(gate): continue
		if gate.aerial and (not c.air or high<AIR_HEIGHT): continue
		if not found or gate.gold: found = gate
	index += 1
	widened = false
	remaining = .88
	missed = not found
	if missed:
		feedback = "漏门   连击中断" if streak>0 else "漏门"
		streak = 0
		return
	last_gold = found.gold
	hits += 1
	gold += int(found.gold)
	streak += 1
	longest = maxi(longest,streak)
	var speed: bool = c.v>=40.
	var gain := (200 if found.gold else 100)+mini(streak-1,5)*20+(50 if speed else 0)
	r.run.score += gain
	c.energy = minf(100,c.energy+8)
	feedback = ("飞跃金门" if found.aerial else "金门" if found.gold else "蓝门")
	feedback += ("  高速" if speed else "")+"   +%d"%gain
	r.event.emit("light",c,found)
