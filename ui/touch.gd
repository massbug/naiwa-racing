extends CanvasLayer
## Multi-touch driving controls for mobile/Android.
## Stays invisible and inactive on desktop unless NAIWA_TOUCH=1 is set.

const Race = preload("res://race/race.gd")
const Marks = preload("res://ui/markings.gd")
const BODY = preload("res://ui/Rally500.ttf")
const HEAD = preload("res://ui/Rally800.ttf")
const NUM = preload("res://ui/ApexDisplay.ttf")
const PAPER := Color("fffdf7")
const ORANGE := Color("ff8041")
const BOOST := Color("83e5eb")
const DANGER := Color("ff6957")
const INK := Color("101619")
const LIGHT := Color(.97,.982,.984,.84)
const RULE := Color(.96,.97,.98,.23)

var enabled := false
var active := false
var auto_throttle := true

var steer := 0.0
var throttle := false
var brake := false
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

# Active touch fingers tracked inside control zones: finger_index -> String (control id)
var _fingers: Dictionary = {}
# Cached layout rectangles updated on draw/resize
var _zones: Dictionary = {}
var _w := 1600.0
var _h := 900.0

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
	_compute_layout()
	if panel.visible:
		panel.queue_redraw()

func reset() -> void:
	_fingers.clear()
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
			_recompute_state()
		else:
			reset()
	panel.visible = active
	if active:
		_compute_layout()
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
	if panel == null:
		return
	_w = maxf(640.0, panel.size.x)
	_h = maxf(360.0, panel.size.y)
	var mx := minf(68.0, _w * 0.036)
	var my := minf(48.0, _h * 0.044)
	var steer_w := 148.0
	var steer_h := 132.0
	var gap := 18.0
	var steer_y := _h - my - steer_h

	_zones.clear()
	# Left thumb: steering pads + utility pills above
	_zones["left"] = Rect2(mx, steer_y, steer_w, steer_h)
	_zones["right"] = Rect2(mx + steer_w + gap, steer_y, steer_w, steer_h)
	_zones["auto"] = Rect2(mx, steer_y - 62.0, 152.0, 44.0)
	_zones["reverse"] = Rect2(mx + 166.0, steer_y - 62.0, 112.0, 44.0)

	# Right thumb: Brake + Gas on bottom row, Nitro + Skills above
	var pad_w := 140.0
	var pad_h := 120.0
	var right_end := _w - mx
	var bottom_y := _h - my - pad_h
	_zones["gas"] = Rect2(right_end - pad_w, bottom_y, pad_w, pad_h)
	_zones["brake"] = Rect2(right_end - pad_w * 2.0 - gap, bottom_y, pad_w, pad_h)

	var mid_h := 88.0
	var mid_y := bottom_y - gap - mid_h
	_zones["nitro"] = Rect2(right_end - pad_w, mid_y, pad_w, mid_h)
	_zones["skill"] = Rect2(right_end - pad_w * 2.0 - gap, mid_y, pad_w, mid_h)

	var cfg: Dictionary = Race.DRIVERS[current]
	if cfg.alt != "":
		_zones["alt"] = Rect2(right_end - pad_w * 2.0 - gap, mid_y - 14.0 - 70.0, pad_w, 70.0)

func _hit_zone(pos: Vector2) -> String:
	for key in _zones:
		var r: Rect2 = _zones[key]
		if r.grow(10.0).has_point(pos):
			return key
	return ""

func _to_canvas(pos: Vector2) -> Vector2:
	return panel.get_global_transform_with_canvas().affine_inverse() * pos

func _input(e: InputEvent) -> void:
	if not active:
		return
	if e is InputEventScreenTouch:
		var pos := _to_canvas(e.position)
		if e.pressed:
			var hit := _hit_zone(pos)
			if hit == "":
				return
			if hit == "auto":
				auto_throttle = not auto_throttle
				_recompute_state()
				panel.queue_redraw()
				get_viewport().set_input_as_handled()
				return
			_fingers[e.index] = hit
			if hit == "skill":
				skill_latched = true
			elif hit == "alt":
				alt_latched = true
			_recompute_state()
			panel.queue_redraw()
			get_viewport().set_input_as_handled()
		else:
			if _fingers.has(e.index):
				_fingers.erase(e.index)
				_recompute_state()
				panel.queue_redraw()
				get_viewport().set_input_as_handled()
	elif e is InputEventScreenDrag:
		if not _fingers.has(e.index):
			return
		var pos := _to_canvas(e.position)
		var prev: String = _fingers[e.index]
		var hit := _hit_zone(pos)
		# Allow smooth thumb sliding between left and right steering pads
		if prev in ["left", "right"]:
			if hit in ["left", "right"]:
				_fingers[e.index] = hit
			else:
				var left_r: Rect2 = _zones["left"]
				var right_r: Rect2 = _zones["right"]
				var mid_x := (left_r.end.x + right_r.position.x) * 0.5
				if pos.x < right_r.end.x + 80.0 and pos.y > left_r.position.y - 80.0:
					_fingers[e.index] = "left" if pos.x < mid_x else "right"
				else:
					_fingers.erase(e.index)
		elif hit != prev and hit != "auto":
			if hit != "":
				_fingers[e.index] = hit
				if hit == "skill":
					skill_latched = true
				elif hit == "alt":
					alt_latched = true
			else:
				_fingers.erase(e.index)
		_recompute_state()
		panel.queue_redraw()
		get_viewport().set_input_as_handled()

func _recompute_state() -> void:
	var left_on := false
	var right_on := false
	var gas_on := false
	var brake_on := false
	var nitro_on := false
	var sk_on := false
	var alt_on := false
	var rev_on := false
	for zone in _fingers.values():
		match zone:
			"left": left_on = true
			"right": right_on = true
			"gas": gas_on = true
			"brake": brake_on = true
			"nitro": nitro_on = true
			"skill": sk_on = true
			"alt": alt_on = true
			"reverse": rev_on = true
	steer = float(right_on) - float(left_on)
	brake = brake_on
	throttle = (auto_throttle and not brake_on) or gas_on
	nitro = nitro_on
	skill_held = sk_on
	alt_held = alt_on
	reverse = rev_on

func _is_pressed(zone: String) -> bool:
	return zone in _fingers.values()

func _slab(r: Rect2, fill: Color, border: Color, cut := 12.0) -> void:
	var pts := PackedVector2Array([
		Vector2(r.position.x, r.position.y),
		Vector2(r.end.x, r.position.y),
		Vector2(r.end.x, r.end.y - cut),
		Vector2(r.end.x - cut, r.end.y),
		Vector2(r.position.x, r.end.y),
	])
	panel.draw_colored_polygon(pts, fill)
	var outline := pts.duplicate()
	outline.append(pts[0])
	panel.draw_polyline(outline, border, 2.0, true)

func _label(cx: float, cy: float, text: String, size: int, color: Color, font: Font = HEAD) -> void:
	var w_txt := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var base := cy + (font.get_ascent(size) - font.get_descent(size)) * 0.44
	panel.draw_string(font, Vector2(cx - w_txt * 0.5, base), text, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _draw_chevron(cx: float, cy: float, dir: float, color: Color, scale := 18.0) -> void:
	var pts := PackedVector2Array([
		Vector2(cx - dir * scale * 0.45, cy - scale * 0.72),
		Vector2(cx + dir * scale * 0.55, cy),
		Vector2(cx - dir * scale * 0.45, cy + scale * 0.72),
	])
	panel.draw_polyline(pts, color, 4.5, true)

func _draw_controls() -> void:
	if not active or race == null:
		return
	var c: Dictionary = race.me
	var cfg: Dictionary = Race.DRIVERS[current]
	var busy: bool = c.jam > 0.0 or c.stun > 0.0

	# Left / Right steering
	for side in ["left", "right"]:
		var r: Rect2 = _zones[side]
		var on := _is_pressed(side)
		_slab(r, Color(ORANGE, 0.42) if on else Color(INK, 0.48), ORANGE if on else Color(PAPER, 0.34), 14.0)
		var mid := r.get_center()
		_draw_chevron(mid.x, mid.y - 8.0, -1.0 if side == "left" else 1.0, PAPER if on else LIGHT, 20.0)
		_label(mid.x, r.end.y - 26.0, "左转" if side == "left" else "右转", 17, PAPER if on else LIGHT, HEAD)

	# Auto-throttle & Reverse pills
	var auto_r: Rect2 = _zones["auto"]
	_slab(auto_r, Color(ORANGE, 0.28) if auto_throttle else Color(INK, 0.46), ORANGE if auto_throttle else Color(PAPER, 0.28), 8.0)
	_label(auto_r.get_center().x, auto_r.get_center().y, "自动油门 开" if auto_throttle else "自动油门 关", 16, PAPER if auto_throttle else LIGHT, HEAD)

	var rev_r: Rect2 = _zones["reverse"]
	var rev_on := _is_pressed("reverse")
	_slab(rev_r, Color(ORANGE, 0.38) if rev_on else Color(INK, 0.46), ORANGE if rev_on else Color(PAPER, 0.28), 8.0)
	_label(rev_r.get_center().x, rev_r.get_center().y, "回望", 16, PAPER if rev_on else LIGHT, HEAD)

	# Brake / Drift
	var brake_r: Rect2 = _zones["brake"]
	var brake_on := _is_pressed("brake")
	_slab(brake_r, Color(DANGER, 0.45) if brake_on else Color(INK, 0.48), DANGER if brake_on else Color(PAPER, 0.34), 14.0)
	_label(brake_r.get_center().x, brake_r.get_center().y - 10.0, "刹车", 24, PAPER, HEAD)
	_label(brake_r.get_center().x, brake_r.get_center().y + 22.0, "转向漂移", 14, PAPER if brake_on else LIGHT, BODY)

	# Gas
	var gas_r: Rect2 = _zones["gas"]
	var gas_on := _is_pressed("gas") or (auto_throttle and not brake_on)
	_slab(gas_r, Color(ORANGE, 0.42 if _is_pressed("gas") else 0.24) if gas_on else Color(INK, 0.48), ORANGE if gas_on else Color(PAPER, 0.34), 14.0)
	_label(gas_r.get_center().x, gas_r.get_center().y - 10.0, "加速", 24, PAPER, HEAD)
	_label(gas_r.get_center().x, gas_r.get_center().y + 22.0, "自动中" if (auto_throttle and not brake_on) else "按住", 14, PAPER if gas_on else LIGHT, BODY)

	# Nitro
	var nitro_r: Rect2 = _zones["nitro"]
	var energy := clampf(float(c.energy) * 0.01, 0.0, 1.0)
	var nitro_active: bool = _is_pressed("nitro") or c.nitro or c.boost > 0.0
	_slab(nitro_r, Color(BOOST, 0.35) if nitro_active else Color(INK, 0.52), BOOST if (nitro_active or energy > 0.15) else Color(PAPER, 0.28), 10.0)
	panel.draw_rect(Rect2(nitro_r.position.x + 8.0, nitro_r.end.y - 10.0, (nitro_r.size.x - 16.0), 4.0), RULE)
	panel.draw_rect(Rect2(nitro_r.position.x + 8.0, nitro_r.end.y - 10.0, (nitro_r.size.x - 16.0) * energy, 4.0), BOOST)
	marks.icon("bolt", nitro_r.position.x + 28.0, nitro_r.get_center().y - 4.0, 24.0, BOOST if energy > 0.05 else LIGHT)
	_label(nitro_r.get_center().x + 12.0, nitro_r.get_center().y - 6.0, "氮气", 22, PAPER if energy > 0.05 else LIGHT, HEAD)

	# Primary skill
	_draw_skill_button(_zones["skill"], cfg.skill, cfg.icon, float(c.cd), float(cfg.cd), busy, _is_pressed("skill"))

	# Secondary skill (if driver has one)
	if _zones.has("alt"):
		var alt_icon := "smoke" if current == 0 else "rope"
		_draw_skill_button(_zones["alt"], cfg.alt, alt_icon, float(c.second), float(cfg.cool), busy, _is_pressed("alt"))

func _draw_skill_button(r: Rect2, title: String, icon: String, cool: float, duration: float, busy: bool, held: bool) -> void:
	var ready := cool <= 0.0 and not busy
	var fill := clampf(1.0 - cool / maxf(0.1, duration), 0.0, 1.0)
	var bg := Color(ORANGE, 0.45) if (held and ready) else Color(INK, 0.58 if ready else 0.44)
	var bd := ORANGE if ready else Color(PAPER, 0.25)
	_slab(r, bg, bd, 10.0)
	panel.draw_rect(Rect2(r.position.x + 8.0, r.end.y - 9.0, r.size.x - 16.0, 3.5), RULE)
	panel.draw_rect(Rect2(r.position.x + 8.0, r.end.y - 9.0, (r.size.x - 16.0) * fill, 3.5), ORANGE if ready else LIGHT)
	marks.icon(icon, r.position.x + 26.0, r.get_center().y - 4.0, 24.0, ORANGE if ready else LIGHT)
	if cool > 0.0:
		_label(r.get_center().x + 14.0, r.get_center().y - 4.0, "%.1fs" % maxf(0.1, cool), 21, PAPER, NUM)
	else:
		_label(r.get_center().x + 14.0, r.get_center().y - 4.0, title, 18, PAPER if ready else LIGHT, HEAD)
