extends RefCounted
## Distance fields keep thin strokes sharp at native output resolution.
## Vector paths live in ui/authoring/markings_source.gd. The 14 px range
## softens the 16 px field slightly to cover small diagonal edges.
const CREST = preload("res://ui/crest.svg")
const SHEET = preload("res://ui/badges.png")
const INDEX := {"pass":0,"trail":1,"stopwatch":2,"flag":3,"swap":4,"audio":5,"muted":6,"camera":7,"shield":8,"bolt":9,
	"flight":10,"cloud":11,"wave":12,"can":13,"bubble":14,"rope":15,"smoke":16,"exit":17,"pause":18,"play":19}
const TILE := 160.
const SCALE := TILE / 128.
var canvas: Control

func _init(target: Control):
	canvas = target

func logo(x: float,y: float,width: float) -> void:
	canvas.draw_texture_rect(CREST,Rect2(x,y-width*.35,width,width*.70),false)

func icon(kind: String,x: float,y: float,size: float,color: Color) -> void:
	var index: int = INDEX[kind]
	var source := Rect2(index%4*TILE,(index>>2)*TILE,TILE,TILE)
	var side := size*SCALE
	canvas.draw_msdf_texture_rect_region(SHEET,Rect2(x-side*.5,y-side*.5,side,side),source,color,0.,14.,1.)
