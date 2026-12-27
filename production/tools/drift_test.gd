extends SceneTree
## Real road geometry, no renderer. Exercise both directions and a lost
## release snapshot on an actual pair of ENet peers.
const Race = preload("res://race/race.gd")
const Lan = preload("res://runtime/lan.gd")
const Touch = preload("res://ui/touch.gd")
const DT := 1./90.
var failures := 0
var checks := 0
var server = Lan.new()
var guest = Lan.new()
var releases := 0
var stages := []

func check(ok: bool, label: String):
	checks+=1
	if not ok:
		failures+=1
		push_error(label)

func place(r,c,start:=65.):
	c.s=start
	c.u=-3.
	c.v=37.
	Race.Terrain.sample(r.track,c)

func road():
	var r=Race.new()
	for driver in 5:
		var previous:=0.
		for tier in range(1,4):
			r.setup(driver,false,true)
			var c=r.me
			place(r,c)
			for i in [0,34,54,76][tier]:
				r.step(DT,{"steer":.6,"brake":true})
			check(c.tier==tier,"Tier %d, car %d"%[tier,driver])
			r.step(DT,{})
			check(c.drifts==1 and c.release_tier==tier and c.boost>previous and c.tier==0,"Release %d, car %d"%[tier,driver])
			previous=c.boost
	r.setup(2,false,true)
	place(r,r.me,86.)
	for i in 76:
		r.step(DT,{"brake":true,"steer":.51 if i<32 else -.68})
	check(r.me.link==1 and r.me.drift_dir<0 and r.me.tier>0 and r.me.drifts==0,"S bend holds charge")
	r.step(DT,{})
	check(r.me.drifts==1,"Linked corners pay out once")
	r.setup(2,false,true)
	place(r,r.me)
	for i in 54:r.step(DT,{"steer":.6,"brake":true})
	r.me.stun=1.
	r.step(DT,{})
	check(r.me.tier==0 and r.me.drifts==0,"Stun cancels the reward")
	var touch=Touch.new()
	touch.race=r
	touch.brake=true
	touch.steer=.2
	check(touch.driving_steer()>.24,"Thumb assist crosses entry threshold")
	r.me.air=true
	check(touch.driving_steer()==touch.steer,"Air trick axes unchanged")
	touch.free()

func attach(net):
	var r=Race.new()
	r.setup(net.chosen,false,false,net.race_seed)
	net.attach(r)

func pump():
	for i in 12:
		server.poll()
		guest.poll()
		OS.delay_msec(2)

func cue(kind,c,data):
	if c.idx!=guest.chosen:return
	if kind=="drift_stage":stages.append(data)
	if kind=="drift":releases+=1

func network():
	server.started.connect(attach.bind(server))
	guest.started.connect(attach.bind(guest))
	guest.chosen=2
	if server.create()!=OK or guest.join("127.0.0.1")!=OK:
		check(false,"Cannot bind test peers")
		return
	pump()
	if guest.seats.size()!=2:
		check(false,"Room handshake")
		return
	guest.toggle_ready()
	pump()
	server.start()
	pump()
	if not guest.running:
		check(false,"No race")
		return
	guest.race.event.connect(cue)
	server.countdown=0.
	var car=server.race.cars[guest.chosen]
	place(server.race,car)
	for end in [34,54,76]:
		guest.drive({"brake":true,"steer":.6})
		pump()
		while server.race.time<(end-.5)*DT:server.race.step(DT,{})
		server.publish(.1)
		pump()
		guest.apply_frame()
		check(guest.race.me.tier==car.tier and absf(guest.race.me.arc-car.arc)<.0001,"Remote charge")
	check(stages==[1,2,3],"Stage cues in order")
	guest.drive({})
	pump()
	server.race.step(DT,{})
	server.publish(.1)
	pump()
	guest.pending=[] # Simulate dropping the first release frame.
	for i in 2:
		for j in 4:server.race.step(DT,{})
		server.publish(.1)
		pump()
		guest.apply_frame()
	check(releases==1 and guest.race.me.release_tier==3,"Recover release cue exactly once")
	check(absf(guest.race.me.boost-car.boost)<.0001 and guest.race.me.foam==car.foam,"Remote boost and charge")
	car.surface="powder"
	server.publish(.1)
	pump()
	guest.apply_frame()
	check(guest.race.me.surface=="powder","Remote surface")

func _init():
	road()
	network()
	guest.close()
	server.close()
	print("Drift checks=",checks," failures=",failures)
	quit(int(failures>0))
