extends RefCounted
## Limit unnecessary rendering before trading detail for thermal headroom.
## Android API 29+ reports thermal severity, not a device-specific Celsius value.
var power
var severity := 0
var next_poll := 0
var cooler_since := -1
var cap := 0
var resolution := 1.
var mode := 1
var active := false

func setup() -> void:
	active = OS.has_feature("mobile") and DisplayServer.get_name()!="headless" and Engine.get_write_movie_path().is_empty()
	if not active or not Engine.has_singleton("AndroidRuntime"): return
	var android = Engine.get_singleton("AndroidRuntime")
	var wrapper = Engine.get_singleton("JavaClassWrapper")
	if not android or not wrapper: return
	var version = wrapper.wrap("android.os.Build$VERSION")
	if version and version.SDK_INT>=29:
		power = android.getApplicationContext().getSystemService("power")

func sample(status: int,now: int) -> void:
	# Respond immediately to heat. Wait before restoring a higher budget.
	if status>=severity:
		severity = status
		cooler_since = -1
	elif cooler_since<0:
		cooler_since = now
	elif now-cooler_since>=15000:
		severity = maxi(status,severity-1)
		cooler_since = -1

func plan(state: String,dialog: String) -> void:
	cap = 30 if mode==0 else 60
	resolution = .91 if mode==0 else 1.
	if severity>=2:
		cap = mini(cap,45)
		resolution = minf(resolution,.94 if mode==2 else .90)
	if severity>=3:
		cap = 30
		resolution = .83
	if state=="menu" or state=="reel":
		cap = 24 if mode==0 or severity>=2 else 30
	if not dialog.is_empty() or state=="results": cap = 15
	if severity>=4: cap = 15

func update(state: String,dialog: String,preset: int) -> void:
	var now := Time.get_ticks_msec()
	if power and now>=next_poll:
		next_poll = now+2000
		sample(power.getCurrentThermalStatus(),now)
	mode = preset
	plan(state,dialog)
	if Engine.max_fps!=cap: Engine.max_fps = cap
