extends SceneTree
## GPU regression for the first render of two-sided spruce branches.
## Run with --embedded --rendering-method mobile --fixed-fps 60,
## NAIWA_TOUCH=1 and a fresh, isolated NAIWA_TEST_HOME (as in descent_suite).
## Optional TUTORIAL_SHOTS captures the same poses without stalling compilation.
const Save = preload("res://runtime/save.gd")
const SHOTS := [21, 46, 69, 171]
var folder := OS.get_environment("TUTORIAL_SHOTS")
var shots := {}

func _initialize() -> void:
	var home := OS.get_environment("NAIWA_TEST_HOME")
	if DisplayServer.get_name()!="embedded" or RenderingServer.get_current_rendering_method()!="mobile" or OS.get_environment("NAIWA_TOUCH")!="1":
		printerr("Use the embedded mobile renderer and touch controls.")
		quit(2)
		return
	if home.is_empty() or not OS.get_user_data_dir().begins_with(home+"/") or FileAccess.file_exists(Save.FILE):
		printerr("Requires an empty test profile.")
		quit(2)
		return
	var cfg := ConfigFile.new()
	cfg.set_value("game","tutorial_done",false)
	cfg.set_value("game","quality",2)
	cfg.set_value("game","quality_format",2)
	if cfg.save(Save.FILE)!=OK:
		quit(2)
		return
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_attach_to_screen(viewport,Rect2(),-1)
	RenderingServer.viewport_set_update_mode(viewport,RenderingServer.VIEWPORT_UPDATE_ALWAYS)
	call_deferred("run")

# On the snowy starting straight, the sky and shaded snow are light blue.
# The broken branches are saturated cobalt, hundreds of samples per frame.
func blue_samples(image: Image) -> int:
	image.convert(Image.FORMAT_RGB8)
	var pixels := image.get_data()
	var w := image.get_width()
	var count := 0
	for y in range(0,image.get_height()>>1,5):
		for x in range(0,w,5):
			var k := (y*w+x)*3
			if pixels[k+2]>pixels[k+1]+64 and pixels[k+2]>pixels[k]+95:
				count+=1
	return count

func run() -> void:
	seed(683001)
	if change_scene_to_file("res://launch.tscn")!=OK:
		quit(2)
		return
	var frame := 0
	var failures := 0
	while frame<196:
		await RenderingServer.frame_post_draw
		if not current_scene or root.disable_3d: continue
		var board := current_scene.get_node_or_null("Board")
		var app = board.game if board else current_scene
		if not app or app.staging: continue
		frame+=1
		var image := root.get_texture().get_image()
		if not image or image.is_empty() or not app.touch.enabled:
			quit(2)
			return
		var count := blue_samples(image)
		if count>0:
			print("Blue canopy at frame ",frame," samples=",count)
			failures+=1
		if not folder.is_empty() and frame in SHOTS: shots[frame]=image
		# Request new pipelines while the branches are in view. Check every
		# frame, including the fallback between the request and specialization.
		match frame:
			45:
				if not app.tutorial:
					quit(2)
					return
				app.command("quality",1)
			68: app.command("quality",2)
			89: app.command("skip_tutorial")
			108: app.command("start")
			140: app.command("quality",0)
			170:
				if app.state!="race" or app.tutorial:
					quit(2)
					return
				app.command("quality",2)
	for n in shots:
		if shots[n].save_png(folder.path_join("f%03d.png"%n))!=OK:
			quit(2)
			return
	print("Canopy frames=",frame," failures=",failures)
	quit(int(failures>0))
