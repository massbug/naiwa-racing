extends RefCounted
## One pair of downhill races. The opening classification doubles as
## the starting order for the final, read from the back of the field.
const POINTS := [10,7,5,3,1]
var opener := PackedInt32Array()
var order := PackedInt32Array()
var totals := PackedInt32Array([0,0,0,0,0])
var gains := PackedInt32Array([0,0,0,0,0])
var place := 0
var final := false
var settled := false
var first_forest := false

static func valid(data: Variant) -> bool:
	if not data is PackedInt32Array or data.size()!=6 or data[5]<0 or data[5]>5: return false
	for i in 5:
		if data.find(i)<0 or data.find(i)>=5: return false
	return true

func previous(id: int) -> int:
	if not final: return 0
	var rank := opener.find(id)
	return POINTS[rank] if rank<opener[5] else 0

func grid(r,first: bool,data: PackedInt32Array) -> void:
	first_forest = first
	final = valid(data)
	if not final: return
	opener = data.duplicate()
	for i in 5:
		var c: Dictionary = r.cars[opener[i]]
		c.s = i*3.0
		c.prev_rank = 5-i
		r.Terrain.sample(r.track,c)
	for i in 5: r.leaders[i] = r.cars[opener[4-i]]
	r.rank = 5-opener.find(r.player)
	r.run.furthest = r.me.s
	update(r)

func update(r,finish:=false) -> void:
	# Insertion is stable. Equal totals are settled by final-leg order,
	# even for retirees who both scored zero this leg.
	if settled: return
	order.clear()
	for i in 5:
		var c: Dictionary = r.leaders[i]
		var id: int = c.idx
		gains[id] = 0 if c.out or (finish and not c.finish) else POINTS[i]
		totals[id] = previous(id)+gains[id]
		var at := order.size()
		while at>0 and totals[order[at-1]]<totals[id]: at-=1
		order.insert(at,id)
	place = order.find(r.player)+1
	if finish:
		settled = true
		if not final:
			opener = order.duplicate()
			opener.append(5-gains.count(0))
