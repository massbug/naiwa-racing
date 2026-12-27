extends SceneTree
const Lan = preload("res://runtime/lan.gd")
const Race = preload("res://race/race.gd")
var peers := []

func pump(n:int):
	for j in n:
		for p in peers: p.poll()
		OS.delay_msec(2)

func setup(p):
	var r = Race.new()
	r.setup(p.chosen,p.woods,false,p.race_seed)
	p.attach(r)

func _init():
	for size in [2,3,4,5]:
		var h = Lan.new()
		peers = [h]
		h.woods = size%2==0
		h.started.connect(setup.bind(h))
		assert(h.create()==OK)
		for i in range(1,size):
			var c = Lan.new()
			peers.append(c)
			c.started.connect(setup.bind(c))
			c.browse()
			c.next_ping = Time.get_ticks_msec()+3000
			c.discovery.set_dest_address("127.0.0.1",Lan.PORT+1)
			c.discovery.put_packet(Lan.VERSION.to_utf8_buffer())
			pump(8)
			assert(c.address=="127.0.0.1")
			assert(c.join(c.address)==OK)
		pump(80)
		print("Seats ",h.seats)
		assert(h.seats.size()==size and not h.can_start())
		for c in peers.slice(1):
			assert(c.chosen!=h.chosen)
			c.toggle_ready()
		pump(30)
		assert(h.can_start())
		if size==2:
			peers[1].select_car(3)
			pump(25)
			assert(not h.can_start() and peers[1].chosen==3)
			peers[1].toggle_ready()
			pump(25)
			assert(h.can_start())
		h.start()
		pump(30)
		assert(h.race.cars.filter(func(c):return c.bot).size()==5-size)
		h.countdown=0
		# Unreliable updates can skip frames. Compare against the host
		# at the received frame, not a newer simulation tick.
		var positions := {}
		for tick in 90:
			for c in peers.slice(1):
				c.drive({"steer":0.1,"pitch":0.,"throttle":true,"skill":tick==35})
			pump(2)
			for j in 3:
				h.race.step(1./90.,{"throttle":true})
			h.publish(1./30.)
			positions[h.frame] = h.race.cars.map(func(car): return car.s)
			pump(2)
			for c in peers.slice(1):
				c.apply_frame()
				assert(c.race.me.idx==c.chosen and c.race.forest==h.woods)
				if c.last_frame>0:
					assert(absf(c.race.me.s-positions[c.last_frame][c.chosen])<.01)
		for c in peers.slice(1):
			pump(8)
			c.apply_frame()
			print("driver ",c.chosen," s=",c.race.me.s," frame=",c.last_frame)
			assert(c.race.me.s>10 and h.frame-c.last_frame<=3)
			assert(absf(c.race.me.s-positions[c.last_frame][c.chosen])<.01)
		if size==5:
			var drop = peers.pop_back()
			drop.close()
			pump(60)
			assert(h.race.cars[drop.chosen].bot)
		h.race.me.s = Race.L-.1
		h.race.open = true
		h.race.run.furthest = h.race.me.s
		h.race.me.v = 36.
		h.race.step(1./90.,{"throttle":true})
		h.publish(.05)
		pump(20)
		for c in peers.slice(1):
			c.apply_frame()
			var leader = c.race.cars[h.chosen]
			assert(not c.ended and c.race.laps==2 and leader.lap==2 and leader.finish==0.)
			assert(leader.first_time>0. and leader.s<1. and c.race.leaders.front().idx==h.chosen)
			assert(c.race.me.lap==1 and c.race.rank>1)
			assert(c.race.open and not h.race.open)
		h.race.me.finish = 2.
		h.race.time = 33.
		h.publish(0.)
		pump(20)
		for p in peers:
			assert(p.ended and p.race.cars[0].finish==2.)
			assert(absf(p.race.me.s-h.race.cars[p.chosen].s)<.01)
		for p in peers:
			p.close()
		print("PASS ",size)
	quit()
