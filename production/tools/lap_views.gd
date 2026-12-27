extends SceneTree
## Bake the four timing-straight sight lines in each lighting condition.
## Run with --resolution 960x360 --script production/tools/lap_views.gd -- --windowed.
func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	seed(349)
	var app = load("res://rally.tscn").instantiate()
	app.auto_pause = false
	app.testing = true
	root.add_child(app)
	app.set_process(false)
	app.set_process_input(false)
	app.command("quality",0)
	var cam = app.camera
	for wood in [false,true]:
		app.command("course",int(wood))
		app._start()
		app.gui.hide()
		app.lap_link.hide()
		app.tokens.hide()
		app.motes.hide()
		app.fx.reset()
		for rig in app.rigs: rig.hide()
		var road = app.game.track
		for dusk in [false,true]:
			app.stage.evening(dusk)
			for rear in [false,true]:
				var s: float = road.L if rear else 0.
				app.stage.drive(s,false,false,10.)
				cam.transform = Transform3D(Basis.from_euler(road.rotation(s)),road.pose(s))
				cam.translate_object_local(Vector3.UP*2.25)
				if rear: cam.rotate_object_local(Vector3.UP,PI)
				cam.fov = rad_to_deg(2.*atan(5.25/16.))
				cam.focus(0.,0.)
				for i in 12: await process_frame
				await RenderingServer.frame_post_draw
				var n := int(wood)*4+int(dusk)*2+int(rear)
				var frame := root.get_texture().get_image()
				if frame.get_size()!=Vector2i(960,360) or frame.save_jpg("res://runtime/effects/link%d.jpg"%n,.94)!=OK:
					push_error("Timing view capture failed, expected 960 x 360")
					quit(1)
					return
				print("Timing view ",n)
		app.command("home")
	quit()
