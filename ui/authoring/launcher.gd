extends SceneTree
## Export one mountain insignia at native and adaptive launch sizes.
## The adaptive foreground fits in the safe circle, including the top ridge.
const UI := "res://ui"
const COLORS := """<defs>
 <linearGradient id="asphalt" x1="0" y1="0" x2=".92" y2="1">
  <stop stop-color="#343a39"/><stop offset=".56" stop-color="#161d20"/><stop offset="1" stop-color="#090d10"/>
 </linearGradient>
 <linearGradient id="sun" x1=".28" y1="0" x2=".73" y2="1">
  <stop stop-color="#ffcb82"/><stop offset="1" stop-color="#ff6f30"/>
 </linearGradient>
</defs>"""
var dest := UI
var failed := false

func _mark(size: float,mono:=false) -> String:
	var crest := FileAccess.get_file_as_string("res://ui/crest.svg")
	var body := crest.substr(crest.find(">")+1).get_slice("</svg>",0)
	body = body.replace("#ff8041","#ffffff" if mono else "url(#sun)")
	return '<g transform="translate(256 249) scale(%.4f) translate(-170 -119)">%s</g>'%[size,body]

func _background(adaptive:=false) -> String:
	if adaptive: return '<rect width="512" height="512" fill="url(#asphalt)"/>'
	return '<rect x="28" y="28" width="456" height="456" rx="105" fill="url(#asphalt)" stroke="#41484a" stroke-width="4"/>'

func _bake(name: String,art: String,side: int,keep:=false) -> void:
	var svg := '<svg viewBox="0 0 512 512" width="512" height="512" xmlns="http://www.w3.org/2000/svg">\n'+COLORS+"\n"+art+"\n</svg>\n"
	if keep:
		var out := FileAccess.open(dest.path_join(name+".svg"),FileAccess.WRITE)
		if not out:
			failed = true
			return
		out.store_string(svg)
		out.close()
	var image := Image.new()
	if image.load_svg_from_string(svg,side/512.)!=OK or image.get_width()!=side or image.save_png(dest.path_join(name+".png"))!=OK:
		failed = true
		push_error("Failed to draw "+name)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args: dest = args[0]
	DirAccess.make_dir_recursive_absolute(dest.path_join("launcher"))
	_bake("mark",_background()+_mark(1.),1024,true)
	_bake("boot",_mark(.77),320)
	_bake("launcher/plate",_background(true),432)
	_bake("launcher/rider",_mark(.718),432)
	_bake("launcher/mono",_mark(.718,true),432)
	print("Launcher images written to ",dest," success=",not failed)
	quit(int(failed))
