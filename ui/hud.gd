extends CanvasLayer
## Screen-space instruments stay at native display resolution. Logical
## anchors use the expanded 1600 x 900 canvas, never the 3D viewport.
signal action(command: String, value: int)

const Race = preload("res://race/race.gd")
const Marks = preload("res://ui/markings.gd")
const Touch = preload("res://ui/touch.gd")
const BODY = preload("res://ui/Rally500.ttf")
const HEAD = preload("res://ui/Rally800.ttf")
const NUM = preload("res://ui/ApexDisplay.ttf")
const FACE = [
	preload("res://ui/roster/driver0.png"), preload("res://ui/roster/driver1.png"),
	preload("res://ui/roster/driver2.png"), preload("res://ui/roster/driver3.png"),
	preload("res://ui/roster/driver4.png")
]
const PAPER := Color("fffdf7")
const ORANGE := Color("ff8041")
const BOOST := Color("83e5eb")
const DANGER := Color("ff6957")
const INK := Color("101619")
const SHADE := Color(.04,.056,.066,.76)
const LIGHT := Color(.97,.982,.984,.84)
const DIM := Color(.94,.96,.97,.67)
const RULE := Color(.96,.97,.98,.23)
const DARK := Color(.005,.008,.013,.52)
const CAM := ["追车","贴地","驾驶舱","侧前方"]
const QUALITY := ["极致画质","高画质","流畅画质"]
const TRACK := ["雪岭公路","雾林速降"]
const MODE := ["五人竞速","单人计时"]
const TRACK_ICON := ["pass","trail"]
const MODE_ICON := ["flag","stopwatch"]
const DRIVER := Race.DRIVERS
const ORDER := Race.LINE_UP
const HINTS := [
	["奶粉在身后齐射时，按空格反击。","按 F 在身后放出烟幕，让追兵减速。"],
	["连续五轮齐射，让前方对手失速。","奶鼠在前方时，留意它的反击。"],
	["投出四罐汽水，路面会留下湿滑痕迹。","按 F 套住前车。遇到水球会自动撑伞。"],
	["连续抛出水球，干扰附近的对手。","留意奶蛙的汽水，尽量避开湿滑路面。"],
	["冲刺时能短暂抵御干扰。","接近雪岭岔路时冲刺，驶入右侧隧道。"]
]

var panel: Control
var _ring := ColorRect.new()
var _scale := ShaderMaterial.new()
var marks: Marks
var stage := "menu"
var current := 1
var wood := false
var timed := false
var quality_level := 0
var mute := false
var record := 0.0
var cam_mode := 0
var countdown := 0.0
var race
var w := 1600.0
var h := 900.0
var buttons: Array = []
var cursor := Vector2(-10,-10)
var pressed := ""
var message := ""
var remaining := 0.0
var _message_time := 0.0
var _select_time := 0.0
var _rank_time := 0.0
var _rank := 0
var _previous_best := 0.0
var _peak_speed := 0.0
var _longest_jump := 0.0
var _mix
var _focus := 0
var _drag := -1
var _meter_x:=.0
const METER_WIDTH:=312.
var _menu_fade: GradientTexture2D
var _top: GradientTexture2D
var _bottom: GradientTexture2D
var _halo: GradientTexture2D
var _profiles: Array[PackedVector2Array] = []

func _ready() -> void:
	layer = 20
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = Control.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	panel.draw.connect(_render)
	panel.resized.connect(panel.queue_redraw)
	panel.gui_input.connect(_pointer)
	panel.mouse_exited.connect(_exit)
	marks = Marks.new(panel)
	_scale.shader = preload("res://ui/dial.gdshader")
	_ring.material = _scale
	_ring.visible = false
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.size = Vector2(244,244)
	panel.add_child(_ring)
	_menu_fade = _gradient(Vector2.ZERO, Vector2.RIGHT,[.95,.84,.49,0.],[0.,.45,.76,1.])
	_top = _gradient(Vector2.ZERO,Vector2.DOWN,[.82,.52,0.],[0.,.36,1.])
	_bottom = _gradient(Vector2.DOWN,Vector2.ZERO,[.78,.35,0.],[0.,.43,1.])
	_halo = _gradient(Vector2(.5,.5),Vector2(1.,.5),[.77,.64,0.],[0.,.36,1.],true)
	var route := Race.Track.new()
	for trail in [false,true]:
		route.setup(trail)
		var points := PackedVector2Array()
		for m in range(0,Race.L+1,20):
			points.append(Vector2(float(m)/Race.L,(route.height(0.)-route.height(m))/route.vertical_drop))
		_profiles.append(points)

func _gradient(a: Vector2,b: Vector2,alpha: Array,stops: Array,radial:=false) -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	var c := PackedColorArray()
	for opacity in alpha: c.append(Color(INK,opacity))
	g.offsets = PackedFloat32Array(stops)
	g.colors = c
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL if radial else GradientTexture2D.FILL_LINEAR
	tex.fill_from = a
	tex.fill_to = b
	tex.width = 256 if radial or a.x!=b.x else 4
	tex.height = 256 if radial or a.y!=b.y else 4
	return tex

func _exit() -> void:
	cursor = Vector2(-10,-10)
	pressed = ""
	panel.queue_redraw()

func _move_fader(kind: String) -> void:
	var unit:=clampf((cursor.x-_meter_x)/METER_WIDTH,0.,1.)
	action.emit(kind,_drag*101+roundi(100.*unit))

func _pointer(e: InputEvent) -> void:
	if not (e is InputEventMouseMotion or e is InputEventMouseButton): return
	cursor = e.position
	if stage=="mix" and _drag>=0:
		if e is InputEventMouseMotion:
			if e.button_mask&MOUSE_BUTTON_MASK_LEFT:
				_move_fader("mix_drag")
				return
			_drag=-1
		elif e.button_index==MOUSE_BUTTON_LEFT and not e.pressed:
			_move_fader("mix_drop")
			_drag=-1
			pressed=""
			return
	var hit := ""
	var cmd := ""
	var val := 0
	for b in buttons:
		if b[0].has_point(cursor):
			cmd = b[1]
			val = b[2]
			hit = cmd+str(val)
			break
	panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hit!="" else Control.CURSOR_ARROW
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			if cmd=="mix_row" and cursor.x>=_meter_x-15. and cursor.x<=_meter_x+METER_WIDTH+15.:
				_drag=val
				_move_fader("mix_drag")
				return
			pressed = hit
		else:
			var accept := hit!="" and hit==pressed
			pressed = ""
			if accept: action.emit(cmd,val)
	panel.queue_redraw()

func _page(kind: String, shown:=true) -> void:
	if stage!=kind:
		_drag=-1
		pressed = ""
		buttons.clear()
		panel.mouse_default_cursor_shape = Control.CURSOR_ARROW
	stage = kind
	_ring.visible = kind=="race" and countdown<=0. and shown
	panel.visible = shown
	if shown: panel.queue_redraw()

func menu(idx: int, forest: bool, solo: bool, quality: int, muted: bool, best: float) -> void:
	if idx!=current and stage=="menu": _select_time = .17
	current = idx
	wood = forest
	timed = solo
	quality_level = quality
	mute = muted
	record = best
	race = null
	remaining = 0.
	_page("menu")

func reel(view_hidden:=false) -> void:
	_page("reel",not view_hidden)

func hud(r, cam: int, count: float, view_hidden: bool) -> void:
	if race!=r or (stage!="race" and stage!="pause"):
		_previous_best = record if wood==r.forest and timed==r.solo else 0.
		_rank = r.rank
		_rank_time = 0.
		_peak_speed = 0.
		_longest_jump = 0.
		remaining = 0.
	race = r
	_peak_speed = maxf(_peak_speed,r.me.v)
	_longest_jump = maxf(_longest_jump,r.me.airtime)
	cam_mode = cam
	countdown = count
	current = r.me.idx
	wood = r.forest
	timed = r.solo
	if _rank != r.rank:
		_rank = r.rank
		_rank_time = .38
	_page("race",not view_hidden)

func pause(cam: int, quality: int, muted: bool) -> void:
	cam_mode = cam
	quality_level = quality
	mute = muted
	_page("pause")

func mixer(settings,index: int,muted: bool) -> void:
	_mix=settings
	_focus=index
	mute=muted
	_page("mix")

func help(idx: int) -> void:
	current = idx
	_page("help")

func results(r, best: float) -> void:
	race = r
	current = r.me.idx
	wood = r.forest
	timed = r.solo
	record = best
	_page("results")

func flash(text: String, seconds:=1.6) -> void:
	message = text
	remaining = seconds
	_message_time = seconds

func _process(delta: float) -> void:
	if stage=="race":
		remaining = maxf(remaining-delta,0.)
		_rank_time = maxf(_rank_time-delta,0.)
	elif stage=="menu" and _select_time>0.:
		_select_time = maxf(_select_time-delta,0.)
		panel.queue_redraw()

func _clock(seconds: float) -> String:
	var ticks := maxi(0,roundi(seconds*100.0))
	return "%02d:%02d.%02d" % [floori(ticks/6000.),floori(ticks/100.)%60,ticks%100]

func _text(x: float,y: float,title: String,px: int,color:=PAPER,font: Font=BODY,align:=0.,shadow:=false,slant:=false) -> void:
	var left := x
	if align!=0.: left -= font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*align
	var v := Vector2(roundf(left),roundf(y+(font.get_ascent(px)-font.get_descent(px))*.5))
	if slant:
		panel.draw_set_transform_matrix(Transform2D(Vector2.RIGHT,Vector2(-.16,1.),Vector2(roundf(left),roundf(y))))
		v -= Vector2(roundf(left),roundf(y))
	if shadow:
		panel.draw_string(font,v+Vector2(1,2),title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,Color(DARK,DARK.a*color.a))
	panel.draw_string(font,v,title,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)
	if slant: panel.draw_set_transform_matrix(Transform2D.IDENTITY)

func _plate(x: float,y: float,dx: float,dy: float,c:=SHADE) -> void:
	panel.draw_rect(Rect2(x,y,dx,dy),c)

func _line(x: float,y: float,x2: float,y2: float,c:=RULE,t:=1.) -> void:
	panel.draw_line(Vector2(x,y),Vector2(x2,y2),c,t,true)

func _slab(x: float,y: float,dx: float,dy: float,col: Color,cut:=8.) -> void:
	var p := PackedVector2Array([Vector2(x+cut,y),Vector2(x+dx,y),Vector2(x+dx-cut,y+dy),Vector2(x,y+dy)])
	panel.draw_colored_polygon(p,col)
	_line(x,y+dy,x+cut,y,col,1.)
	_line(x+dx-cut,y+dy,x+dx,y,col,1.)

func _hit(box: Rect2,cmd: String,v:=0) -> bool:
	buttons.append([box,cmd,v])
	return box.has_point(cursor)

func _key(x: float,y: float,key: String,color:=PAPER,fill:=false) -> float:
	var span := maxf(26.,HEAD.get_string_size(key,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+14.)
	var region := Rect2(roundf(x),roundf(y)-12.,span,24.)
	if fill:
		panel.draw_rect(region,color)
	else:
		panel.draw_rect(region,Color(color,.7),false,1.55,true)
	_text(x+span*.5,y-1,key,14,INK if fill else color,HEAD,.5)
	return span

func _chevron(x: float,y: float,side: float,c: Color,size:=7.) -> void:
	_line(x-size*.5*side,y-size,x+size*.5*side,y,c,2.7)
	_line(x-size*.5*side,y+size,x+size*.5*side,y,c,2.7)

func _primary(box: Rect2,label: String,cmd: String,key:="ENTER") -> void:
	var hovering := _hit(box,cmd)
	var c := PAPER if hovering else ORANGE
	if pressed==cmd+"0": c = c.darkened(.12)
	_slab(box.position.x,box.position.y,box.size.x,box.size.y,c,13.)
	var y := box.get_center().y
	_text(box.position.x+35,y-1,label,27,INK,HEAD,0.,false,true)
	_key(box.end.x-(123. if key=="ENTER" else 101.),y,key,INK)
	_chevron(box.end.x-34,y,1.,INK,8.)
	_chevron(box.end.x-46,y,1.,INK,8.)

func _banner(x: float,y: float) -> void:
	marks.logo(x,y,59)
	_text(x+75,y-2,"奶团飞车",44,PAPER,HEAD,0.,false,true)
	_line(x+282,y-14,x+277,y+14,DIM,1.4)
	_text(x+302,y+1,"MILKY RALLY",22,ORANGE,NUM)

func _settings(x: float,y: float) -> void:
	var commands := ["quit","help","sound","mix","quality","reel"]
	var spans := [78,112,86,106,151,153]
	var keys := ["","F1","M","N","G","V"]
	var labels := ["退出","玩法","","音量",QUALITY[quality_level],"赛况演示"]
	for i in commands.size():
		var span: float = spans[i]
		var cmd: String = commands[i]
		var value := (quality_level+1)%3 if cmd=="quality" else int(not mute) if cmd=="sound" else 0
		x -= span
		var over := _hit(Rect2(x,y-24,span,48),cmd,value)
		var c := ORANGE if over else PAPER
		if over: _slab(x,y-22,span,44,Color(INK,.5))
		var a := x+13
		if i==0:
			marks.icon("exit",a+8,y,18,c)
			a+=22
		else:
			a+=_key(a,y,keys[i],c)+10
		if i==2:
			marks.icon("muted" if mute else "audio",a+12,y,22,c)
		else:
			_text(a,y-1,labels[i],18,c,BODY,0.,true)

func _roster(x: float,cy: float) -> void:
	var actor: Dictionary = DRIVER[current]
	var slide := 18.*pow(_select_time/.17,2.)
	_text(x+slide,cy,actor.name,79,PAPER,HEAD,0.,true,true)
	_line(x+196+slide,cy-18,x+188+slide,cy+20,ORANGE,4.)
	_text(x+220+slide,cy+5,actor.vehicle,31,PAPER,HEAD,0.,true,true)
	var row := cy+74
	marks.icon(actor.icon,x+15,row,28,ORANGE)
	_text(x+43,row-1,actor.skill,21,PAPER,HEAD)
	if actor.alt!="":
		_line(x+186,row-9,x+186,row+9,RULE,2.)
		marks.icon("smoke" if current==0 else "rope",x+218,row,26,ORANGE)
		_text(x+242,row-1,actor.alt,21,PAPER,HEAD)
	_key(x+398,row,"A",LIGHT)
	_key(x+434,row,"D",LIGHT)
	for i in 5:
		var left := x+96.*i
		var idx: int = ORDER[i]
		var active := current==idx
		var over := _hit(Rect2(left,cy+107,87.,120.),"car",idx)
		var y := cy+115.-(4. if active else 2. if over else 0.)
		var bg := Color(.76,.8,.84,.16 if not over else .32)
		if active: bg = ORANGE
		var corners := PackedVector2Array([Vector2(left+9,y),Vector2(left+88,y),Vector2(left+79,y+73),Vector2(left,y+73)])
		panel.draw_colored_polygon(corners,bg)
		var uv := PackedVector2Array([Vector2(.10,.01),Vector2(.98,.01),Vector2(.89,1.),Vector2(.01,1.)])
		var tint := Color.WHITE if over or active else Color(.85,.87,.89,.94)
		panel.draw_colored_polygon(corners,tint,uv,FACE[idx])
		_plate(left,y+73,79,3 if active else 1,ORANGE if active else RULE)
		# Protect the hotkey against bright ears and hair.
		if not active:
			_slab(left+6.,y,21.,20.,Color(INK,.7),2.5)
		_text(left+17.5,y+10,str(i+1),14,INK if active else PAPER,NUM,.5)
		_text(left+39,cy+211,DRIVER[idx].name,19,ORANGE if active else PAPER if over else LIGHT,HEAD if active else BODY,.5)

func _profile(x: float,y: float,width: float,height: float) -> void:
	# Plot the actual route profile, including the successive shelves at
	# the snow pass. Positions are sampled only once on first load.
	var vertices := PackedVector2Array()
	for point in _profiles[int(wood)]: vertices.append(Vector2(x+point.x*width,y+point.y*height))
	_line(x,y+height,x+width,y+height,RULE,1.2)
	for i in 5:
		var loc := vertices[i*24]
		_line(loc.x,loc.y,loc.x,y+height,RULE)
	panel.draw_polyline(vertices,Color(ORANGE,.96),2.3,true)
	panel.draw_circle(vertices[0],3.5,PAPER,true,-1,true)
	panel.draw_circle(vertices[-1],3.5,PAPER,true,-1,true)

func _course(x: float,cy: float) -> void:
	for i in 2:
		var a := x+236.*i
		var active := int(wood)==i
		var over := _hit(Rect2(a,cy-28,224,60),"course",i)
		var c := PAPER if active or over else DIM
		if over: _slab(a,cy-27,224,56,Color(PAPER,.07))
		_key(a+8,cy,"Q" if i==0 else "E",c)
		marks.icon(TRACK_ICON[i],a+68,cy,33,ORANGE if active else c)
		_text(a+99,cy-2,TRACK[i],25,c,HEAD)
		_plate(a,cy+31,224,3 if active else 1,ORANGE if active else RULE)
	var detail := cy+76
	_text(x+4,detail,"2.4",29,PAPER,NUM)
	_text(x+58,detail+3,"KM",18,LIGHT,NUM)
	_line(x+111,detail-10,x+111,detail+10,RULE,1.7)
	_text(x+135,detail,"落差",17,LIGHT)
	_text(x+184,detail,"655" if wood else "349",27,PAPER,NUM)
	_text(x+242,detail+3,"M",18,LIGHT,NUM)
	_profile(x+291,detail-16,165,33)
	_plate(x,cy+116,460,1,RULE)
	var mode_y := cy+155
	var toggle := _hit(Rect2(x,mode_y-30,460,60),"solo",int(not timed))
	if toggle: _slab(x,mode_y-28,460,56,Color(PAPER,.07))
	_key(x+8,mode_y,"T",PAPER)
	marks.icon(MODE_ICON[int(timed)],x+68,mode_y,27,PAPER)
	_text(x+99,mode_y-1,MODE[int(timed)],23,PAPER,HEAD)
	marks.icon("swap",x+217,mode_y,24,ORANGE if toggle else LIGHT)
	_text(x+456,mode_y-14,"个人最佳",16,LIGHT,BODY,1.,true)
	_text(x+456,mode_y+12,_clock(record) if record>0. else "--:--.--",21,PAPER,NUM,1.,true)

func _menu() -> void:
	var x := minf(112.,w*.047)
	var extra := h-900.
	panel.draw_texture_rect(_menu_fade,Rect2(0,0,maxf(745.,minf(1040.,w*.465)),h),false)
	panel.draw_texture_rect(_top,Rect2(0,0,w,151.),false,Color(1,1,1,.93))
	panel.draw_texture_rect(_bottom,Rect2(0,h-231.,w,231.),false,Color(1,1,1,.62))
	_banner(x,65)
	_settings(w-x,64)
	_roster(x,202+extra*.32)
	_course(x,508+extra*.57)
	_primary(Rect2(x-3,762.+extra*.77,471,75),"开始比赛","start")

func _render() -> void:
	w = panel.size.x
	h = panel.size.y
	buttons.clear()
	match stage:
		"menu": _menu()
		"reel":
			var x := w-215.
			var y := 39.
			var hot := _hit(Rect2(x,y,169,48),"home")
			_slab(x,y,169,48,SHADE if hot else DARK)
			_key(x+19,y+24,"ESC")
			_text(x+74,y+23,"退出演示",18,ORANGE if hot else PAPER)
		"race": _hud()
		_: _dialog()

func _hud() -> void:
	var x := minf(96.,w*.034)
	var y := minf(72.,h*.042)
	var c: Dictionary = race.me
	if countdown>0.:
		_grid(x,y)
		return
	panel.draw_texture_rect(_top,Rect2(0,0,w,y+129),false,Color(1,1,1,.78))
	panel.draw_texture_rect(_bottom,Rect2(0,h-192,w,192),false,Color(1,1,1,.58))
	_order(x,y,c)
	_distance(w*.5,y,c.s)
	_camera(w-x,y+19)
	if Touch.is_touch_platform():
		_speed(w*.5,h-y-116,c)
	else:
		_speed(w-x-108,h-y-125,c)
		_skills(x,h-y-33,c)
	_cues(w*.5,y+103,c)

func _grid(x: float,y: float) -> void:
	var middle := w*.5
	var cy := h*.17
	panel.draw_texture_rect(_top,Rect2(0,0,w,y+208),false,Color(1,1,1,.69))
	panel.draw_texture_rect(_halo,Rect2(middle-141,cy-132,282,266),false,Color(1,1,1,.77))
	panel.draw_texture_rect(_bottom,Rect2(0,h-200,w,200),false)
	marks.icon(TRACK_ICON[int(wood)],x+17,y+16,32,ORANGE)
	_text(x+45,y+13,TRACK[int(wood)],24,PAPER,HEAD,0.,true,true)
	_text(x+3,y+54,MODE[int(timed)],19,LIGHT,BODY,0.,true)
	var count := clampi(ceili(countdown),1,3)
	var phase := 1.-clampf(countdown-count+1.,0.,1.)
	_text(middle,cy-11,str(count),117,PAPER,NUM,.5,true)
	for i in 3:
		var a := middle-67.+47.*i
		_slab(a,cy+56,40,6,ORANGE if i<=3-count else RULE,2.5)
		if i==3-count and phase>.04:
			_slab(a,cy+56,40.*phase,6,PAPER,2.)
	var base := h-y-16.
	if Touch.is_touch_platform():
		_text(middle,base-1,"左屏转向  ·  右屏刹车漂移 / 氮气 / 技能  ·  默认自动油门",20,PAPER,HEAD,.5,true)
	else:
		var pos := middle-316.
		for row in [["W","加速",104],["S","刹车",105],["A D","转向",120],["SHIFT","氮气",138],["1–4","切换视角",130]]:
			var span := _key(pos,base,row[0],PAPER)
			_text(pos+span+9.,base-1,row[1],18,PAPER,HEAD,0.,true)
			pos+=float(row[2])

func _order(x: float,y: float,c: Dictionary) -> void:
	if timed:
		panel.draw_texture_rect(_halo,Rect2(x-179.,y-123.,503,342),false,Color(1,1,1,.61))
		marks.icon("stopwatch",x+15,y+17,29,ORANGE)
		_text(x+42,y+14,"单人计时",23,PAPER,HEAD,0.,true,true)
		_text(x+3,y+51,TRACK[int(wood)],18,PAPER,BODY,0.,true)
		if _previous_best>0.:
			_text(x+3,y+91,"最佳",17,LIGHT,BODY,0.,true)
			_text(x+55,y+91,_clock(_previous_best),20,PAPER,NUM,0.,true)
		return
	panel.draw_texture_rect(_halo,Rect2(x-220,y-171,511,554),false,Color(1,1,1,.6))
	var accent := PAPER.lerp(ORANGE,smoothstep(0.,.38,_rank_time))
	_text(x+22,y+22,str(race.rank),72,accent,NUM,.5,true)
	_text(x+58,y+36,"/ 5",29,PAPER,NUM,0.,true)
	var hp := maxi(0,4-int(c.dmg))
	var tint := DANGER if hp<=1 else PAPER
	marks.icon("shield",x+10,y+76,20,tint)
	for i in 4:
		_slab(x+27+i*22,y+73,18,7,tint if i<hp else RULE,2.)
	var row := 0
	for d in race.leaders:
		var row_y := y+101+row*33
		var mine: bool = d.idx==current
		var color := INK if mine else DIM if d.out else PAPER
		_slab(x-1,row_y,119,31,ORANGE if mine else Color(INK,.55),5.)
		_text(x+18,row_y+15,str(row+1),17,color,NUM,.5)
		_text(x+40,row_y+14,DRIVER[d.idx].name,18,color,HEAD if mine else BODY)
		if d.out:
			_line(x+38,row_y+15,x+81,row_y+15,DIM,1.5)
			marks.icon("exit",x+97,row_y+15,16,DANGER)
		elif d.finish:
			marks.icon("flag",x+97,row_y+15,15,PAPER)
		elif mine:
			_chevron(x+97,row_y+15,1.,INK,4.1)
		row+=1

func _distance(mid: float,y: float,meters: float) -> void:
	var left := mid-175.
	var ratio := clampf(meters/Race.L,0.,1.)
	var remaining_m := maxi(0,Race.L-roundi(meters))
	_text(left,y+12,_clock(race.time),29,PAPER,NUM,0.,true)
	_text(mid+20,y+12,"剩余",16,LIGHT,BODY,0.,true)
	if remaining_m>=1000:
		_text(mid+145,y+12,"%.2f"%(remaining_m*.001),24,PAPER,NUM,1.,true)
		_text(mid+178,y+15,"KM",16,PAPER,NUM,1.,true)
	else:
		_text(mid+155,y+12,str(remaining_m),24,PAPER,NUM,1.,true)
		_text(mid+178,y+15,"M",16,PAPER,NUM,1.,true)
	var a := left+333.*ratio
	_plate(left,y+41.,333.,3,Color(PAPER,.43))
	_plate(left,y+41.,333.*ratio,3,ORANGE)
	for i in range(1,4):
		var xx := left+i*333.*.25
		_line(xx,y+39,xx,y+46,LIGHT,1.7)
	_slab(a-3.,y+36.,6.,13.,PAPER,2.)
	marks.icon("flag",mid+173.,y+42.,18.,PAPER)

func _camera(end: float,cy: float) -> void:
	var x := end-249.
	var over := _hit(Rect2(x,cy-23.,145,46),"camera",(cam_mode+1)%4)
	if over: _slab(x,cy-23.,145,46,SHADE)
	var c := ORANGE if over else PAPER
	_key(x+11,cy,"C",c)
	marks.icon("camera",x+61,cy,23,c)
	_text(x+82,cy-1,CAM[cam_mode],18,c,BODY,0.,true)
	var hot := _hit(Rect2(end-98.,cy-23.,99,46),"pause")
	if hot: _slab(end-98.,cy-23.,99,46,SHADE)
	c = ORANGE if hot else PAPER
	_key(end-89.,cy,"P",c)
	_text(end-46.,cy-1,"暂停",18,c,BODY,0.,true)

func _speed(x: float,y: float,c: Dictionary) -> void:
	var active: bool = c.nitro or c.boost>0.
	var accent := BOOST if active else ORANGE
	var kmh := roundi(float(c.v)*3.6)
	_ring.position = Vector2(x-122,y-122)
	_scale.set_shader_parameter("telemetry",Vector2(clampf(kmh/200.,0.,1.),clampf(c.energy*.01,0.,1.)))
	_scale.set_shader_parameter("accent",accent)
	_scale.set_shader_parameter("boosting",active)
	panel.draw_texture_rect(_halo,Rect2(x-191,y-187,382,374),false,Color(1,1,1,.9))
	_text(x,y-8,str(kmh),74,PAPER,NUM,.5,true)
	_text(x,y+39,"KM/H",18,accent if active else PAPER,NUM,.5,true)
	marks.icon("bolt",x-55,y+100,21,accent)
	_text(x-38,y+99,"氮气",16,PAPER,HEAD,0.,true)
	_key(x+7,y+100,"SHIFT",BOOST if active else PAPER,active)
	if c.air:
		_text(x,y-146,"腾空  %.2f s"%float(c.airtime),20,PAPER,HEAD,.5,true)
	elif c.drift>.09:
		_text(x,y-146,"漂移  %.1f s"%float(c.drift),20,PAPER,HEAD,.5,true)
	elif c.slip>.73 and not active:
		_text(x,y-146,"跟车补气",20,PAPER,HEAD,.5,true)

func _skill(x: float,cy: float,title: String,icon: String,key: String,cool: float,duration: float,disabled: bool) -> void:
	var ready := cool<=0. and not disabled
	var color := ORANGE if ready else LIGHT
	var fill := clampf(1.-cool/maxf(.1,duration),0.,1.)
	_slab(x-3,cy-26,237,53,Color(INK,.69),9.)
	marks.icon(icon,x+27,cy,31,color)
	_text(x+54,cy-2,title,20,PAPER if ready else LIGHT,HEAD)
	if cool>0.:
		_text(x+199,cy,"%.1f"%maxf(.1,cool),22,PAPER,NUM,1.)
		_text(x+204,cy+2,"s",15,LIGHT,HEAD)
	else:
		_key(x+(169. if key=="空格" else 185.),cy,key,color,ready)
	_plate(x-3,cy+25,228.,2,RULE)
	_plate(x-3,cy+25,228.*fill,2,ORANGE if ready else LIGHT)

func _skills(x: float,y: float,c: Dictionary) -> void:
	var busy: bool = c.jam>0. or c.stun>0.
	var cfg: Dictionary = DRIVER[current]
	_skill(x,y,cfg.skill,cfg.icon,"空格",c.cd,cfg.cd,busy)
	if cfg.alt!="":
		_skill(x,y-62,cfg.alt,"smoke" if current==0 else "rope","F",c.second,cfg.cool,busy)

func _cues(x: float,cy: float,c: Dictionary) -> void:
	if race.time<.60:
		var k := 1.-smoothstep(.35,.60,race.time)
		_text(x,cy+22.-(1.-k)*15.,"GO",73,Color(PAPER,k),NUM,.5,true)
		return
	var prompt := ""
	var ink := PAPER
	var opacity := 1.
	if c.jam>0.:
		prompt = "船炮失灵"
		ink = DANGER
	elif current==0 and race.cars[1].salvo>.32 and race.cars[1].s<c.s and c.s-race.cars[1].s<44. and c.cd<=0. and race.cars[1].alt==c.alt:
		prompt = "按空格反击"
		ink = ORANGE
	elif remaining>0.:
		prompt = message
		opacity = smoothstep(0.,.14,remaining)*smoothstep(0.,.075,_message_time-remaining)
	elif c.smoked>0.:
		prompt = "烟幕区"
	if prompt.is_empty(): return
	var length := HEAD.get_string_size(prompt,HORIZONTAL_ALIGNMENT_LEFT,-1,22).x
	var offset := 7.*(1.-opacity)
	_slab(x-length*.5-26,cy-22-offset,length+52,44,Color(INK,.78*opacity),8.)
	_text(x,cy-2-offset,prompt,22,Color(ink,opacity),HEAD,.5)


func _option(box: Rect2,label: String,cmd: String,value:=0,selected:=false,hotkey:="") -> void:
	var over := _hit(box,cmd,value)
	var c := INK if selected else PAPER
	var col := PAPER if selected else Color(PAPER,.25 if over else .105)
	if pressed==cmd+str(value): col = col.darkened(.16)
	_slab(box.position.x,box.position.y,box.size.x,box.size.y,col,9.)
	if selected or over: _plate(box.position.x,box.end.y-3,box.size.x-9,3,ORANGE)
	var middle := box.get_center()
	if hotkey!="":
		_key(box.position.x+24,middle.y,hotkey,c)
		middle.x+=24
	_text(middle.x,middle.y-1,label,20,c,HEAD,.5)

func _dialog() -> void:
	var x := minf(114.,w*.047)
	var y := (h-900.)*.5
	if stage=="help":
		_plate(0,0,w,h,Color(INK,.92))
		_guide((w-1370.)*.5,y)
		return
	_plate(0,0,w,h,Color(INK,.15 if stage=="results" else .38))
	panel.draw_texture_rect(_menu_fade,Rect2(0,0,967,h),false)
	_banner(x,65)
	if stage=="mix":
		_mix_page(x,y)
	elif stage=="pause":
		_pause_page(x,y)
	else:
		_finish_page(x,y)

func _pause_page(x: float,y: float) -> void:
	_text(x,y+169,"比赛暂停",52,PAPER,HEAD,0.,true,true)
	marks.icon(TRACK_ICON[int(wood)],x+16,y+237,29,ORANGE)
	_text(x+43,y+235,TRACK[int(wood)],22,PAPER,HEAD)
	_text(x+162,y+236,MODE[int(timed)],19,LIGHT)
	if race!=null: _text(x+496,y+236,_clock(race.time),29,PAPER,NUM,1.)
	_text(x,y+322,"驾驶视角",20,LIGHT)
	for i in 4:
		_option(Rect2(x+i*127,y+351,118,52),CAM[i],"camera",i,cam_mode==i)
	_text(x,y+454,"画面质量",20,LIGHT)
	for i in 3:
		_option(Rect2(x+i*169,y+483,160,52),QUALITY[i],"quality",i,quality_level==i)
	var hovered := _hit(Rect2(x,y+563,243,52),"sound",int(not mute))
	if hovered: _slab(x,y+563,243,52,Color(PAPER,.10))
	marks.icon("muted" if mute else "audio",x+22,y+589,25,ORANGE if hovered else PAPER)
	_text(x+53,y+588,"声音关" if mute else "声音开",21,PAPER,HEAD)
	_key(x+199,y+589,"M",ORANGE if hovered else LIGHT)
	_option(Rect2(x+255,y+563,243,52),"音量调节","mix",0,false,"N")
	_plate(x,y+624,498,1,RULE)
	_option(Rect2(x,y+673,243,56),"重新选车","home")
	_option(Rect2(x+255,y+673,243,56),"重新开始","again")
	_primary(Rect2(x,y+761,498,75),"继续比赛","resume","ESC")

func _mix_page(x: float,y: float) -> void:
	_text(x,y+164,"音量调节",52,PAPER,HEAD,0.,true,true)
	var sound_box:=Rect2(x+392,y+140,198,48)
	var hovered:=_hit(sound_box,"sound",int(not mute))
	var shade:=ORANGE if hovered or mute else PAPER
	if hovered:_slab(sound_box.position.x,sound_box.position.y,sound_box.size.x,sound_box.size.y,Color(INK,.45))
	_key(x+424,y+164,"M",shade)
	marks.icon("muted" if mute else "audio",x+481,y+164,21,shade)
	_text(x+505,y+163,"声音关" if mute else "声音开",20,shade,HEAD)
	_text(x,y+227,"已静音，按 M 恢复声音" if mute else "调整后自动试听，按空格再次试听",19,ORANGE if mute else LIGHT)
	_line(x,y+262,x+586,y+262)
	_meter_x=x+180.
	for i:int in _mix.KEYS.size():
		var cy:=y+302.+i*63.
		var hot:=_hit(Rect2(x-8,cy-28,600,56),"mix_row",i)
		var selected:=i==_focus
		var tone:=ORANGE if selected else PAPER if hot else LIGHT
		if selected or hot:
			_slab(x-12.,cy-26.,614.,52.,Color(INK,.52 if selected else .25))
		if selected:_slab(x-12,cy-26.,7.,52.,ORANGE,3.)
		_text(x+12,cy-1,_mix.NAMES[i],22,PAPER if selected else LIGHT,HEAD if selected else BODY)
		var f:float=_mix.value[i]*.01
		var end:=_meter_x+f*METER_WIDTH
		var c:=Color(tone,.44) if mute else tone
		_plate(_meter_x,cy-2.,METER_WIDTH,4.,Color(PAPER,.22))
		_plate(_meter_x,cy-2.,f*METER_WIDTH,4.,c)
		_plate(_meter_x+METER_WIDTH*.8,cy+6.,1.6,6.,Color(PAPER,.65))
		_slab(end-5.,cy-10.,10.,20.,c,3.)
		_text(x+560,cy-1,str(_mix.value[i]),23,tone,NUM,1.)
		_text(x+566,cy,"%",16,tone)
	_line(x,y+663,x+586,y+663)
	_text(x,y+704,"↑ ↓   选择",18,LIGHT)
	_text(x+153,y+704,"A / D   调节",18,LIGHT)
	_text(x+586,y+704,"默认音量  80%",18,LIGHT,BODY,1.)
	_option(Rect2(x,y+761,235,70),"恢复默认","mix_reset",0,false,"R")
	_primary(Rect2(x+247,y+761,337,70),"完成","mix_close","ESC")

func _guide(x: float,y: float) -> void:
	_banner(x,y+68)
	_text(x,y+161,"驾驶指南",49,PAPER,HEAD,0.,false,true)
	_text(x+1370,y+154,"五人竞速率先冲线获胜，耐久耗尽退赛。单人计时挑战个人最佳。",19,LIGHT,BODY,1.)
	var controls := [
		[["加速","W","↑"],["刹车","S","↓"],["转向","A","D"],["漂移","S + A","S + D"],["氮气","SHIFT"],["主技能 / 副技能","空格","F"],["切换车手","A D","1–5"]],
		[["切换视角","C","1–4"],["按住回望","R"],["隐藏界面","H"],["暂停 / 继续","P","ESC"],["切换画质 / 声音","G","M"],["全屏","F11"],["切换赛道 / 赛制","Q E","T"]]
	]
	for i in 2:
		var a := x+741*i
		for row in 7:
			var pos := y+239+54*row
			var set_: Array = controls[i][row]
			_text(a,pos,set_[0],21,PAPER,BODY)
			var key_right := a+621
			for k in range(set_.size()-1,0,-1):
				var label: String = set_[k]
				var width := maxf(26.,HEAD.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x+14.)
				key_right -= width
				_key(key_right,pos,label,PAPER)
				key_right-=10.
			_plate(a,pos+26,624,1,RULE)
	var bottom := y+688.
	panel.draw_texture_rect(FACE[current],Rect2(x,bottom-12,118,98),false)
	_plate(x,bottom+86,118,3,ORANGE)
	var actor: Dictionary = DRIVER[current]
	var label: String = actor.name+"    /    "+actor.skill
	if actor.alt!="": label+="    ·    "+actor.alt
	_text(x+155,bottom,label,25,ORANGE,HEAD)
	for j in 2: _text(x+155,bottom+46+j*34,HINTS[current][j],20,PAPER)
	_primary(Rect2(x+1006,y+715,362,71),"返回选车","resume","ESC")

func _finish_page(x: float,y: float) -> void:
	var out: bool = race.me.out
	var title := "车辆损毁   /   退赛" if out else "计时完成" if timed else "冠军" if race.rank==1 else "第 %d 名"%int(race.rank)
	_text(x,y+168,title,54 if out else 64,PAPER,HEAD,0.,true,true)
	marks.icon(TRACK_ICON[int(wood)],x+15,y+244,31,ORANGE)
	_text(x+44,y+243,TRACK[int(wood)],23,PAPER,HEAD)
	_line(x+163,y+232,x+159,y+255,DIM,1.5)
	_text(x+181,y+243,MODE[int(timed)],20,LIGHT)
	if timed:
		_time_results(x,y+323)
	else:
		_race_results(x,y+313)
	var best := not out and record>0. and (not _previous_best or record<_previous_best)
	if record>0.:
		_text(x,y+674,"个人最佳",20,LIGHT)
		_text(x+115,y+674,_clock(record),30,PAPER,NUM)
		if best: _text(x+530,y+673,"新纪录",23,ORANGE,HEAD,1.,true,true)
	elif out:
		_text(x,y+674,"完成里程",20,LIGHT)
		_text(x+532,y+674,"%.2f KM"%(float(race.me.s)*.001),28,PAPER,NUM,1.)
	_option(Rect2(x,y+760,229,73),"重新选车","home",0,false,"ESC")
	_primary(Rect2(x+244,y+760,292,73),"再跑一局","again")

func _time_results(x: float,y: float) -> void:
	var c: Dictionary = race.me
	_text(x,y,"本次用时",19,LIGHT)
	_text(x,y+72,_clock(c.finish if c.finish else race.time),78,PAPER,NUM)
	var rows := [
		["最高时速","%d KM/H"%roundi(maxf(_peak_speed,c.v)*3.6)],
		["飞跃次数",str(c.flights)],
		["最长腾空","%.2f"%maxf(_longest_jump,c.airtime)]
	]
	for i in rows.size():
		var by := y+161+52.*i
		_plate(x,by-26,533,1,RULE)
		_text(x,by,rows[i][0],19,LIGHT)
		if i==2:
			_text(x+508,by,rows[i][1],24,PAPER,NUM,1.)
			_text(x+532,by+1,"s",18,PAPER,HEAD,1.)
		else:
			_text(x+532,by,rows[i][1],24,PAPER,NUM,1.)
	_plate(x,y+291,533,1,RULE)

func _race_results(x: float,y: float) -> void:
	_text(x+8,y,"名次",17,LIGHT)
	_text(x+83,y,"车手",17,LIGHT)
	_text(x+172,y,"载具",17,LIGHT)
	_text(x+402,y,"用时",17,LIGHT,BODY,1.)
	_text(x+523,y,"差距",17,LIGHT,BODY,1.)
	var leader_time: float = race.leaders[0].finish
	for i in race.leaders.size():
		var item: Dictionary = race.leaders[i]
		var mine: bool = item.idx==current
		var ink := INK if mine else PAPER
		var accent := INK if mine else LIGHT
		var by: float = y+54.+i*56.
		if mine:
			_slab(x-8,by-26,555,53,ORANGE,9.)
		else:
			_plate(x,by+27,534,1,RULE)
		_text(x+26,by,"%02d"%(i+1),22,ink,NUM,.5)
		_text(x+82,by-1,item.cfg.name,21,ink,HEAD)
		_text(x+172,by-1,item.cfg.vehicle,18,accent)
		if item.out:
			_text(x+402,by-1,"退赛",18,ink,HEAD,1.)
		else:
			_text(x+402,by,_clock(item.finish),22,ink,NUM,1.)
		if i==0 or item.out:
			_line(x+504,by,x+522,by,accent,2.)
		else:
			_text(x+523,by,"+%.2f"%maxf(0.,item.finish-leader_time),20,accent,NUM,1.)
