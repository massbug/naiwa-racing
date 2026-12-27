extends SceneTree
## Run two headless Godot processes, one with -- host and one with -- guest.
func _init():
	call_deferred("run")

func run():
	var app = load("res://rally.tscn").instantiate()
	app.testing = true
	app.auto_pause = false
	root.add_child(app)
	app.set_process(false)
	app.fixed_inputs = {"throttle":true,"skill":true}
	app.command("lan")
	var net = app.lan
	var hosting = "host" in OS.get_cmdline_user_args()
	var watch = "watch" in OS.get_cmdline_user_args()
	var err = net.create() if hosting else net.join("127.0.0.1")
	if err!=OK:
		quit(1)
		return
	var size = int(OS.get_environment("LAN_PLAYERS")) if OS.has_environment("LAN_PLAYERS") else 2
	var sent = false
	var observed := false
	var until := Time.get_ticks_msec()+95000
	while Time.get_ticks_msec()<until and app.lan==net and not net.ended:
		app._process(.075)
		if watch and net.running and app.game.time>3.:
			if hosting and not app.game.me.out:
				for idx in net.seats.values():
					app.game.duel.retire(app.game,app.game.cars[idx],"stone")
			if app._offer_watch() and not observed:
				var player: int = app.game.player
				app.command("watch")
				var first: int = app.watch_id
				app.command("follow",1)
				app.command("camera",2)
				app._process(.075)
				observed = first>=0 and app.watch_id>=0 and first!=app.watch_id and app.camera.mode==2 and app.game.player==player and app.game.me.out
				if not observed:
					push_error("LAN spectator control failed")
					quit(1)
					return
				app.command("settle")
				if app.watch_id>=0 or net.ended or not app._offer_watch():
					push_error("Return to waiting failed")
					quit(1)
					return
				app.command("watch")
				print("Watching car ",app.watch_id," as ",player)
		if not net.running and not net.ended:
			if net.can_start() and net.seats.size()==size: net.start()
			elif not hosting and not sent and net.seats.size()>=2:
				net.toggle_ready()
				sent = true
		OS.delay_msec(5)
		await process_frame
	if net.ended: print("details ",app.game.me.idx," s=",app.game.me.s," out=",app.game.me.out," cause=",app.game.me.cause," bot=",app.game.me.bot," throttle=",app.game.me.drive.throttle)
	if net.ended and (app.game.me.s>10 or app.game.me.out) and (not watch or (observed and app.watch_id<0)):
		print("PASS local=",net.chosen," rank=",app.game.rank," scores=",app.game.leaders.map(func(c):return [c.idx,c.finish,c.s]))
		app._lan_leave()
		quit(0)
	else:
		push_error("LAN scene failed")
		quit(1)
