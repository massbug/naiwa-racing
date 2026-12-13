extends AudioStreamPlayer
## One continuous transport through the loading card and showroom. Never mix
## menu music into the driving demo, recorded takes, or a race in progress.
const SONG=preload("res://ui/summit.ogg")
var session:Node
var silent:=false
var gain:=.0
var trim:=1.

func start(off:bool,initial_gain:float):
 trim=initial_gain
 name="SummitMusic"
 stream=SONG
 silent=off
 gain=.0 if off else .365*trim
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
 var desired:=.365
 if is_instance_valid(session):
  desired=.239 if session.state=="menu" else .0
  trim=session.sound.levels.gain[0]
  if session.dialog=="mix":
   desired=.239 if session.mix_row==0 else (.098 if session.state=="menu" else .0)
  elif session.dialog!="":desired*=.63
 desired*=trim
 if desired>.0 and not playing:play()
 if not playing:return
 gain=lerpf(gain,desired,1.-exp(-(9.2 if desired<gain else 4.)*dt))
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
