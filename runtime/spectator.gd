extends RefCounted
## Read-only camera feed. The simulator always retains the eliminated driver
## as player, including on the LAN host. Input and records never use this copy.
const Race = preload("res://race/race.gd")
var frame := Race.new()
var target := -1
var previous_camera := 0

static func active(car: Dictionary) -> bool:
	return not car.out and not car.off and car.finish<=0.

static func available(r) -> bool:
	if not r or r.solo: return false
	for car in r.leaders:
		if car.idx!=r.player and active(car): return true
	return false

func choose(r,direction: int) -> int:
	if not available(r): return -1
	var order: Array = r.leaders
	var start := -1
	for i in order.size():
		if order[i].idx==target:
			start = i
			break
	if direction==0 and start>=0 and active(order[start]): return target
	var stride := -1 if direction<0 else 1
	for i in range(1,order.size()+1):
		var car: Dictionary = order[posmod(start+i*stride,order.size())]
		if car.idx!=r.player and active(car): return car.idx
	return -1

func capture(r) -> Race:
	frame.forest = r.forest
	frame.track = r.track
	frame.time = r.time
	frame.laps = r.laps
	frame.opened_laps = r.opened_laps
	frame.caps = r.caps
	frame.player = target
	frame.items = r.items
	frame.cars.clear()
	frame.leaders.clear()
	# Camera suspension, wheel contact and cockpit poses write presentation
	# fields. Leave both the authoritative cars and their drive data untouched.
	for source in r.cars:
		var car: Dictionary = source.duplicate()
		car.drive = source.drive.duplicate()
		car.bot = car.idx!=target
		frame.cars.append(car)
	frame.me = frame.cars[target]
	for leader in r.leaders:
		frame.leaders.append(frame.cars[leader.idx])
		if leader.idx==target: frame.rank = frame.leaders.size()
	return frame
