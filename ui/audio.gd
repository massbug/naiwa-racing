extends Node
## Vehicle and surface sound are separate. The race supplies position, contact
## state and event timing. The mixer interpolates gains and pitch continuously,
## even across a pause, a camera cut, or a change of road surface.

const Bank = preload("res://ui/sound_bank.gd")
const Track = preload("res://race/track.gd")
const LOOPS := ["alpine","grove","tarmac","gravel","timber","spray","powder","ice","scrub",
	"load","coast","wind","pressure","collar","surge","falls","rill",
	"tin","skiff","cart","latex","chair"]
enum { ALPS, FOREST, ROAD, MUD, WOOD, WATER, POWDER, ICE, SLIDE, LOAD, COAST, WIND,
	PRESSURE, COLLAR, BOOST, FALLS, CREEK, CAR }
const BODY_GAIN := [.151,.158,.124,.15,.153]
const WHEEL_RATE := [1.05,.93,1.23,.87,1.02]
# Camera changes redistribute energy and perspective. The unshielded trailing
# camera hears brighter air. The seat hears more body, low pressure and cloth.
const CHASSIS_MIX := [1.,.791,1.139,.89]
const CONTACT_MIX := [1.,1.23,.926,.86]
const WIND_MIX := [1.,.812,.493,1.121]
const BUFFET_MIX := [.78,.92,1.36,.74]
const MAX_VOICES := 24
const FLEX := [["flex_tin0","flex_tin1"],["flex_skiff0","flex_skiff1"],
	["flex_cart0","flex_cart1"],["flex_latex0","flex_latex1"],["flex_chair0","flex_chair1"]]

var _water_pan := AudioEffectPanner.new()
var _pan_spray := 0.
var _water_tail := 0.
var _board := false
var _snow := 0.
var _ice := false
var _collar := 0.
var _throttle := 0.
var _acceleration := 0.
var _resist := 0.
var _roughness := 0.
var _recovery := 0.
var _duck := 0.
var _airborne := 0.
var _falling := 0.
var _charging := false
var _last_hub := Vector4.ZERO
var _last_contact := .0
var _next_shock := 0.
var _next_grain := 0.
var _next_tree := 0.
var _next_scuff := 0.
var _pull_time := 0.
var _next_portal := 0.
var _gust := 1.
# The route baker records the flags it could actually anchor on each verge.
# Space rather than a metronome drives all three channels of the fly-by.
var _gates:Array=JSON.parse_string(FileAccess.get_file_as_string("res://landscape/features/wind.json"))
var _post := 0
var _rush := 0.
var _shift := 0.
var _last_launch := PackedFloat32Array([-1.,-1.,-1.,-1.,-1.])
var _next_voice := 0
var _last_variant: Dictionary = {}
var _remaining: Dictionary = {}
var _variation_rng := RandomNumberGenerator.new()
var _last_boost := PackedFloat32Array([-1.,-1.,-1.,-1.,-1.])
var muted := false
var levels:=preload("res://ui/levels.gd").new()
var _audition: AudioStreamPlayer
var _audition_time:=.0
var _audition_peak:=.0
var _audition_channel:=-1
var beds: Array[AudioStreamPlayer] = []
var voices: Array[AudioStreamPlayer] = []
var _fading: Array[AudioStreamPlayer] = []
var _target := PackedFloat32Array()
var _rate := PackedFloat32Array()
var _gains := PackedFloat32Array()
var _buses: Array[StringName] = []
var _master: StringName
var _score: StringName
var _score_tone := AudioEffectLowPassFilter.new()
var _score_dip := 0.
var _hang := 0.
var _field: StringName
var _left: StringName
var _right: StringName
var _pans: Array[AudioEffectPanner] = []
var _pan_target := PackedFloat32Array([0.,0.,0.,0.,0.])
var _air_pan := AudioEffectPanner.new()
var _reverb := AudioEffectReverb.new()
var _echo := AudioEffectDelay.new()
var _tone := AudioEffectLowPassFilter.new()
var _rng := RandomNumberGenerator.new()
var _previous := PackedFloat32Array([INF,INF,INF,INF,INF])
var _passes := PackedFloat32Array([0.,0.,0.,0.,0.])
var _last_driver := -1
var _last_lap := 1
var _pass_accent := -1.
var _last_time := -1.
var _by_edge := false
var _next_brush := 0.
var _next_splash := 0.
var _wet := 0.
var _ground := 1.
var _surface := 0.
var _trees := 0.
var _approach := 0.
var _drift_load := 0.
var _skid := 0.
var _cave_target := 0.
var _cave := 0.
var _air_side := 0.
var _falls := 0.
var _stream := 0.
var _tunnel := 0.
var _view := 0
var _draft := 0.
var _last_spray := PackedFloat32Array([-1.,-1.,-1.,-1.,-1.])

func _bus(label: String,parent_bus: StringName,effect: AudioEffect=null) -> StringName:
	var bus := StringName("Naiwa_%d_%s"%[get_instance_id(),label])
	var n := AudioServer.bus_count
	AudioServer.add_bus()
	AudioServer.set_bus_name(n,bus)
	AudioServer.set_bus_send(n,parent_bus)
	if effect: AudioServer.add_bus_effect(n,effect)
	_buses.append(bus)
	return bus

func _mixer() -> void:
	# Keep the game's effects, mute and limiter isolated from the editor and
	# any host project's Master bus. Children are removed in reverse order.
	var limit := AudioEffectHardLimiter.new()
	limit.ceiling_db = -2.4
	limit.release = .141
	_master = _bus("Mix",&"Master",limit)
	# Filter only the record. Neither UI clicks nor the course reflections
	# should pass through a sweep on a long jump or pause.
	_score_tone.cutoff_hz = 19000.
	_score_tone.resonance = .5
	_score = _bus("Music",_master,_score_tone)
	_tone.cutoff_hz = 17600.
	_tone.resonance = .48
	_field = _bus("Course",_master,_tone)
	var bus_idx := AudioServer.get_bus_index(_field)
	# Reserve peak headroom where water, tyre and body sum during a landing.
	# UI and count-in stay on the dry bus.
	AudioServer.set_bus_volume_db(bus_idx,-4.)
	_echo.tap1_delay_ms = 48.
	_echo.tap2_delay_ms = 103.
	_echo.tap1_level_db = -60.
	_echo.tap2_level_db = -60.
	_echo.tap1_pan = -.48
	_echo.tap2_pan = .56
	_echo.feedback_active = false
	AudioServer.add_bus_effect(bus_idx,_echo)
	_reverb.predelay_msec = 26.
	_reverb.predelay_feedback = .18
	_reverb.room_size = .81
	_reverb.damping = .52
	_reverb.spread = .94
	_reverb.hipass = .23
	_reverb.dry = 1.
	_reverb.wet = .035
	AudioServer.add_bus_effect(bus_idx,_reverb)
	var left_pan := AudioEffectPanner.new()
	left_pan.pan = -.62
	var right_pan := AudioEffectPanner.new()
	right_pan.pan = .62
	_left = _bus("Left",_field,left_pan)
	_right = _bus("Right",_field,right_pan)
	var spray_bus := _bus("Spray",_field,_water_pan)
	var wind_bus := _bus("Air",_field,_air_pan)
	for i in LOOPS.size():
		var channel := _field
		if i==WATER:
			channel = spray_bus
		elif i==WIND or i==PRESSURE or i==COLLAR:
			channel = wind_bus
		elif i==FALLS:
			channel = _right
		elif i>=CAR:
			var panner := AudioEffectPanner.new()
			channel = _bus(LOOPS[i],_field,panner)
			_pans.append(panner)
		var player := _player(channel)
		player.stream = Bank.LOOPS[LOOPS[i]]
		beds.append(player)

func _player(channel: StringName) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = channel
	p.volume_db = -80.
	add_child(p)
	return p

func _ready() -> void:
	# Silent automated rendering needs no playback, but Godot's Movie Writer
	# also uses the Dummy driver and must receive the complete game mix.
	if AudioServer.get_driver_name()=="Dummy" and Engine.get_write_movie_path().is_empty():
		set_process(false)
		return
	_setup_audio()

func _setup_audio() -> void:
	_rng.seed = 568167
	_variation_rng.seed = 271093
	_mixer()
	_audition=_player(_master)
	for i in MAX_VOICES: voices.append(_player(_field))
	_target.resize(beds.size())
	_gains.resize(beds.size())
	_rate.resize(beds.size())
	_rate.fill(1.)
	if muted: toggle(true)

func toggle(value: bool) -> void:
	muted = value
	if _buses.is_empty(): return
	AudioServer.set_bus_mute(AudioServer.get_bus_index(_master),muted)
	if muted:
		_score_dip = 0.
		_hang = 0.
		_fading.clear()
		end_audition()
		for voice in voices: voice.stop()
		for player in beds:
			player.stop()
			player.volume_db = -80.
		_gains.fill(0.)

func _take(clip: String) -> String:
	if not Bank.VARIANTS.has(clip): return clip
	var choices: Array = Bank.VARIANTS[clip]
	# Use every take before refilling, with no immediate repeat at the
	# boundary. Keep this independent of spatial jitter and suspension.
	var full := (1 << choices.size()) - 1
	var left: int = _remaining.get(clip, full)
	if left==0: left=full
	var eligible := left
	if left==full and _last_variant.has(clip):
		eligible &= ~(1 << int(_last_variant[clip]))
	var count := 0
	for i in choices.size(): count += (eligible >> i) & 1
	var pick := _variation_rng.randi_range(1, count)
	for i in choices.size():
		if (eligible & (1 << i))==0: continue
		pick -= 1
		if pick==0:
			_last_variant[clip] = i
			_remaining[clip] = left & ~(1 << i)
			return choices[i]
	return clip

func _play(clip: String,volume: float,rate:=1.,side:=0.,dry:=false) -> void:
	volume *= levels.one_shot(clip)
	if muted or volume<.009 or voices.is_empty(): return
	# Reuse a bounded voice pool. Preserve the stronger impacts if several
	# rivals all hit an interaction on the same simulation step.
	# Use a rolling search for a free voice. Query the audio server for
	# playback position only if all 24 voices are actually occupied.
	var slot := -1
	for offset in MAX_VOICES:
		var id := (_next_voice+offset)%MAX_VOICES
		if not voices[id].playing:
			slot = id
			break
	if slot<0:
		var quietest := volume
		for id in MAX_VOICES:
			var voice := voices[id]
			var remaining := 1.-voice.get_playback_position()/maxf(.03,voice.stream.get_length())
			var weight := voice.volume_linear*remaining
			if weight<quietest:
				quietest = weight
				slot = id
		if slot<0: return
	_next_voice = (slot+1)%MAX_VOICES
	var chosen := voices[slot]
	_fading.erase(chosen)
	chosen.stop()
	# Route and prioritize the event before choosing its recording.
	chosen.stream = Bank.CUES[_take(clip)]
	chosen.bus = _master if dry else _left if side<-.32 else _right if side>.32 else _field
	chosen.pitch_scale = clampf(rate,.5,1.8)
	chosen.volume_linear = volume
	chosen.play()

func car_select(driver:int) -> void:
	cue("select")
	_play(FLEX[driver][0],.169,_rng.randf_range(.95,1.03),.11,true)

func course_select(forest:bool) -> void:
	# The dry selector locates the cut, followed by a short natural tail
	# from the destination surface. The rest is a continuous bed crossfade.
	_play("select",.184,1.07 if forest else .94,0.,true)
	_play("leaves" if forest else "pass",.247 if forest else .19,.94 if forest else 1.13,0.,true)

func cue(kind: String) -> void:
	match kind:
		"select","click": _play("select",.27,_rng.randf_range(.97,1.04),0.,true)
		"start": _play("start",.43,1.,0.,true)
		"count": _play("count",.38,1.,0.,true)
		"go": _play("go",.37,1.,0.,true)
		"line","finish": _play("line",.43,1.,0.,true)
		"fork","hint": _play("select",.27,.745,0.,true)
		"pair": _play("burst",.44)
		"land": _play("land_dirt" if _surface>.5 else "land_asphalt",.55)
		"out","blast": _play("retire_"+LOOPS[CAR+maxi(0,_last_driver)],.83)
		_:
			if Bank.CUES.has(kind): _play(kind,.37)

func event(kind: String,c: Dictionary,info,game) -> void:
	if muted or beds.is_empty(): return
	var me: Dictionary = game.me
	if c.alt!=me.alt and not game.exhibition: return
	var dx: float = c.u-me.u
	var dz: float = c.s-me.s
	if kind=="splash":
		dx = info.u-me.u
		dz = info.s-me.s
	var d := sqrt(dx*dx+dz*dz)
	var side := clampf(dx/maxf(1.3,absf(dz)*.43),-1.,1.)
	var amp := 1.
	if c.bot or kind=="splash":
		amp = (1. if game.exhibition else .615)/(1.+d*(.042 if game.exhibition else .152))
	var pitch := _rng.randf_range(.922,1.086)
	match kind:
		"go","line","fork","hint":
			if not c.bot:
				cue(kind)
				if not game.exhibition and game.run.mode in [game.Run.CLASSIC,game.Run.LIGHT,game.Run.CUP]:
					if kind=="go":
						_play("applause",.101,.94)
						_play("ratchet",.42,.92,0.,true)
						_play("slam",.36,1.15,0.,true)
					if kind=="line": _play("cheer",.189 if game.rank==1 else .147,1.04)
		"lap":
			if not c.bot:
				_accent("split",.44)
				_play("split",.61,1.08,0.,true)
		"cap":
			if not c.bot:
				if info.star or c.string_n==3:
					_play("ratchet",.28,1.42,0.,true)
				if info.star: _play("star_pick",.164,.98+.05*float(c.timing),0.,true)
				else: _play("cap_pick",.137 if c.string_n<3 else .176,.856+.145*float(c.string_n),0.,true)
		"pop","rocket":
			_play("fizz_open",amp*(.14 if c.bot else .234),pitch,side,not c.bot)
		"orange","smash":
			_play("citrus",amp*.48,.83 if kind=="orange" else 1.15,side)
		"magnet":
			_play("pull_tab",.221,1.,0.,true)
		"light":
			_play("select",.115 if info.gold else .082,(1.25 if info.gold else .88)+.043*(game.run.lights.streak%4))
		"pass":
			# The ordinary fly-by stays spatial. Accent a confirmed rank gain.
			if not c.bot and (game.time<_pass_accent or game.time-_pass_accent>1.2):
				_pass_accent=game.time
				_play("aircut",.34,1.39,0.,true)
				_accent("aircut",.19)
		"bump","tumble","snow":
			var volume := amp*(.28 if kind=="bump" else .48)
			_flex(c.idx,volume,side)
			_play("snow_hit" if kind=="snow" else "wall" if kind=="tumble" else "hit",volume*.74,pitch/sqrt(c.spec.mass),side)
		"save":
			if not c.bot: _play("draft",.22,pitch)
		"land":
			if not c.bot and c.landing==3: _play("drift_release",.36,1.12+.037*game.run.combo,side)
			var dirt: bool = game.forest or (c.s>490. and c.s<1173. and not c.alt)
			var force := smoothstep(3.,21.,c.impact)
			var weight := lerpf(.325,.73,force)*clampf(sqrt(c.spec.mass)*c.cushion,.66,1.21)
			if not c.bot:
				_duck = .35+.48*force
				_recovery = force
				if force>.13 and not c.bounce: _play("rebound",.46*force,1.23-.27*force,0.,true)
			_flex(c.idx,amp*(.168+.204*force),side)
			var landing := "land_dirt" if dirt else "land_asphalt"
			if c.surface in ["snow","powder"]: landing = "snow_hit"
			elif c.surface=="timber" or c.get("timber",false): landing = "bridge"
			if not c.bot: _accent(landing,.14+.32*force)
			_play(landing,amp*weight,pitch*(1.052-.115*force),side)
			if c.get("wetness",0.)>.34: _play("splash",amp*.41,pitch,side)
		"wall":
			if not c.bot:
				side = signf(c.u)
				_duck = .47
				_accent("wall",.32)
				_play("slam",.37,pitch,side)
			_play("wall",amp*.527,pitch,side)
			_flex(c.idx,amp*.209,-side)
		"hit":
			if not c.bot:
				_duck = .61
				_accent("hit",.39)
				_play("strike",.51,pitch,0.,true)
			_play("hit",amp*.57,pitch,side)
			_flex(c.idx,amp*.32,side)
		"out":
			_play("retire_"+LOOPS[CAR+int(c.idx)],amp*(.784 if c.idx==3 else .915),1.,side)
		"gate":
			_play("gate",amp*.845,pitch,side)
		"boost":
			# Strips already raise the continuous surge layer. Only a
			# deliberate ignition gets an attack, even after an airborne gap.
			# Bots feather the throttle on rough ground. Their engine and
			# pass-by layers already convey changes in speed.
			if c.bot or (game.time-_last_boost[c.idx]<.75 and game.time>=_last_boost[c.idx]): return
			_last_boost[c.idx] = game.time
			_accent("boost",.35)
			_play("afterburn",.38,1.22,0.,true)
			_play("boost",amp*.33,pitch,side)
		"drift_stage":
			if not c.bot: _play("scuff",.12+.028*int(info),.86+.19*int(info),c.drift_dir*.32)
		"drift":
			if not c.bot:
				_accent("drift_release",.14+.07*c.release_tier)
				_play("aircut",.15+.095*c.release_tier,1.48-.12*c.release_tier,c.drift_dir*.51)
			_play("drift_release",amp*(.28+.054*c.release_tier),.84+.115*c.release_tier,side)
			if c.release_tier==3: _play("boost",amp*.156,1.21,side)
		"fly":
			# A rebound leaves the suspension, not another ramp.
			var rebound: bool = c.bounce
			var lift := smoothstep(1.8,10.5,minf(3.4,c.impact*.32) if rebound else c.lift_speed)
			if not c.bot and not rebound:
				_play("lip",.138+.103*lift,pitch,side)
				_duck = .143+.153*lift
			_play("fly",amp*(.092 if c.bot or rebound else .165+.16*lift),pitch,side)
		"skill":
			match str(info):
				"smoke": _play("mist",amp*.47,pitch,side)
				"rope": _play("whip",amp*.46,pitch,side)
				"dash": _play("dash",amp*.51,pitch,side)
				"soda": _play("soda_open",amp*.32,pitch,side)
		"launch":
			# Preserve the first transient in a volley. Shorten the perceived
			# tail of repeated launches so the route remains audible.
			if info.kind=="pair" and info.side!=1: return
			var age: float = game.time-_last_launch[c.idx]
			var attack := 1. if age>.37 or age<0. else .63
			_last_launch[c.idx] = game.time
			var level := amp*attack*(.81 if c.bot else 1.)
			match info.kind:
				"pair": _play("burst",level*.426,pitch,side)
				"stone": _play("sling",level*.48,pitch,side)
				"balloon": _play("bubble",level*.236,pitch,side)
				"soda": _play("soda",level*.217,pitch,side)
		"splash":
			if info.kind in ["balloon","soda"] and d<19.:
				# A volley can hit the same puddle many times within one mixer
				# block. Let the spray tails overlap without masking every other car.
				if game.time-_last_spray[c.idx]<.127 and game.time>=_last_spray[c.idx]: return
				_last_spray[c.idx] = game.time
				_play("splash",amp*(.201 if info.kind=="balloon" else .313),pitch,side)
		"jam": _play("jam",amp*.54,pitch,side)
		"block": _play("block",amp*.46,pitch,side)
		"fog": _play("mist",amp*.39,.73,side)

func _bed(i: int,level: float,pitch:=1.) -> void:
	_target[i] = maxf(0.,level)
	_rate[i] = maxf(.41,pitch)

func _idle() -> void:
	# Pause/retry can happen amid a volley. Fade its old world voices,
	# leaving menu cues free to play immediately. A finish calls settle()
	# in the same tick and keeps the whole tail.
	_fading.clear()
	for voice in voices:
		if voice.playing and voice.bus!=_master: _fading.append(voice)
	_target.fill(0.)
	_air_side = 0.
	_pan_spray = 0.
	_collar = 0.
	_airborne = 0.
	_hang = 0.
	_score_dip = 0.
	_duck = 0.
	_tunnel = _cave_target
	_cave_target = 0.
	_last_driver = -1
	_last_time = -1.

func settle() -> void:
	# Leave the driver by the road. Keep the local ambience under the
	# celebration, or under the final thumps and creaks of the wreckage.
	if beds.is_empty(): return
	_fading.clear()
	_cave_target = _tunnel
	_breeze(.134*(1.-.81*_tunnel))
	_bed(FALLS,_falls*.65)
	_bed(CREEK,_stream*.74)

func showroom(wood: bool) -> void:
	if beds.is_empty(): return
	_trees = 1. if wood else 0.
	_cave_target = 0.
	_breeze(.155)

func _breeze(level: float) -> void:
	_bed(ALPS,level*sqrt(1.-_trees))
	_bed(FOREST,level*sqrt(_trees))

func _watercourses(s: float,lateral: float,forest: bool,velocity: float) -> void:
	# Near-field sources only. Falls sit to the right of the route, with
	# shorter, wider streams beneath the three forest bridges.
	var distance := absf(s-1052.) if forest else minf(absf(s-362.),absf(s-1441.))
	var approach := clampf(velocity/343.,0.,.17)
	if distance<73.:
		var offset := 1052.-s if forest else (362.-s if s<900. else 1441.-s)
		var cross := maxf(9.,20.-lateral)
		var range_m := sqrt(offset*offset+cross*cross)
		_falls = .174*(1.-smoothstep(12.,73.,range_m))*minf(1.33,20./range_m)
		_bed(FALLS,_falls,1.+approach*offset/range_m)
	else:
		_falls = 0.
		_target[FALLS] = 0.
	var stream_d := minf(absf(s-320.),minf(distance,absf(s-1825.)))
	_stream = .14*(1.-smoothstep(1.5,33.,stream_d)) if forest else 0.
	_bed(CREEK,_stream)

func _flex(id: int,volume: float,side: float) -> void:
	_play(FLEX[id][_rng.randi_range(0,1)],volume,_rng.randf_range(.82,1.19),side)

func _opponents(game,me: Dictionary) -> void:
	for c in game.cars:
		var idx: int = c.idx
		if idx==me.idx: continue
		var z: float = c.s-me.s
		if c.lap!=me.lap or c.off or c.out or c.finish or c.alt!=me.alt or absf(z)>46.:
			_target[CAR+idx] = 0.
			_previous[idx] = INF
			continue
		var x: float = c.u-me.u
		var closing: float = c.v-me.v
		var d := sqrt(x*x+z*z+1.21)
		_pan_target[idx] = .86*clampf(1.65*x/d,-1.,1.)
		# Project both velocities onto the line of sight. Relative pitch crosses
		# unity continuously at the listener, including a lateral cut across a lane.
		var listener: float = (me.v*z+me.vu*x)/d
		var source: float = (c.v*z+c.vu*x)/d
		var ratio := clampf((343.+listener)/(343.+source),.82,1.21)
		var volume: float = BODY_GAIN[idx]*.77*exp(-d*.123)*smoothstep(.8,16.,c.v)
		if c.air: volume*=.22
		if c.nitro: volume*=1.16
		_bed(CAR+idx,volume*(1.-.69*_airborne),ratio*clampf(.43+c.v*.0182,.52,1.46))
		# Fire just ahead of the closest point, so the pressure front and
		# the passing vehicle reach the camera at the same moment.
		if is_finite(_previous[idx]) and absf(z-_previous[idx])<8. and absf(closing)>2.:
			var lead := .119*closing
			var crossed := (_previous[idx]+lead)*closing<0. and (z+lead)*closing>=0.
			var missed := _previous[idx]*z<=0. and absf(z)<1.6
			if (crossed or missed) and game.time>_passes[idx] and me.v>8.:
				_passes[idx] = game.time+1.16
				var strength := smoothstep(1.,17.,absf(closing))
				var gain := (.12+.284*strength)*(1.-smoothstep(2.15,9.2,absf(x)))
				var rate := _rng.randf_range(.81,.94)+.28*strength
				_play("pass" if closing<0. else "draft",gain,rate,signf(x))
				if gain>.15: _flex(idx,gain*.331,signf(x))
		_previous[idx] = z

func _begin(me: Dictionary,time: float) -> void:
	_previous.fill(INF)
	_passes.fill(0.)
	_last_spray.fill(-1.)
	_last_boost.fill(-1.)
	_last_launch.fill(-1.)
	_last_driver = me.idx
	_by_edge = false
	_next_brush = me.s+10.
	_post = 0
	_rush = 0.
	_shift = 0.
	_next_tree = me.s+15.
	_next_grain = me.s+10.
	_next_splash = time
	_next_shock = time+.25
	_next_scuff = time
	_pull_time = 0.
	_next_portal = time
	_last_hub = me.get("hub",Vector4.ZERO)
	_last_contact = me.get("surface_feedback",0.)
	_board = me.get("timber",false) or me.surface=="timber"
	_charging = false
	_water_tail = 0.
	_wet = 0.
	_roughness = 0.
	_skid = 0.
	_drift_load = 0.
	_recovery = 0.
	_airborne = 0.
	_falling = 0.
	_duck = 0.

func _contact(me: Dictionary,dt: float,t: float,s: float) -> void:
	var speed: float = me.v
	var board: bool = me.get("timber",false) or me.surface=="timber"
	var roll := smoothstep(4.,37.,speed)*_ground
	_snow = 1. if me.surface=="powder" else .67 if me.surface=="snow" else 0.
	_ice = me.surface=="ice"
	if _board!=board and roll>.02 and me.land<=0.:
		_play("bridge",(.22+.19*roll)*(1. if board else .82),.72+.52*roll)
	_board = board
	var wet := clampf(me.get("wetness",0.),0.,1.)*_ground
	var left: float = me.get("wet_left",wet)
	var right: float = me.get("wet_right",wet)
	# Contact sample is taken at each rear wheel, on the same puddle
	# coverage as the particles. A shallow film stays on the tyre briefly.
	if wet>.03: _pan_spray = clampf(.77*(right-left),-.71,.71)
	else: _pan_spray*=exp(-dt*4.)
	if wet>.5 and _wet<=.5 and speed>7. and t>_next_splash and me.land<=0:
		var deep := wet>.67 or left+right>.91
		_play("sheet" if deep else "spritz",(.06+.10*roll)*(.65+.38*wet),_rng.randf_range(.76,1.16),_pan_spray)
		_next_splash = t+1.45
	_water_tail = maxf(_water_tail*exp(-dt*6.1),wet)
	_wet = wet
	var hub: Vector4 = me.get("hub",Vector4.ZERO)
	var contact: float = me.get("surface_feedback",0.)
	var change := (hub-_last_hub).length()*.73+absf(contact-_last_contact)
	_last_hub = hub
	_last_contact = contact
	# Normalize by travelled metres so the same rut is not twice as loud
	# when the display rate changes from 60 to 30 Hz.
	var old_roughness := _roughness
	var deformation := change/maxf(.43,speed*dt)
	_roughness = maxf(_roughness*exp(-dt*10.),smoothstep(.0015,.022,deformation)*roll)
	var braking: float = me.drive.brake
	var slip := clampf(absf(me.slide)+.74*braking+absf(me.skid)*1.28+(.21 if me.surface=="ice" else 0.),0.,1.)*_ground
	var curve := absf(me.steer)*smoothstep(21.,46.,speed)
	var grip := clampf(slip+smoothstep(.37,.93,curve)*.46,0.,1.)
	if grip>.31 and _skid<=.31 and t>_next_scuff and speed>10.:
		var key := "snow_hit" if _snow>0. else "stones" if _surface>.55 else "scuff"
		_play(key,.115+.126*grip,_rng.randf_range(.78,1.23),-signf(me.steer))
		_next_scuff = t+.66
	_skid = grip*_ground
	_drift_load = lerpf(_drift_load,absf(me.slide)*(.35+.2*me.tier),1.-exp(-dt*12.))
	if roll<.035 or me.land>.17: return
	# A sustained vibration belongs in the bed. Fire a single suspension
	# accent on a hard compression, never from a timer on smooth asphalt.
	if t>_next_shock and old_roughness<.63 and _roughness>=.63 and not me.rumble:
		var side := signf(hub.x+hub.z-hub.y-hub.w)
		_flex(me.idx,(.048+.061*_roughness)*roll,side)
		_next_shock = t+1.65
	if not board and _snow==0. and s>_next_grain and _surface>.41 and (grip>.37 or _approach>.55):
		_play("loam" if _wet>.16 else "stones",(.048+.064*grip)*roll,
			_rng.randf_range(.84,1.19),signf(me.u))
		_next_grain = s+_rng.randf_range(45.,81.)

func _roadside(me: Dictionary,s: float) -> void:
	if me.v<11. or me.air or _tunnel>.1: return
	# Leave the centre of the road quiet. A close pass needs an edge and
	# a new approach, not a fresh random sample every few metres.
	if _approach<.12: _by_edge = false
	if _approach>.52 and not _by_edge:
		_by_edge = true
		if s>=_next_brush:
			_play("leaves" if _trees>.53 else "brush",.065+.084*_approach,
				_rng.randf_range(.85,1.16),signf(me.u))
			_next_brush = s+62.
	if _trees>.53 and s>=_next_tree and _approach>.18 and absf(me.vu)>2.:
		_play("trunk" if _rng.randf()<.64 else "branch",.076,
			_rng.randf_range(.81,1.18),signf(me.u))
		_next_tree = s+_rng.randf_range(83.,157.)

# Add a short moving pressure peak to existing wind beds. The pitch
# crosses neutral at the mast. Paired flags cancel their left-right bias.
func _fly_by(me: Dictionary,forest: bool) -> void:
	_rush = 0.
	_shift = 0.
	if me.v<12. or me.height>6.: return
	var s: float=me.s
	var at: float=me.u
	var pace:=smoothstep(12.,48.,me.v)*(1.-smoothstep(2.,6.,me.height))
	var pan:=0.
	if me.alt:
		# The light bays are at 1653 + 22n. Deepest at the stone ring.
		var gap:=fposmod(s-1653.+11.,22.)-11.
		var envelope:float=pace*_tunnel*(1.-smoothstep(.0,8.7,absf(gap)))
		_rush=envelope*(.43+.22*smoothstep(1.1,3.2,absf(at)))
		_shift=-.66*gap/8.7*envelope
		pan=at*.031*_rush
	else:
		var points:Array=_gates[int(forest)]
		while _post>0 and points[_post-1][0]>=s-14.:_post-=1
		while _post<points.size() and points[_post][0]<s-14.:_post+=1
		var i:=_post
		while i<points.size() and points[i][0]<s+14.:
			var d:float=points[i][0]-s
			var u:float=points[i][1]-at
			var across:=absf(u)
			var near:=1.-smoothstep(1.3,10.5,across)
			var extent:=6.9+across*.65
			var field:=pace*(1.-smoothstep(.05,extent,absf(d)))*(.19+.76*near)
			_rush=maxf(_rush,field)
			_shift+=field*d/extent
			pan+=signf(u)*field*.286
			i+=1
	_air_side=clampf(_air_side+pan,-.64,.64)

func motion(game,delta: float,camera_mode:=0) -> void:
	if muted or beds.is_empty(): return
	var me: Dictionary = game.me
	var t: float = game.time
	var s: float = me.s
	var dt := clampf(delta,.001,.16)
	_view = clampi(camera_mode,0,3)
	_draft = clampf(me.slip,0.,1.)
	if _last_driver!=me.idx or t<_last_time or _last_lap!=me.lap: _begin(me,t)
	_last_lap = me.lap
	_last_time = t
	# These transitions match surface.gdshader and the two tunnel portals.
	_surface = 1. if game.forest else smoothstep(472.,512.,s)*(1.-smoothstep(1148.,1196.,s))
	_trees = 1. if game.forest else smoothstep(394.,506.,s)*(1.-smoothstep(1120.,1237.,s))
	_cave_target = smoothstep(Track.GATE-5.,Track.GATE+11.,s)*(1.-smoothstep(Track.END-11.,Track.END+5.,s)) if me.alt else 0.
	if (_cave_target>.39)!=(_tunnel>.39) and t>_next_portal and me.v>15.:
		_play("portal",.276,.88 if _cave_target>_tunnel else 1.16)
		_next_portal = t+1.2
	_tunnel = _cave_target
	_watercourses(s,me.u,game.forest,me.v)
	_ground = 0. if me.air else 1.
	_throttle = clampf(me.drive.throttle,0.,1.)
	_acceleration = clampf(me.drive.accel,-1.,1.)
	_resist = clampf(me.drive.brake,0.,1.)
	if me.nitro: _pull_time += dt
	if _charging and not me.nitro_started and _pull_time>.72 and me.v>12.:
		_play("vent",.103,_rng.randf_range(.84,1.13))
	_charging = me.nitro_started and not me.nitro_empty
	if not _charging: _pull_time = 0.
	_duck*=exp(-dt*5.1)
	_recovery*=exp(-dt*6.2)
	# The crest removes road load and most wind. Aim the returning air rush
	# at the real landing, using velocity relative to the falling grade.
	_falling = 0.
	if me.air:
		var descent: float = me.v*sin(game.track.pitch(s,me.alt))-me.vy
		_falling = smoothstep(1.,9.,descent)*(1.-smoothstep(.16,2.9,me.height))
	_airborne = lerpf(_airborne,(1.-_ground)*(1.-.69*_falling),1.-exp(-dt*15.))
	# Ignore momentary loss of contact and the second bounce. Open up
	# again just before touchdown, as the wheel noise returns.
	_hang = smoothstep(.22,.68,me.airtime)*(1.-_falling) if me.air and not me.bounce else 0.
	_collar = lerpf(_collar,1. if _view==2 else 0.,1.-exp(-dt*9.))
	_air_side = clampf((-me.steer*.21-me.vu*.015)*(1.+.29*_collar),-.41,.41)
	_gust = 1.+.092*sin(.067*s+.71*sin(.079*s))+.054*sin(.173*s+.8*me.u)+.086*absf(me.steer)
	var limit: float = -game.Terrain.left(game.track,me) if me.u<0 else game.Terrain.right(game.track,me)
	var margin: float = limit-absf(me.u)
	_approach = (1.-smoothstep(.05,1.44,margin))*smoothstep(14.,36.,me.v)*_ground
	_fly_by(me,game.forest)
	_contact(me,dt,t,s)
	_roadside(me,s)
	_opponents(game,me)
	_pan_target[me.idx] = 0.
	var shake: float = 1.+.39*me.shock+.46*_recovery+.28*me.rumble+.16*_roughness+.12*_skid
	var body: float = BODY_GAIN[me.idx]*CHASSIS_MIX[_view]*smoothstep(.01,6.,me.v)*(.56+.57*minf(1.,me.v/38.))*shake
	var wheel: float = clampf(.47+me.v*.0178+me.drive.boost*.028,.49,1.51)
	_bed(CAR+int(me.idx),body*(1.-.85*_airborne),wheel)

func drive(speed: float,steer: float,nitro: bool,forest: bool,dt: float) -> void:
	if dt>=.5 and speed<=0.:
		_idle()
		return
	if muted or beds.is_empty(): return
	if _last_driver<0:
		_board = false
		_ice = false
		_snow = 0.
		_surface = 1. if forest else 0.
		_trees = _surface
	var v := clampf(speed/47.,0.,1.14)
	var active := smoothstep(.2,7.,speed)
	var burst := 1. if nitro else 0.
	var charge := maxf(0.,_acceleration)
	var wet := maxf(_wet,_water_tail*.62)
	var contact: float = active*_ground*CONTACT_MIX[_view]
	var base := contact*(.065+.149*v)*(1.-wet*.42)*(1.+.18*_roughness+.24*_recovery)
	var special := _board or _ice or _snow>0.
	var hard := .0 if special else sqrt(1.-_surface)
	var dirt := .0 if special else sqrt(_surface)
	var scuff := clampf(_skid+.198*smoothstep(.51,.94,steer)*v,0.,1.)
	var rolling := clampf(.34+.92*v,.43,1.46)
	_breeze((.147-.049*v+.062*_airborne)*(1.-_tunnel))
	_bed(ROAD,base*hard,rolling)
	_bed(MUD,base*dirt*(.957+.405*scuff),.43+.816*v+.13*_drift_load)
	_bed(WOOD,base*1.36 if _board else 0.,clampf(speed/34.,.44,1.56))
	_bed(WATER,contact*wet*(.133+.157*v),.714+.49*v)
	_bed(POWDER,base*(.69+.49*_snow+.21*scuff) if _snow>0. else 0.,.66+.62*v-.19*_snow+.14*_drift_load)
	_bed(ICE,base*(.84+.54*scuff) if _ice else 0.,.63+.56*v+.16*scuff)
	var shear := .12 if _ice else .0 if _snow>0. else 1.-.79*_surface
	_bed(SLIDE,scuff*contact*(.17+.23*v)*shear,.75+.31*v+.11*scuff+.22*_drift_load)
	var driven := clampf(_throttle*.68+.71*charge+.38*burst,0.,1.)
	var spin: float = WHEEL_RATE[maxi(0,_last_driver)]*clampf(.26+.93*v,.43,1.38)
	_bed(LOAD,active*(.023+.152*driven+.028*_recovery)*(1.-.64*_airborne),spin*(1.+.083*charge))
	_bed(COAST,active*(.068+.099*v)*(1.-.81*driven)*(1.-.57*_resist)*_ground,spin*.96)
	var exposure := active*(1.-.602*_airborne)*_gust
	var flow: float = WIND_MIX[_view]*exposure*(.023+.19*v*v+.036*burst+.091*_falling)
	var wake: float = BUFFET_MIX[_view]*exposure*(.14*v*v+.058*_approach+.05*_draft+.047*charge+.07*_falling)
	_bed(WIND,flow*(1.-.47*_draft)*(1.-.57*_tunnel)*(1.+.15*_rush),.66+.55*v+.031*charge+.082*_shift)
	_bed(PRESSURE,wake*(1.-.32*_tunnel)*(1.+.69*_rush),.74+.36*v+.32*_shift)
	_bed(COLLAR,_collar*exposure*(.031+.107*v+.089*_approach),.63+.58*v)
	_bed(BOOST,burst*active*(.115+.051*charge)*(1.-.69*_airborne),.64+.67*v+.09*charge)

func score_bus() -> StringName:
	return _score if not _score.is_empty() else &"Master"

func _accent(clip: String,depth: float) -> void:
	# Simultaneous hits take the strongest dip. Muted effects leave music alone.
	_score_dip = maxf(_score_dip,depth*minf(1.,levels.one_shot(clip)))

func score_mix(dt: float,paused: bool) -> float:
	var target := 1450. if paused else lerpf(19000.,5400.,_hang)
	_score_tone.cutoff_hz = lerpf(_score_tone.cutoff_hz,target,1.-exp(-dt*14.))
	var gain := 1.-_score_dip
	_score_dip *= exp(-dt*6.8)
	return gain

func audition(channel:int,driver:int,forest:bool) -> void:
	if muted or _audition==null: return
	if channel==levels.MUSIC:
		end_audition()
		return
	var clip:String=["",LOOPS[CAR+driver],"gravel" if forest else "tarmac","wind","grove" if forest else "alpine","go"][channel]
	if _audition_channel!=channel or not _audition.playing:
		_audition.stop()
		_audition.stream=Bank.LOOPS[clip] if Bank.LOOPS.has(clip) else Bank.CUES[clip]
		_audition.volume_db=-80.
		_audition.play()
		_audition_channel=channel
	var base:float=[0.,.42,.395,.32,.397,.38][channel]
	_audition_peak=base*levels.gain[channel]
	_audition_time=.92

func end_audition() -> void:
	_audition_time=.0
	_audition_channel=-1
	if _audition:_audition.stop()

func _process(delta: float) -> void:
	if muted or beds.is_empty(): return
	if _audition_time>0.:
		_audition_time=maxf(.0,_audition_time-delta)
		_audition.volume_linear=_audition_peak*smoothstep(.0,.18,_audition_time)
		if _audition_time<=.0:end_audition()
	var dt := minf(delta,.1)
	for i in range(_fading.size()-1,-1,-1):
		var voice := _fading[i]
		voice.volume_db = maxf(-80.,voice.volume_db-dt*312.)
		if not voice.playing or voice.volume_db<=-68.:
			voice.stop()
			_fading.remove_at(i)
	var blend := 1.-exp(-dt*12.)
	var slow := 1.-exp(-dt*3.)
	var fast := 1.-exp(-dt*24.)
	_cave = lerpf(_cave,_cave_target,blend)
	var cutoff := lerpf(16400.,9780.,_collar)*(1.-.39*_airborne)
	_tone.cutoff_hz = lerpf(cutoff,minf(cutoff,6130.),_cave)
	_water_pan.pan = lerpf(_water_pan.pan,_pan_spray,fast)
	_reverb.wet = .034+.051*_trees+.468*_cave
	_reverb.dry = 1.-.192*_cave
	_echo.tap1_level_db = linear_to_db(.008+.032*_trees+.273*_cave)
	_echo.tap2_level_db = linear_to_db(.005+.018*_trees+.182*_cave)
	_air_pan.pan = lerpf(_air_pan.pan,_air_side,blend)
	for i in _pans.size():
		_pans[i].pan = lerpf(_pans[i].pan,_pan_target[i],blend)
	for i in beds.size():
		var target:float = _target[i]*levels.gain[levels.GROUPS[i]]*(1.-.64*_duck)
		if _gains[i]==0. and target<.00016: continue
		var k := slow if i<=FOREST else fast if i>=ROAD and i<=SLIDE else blend
		if i==LOAD or i==BOOST: k = 1.-exp(-dt*6.5)
		_gains[i] = lerpf(_gains[i],target,k)
		var player := beds[i]
		if _gains[i]<.00016 and target<.00016:
			_gains[i] = 0.
			player.stop()
			continue
		var was_playing := player.playing
		if was_playing and is_equal_approx(player.volume_linear,target) and is_equal_approx(player.pitch_scale,_rate[i]): continue
		player.pitch_scale = lerpf(player.pitch_scale,_rate[i],blend) if was_playing else _rate[i]
		player.volume_linear = _gains[i]
		if not was_playing:
			# A reloaded patch or clutch should not always expose the same grain.
			var offset := _rng.randf()*player.stream.get_length()*.96 if i>=ROAD else .0
			player.play(offset)

func _notification(what: int) -> void:
	# Notify CoreAudio while this frame can still drain playback stops.
	# An external host may choose to handle or cancel its own close request.
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and get_tree().auto_accept_quit:
		toggle(true)

func _exit_tree() -> void:
	end_audition()
	for player in beds+voices:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	for i in range(_buses.size()-1,-1,-1):
		var index := AudioServer.get_bus_index(_buses[i])
		if index>0: AudioServer.remove_bus(index)
	_buses.clear()
