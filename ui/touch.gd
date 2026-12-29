extends CanvasLayer
## Multi-touch driving controls for mobile/Android.
## Stays invisible and inactive on desktop unless NAIWA_TOUCH=1 is set.

const Race = preload("res://race/race.gd")
const Marks = preload("res://ui/markings.gd")
const PAPER := Color("fcf9ef")
const ORANGE := Color("ff702f")
const BOOST := Color("72f8e4")
const DANGER := Color("ff6957")
const INK := Color("101c26")
const LIGHT := Color(.97,.982,.984,.84)
const RULE := Color(.96,.97,.98,.23)

var enabled := false
var active := false
var auto_throttle := true

var pitch := 0.0
var steer := 0.0
var throttle := false
var brake := false
var brake_cancelled := false
var nitro := false
var skill_held := false
var alt_held := false
var skill_latched := false
var alt_latched := false
var reverse := false

var panel: Control
var marks: Marks
var race
var current := 1
var countdown := 0.

# A finger owns one control until release. Steering keeps capture outside the disc.
var _fingers: Dictionary = {}
var _zones: Dictionary = {}
var _icons: Dictionary = {}
var _knob := Vector2.ZERO
var _look_area := Rect2()
var _look_origin := Vector2.ZERO
var look := Vector2.ZERO
var _cooling := {}
var _flash_until := {}
var sensitivity := 1
var button_size := 1
var performance := 1

static func safe_area(view: Control) -> Rect2:
	var full := Rect2(Vector2.ZERO,view.size)
	if not (OS.has_feature("android") or OS.has_feature("ios")):
		return full
	var native := Rect2(DisplayServer.get_display_safe_area())
	var window := Vector2(view.get_window().size)
	if not native.has_area() or window.x<=0 or window.y<=0:
		return full
	var ratio := view.size/window
	var safe := full.intersection(Rect2(native.position*ratio,native.size*ratio))
	# Orientation can change a frame before the OS reports the new insets.
	return safe if safe.size.x>view.size.x*.8 and safe.size.y>view.size.y*.8 else full

func read(cfg: ConfigFile) -> void:
	performance = clampi(cfg.get_value("touch","performance",1),0,2)
	auto_throttle = cfg.get_value("touch","auto",true)
	sensitivity = clampi(cfg.get_value("touch","sensitivity",1),0,2)
	button_size = clampi(cfg.get_value("touch","size",1),0,2)

func store_in(cfg: ConfigFile) -> void:
	cfg.set_value("touch","performance",performance)
	cfg.set_value("touch","auto",auto_throttle)
	cfg.set_value("touch","sensitivity",sensitivity)
	cfg.set_value("touch","size",button_size)

static func is_touch_platform() -> bool:
	return OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile") or OS.get_environment("NAIWA_TOUCH") == "1"

func _ready() -> void:
	enabled = is_touch_platform()
	layer = 25
	process_mode = Node.PROCESS_MODE_ALWAYS
	panel = Control.new()
	add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.draw.connect(_draw_controls)
	panel.resized.connect(_on_resized)
	marks = Marks.new(panel)
	panel.visible = false

func _on_resized() -> void:
	reset()
	if panel.visible:
		_compute_layout()
		_recompute_state()
		panel.queue_redraw()

func reset() -> void:
	brake_cancelled = brake
	_fingers.clear()
	look = Vector2.ZERO
	_cooling.clear()
	_flash_until.clear()
	_knob = Vector2.ZERO
	pitch = 0.0
	steer = 0.0
	throttle = false
	brake = false
	nitro = false
	skill_held = false
	alt_held = false
	skill_latched = false
	alt_latched = false
	reverse = false

func set_active(show: bool, r = null) -> void:
	var want := enabled and show and r != null
	race = r
	if r != null:
		current = r.me.idx
	if want != active:
		active = want
		if active:
			_compute_layout()
			_recompute_state()
		else:
			reset()
	panel.visible = active
	if active:
		panel.queue_redraw()

func consume_skill() -> bool:
	var v := skill_latched or skill_held
	skill_latched = false
	return v

func consume_alt() -> bool:
	var v := alt_latched or alt_held
	alt_latched = false
	return v

func _compute_layout() -> void:
	_layout(safe_area(panel))

# The preview uses the selected event in the garage, and the actual run when paused.
static func icons_for(driver: int,mode: int,game=null) -> Dictionary:
	var icons := {"reverse":"mirror","nitro":"bolt","brake":"brake","gas":"gas"}
	if mode==Race.Run.FREE:
		icons.skill = "restart"
	elif mode==Race.Run.LIGHT:
		icons.skill = "finish"
	elif game and game.solo and game.caps:
		icons.skill = "magnet"
	else:
		icons.skill = Race.DRIVERS[driver].icon
		if Race.DRIVERS[driver].alt!="": icons.alt = "cloud" if driver==0 else "rope"
	return icons

func _layout(area: Rect2) -> void:
	_icons = icons_for(current,race.run.mode if race else Race.Run.CLASSIC,race)
	if race and race.tutorial: _icons.erase("alt")
	_zones = zones_for(area,current,_icons.has("alt"))
	_look_area = Rect2(area.position+Vector2(area.size.x*.52,156.),Vector2(area.size.x*.48-28.,area.size.y*.65-156.))

func zones_for(area: Rect2,driver: int,extra: bool) -> Dictionary:
	var zones := {}
	var unit: float = [0.90,1.0,1.14][button_size]
	var bottom := area.end.y - 46.
	var edge := area.end.x - 52.
	var radius := 149.*unit
	var center := Vector2(area.position.x + 76.+radius,bottom-radius-12.)
	_disc(zones,"stick",center,radius)
	_disc(zones,"reverse",center+Vector2(-103.,-226.)*unit,54.*unit)

	# Identical reach for the three core actions on both throttle presets.
	var corner := Vector2(edge,bottom)
	_disc(zones,"brake",corner-Vector2(315.,102.)*unit,84.*unit)
	if not auto_throttle: _disc(zones,"gas",corner-Vector2(84.,78.)*unit,79.*unit)
	_disc(zones,"nitro",corner-Vector2(166.,241.)*unit,85.*unit)
	# Lift both skills together without moving the pedals or covering the
	# tour and relay panels on shorter screens with large buttons.
	var skill_center := corner-Vector2(83.,417.)*unit
	var lift := 24.*unit
	if race and race.course:
		var hud_bottom := area.position.y+(292. if race.relay else 250.)
		lift = clampf(skill_center.y-75.*unit-hud_bottom,0.,lift)
	skill_center.y -= lift
	_disc(zones,"skill",skill_center,75.*unit)
	if extra and Race.DRIVERS[driver].alt!="":
		_disc(zones,"alt",skill_center+Vector2(-168.,10.)*unit,68.*unit)

	return zones

func _disc(zones: Dictionary,key: String,center: Vector2,radius: float) -> void:
	var half := Vector2.ONE*radius
	zones[key] = Rect2(center-half,half*2.)

func _inside(key: String,pos: Vector2,margin: float) -> bool:
	var disc: Rect2 = _zones[key]
	return disc.get_center().distance_to(pos)<=disc.size.x*.5+margin

func _hit_zone(pos: Vector2) -> String:
	for key in _zones:
		if key=="skill" and race and race.tutorial and race.tutorial.step!=Race.Tutorial.SKILL: continue
		if _inside(key,pos,12. if key=="stick" else 7.):
			return key
	return ""

func _move_stick(pos: Vector2) -> void:
	var rect: Rect2 = _zones.stick
	var offset := (pos-rect.get_center())/(rect.size.x*.35)
	_knob = offset.limit_length()
	pitch = signf(offset.y)*smoothstep(.14,.95,absf(offset.y))
	# Vertical movement follows the thumb but cannot weaken a deliberate turn.
	var x := clampf((absf(offset.x)-.08)/.92,0.,1.)
	var curve: float = [.75,.45,.12][sensitivity]
	steer = signf(offset.x)*lerpf(x,x*x,curve)

# Shape the thumb axis before networking. The host uses the same tyre
# physics and charge thresholds for every controller.
func driving_steer() -> float:
	if not brake or not race or race.me.air or race.me.charging: return steer
	var c: Dictionary = race.me
	if c.drift<=0. and Race.Flight.can_charge(c) and absf(steer)<.42: return steer
	var axis := absf(steer)
	if axis<.08: return 0.
	var aim := minf(1.,axis+.105*sin(PI*axis))
	if c.drift>0 and steer*c.drift_dir>0.:
		aim *= 1.-.38*smoothstep(.34,.84,c.strain)
	return signf(steer)*aim

func _input(e: InputEvent) -> void:
	if not active or not (e is InputEventScreenTouch or e is InputEventScreenDrag):
		return
	var pos: Vector2 = panel.get_global_transform_with_canvas().affine_inverse()*e.position
	if e is InputEventScreenTouch and e.pressed and not e.canceled:
		var hit := _hit_zone(pos)
		if hit.is_empty() and _look_area.has_point(pos) and not _is_pressed("look"):
			hit = "look"
			_look_origin = pos
		if hit.is_empty() or _is_pressed(hit):
			return
		_fingers[e.index] = hit
		if hit=="stick": _move_stick(pos)
		if hit=="skill": skill_latched = true
		if hit=="alt": alt_latched = true
	elif not _fingers.has(e.index):
		return
	elif e is InputEventScreenDrag:
		if _fingers[e.index]=="stick":
			_move_stick(pos)
		elif _fingers[e.index]=="look":
			var drag := pos-_look_origin
			look = Vector2(clampf(drag.x/370.,-1.,1.),clampf(drag.y/260.,-1.,1.)) if drag.length()>9. else Vector2.ZERO
		elif not _inside(_fingers[e.index],pos,38.):
			if _fingers[e.index]=="brake": brake_cancelled = true
			_fingers.erase(e.index)
	else:
		var hit: String = _fingers[e.index]
		_fingers.erase(e.index)
		if hit=="look":look = Vector2.ZERO
		if hit=="stick":
			_knob = Vector2.ZERO
			pitch = 0.0
			steer = 0.
		if e.canceled:
			if hit=="brake": brake_cancelled = true
			if hit=="skill": skill_latched = false
			if hit=="alt": alt_latched = false
	_recompute_state()
	panel.queue_redraw()
	get_viewport().set_input_as_handled()

func consume_cancel() -> bool:
	var value := brake_cancelled
	brake_cancelled = false
	return value

func cancel_look() -> void:
	look = Vector2.ZERO
	for index in _fingers.keys():
		if _fingers[index]=="look": _fingers.erase(index)

func _recompute_state() -> void:
	brake = _is_pressed("brake")
	throttle = not brake and (auto_throttle or _is_pressed("gas"))
	nitro = _is_pressed("nitro")
	skill_held = _is_pressed("skill")
	alt_held = _is_pressed("alt")
	reverse = _is_pressed("reverse")

func _is_pressed(zone: String) -> bool:
	return zone in _fingers.values()

func _draw_controls() -> void:
	if not active or race==null: return
	var c: Dictionary = race.me
	var cfg: Dictionary = Race.DRIVERS[current]
	var disc: Rect2 = _zones.stick
	var center := disc.get_center()
	var radius := disc.size.x*.5
	var held := _is_pressed("stick")
	if race.tutorial:
		var lesson: Race.Tutorial = race.tutorial
		if lesson.step==Race.Tutorial.DONE: return
		var target: String = Race.Tutorial.CONTROL[lesson.step]
		if _zones.has(target):
			var zone: Rect2 = _zones[target]
			var pulse := .5+.5*sin(Time.get_ticks_msec()*.006)
			panel.draw_arc(zone.get_center(),zone.size.x*.5+9.+pulse*5.,0.,TAU,96,Color(BOOST,.92-.32*pulse),6.,true)
	panel.draw_circle(center,radius,Color(INK,.36),true,-1.,true)
	panel.draw_arc(center,radius,0.,TAU,96,ORANGE if held else Color(PAPER,.55),3.,true)
	var knob := center+_knob*radius*.68
	panel.draw_circle(knob,radius*.34,ORANGE if held else Color(PAPER,.43),true,-1.,true)
	panel.draw_arc(knob,radius*.34,0.,TAU,48,PAPER,2.,true)
	_button("reverse")
	var zone: bool = c.charging or (c.pop==0 and Race.Flight.can_charge(c))
	var progress: float = c.charge if zone else Race.Handling.progress(c)
	_button("brake",ORANGE if progress>0. else PAPER,progress if progress>0. else -1.)
	if _zones.has("gas"): _button("gas")
	var ready: bool = race.caps and c.foam==Race.Caps.FULL
	var energy: float = 1. if ready else c.overdrive/c.can_time if c.overdrive>0. else c.energy*.01
	var launch := countdown>0. and countdown<=.72
	_button("nitro",DANGER if c.nitro_empty else BOOST,energy,ready or launch)
	if race.tutorial and race.tutorial.step!=Race.Tutorial.SKILL: return
	if race.run.mode==Race.Run.FREE:
		_button("skill")
	elif race.run.lights:
		var lights = race.run.lights
		if lights.index>=lights.rows.size(): return
		_button("skill",BOOST,minf(1.,c.energy/Race.Run.LightRun.COST),lights.widened,c.energy<Race.Run.LightRun.COST)
	elif race.solo and race.caps:
		_skill("skill",c.cd,c.magnet_cd,c.energy<25.,c.magnet>0.)
	else:
		var busy: bool = c.jam>0. or c.stun>0. or c.crash>0.
		_skill("skill",c.cd,cfg.cd,busy)
		if _zones.has("alt"): _skill("alt",c.second,cfg.cool,busy)

# Rings carry charge and cooldown even when a button is held. Never move its hit region.
func _button(key: String,accent:=PAPER,progress:=-1.,charged:=false,disabled:=false) -> void:
	var box: Rect2 = _zones[key]
	var center := box.get_center()
	var on := _is_pressed(key)
	var radius := box.size.x*(.47 if on else .5)
	var base := Color("0a1a29",.58)
	var bright := on or charged
	var fill := ORANGE if on else BOOST if charged else base
	var ink := INK if bright else Color(PAPER,.42) if disabled else accent
	if countdown>0. and key!="nitro":
		fill.a *= .65
		ink.a *= .66
	panel.draw_circle(center,radius,fill,true,-1.,true)
	panel.draw_arc(center,radius,0.,TAU,80,Color(accent,.44),2.4,true)
	if progress>0.:
		panel.draw_arc(center,radius-1.,-PI*.5,-PI*.5+TAU*minf(progress,1.),80,INK if bright else accent,5.5,true)
	var pulse: float = (_flash_until.get(key,0.)-race.time)/.32
	if pulse>0. or charged:
		panel.draw_arc(center,radius+6.,0.,TAU,80,Color(BOOST,pulse if pulse>0. else .5+.25*sin(race.time*6.)),4.,true)
	marks.icon(_icons[key],center.x,center.y,radius*(1.16 if key in ["nitro","reverse"] else 1.10),ink)
	if disabled and on: panel.draw_line(center-Vector2(.45,-.45)*radius,center+Vector2(.45,-.45)*radius,DANGER,5.,true)

func _skill(key: String,cool: float,duration: float,busy: bool,charged:=false) -> void:
	var ready := cool<=0. and not busy
	if ready and _cooling.get(key,false): _flash_until[key] = race.time+.32
	_cooling[key] = not ready
	var progress := clampf(1.-cool/maxf(.01,duration),0.,1.) if cool>0. else -1.
	_button(key,BOOST if cool>0. else PAPER,progress,charged,not ready)
