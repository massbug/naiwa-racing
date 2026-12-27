extends RefCounted
## Distance fields keep thin strokes sharp at native output resolution.
## Paths live in ui/authoring/snowline.svg and markings_source.gd. A 14 px range
## softens the 16 px field slightly to cover small diagonal edges.
# The Godot project name also identifies the existing save directory.
const DISPLAY_NAME := "奶家国度"
const CREST = preload("res://ui/crest.svg")
const SHEET = preload("res://ui/badges.png")
const INDEX := {
	"brake":0,"gas":1,"bolt":2,"mirror":3,
	"camera":4,"pause":5,"play":6,"restart":7,
	"checkpoint":8,"can":9,"rope":10,"sling":11,
	"cloud":12,"wave":13,"bubbles":14,"dash":15,
	"magnet":16,"shield":17,"flag":18,"finish":19,
	"cap":20,"mountain":21,"rank":22,"crown":23,
	"star":24,"shirt":25,"group":26,"gear":27,
	"help":28,"home":29,"exit":30,"back":31,
	"arr":32,"go":33,"ok":34,"x":35,
	"trail":36,"audio":37,"muted":38,"flight":39
}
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
