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
const PAPER := Color("fcf9ef")
const ORANGE := Color("ff702f")
const BOOST := Color("72f8e4")
const INK := Color("101c26")
const SHADE := Color(.04,.056,.066,.76)
const RULE := Color(.96,.97,.98,.23)
const DARK := Color(.005,.008,.013,.52)
const CAM := ["追车","贴地","驾驶舱","侧前方"]
const QUALITY := ["极致画质","高画质","流畅画质"]
const TRACK := ["雪岭公路","雾林速降"]
const ASSISTS := ["辅助","弱辅助","手动"]
const Album = preload("res://runtime/album.gd")
const Joy = preload("res://runtime/joy.gd")
var pad: Joy
var album: Album = Album.new()
var relay := Race.Relay.new()
const Paddock = preload("res://ui/paddock.gd")
var paddock: Paddock
const Dashboard = preload("res://ui/dashboard.gd")
var dashboard: Dashboard
var coverage
const Podium = preload("res://ui/podium.gd")
var podium: Podium
const PitStop = preload("res://ui/pit_stop.gd")
var pit: PitStop
var anim := 0.
var medals := 0
var cup_resume := false
var cup_place := 0
var crowns := 0
var discipline := 0
var assist := 0
var motion_level := 2
const Lights = Race.Run.LightRun
const HONEY := Color("ffbd53")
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
var marks: Marks
var lan_room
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
var _select_time := 0.0
var _rank_time := 0.0
var _rank := 0
var _previous_best := 0.0
var _mix
var _focus := 0
var _drag := -1
var _meter_x:=.0
const METER_WIDTH:=312.
var _top: GradientTexture2D
var _bottom: GradientTexture2D

func _ready() -> void:
	get_window().title = Marks.DISPLAY_NAME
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
	paddock = Paddock.new(self)
	dashboard = Dashboard.new(self)
	coverage = preload("res://ui/coverage.gd").new(self)
	podium = Podium.new(self)
	pit = PitStop.new(self)
	_top = _gradient(Vector2.ZERO,Vector2.DOWN,[.82,.52,0.],[0.,.36,1.])
	_bottom = _gradient(Vector2.DOWN,Vector2.ZERO,[.78,.35,0.],[0.,.43,1.])

func _gradient(a: Vector2,b: Vector2,alpha: Array,stops: Array) -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	var c := PackedColorArray()
	for opacity in alpha: c.append(Color(INK,opacity))
	g.offsets = PackedFloat32Array(stops)
	g.colors = c
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_LINEAR
	tex.fill_from = a
	tex.fill_to = b
	tex.width = 4
	tex.height = 256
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
			if stage=="race" and cmd in ["skill","alt"]: action.emit(cmd,0)
		else:
			var accept := hit!="" and hit==pressed
			pressed = ""
			if accept and cmd not in ["skill","alt","boost"]: action.emit(cmd,val)
	panel.queue_redraw()

func _page(kind: String, shown:=true) -> void:
	if stage!=kind:
		if pad: pad.stage = ""
		_drag=-1
		pressed = ""
		buttons.clear()
		panel.mouse_default_cursor_shape = Control.CURSOR_ARROW
	stage = kind
	panel.visible = shown
	if not shown: pressed = ""
	if shown: panel.queue_redraw()

func menu(idx: int, forest: bool, solo: bool, quality: int, muted: bool, best: float, events:=false) -> void:
	if idx!=current and stage=="menu": _select_time = .17
	current = idx
	wood = forest
	timed = solo
	quality_level = quality
	mute = muted
	record = best
	race = null
	remaining = 0.
	_page("events" if events else "menu")

func reel(view_hidden:=false) -> void:
	_page("reel",not view_hidden)

# Capture the right record before racing, including direct rematches and
# routes that use a different starting course from the last garage view.
func begin_run(mode: int,best: float) -> void:
	discipline = mode
	record = best
	_previous_best = best

func hud(r, cam: int, count: float, view_hidden: bool) -> void:
	discipline = r.run.mode
	if race!=r:
		dashboard.reset()
		_rank = r.rank
		_rank_time = 0.
		remaining = 0.
	race = r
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

func settings(level: int) -> void:
	quality_level = level
	_page("settings")

func mixer(settings,index: int,muted: bool) -> void:
	_mix=settings
	_focus=index
	mute=muted
	_page("mix")

func help(idx: int) -> void:
	current = idx
	_page("help")

func broadcast(r,cam: int,clock: float,offer: bool,online: bool,watching: bool,left: float,settling: bool) -> void:
	race = r
	cam_mode = cam
	coverage.clock = clock
	coverage.can_watch = offer
	coverage.live = online
	coverage.watching = watching
	coverage.settling = settling
	coverage.remaining = maxf(0.,left)
	_page("broadcast")


func results(r, best: float) -> void:
	race = r
	current = r.me.idx
	wood = r.forest
	timed = r.solo
	record = best
	podium.open(r)
	_page("results")

func flash(text: String, seconds:=1.6) -> void:
	message = text
	remaining = seconds

func _process(delta: float) -> void:
	anim += minf(.08,delta)
	if stage in ["menu","tour","closet","relay","results","lan"]: panel.queue_redraw()
	if stage=="race":
		remaining = maxf(remaining-delta,0.)
		_rank_time = maxf(_rank_time-delta,0.)
	elif stage=="menu" and _select_time>0.:
		_select_time = maxf(_select_time-delta,0.)
		panel.queue_redraw()

func _record_text() -> String:
	if discipline==Race.Run.CUP: return "%d / 20"%int(record)
	if discipline==Race.Run.FREE: return "B" if not Touch.is_touch_platform() else "RETRY"
	if discipline in [Race.Run.STYLE,Race.Run.LIGHT]: return "%d"%int(record)
	return _clock(record) if record>0. else "--:--.--"

func _won() -> bool:
	if race.relay: return race.relay.record
	if race.tour: return race.tour.record
	if race.cup: return race.cup.final and record>_previous_best
	return not race.me.out and record>0 and (_previous_best<=0 or (record>_previous_best if discipline in [Race.Run.STYLE,Race.Run.LIGHT] else record<_previous_best))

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

func _start_label() -> String:
	if discipline==Race.Run.LIGHT: return "开始追光"
	if discipline==Race.Run.CUP: return "继续决赛" if cup_resume else "出战双峰杯"
	return "开始比赛"

func _cup_route() -> String:
	return ("首站已保存   /   决赛  "+TRACK[1-int(wood)]) if cup_resume else ("首站  "+TRACK[int(wood)]+"   /   决赛  "+TRACK[1-int(wood)])

func _crown(x: float,y: float,r: float,tint: Color) -> void:
	marks.icon("crown",x,y,r*2.4,tint)

func _render() -> void:
	w = panel.size.x
	h = panel.size.y
	buttons.clear()
	match stage:
		"menu","events","tour","closet","relay": paddock.draw()
		"reel":
			var x := Touch.safe_area(panel).end.x-215.
			var y := Touch.safe_area(panel).position.y+39.
			var hot := _hit(Rect2(x,y,169,73 if Touch.is_touch_platform() else 48),"home")
			_slab(x,y,169,48,SHADE if hot else DARK)
			_key(x+19,y+24,"ESC")
			_text(x+74,y+23,"退出演示",18,ORANGE if hot else PAPER)
		"lan": lan_room.draw()
		"race":
			dashboard.draw()
			if lan_room and (race.me.finish or race.me.out):
				_text(w*.5,160,"等待其他车手完赛",28,PAPER,HEAD,.5,true,true)
		"broadcast": coverage.draw()
		"results","ranking": podium.draw()
		_: pit.draw()
	if pad: pad.highlight(self)

func _light_guide(mid: float,y: float,c: Dictionary) -> void:
	var lights: Lights = race.run.lights
	if lights.index>=lights.rows.size(): return
	var gates := lights.rows[lights.index]
	var s: float = gates[0].s
	var scale := 30. if wood else 20. if c.alt and s<race.EXIT else 12.
	var centre := 0.
	if gates.size()>1 and gates[1].u< -7.:
		scale = 8.
		centre = -4.
	_slab(mid-177,y-19,354,38,Color(INK,.76),6.)
	_text(mid-158,y-1,"%d M"%ceili(s-c.s),20,PAPER,NUM)
	var root := mid+36.
	_plate(root-115,y-1,230,2,RULE)
	for gate: Lights.Gate in gates:
		if gate.alt!=c.alt and s<race.EXIT: continue
		var xx: float = root+(gate.u-centre)*scale
		var half := lights.width(gate)*scale
		var tone := HONEY if gate.gold else BOOST
		_plate(xx-half,y-5,2*half,10,tone)
		if gate.aerial:
			_line(xx-6,y-8,xx,y-13,tone,2.5)
			_line(xx+6,y-8,xx,y-13,tone,2.5)
	var lane: float = c.u+(5. if c.alt and s>=race.EXIT else 0.)
	var car_x := root+clampf((lane-centre)*scale,-115.,115.)
	_plate(car_x-4,y-11,8,22,INK)
	_plate(car_x-2,y-10,4,20,PAPER)

func _result_title() -> String:
	if race.cup:
		if race.cup.final: return "双峰杯总冠军" if race.cup.place==1 and race.cup.totals[current]>0 else "总排名第 %d 名"%race.cup.place
		return "首站退赛" if race.me.out else "首站第 %d 名"%race.rank
	if race.run.lights: return Lights.TITLES[Lights.tier(race.run.score,race.laps)]
	var out: bool = race.me.out
	return "自由速降完成" if discipline==Race.Run.FREE else "特技挑战完成" if discipline==Race.Run.STYLE else "车辆损毁   /   退赛" if out else "计时完成" if timed else "冠军" if race.rank==1 else "第 %d 名"%int(race.rank)
