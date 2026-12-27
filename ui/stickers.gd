extends RefCounted
## Screen-space printing kit shared by the paddock, the race and the podium.
## All measurements are in the expanded 1600 x 900 reference canvas.
const PINS = preload("res://ui/rally_pins.svg")
const BODY = preload("res://ui/Rally500.ttf")
const BOLD = preload("res://ui/Rally800.ttf")
const DIGIT = preload("res://ui/ApexDisplay.ttf")
const Race = preload("res://race/race.gd")
const Run = Race.Run
const Tour = Race.Tour
const Relay = Race.Relay
const Album = preload("res://runtime/album.gd")
const Touch = preload("res://ui/touch.gd")
# Snowline palette. Use orange for primary actions, mint for charge and active settings.
const NAVY := Color("101c26")
const DEEP := Color("08141e")
const OCEAN := Color("213441")
const STORM := Color("455c69")
const PAPER := Color("fcf9ef")
const MILK := Color("ffffff")
const MINT := Color("72f8e4")
const YELLOW := Color("ffbf59")
const TANGERINE := Color("ff934f")
const ORANGE := Color("ff702f")
const RED := Color("ff6756")
const SKY := Color("8acbe2")
const GREY := Color("c1cacd")
const LIGHT := Color(.97,.982,.984,.84)
const DIM := Color(.94,.96,.97,.67)
const RULE := Color(.96,.97,.98,.23)
const SMOKE := Color(.033,.047,.054,.76)
const SHADE := Color(.012,.018,.022,.5)
const RAIL = preload("res://ui/snowline_rail.svg")
const Marks = preload("res://ui/markings.gd")
const CREST = Marks.CREST
var ui
var p: Control
var mobile := false
var gamepad := false
var area: Rect2
var t := 0.

func _init(view) -> void:
	ui = view
	p = view.panel
	mobile = Touch.is_touch_platform()

func begin() -> void:
	gamepad = ui.pad and ui.pad.active
	mobile = Touch.is_touch_platform() and not gamepad
	area = Touch.safe_area(p)
	t = ui.anim

func poly(points: Array,color: Color) -> void:
	p.draw_colored_polygon(PackedVector2Array(points),color)

func line(a: Vector2,b: Vector2,c: Color,width:=2.) -> void:
	p.draw_line(a,b,c,width,true)

func circle(v: Vector2,r: float,c: Color) -> void:
	p.draw_circle(v,maxf(.01,r),c,true,-1.,true)

func arc(v: Vector2,r: float,lo: float,hi: float,color: Color,width:=3.) -> void:
	if hi>lo+.002: p.draw_arc(v,r,lo,hi,clampi(ceili((hi-lo)*r*.38),10,100),color,width,true)

func label(x: float,y: float,s: String,px: int,c:=PAPER,align:=0.,font: Font=BOLD,shadow:=false) -> void:
	ui._text(x,y,s,px,c,font,align,shadow)

func text_width(s: String,px: int,font: Font=BOLD) -> float:
	return font.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x

func fit(x: float,y: float,s: String,span: float,px: int,c:=PAPER,align:=0.,font: Font=BOLD) -> void:
	var size := mini(px,floori(px*span/maxf(1.,text_width(s,px,font))))
	label(x,y,s,size,c,align,font)

func star(v: Vector2,r: float,fill: Color,outline:=NAVY,edge:=2.,angle:=.0) -> void:
	for i in 2:
		if i==0 and edge<=0: continue
		var points := PackedVector2Array()
		for j in 10:
			var a := angle+j*PI*.2
			points.append(v+Vector2(sin(a),-cos(a))*(r+(edge*1.55 if i==0 else 0.))*(.54 if j%2 else 1.))
		var col := outline if i==0 else fill
		p.draw_colored_polygon(points,col)
		if r>=12.:
			points.append(points[0])
			p.draw_polyline(points,col,1.1,true)

# Shared two-cell atlas for chips on the pickup flight path.
func cap(v: Vector2,r: float,rare:=false) -> void:
	var half := Vector2.ONE*(r*128./108.)
	p.draw_texture_rect_region(PINS,Rect2(v-half,half*2.),Rect2(256*int(rare),0,256,256))

# Shared wordmark. Coordinates refer to the left edge and optical centre.
func logo(at: Vector2,zoom:=1.) -> void:
	var width := 59.*zoom
	p.draw_texture_rect(CREST,Rect2(at.x,at.y-width*.35,width,width*.70),false)
	var title := Marks.DISPLAY_NAME
	var px := roundi(44.*zoom)
	var v := at+Vector2(75.*zoom,-2.*zoom)
	var tr := Transform2D(Vector2.RIGHT,Vector2(-.16,1.),v.round())
	p.draw_set_transform_matrix(tr)
	var base := Vector2(0,roundf((BOLD.get_ascent(px)-BOLD.get_descent(px))*.5))
	p.draw_string(BOLD,base+Vector2(1,2),title,0,-1,px,SHADE)
	p.draw_string(BOLD,base,title,0,-1,px,PAPER)
	p.draw_set_transform_matrix(Transform2D.IDENTITY)
	var end := v.x+text_width(title,px)+28.*zoom
	line(Vector2(end+3.*zoom,at.y-14.*zoom),Vector2(end-2.*zoom,at.y+14.*zoom),DIM,1.4*zoom)
	px = roundi(22.*zoom)
	p.draw_string(DIGIT,Vector2(end+22.*zoom,at.y+(DIGIT.get_ascent(px)-DIGIT.get_descent(px))*.5).round(),"NAIWA RACING",0,-1,px,ORANGE)

func title_at(v: Vector2,s: String,px: int,tint:=PAPER,align:=.0) -> void:
	ui._text(v.x,v.y,s,px,tint,BOLD,align,true,true)

func cut(b: Rect2,tint: Color,skew:=.16) -> void:
	var delta := minf(b.size.y*skew,b.size.x*.16)
	ui._slab(b.position.x,b.position.y,b.size.x,b.size.y,tint,delta)

func diamond(at: Vector2,r: float,tint: Color,full:=true) -> void:
	var points := PackedVector2Array([at+Vector2.UP*r,at+Vector2.RIGHT*r,at+Vector2.DOWN*r,at+Vector2.LEFT*r,at+Vector2.UP*r])
	if full: p.draw_colored_polygon(points,tint)
	p.draw_polyline(points,tint,1.7,true)

func checker(at: Vector2,n: int,m: int,step: float,color: Color) -> void:
	for j in m:
		for i in n:
			if (i+j)%2: continue
			var a := at+Vector2(i-j*.23,j)*step
			var dx := Vector2.RIGHT*step
			var dy := Vector2(-.23,1)*step
			poly([a,a+dx,a+dx+dy,a+dy],color)

func key(x: float,y: float,s: String,fg:=NAVY,bg:=PAPER,px:=15) -> float:
	if gamepad: s = ui.pad.LABELS.get(s,"")
	if mobile or s.is_empty(): return 0.
	var width := maxf(px+11,text_width(s,px)+14)
	var rect := Rect2(roundf(x),roundf(y)-roundf(px*.5)-5,width,px+11)
	p.draw_rect(rect,Color(fg,.22))
	p.draw_rect(rect,Color(bg,.76),false,1.35,true)
	label(rect.get_center().x,y-1,s,px,bg,.5)
	return width

func icon(name: String,x: float,y: float,size: float,color: Color) -> void:
	ui.marks.icon(name,x,y,size,color)

func arrow(at: Vector2,dir: int,color: Color,size:=9.,width:=4.) -> void:
	line(at-Vector2(.55*dir,-1)*size,at+Vector2(.55*dir,0)*size,color,width)
	line(at-Vector2(.55*dir,1)*size,at+Vector2(.55*dir,0)*size,color,width)

func hit(b: Rect2,cmd: String,v:=0) -> bool:
	return ui._hit(b,cmd,v) and (not mobile or held(cmd,v))

func held(cmd: String,v:=0) -> bool:
	return ui.pressed==cmd+str(v)

func action(b: Rect2,title: String,cmd: String,hint: String="",accent:=ORANGE,px:=32) -> void:
	var hot := hit(b,cmd)
	var down := held(cmd)
	if down: b.position.y += 2.
	var at := b.get_center()
	var c := PAPER if hot else accent
	cut(b,c)
	var mark: String = {"start":"flag","resume":"play","again":"restart","advance":"flag","back":"ok","mix_close":"ok","tour_play":"flag","relay_play":"flag","wear":"shirt","confirm_home":"home","confirm_again":"restart"}.get(cmd,"")
	var off := b.position.x+30.
	if mark and b.size.x>=305.:
		var side := minf(44.,b.size.y*.44)
		icon(mark,off+side*.5,at.y,side,NAVY)
		off += side+14.
	var end := b.end.x-30.
	icon("go",end-17.+(3. if hot else 0.),at.y,minf(40.,b.size.y*.42),NAVY)
	end -= 49.
	if not mobile and hint and b.size.x>=420.:
		var full := text_width(ui.pad.LABELS.get(hint,hint) if gamepad else hint,17)+17.
		key(end-full,at.y,hint,c,NAVY,17)
		end -= full+15.
	var size := mini(px,floori(px*(end-off)/maxf(1.,text_width(title,px))))
	ui._text(off,at.y-1,title,size,NAVY,BOLD,0.,false,true)

func button(b: Rect2,title: String,cmd: String,v:=0,selected:=false,px:=23,accent:=ORANGE) -> void:
	var hot := hit(b,cmd,v)
	if held(cmd,v): b.position.y += 2.
	var bg := MILK if hot else accent if selected else Color(STORM,.48)
	cut(b,bg)
	fit(b.get_center().x,b.get_center().y-1,title,b.size.x-20,px,NAVY if selected or hot else PAPER,.5)

func bar(b: Rect2,ratio: float,color: Color) -> void:
	cut(b,Color(STORM,.66),.25)
	var dx := clampf(ratio,0.,1.)*b.size.x
	if dx>1.: cut(Rect2(b.position,Vector2(dx,b.size.y)),color,.25)

func locks(at: Vector2,color: Color,r:=13.) -> void:
	arc(at-Vector2(0,r*.18),r*.57,PI,TAU,color,r*.26)
	p.draw_rect(Rect2(at.x-r*.81,at.y-r*.24,r*1.62,r*1.18),color)
	circle(at+Vector2(0,r*.22),r*.2,NAVY)

# The printed edge scales with the active rail, independent of the 3D camera.
func snowline(left: float,span: float,dim:=false) -> void:
	if dim: p.draw_rect(Rect2(Vector2.ZERO,p.size),Color(DEEP,.38))
	p.draw_texture_rect(ui._top,Rect2(0,0,p.size.x,215),false,Color(1,1,1,.7))
	p.draw_texture_rect(ui._bottom,Rect2(0,p.size.y-228,p.size.x,228),false,Color(1,1,1,.55))
	var w := (left+span+35.)*840./618.
	p.draw_texture_rect(RAIL,Rect2(0,0,w,p.size.y),false)

func headline(x: float,y: float,word: String,size: int) -> void:
	title_at(Vector2(x,y),word,size)
	var at := Vector2(x,y+size*.57)
	var w := text_width(word,size)
	poly([at,at+Vector2(w,-10),at+Vector2(w*.82,-5),at+Vector2(w,-4),at+Vector2(w*.1,8),at+Vector2(0,5),at+Vector2(8,3)],ORANGE)

func tape(x: float,y: float,word: String,px: int) -> void:
	var w := text_width(word,px)+36.
	var h := px+19.
	cut(Rect2(x,y-h*.5,w,h),MINT)
	ui._text(x+w*.5,y-1,word,px,NAVY,BOLD,.5,false,true)

func tab(b: Rect2,mark: String,cmd: String,word:="",value:=0) -> void:
	var hot := hit(b,cmd,value)
	var tone := NAVY if hot else PAPER
	cut(b,ORANGE if hot else Color(DEEP,.81))
	var at := b.get_center()
	var size := 28 if mobile else 22
	var offset := (text_width(word,size)+12.)*.5 if word else 0.
	icon(mark,at.x-offset,at.y,42. if mobile else 33.,tone)
	if word: label(at.x+(26 if mobile else 22),at.y-1,word,size,tone,.5)

func item(b: Rect2,word: String,cmd: String,mark: String,value:=0) -> void:
	var hot := hit(b,cmd,value)
	var at := b.get_center()
	cut(b,Color(STORM,.82) if hot else Color(SKY,.125))
	var col := MINT if hot else PAPER
	icon(mark,b.position.x+50,at.y,40 if mobile else 33,col)
	fit(b.position.x+90,at.y-1,word,b.size.x-161.,31 if mobile else 26,col)
	icon("arr",b.end.x-44,at.y,30.,col)

func track_header(x: float,y: float,course: String,mode: String) -> void:
	icon("flag",x+21,y,43.,ORANGE)
	var size := 34 if mobile else 30
	title_at(Vector2(x+58.,y),course,size)
	var sep := x+81.+text_width(course,size)
	line(Vector2(sep+3,y-15),Vector2(sep-3,y+15),DIM)
	fit(sep+21,y,mode,area.size.x*.5-(sep-area.position.x)-171.,26 if mobile else 23,LIGHT)

func modal(dimensions: Vector2,title: String,close: String) -> Rect2:
	var box := Rect2(area.get_center()-dimensions*.5,dimensions)
	p.draw_rect(Rect2(Vector2.ZERO,p.size),Color(DEEP,.7))
	p.draw_rect(box,Color("0d1c27"))
	p.draw_rect(Rect2(box.position,Vector2(dimensions.x,7)),ORANGE)
	var frame := box.grow(-52.)
	title_at(frame.position+Vector2(0,31),title,51)
	tab(Rect2(frame.end.x-64,frame.position.y-12,86,86),"x",close)
	return frame
