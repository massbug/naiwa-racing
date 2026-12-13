extends Node
## Optional end-to-end switch audit. A separate HOME and --switch-check
## are used for release measurements. The master fader is downstream of
## the capture effect. It never touches the system volume or microphone.
var recording=false
var tree:SceneTree
var root:Window
var output=OS.get_environment("TAKES")
var measure=AudioEffectRecord.new()
var rows=[]
var start=Time.get_ticks_usec()
var prior=start
var n=0
var game
var label="boot"
var mark=[]
func _ready():
 tree=get_tree()
 root=tree.root
 run()
func stamp(what,label2=""):
 var t=Time.get_ticks_usec()
 print(t/1000.," ",what," ",label2)
 mark.append([t,what,label2])
func _capture():
 var now=Time.get_ticks_usec()
 var extra=""
 if tree.current_scene and tree.current_scene.name=="Launch":
  extra="load "+str(tree.current_scene.get_node("Board").step)+" "+str(tree.current_scene.get_node("Board").message)
 if tree.current_scene and tree.current_scene.name=="NaiwaRacing":
  extra=tree.current_scene.state+(" forest" if tree.current_scene.woods else " alps")
 rows.append([n,now,now-prior,label,extra,RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION),RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)])
 n+=1
 prior=now
func run():
 DirAccess.make_dir_recursive_absolute(output)
 if Engine.get_write_movie_path().is_empty():AudioServer.set_bus_volume_db(0,-76.)
 measure.format=AudioStreamWAV.FORMAT_16_BITS
 AudioServer.add_bus_effect(0,measure)
 recording=true
 measure.set_recording_active(true)
 root.gui_disable_input=true
 stamp("initialize",AudioServer.get_driver_name())
 RenderingServer.frame_post_draw.connect(_capture)
 await tree.process_frame
 for i in 3000:
  await tree.process_frame
  if tree.current_scene and tree.current_scene.name=="NaiwaRacing":
   game=tree.current_scene
   game.testing=true
   game.auto_pause=false
   game.set_process_unhandled_key_input(false)
   stamp("menu",str(game.quality))
   label="menu"
   break
 if not game:tree.quit(4);return
 var length=12 if OS.get_environment("SWITCHES").is_empty() else clampi(int(OS.get_environment("SWITCHES")),1,80)
 for k in length:
  for j in (12 if k==0 else (5 if k>3 and k<9 else 32)):await tree.process_frame
  label="switch %02d"%k
  var e=InputEventKey.new()
  e.pressed=true
  e.keycode=KEY_Q if k%2 else KEY_E
  stamp(label,"Q" if k%2 else "E")
  game._unhandled_key_input(e)
  stamp("returned",str(game.woods))
  for j in 2:await tree.process_frame
  stamp("presented",str(game.woods))
  label="menu"
 for j in 55:await tree.process_frame
 label="mute"
 stamp("mute")
 game.command("sound")
 for j in 48:await tree.process_frame
 stamp("unmute")
 game.command("sound")
 label="unmute"
 for j in 50:await tree.process_frame
 stamp("start")
 game._start()
 game.fixed_inputs={"throttle":true}
 label="grid"
 for j in 230:await tree.process_frame
 stamp("end")
 RenderingServer.frame_post_draw.disconnect(_capture)
 measure.set_recording_active(false)
 var track=measure.get_recording()
 if track and track.data.size()>0:
  track.save_to_wav(output.path_join("monitor.wav"))
  print("MIX ",track.get_length()," s")
 _detach()
 var f=FileAccess.open(output.path_join("keys.json"),FileAccess.WRITE)
 f.store_string(JSON.stringify({"markers":mark,"frames":rows,"start":start,"device":RenderingServer.get_video_adapter_name(),"driver":RenderingServer.get_current_rendering_driver_name(),"release":OS.has_feature("release"),"size":str(root.size),"audio":AudioServer.get_driver_name()}))
 f.close()
 game.queue_free()
 for j in 6:await tree.process_frame
 tree.quit(0)

func _detach():
 if not recording:return
 recording=false
 measure.set_recording_active(false)
 for i in AudioServer.get_bus_effect_count(0):
  if AudioServer.get_bus_effect(0,i)==measure:
   AudioServer.remove_bus_effect(0,i)
   break

func _exit_tree():
 _detach()
