extends SceneTree
const TILE := 160
const CONTENT := 128
const COLUMNS := 4
const EXTRAS := ["trail","audio","muted","flight"]
const COUNT := 36
var marks
func _initialize() -> void:
	_run.call_deferred()

func _draw() -> void:
	for i in EXTRAS.size():
		var x := TILE*(.5+i%COLUMNS)
		var y := TILE*(.5+floori(float(i)/COLUMNS))
		marks.icon(EXTRAS[i],x,y,CONTENT,Color.WHITE)

func _run() -> void:
	if DisplayServer.get_name()=="headless":
		push_error("Icon baking requires a GPU.")
		quit(1)
		return
	var vp := SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.size = Vector2i(COLUMNS*TILE,ceili(float(EXTRAS.size())/COLUMNS)*TILE)
	vp.msaa_2d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var canvas := Control.new()
	vp.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	marks = load("res://ui/authoring/markings_source.gd").new(canvas)
	canvas.draw.connect(_draw)
	canvas.queue_redraw()
	for i in 3: await process_frame
	await RenderingServer.frame_post_draw
	var image := vp.get_texture().get_image()
	image.convert(Image.FORMAT_RGBA8)
	if image.get_used_rect().size.x < vp.size.x-64:
		push_error("The icon render did not fill the atlas.")
		quit(1)
		return
	# The vector sheet uses four columns of 64-unit symbols with 8 units of padding.
	var vectors := Image.new()
	var svg := FileAccess.get_file_as_string("res://ui/authoring/snowline.svg")
	if vectors.load_svg_from_string(svg,CONTENT / 64.0)!=OK or vectors.get_size()!=Vector2i(COLUMNS*TILE,COUNT/COLUMNS*TILE):
		push_error("Invalid Snowline sheet")
		quit(1)
		return
	vectors.convert(Image.FORMAT_RGBA8)
	var atlas := Image.create(vectors.get_width(),vectors.get_height()+image.get_height(),false,Image.FORMAT_RGBA8)
	atlas.blit_rect(vectors,Rect2i(Vector2i.ZERO,vectors.get_size()),Vector2i.ZERO)
	atlas.blit_rect(image,Rect2i(Vector2i.ZERO,image.get_size()),Vector2i(0,vectors.get_height()))
	var distance := _field(atlas)
	var status := distance.save_png("res://ui/badges.png")
	print("Baked ",COUNT+EXTRAS.size()," vector marks at ",atlas.get_size())
	vp.queue_free()
	await process_frame
	quit(status)

# Two chamfer sweeps extend the antialiased contour on both sides. Signed
# distance is positive inside each symbol and stored in all three channels.
func _field(image: Image) -> Image:
	var w := image.get_width()
	var h := image.get_height()
	var n := w*h
	var src := image.get_data()
	var delta := PackedFloat32Array()
	delta.resize(n)
	delta.fill(9.)
	for i in range(w+1,n-w-1):
		if i%w==0 or i%w==w-1: continue
		var j := i*4+3
		var a := src[j]
		var inside := a>=128
		for index in [j-4,j+4,j-w*4,j+w*4]:
			var neighbor := src[index]
			if (neighbor>=128)==inside: continue
			delta[i] = minf(delta[i],absf(a-127.5)/absf(a-neighbor))
	for signum in [1,-1]:
		var row: int = signum*w
		for k in range(w+1,n-w-1):
			var i := k if signum>0 else n-1-k
			if i%w==0 or i%w==w-1: continue
			var axial := minf(delta[i-signum],delta[i-row])+1.
			var diagonal := minf(delta[i-row-1],delta[i-row+1])+1.41421356
			delta[i]=minf(delta[i],minf(axial,diagonal))
	var dest := PackedByteArray()
	dest.resize(n*3)
	for i in n:
		var d := delta[i] if src[i*4+3]>=128 else -delta[i]
		var value := clampi(roundi(255.*(.5+d/16.)),0,255)
		for channel in 3: dest[i*3+channel]=value
	return Image.create_from_data(w,h,false,Image.FORMAT_RGB8,dest)
