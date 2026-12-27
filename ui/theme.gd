extends AudioStreamPlayer
## A single player keeps music out of the demo and avoids decoding two loops.
const SONG=preload("res://ui/summit.ogg")
const EVENTS=preload("res://ui/downhill.ogg")
const SPECTATE=preload("res://ui/timberline.ogg")
const RACE_SONG=preload("res://ui/redline.ogg")
const FOREST_SONG=preload("res://ui/switchback.ogg")
const VICTORY=preload("res://ui/gold.ogg")
const RETRY=preload("res://ui/replay.ogg")
const LOBBY_GAIN:=.395
const RACE_GAIN:=.48
var session:Node
var silent:=false
var gain:=.0
var trim:=1.

func start(off:bool,initial_gain:float):
 trim=initial_gain
 name="SummitMusic"
 stream=SONG
 silent=off
 gain=.0 if off else LOBBY_GAIN*trim
 volume_linear=gain
 if not off and trim>.0:play()

func follow(game:Node):
 session=game
 game.theme=self
 bus=game.sound.score_bus()
 game.tree_exiting.connect(queue_free)
 silence(game.muted)

func silence(off:bool):
 if silent==off:return
 silent=off
 if off:
  gain=.0
  volume_db=-80.
  stop()

func _process(dt:float):
 if silent:return
 var desired:=LOBBY_GAIN
 var track=SONG
 var attack:=false
 if is_instance_valid(session):
  var racing:bool=session.state=="race" and session.game!=null
  var post:bool=session.state in ["finish","results"] or (racing and session.lan!=null and (session.game.me.out or session.game.me.finish>0.))
  desired=LOBBY_GAIN if session.state=="menu" else .0
  if session.watch_id>=0:
   track=SPECTATE
   desired=.38
  elif post:
   var result:int=session.game.outcome()
   track=VICTORY if result>0 else RETRY if result<0 else EVENTS
   desired=.34 if session.state=="results" or session.dialog=="lan" else .43
   attack=true
  elif session.state=="menu" and session.dialog in ["events","tour","relay","lan"]:
   track=EVENTS
  elif racing:
   track=FOREST_SONG if session.game.forest else RACE_SONG
   if session.count<=0.:
    # Leave the band in tune and lift it gradually over the final 500 m.
    var car:Dictionary=session.game.me
    var sprint:=smoothstep(session.game.L-500.,session.game.L-160.,car.s) if car.lap==session.game.laps else .0
    desired=RACE_GAIN+.075*sprint
    attack=session.dialog==""
  var focus:float=session.sound.score_mix(dt,racing and session.dialog not in ["","mix"])
  desired*=focus
  trim=session.sound.levels.gain[0]
  if session.dialog=="mix":
   if session.mix_row==0:desired=RACE_GAIN if racing else LOBBY_GAIN
   else:desired*=.34
  elif session.dialog not in ["","events","tour","relay","lan","ranking"]:
   # Keep the pause menu quiet even at the final straight's peak gain.
   desired*=.30 if racing else .38
 if stream!=track:
  if gain>.001:
   desired=0.
  else:
   stop()
   stream=track
   gain=0.
   volume_db=-80.
 desired*=trim
 if desired>.0 and not playing:
  # Preserve the attack of the first drum hit and the result stingers.
  if attack:gain=desired*.8
  volume_linear=gain
  play()
 if not playing:return
 gain=lerpf(gain,desired,1.-exp(-(32. if desired<gain else 5.5)*dt))
 if desired==.0 and gain<.00035:
  gain=.0
  stop()
 volume_linear=gain

func _notification(what:int):
 if what==NOTIFICATION_WM_CLOSE_REQUEST and is_inside_tree() and get_tree().auto_accept_quit:
  silence(true)

func _exit_tree():
 stop()
 stream=null
 # On a forced early close (including --quit-after) Godot can tear down
 # CoreAudio before the audio thread consumes its pending STOP commands.
 # Give the driver two buffer intervals only while this root is being
 # destroyed. No delay is introduced by scene changes or mute during play.
 if AudioServer.get_driver_name()!="Dummy" and get_tree().root.is_inside_tree():
  OS.delay_usec(clampi(ceili(2000000.*AudioServer.get_output_latency()),23000,42000))
