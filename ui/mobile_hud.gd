extends "res://ui/hud.gd"
## Keep the desktop artwork, telemetry and commands. Layout uses the expanded
## canvas, with the playable edge inset from cutouts and gesture bars.
var controls: Touch
var heat := 0
var _finger := -1
var _origin := Vector2.ZERO

func _pointer(e: InputEvent) -> void:
	# Only one UI gesture at a time. Driving fingers belong to the touch layer.
	if e is InputEventScreenTouch:
		if e.pressed and _finger<0:
			_finger = e.index
			_origin = e.position
		elif e.index!=_finger:
			return
		if e.canceled:
			pressed = ""
			_drag = -1
			_finger = -1
			panel.queue_redraw()
			return
		if not e.pressed:
			_finger = -1
			var delta: Vector2 = e.position-_origin
			if stage=="menu" and pressed.begins_with("car") and absf(delta.x)>72. and absf(delta.y)<90.:
				pressed = ""
				action.emit("car",ORDER[posmod(ORDER.find(current)-signi(int(delta.x)),5)])
				return
		var click := InputEventMouseButton.new()
		click.position = e.position
		click.button_index = MOUSE_BUTTON_LEFT
		click.pressed = e.pressed
		super._pointer(click)
	elif e is InputEventScreenDrag and e.index==_finger:
		var motion := InputEventMouseMotion.new()
		motion.position = e.position
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		super._pointer(motion)
	elif e.device!=InputEvent.DEVICE_ID_EMULATION and _finger<0:
		super._pointer(e)

func _page(kind: String,shown:=true) -> void:
	if stage!=kind or not shown: _finger = -1
	super._page(kind,shown)
