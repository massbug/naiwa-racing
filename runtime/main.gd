extends Node3D
const Album=preload("res://runtime/album.gd")
const Relay=preload("res://race/relay.gd")
const Tour=preload("res://race/tour.gd")
const Records=preload("res://runtime/records.gd")
const Run=preload("res://race/run.gd")
const Race=preload("res://race/race.gd")
const Reel=preload("res://race/reel.gd")
const Rig=preload("res://vehicles/rig.gd")
const Shutter=preload("res://runtime/effects/shutter.gd")
const Wreck=preload("res://runtime/wreckage.gd")
const Contact=preload("res://landscape/contact.gd")
const QUALITY=["极致画质","高画质","流畅画质"]
const TRACK_STEP=1./90.
const Save=preload("res://runtime/save.gd")
@onready var stage=$Stage
@onready var camera=$Camera
const Touch=preload("res://ui/touch.gd")
var gui=preload("res://ui/mobile_hud.gd").new() if Touch.is_touch_platform() else preload("res://ui/hud.gd").new()
var touch=Touch.new()
var pad=preload("res://runtime/joy.gd").new()
var sound=preload("res://ui/audio.gd").new()
var fx=preload("res://ui/effects.gd").new()
var gates=preload("res://runtime/effects/gates.gd").new()
var oranges=preload("res://runtime/effects/oranges.gd").new()
var tokens=preload("res://runtime/effects/caps.gd").new()
var fill:=OmniLight3D.new()
var signs=preload("res://runtime/effects/waymarks.gd").new()
var festival=preload("res://runtime/effects/festival.gd").new()
var lap_link=preload("res://runtime/effects/lap_link.gd").new()
var motes=preload("res://runtime/effects/drift.gd").new()
var ghost=preload("res://runtime/ghost.gd").new()
var rigs=[]
var preview=Race.Track.new()
var _previews:Dictionary={}
var staging:=false
var theme:AudioStreamPlayer
var mix_row:=0
var mix_from_settings:=false
var preferred_camera:=-1
var mix_dirty:=false
var lan
var room
var game
var tutorial:Race.Tutorial:
 get:return game.tutorial if game else null
var standings
const Spectator=preload("res://runtime/spectator.gd")
const WATCH_WINDOW:=10.
var spectator:=Spectator.new()
var watch_id:int:
 get:return spectator.target
var finish_skip:=false
var reel
var state="menu"
var dialog=""
var cfg=ConfigFile.new()
var album:=Album.new()
var selected=2
var launch_down:=false
var relay_seed:=0
var woods=false
var discipline:=Run.CLASSIC
var assist:=0
var solo:bool:
 get:return discipline not in [Run.CLASSIC,Run.CUP]
 set(value):discipline=Run.TIME if value else Run.CLASSIC
var muted=false
var quality=1
var count=0.
var elapsed=0.
var finish_clock=0.
var credit=0.
var hidden_ui=false
var primary=false
var secondary=false
var last_clip=-1
var auto_pause=true
var fixed_inputs={}
var testing=false
var adaptive=true
var mobile_power=preload("res://runtime/mobile_power.gd").new()
var budget=preload("res://runtime/frame_budget.gd").new()
var grade=ShaderMaterial.new()
var shutter:Shutter
var optical_reset=0
var previous_view=-1
var rendered_lap=1
var rig_pending:=PackedFloat32Array([0.,0.,0.,0.,0.])
var glass_layer:CanvasLayer

func _lens():
 if DisplayServer.get_name()!="headless" and RenderingServer.get_rendering_device()!=null and OS.get_environment("NAIWA_OPTICS")!="screen":
  shutter=Shutter.new()
  var stack=Compositor.new()
  var list:Array[CompositorEffect]=[shutter]
  stack.compositor_effects=list
  camera.compositor=stack
 var overlay=CanvasLayer.new()
 glass_layer=overlay
 overlay.layer=2
 var glass=ColorRect.new()
 glass.mouse_filter=Control.MOUSE_FILTER_IGNORE
 grade.shader=preload("res://runtime/lens.gdshader")
 glass.material=grade
 add_child(overlay)
 overlay.add_child(glass)
 glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


# Normal launches arrive with a worker-owned dictionary of decoded terrain.
# An editor preview, movie take or single scene test can still enter directly.
func prepare_menu(data:Dictionary):
 staging=true
 process_mode=Node.PROCESS_MODE_DISABLED
 $Stage.arrival=data
 fx.vapor.arrival=data

func _ready():
 if testing:adaptive=false
 Save.read_into(cfg)
 selected=clampi(cfg.get_value("game","driver",2),0,Race.DRIVERS.size()-1)
 album.load_from(cfg)
 gui.album=album
 gui.pad=pad
 pad.vibration=cfg.get_value("game","vibration",true)
 Input.joy_connection_changed.connect(_pad_changed)
 assist=clampi(cfg.get_value("game","assist",0),0,2)
 gui.assist=assist
 preferred_camera=clampi(cfg.get_value("game","camera",-1),-1,3)
 _set_motion(clampi(cfg.get_value("game","motion",2),0,2))
 sound.levels.read(cfg)
 muted=cfg.get_value("game","muted",false)
 var default_quality=2 if OS.has_feature("mobile") else 1
 quality=clampi(cfg.get_value("game","quality",default_quality),0,2)
 if cfg.has_section_key("game","quality") and not cfg.has_section_key("game","quality_format"):
  quality=2 if quality==1 else 0
 camera.make_current()
 for i in 5:
  var rig=Rig.new()
  rig.name="Car_%d"%i
  add_child(rig)
  rig.setup(i,$Grid.get_node(Race.DRIVERS[i].name))
  rigs.append(rig)
 fill.name="PodiumFill"
 fill.light_color=Color("fff0dd")
 fill.light_specular=.34
 fill.omni_range=6.3
 fill.omni_attenuation=1.45
 add_child(fill)
 add_child(gates)
 add_child(festival)
 add_child(lap_link)
 add_child(signs)
 add_child(tokens)
 add_child(oranges)
 add_child(motes)
 add_child(ghost)
 add_child(fx)
 fx.boat=rigs[1]
 add_child(sound)
 _lens()
 if Touch.is_touch_platform():
  touch.read(cfg)
  if not testing:mobile_power.setup()
  gui.controls=touch
  get_tree().quit_on_go_back=false
 add_child(gui)
 add_child(touch)
 gui.action.connect(command)
 get_window().size_changed.connect(_viewport_changed)
 get_window().focus_exited.connect(_lost_focus)
 sound.toggle(muted)
 # The Stage child has already applied its initial graphics settings.
 _viewport_changed(stage.quality!=quality)
 if staging:
  gui.visible=false
  return
 _home()

func _route(forest:bool):
 if not _previews.has(forest):
  var track=Race.Track.new()
  track.setup(forest)
  _previews[forest]=track
 return _previews[forest]

func prepare_course(forest:bool):
 _route(forest)
 stage.choose(forest)
 stage.drive(12.49 if forest else 1346.,false,false,.0)

func open_menu(allow_tutorial:=false):
 staging=false
 if allow_tutorial and not cfg.get_value("game","tutorial_done",true):
  _start(-1,null,true)
 else:_home()
 gui.visible=true
 process_mode=Node.PROCESS_MODE_INHERIT

func _viewport_changed(refresh_stage:=true):
 budget.reset()
 if refresh_stage:stage.set_quality(quality)
 get_viewport().scaling_3d_scale=stage.scale_target*mobile_power.resolution
 camera.hq=quality!=2
 fx.quality=quality
 if shutter:shutter.enabled=quality!=2
 if glass_layer:glass_layer.visible=quality!=2
 grade.set_shader_parameter("recovery",.46 if quality==1 else .0)
 optical_reset=3

func _best():
 return Records.best(cfg,woods,discipline)
func _set_motion(value:int):
 gui.motion_level=clampi(value,0,2)
 camera.motion=[0.,.58,1.][gui.motion_level]
 optical_reset=3

func _save():
 if not testing:
  cfg.set_value("game","assist",assist)
  cfg.set_value("game","motion",gui.motion_level)
  cfg.set_value("game","muted",muted)
  cfg.set_value("game","quality",quality)
  cfg.set_value("game","quality_format",2)
  if touch.enabled:touch.store_in(cfg)
  sound.levels.store_in(cfg)
  cfg.set_value("game","driver",selected)
  cfg.save(Save.FILE)
  mix_dirty=false

func _clear():
 if watch_id>=0:camera.mode=spectator.previous_camera
 spectator=Spectator.new()
 finish_skip=false
 pad.release()
 ghost.clear()
 gates.visible=false
 festival.visible=false
 lap_link.visible=false
 signs.visible=false
 fill.visible=false
 tokens.visible=false
 oranges.visible=false
 launch_down=false
 stage.evening(false)
 budget.reset()
 var vp=get_viewport()
 var limit=stage.scale_target*mobile_power.resolution
 if absf(vp.scaling_3d_scale-limit)>.001:vp.scaling_3d_scale=limit
 dialog=""
 fx.reset()
 previous_view=-1
 rendered_lap=1
 rig_pending.fill(0.)
 stage.portrait_shadow(0.)
 optical_reset=3
 if shutter:shutter.update(.0,false,.0,false,.0,.0,Vector2(.5,.5),quality)
 grade.set_shader_parameter("flow",Vector2.ZERO)
 grade.set_shader_parameter("impulse",0.)
 primary=false
 secondary=false
 touch.set_active(false)
 camera.reset()
 for rig in rigs:
  rig.clear_sight_cut()
  rig.cockpit_shadow(false)
  rig.driver_only(false)
  rig.hat.wear(0)
 sound.drive(0,0,false,false,1.)
 elapsed=0.
 hidden_ui=false
 credit=0.
 last_clip=-1
 finish_clock=0.
 standings=null
 count=0.
 game=null
 reel=null

func _home():
 if tutorial:_mark_tutorial_done()
 _clear()
 state="menu"
 _menu()

func _mark_tutorial_done():
 if cfg.get_value("game","tutorial_done",false):return
 cfg.set_value("game","tutorial_done",true)
 _save()

func _tutorial_tick(keys:Dictionary):
 var waiting=tutorial.waiting
 if tutorial.tick(game,TRACK_STEP,keys):
  if tutorial.step==Race.Tutorial.DONE:
   _mark_tutorial_done()
   sound.cue("finish")
  else:sound.cue("click")
 elif not waiting and tutorial.waiting:
  sound.drive(0,0,false,false,1.)

func _cup_status():
 gui.cup_resume=not Records.pending(cfg,woods,selected).is_empty()
 gui.cup_place=Records.podium(cfg,selected)
 gui.crowns=0
 for i in 5:
  if Records.podium(cfg,i)==1:gui.crowns+=1

func _menu():
 _dress()
 if not relay_seed:relay_seed=683001 if testing else maxi(1,randi()&0x7fffffff)
 gui.relay=Relay.new()
 gui.relay.load_from(cfg,selected,woods,relay_seed)
 gui.discipline=discipline
 gui.medals=Records.medals(cfg,woods,selected)
 _cup_status()
 stage.evening(discipline==Run.LIGHT or (discipline==Run.CUP and gui.cup_resume))
 preview=_route(woods)
 stage.choose(woods)
 sound.showroom(woods)
 gui.menu(selected,woods,solo,quality,muted,_best(),dialog=="events")
 _showroom(0.)

func _showroom(dt):
 var forest=lan.woods if lan else woods
 if lan and preview!=_route(forest):
  preview=_route(forest)
  stage.choose(forest)
 var s=12.49 if forest else 1346.
 stage.drive(s,false,false,elapsed)
 var driver=lan.chosen if lan else selected
 var order=[driver]
 for idx in [1,3,2,4,0]:
  if idx!=driver:order.append(idx)
 for i in 5:
  var obj=rigs[order[i]]
  var base=s-[0.,8.7,15.4,21.5,26.3][i]
  var lane=[0.,-4.25,4.6,1.4,-3.9][i]
  obj.visible=true
  obj.position=preview.pose(base,lane)
  obj.rotation=preview.rotation(base)+Vector3(0.,[.034 if forest else -.14,.01,-.13,.04,-.09][i],0.)
  obj.update_car({"steer":sin(.77*elapsed+.8*i)*.064},elapsed,dt)
 # Backlit under the canopy, the metal basket and the face need a soft
 # key from the open side of the road. Reuse the finish light in the
 # garage only. _clear() disables it before the grid or film is shown.
 fill.visible=forest
 if forest:
  var lead=rigs[driver]
  fill.position=lead.position+lead.basis*Vector3(-2.22,3.16,-2.36)
  fill.light_energy=4.45 if not stage.dusk else 4.85
 elif stage.dusk:
  # drive() has set the reference energy for the current time of day.
  stage.sun.light_energy*=.68
 camera.showroom(preview,s,elapsed,_hat_space())
 motes.follow(camera,elapsed,stage.last_tint,quality)

func _hat_space()->float:
 if lan:return .17 if lan.chosen==3 else 0.
 var item:int=rigs[selected].hat.worn
 if not item:return .17 if selected==3 else 0.
 return 1.47 if selected==3 else .72 if item in [3,4,5,6] and selected!=4 else .38

func _cheer():
 var c=game.me
 if c.out:return
 var rig=rigs[c.idx]
 var champ:bool=game.tour.flags==7 if game.tour else game.rank==1 if not game.solo else true
 if game.cup and game.cup.final:champ=game.cup.place==1 and game.cup.totals[c.idx]>0
 if c.finish:rig.actor.celebrate(finish_clock,elapsed,champ)
 rig.hat.animate(elapsed,.0)
 fill.visible=true
 fill.position=rig.position+rig.basis*Vector3(-1.24,3.17,-2.72)
 fill.light_energy=smoothstep(.0,.54,finish_clock)*(3.82 if game.forest or stage.dusk else 1.78)

func _dress():
 for i in 5:
  rigs[i].hat.wear(album.preview if i==selected and dialog=="closet" else album.worn[i] if i==selected else 0)

func _closet():
 if state!="menu":_home()
 album.preview=album.worn[selected]
 dialog="closet"
 _dress()
 gui._page("closet")

func _tour_menu():
 if state!="menu":_home()
 if dialog=="closet":
  dialog=""
  _dress()
 dialog="tour"
 gui._page("tour")

func _relay_menu():
 if state!="menu":_home()
 dialog="relay"
 gui._page("relay")

func _lan_open(reason=""):
 lan=preload("res://runtime/lan.gd").new()
 lan.chosen=selected
 lan.woods=woods
 lan.pace=album.pace
 lan.started.connect(_lan_start)
 lan.failed.connect(_lan_failed)
 lan.finished.connect(_lan_finish)
 room=preload("res://ui/lan_room.gd").new(gui)
 gui.lan_room=room
 room.open(lan,reason)
 stage.evening(false)
 for rig in rigs:rig.hat.wear(0)
 dialog="lan"
 pad.release()

func _lan_leave():
 lan.close()
 lan=null
 room.close()
 gui.lan_room=null
 room=null
 gui.visible=true
 _home()

func _lan_failed(reason):
 _lan_leave()
 _lan_open(reason)

func _lan_start():
 room.input.hide()
 _start()

func _lan_finish():
 _stop_watching()
 touch.set_active(false)
 sound.drive(0,0,false,false,1.)
 sound.settle()
 state="finish"
 finish_clock=3.3
 _render(0.)
 dialog="lan"
 gui._page("lan")

func _lan_frame(dt):
 var keys={} if (game.me.out or game.me.finish) else _input_state()
 primary=false
 secondary=false
 var old=ceili(count)
 if lan.host:
  var live_dt=maxf(0.,dt-count)
  if count>0 and count<=.72 and keys.get("nitro",false) and not launch_down:game.me.launch=1.26
  launch_down=keys.get("nitro",false)
  count=maxf(0.,count-dt)
  lan.countdown=count
  credit+=live_dt
  while credit+1.e-10>=TRACK_STEP:
   game.step(TRACK_STEP,keys)
   game.done=false
   credit-=TRACK_STEP
  lan.publish(dt)
  if lan.ended:return
 else:
  lan.drive(keys)
  lan.apply_frame()
  if lan.ended:return
  count=lan.countdown
 if count>0 and ceili(count)<old:sound.cue("count")
 if game.me.out or game.me.finish:
  if finish_clock==0.:
   sound.drive(0,0,false,false,1.)
   sound.settle()
   pad.release()
  finish_clock+=dt
  if watch_id>=0:
   _watch_frame(dt)
   return
 # Presentation uses bot to distinguish other cars from the local camera.
 for idx in lan.inputs:game.cars[idx].bot=true
 _render(dt)
 for idx in lan.inputs:game.cars[idx].bot=false

func _start(stop: int=-1,leg: Relay=null,lesson:=false):
 if not lan and mobile_power.severity>=4 or stop>=0 and not album.open(stop):return
 _clear()
 _dress()
 state="race"
 game=Race.new()
 var opener=Records.pending(cfg,woods,selected) if not lesson and stop<0 and leg==null and discipline==Run.CUP else PackedInt32Array()
 game.pace=album.pace
 if lesson:
  # Solo with driver abilities, independent of the selected event and course.
  game.setup(selected,false,true,1617,Run.STYLE)
  game.tutorial=Race.Tutorial.new()
  game.run.valid=false
  game.laps=1
 elif lan:
  game.pace=lan.pace
  game.setup(lan.chosen,lan.woods,false,lan.race_seed,Run.CLASSIC)
  lan.attach(game)
  for i in 5:rigs[i].hat.wear(0)
 else:game.setup(selected,woods if opener.is_empty() else not woods,solo,1617 if testing else randi()&0x7fffffff,discipline,stop,leg)
 if game.tour:
  game.tour.start_flags=album.flags[stop]
  game.tour.previous=album.best[stop]
 if game.cup:game.cup.grid(game,woods,opener)
 game.assist=assist
 gui.begin_run(game.run.mode,0. if lesson else game.relay.best if game.relay else album.best[stop] if game.tour else _best())
 if not lan and not lesson:
  Records.load_run(cfg,game)
  ghost.prepare(game)
 gates.visible=game.run.lights!=null
 signs.prepare(game.track)
 festival.visible=game.cup!=null or game.caps!=null
 tokens.visible=game.caps!=null
 oranges.visible=game.course!=null and not game.course.fruit.is_empty()
 stage.evening(gates.visible or (game.cup!=null and game.cup.final) or (game.course!=null and game.course.night))
 game.event.connect(_event)
 stage.choose(game.forest)
 camera.mode=0 if lesson else preferred_camera if preferred_camera>=0 else 2 if game.forest and game.run.mode==Run.TIME else 0
 count=0. if lesson else .78 if game.run.mode==Run.FREE else 3.2
 sound.cue("start")
 _render(0.)

func _retry():
 if state!="race" or game.run.mode!=Run.FREE or mobile_power.severity>=4:return
 if not game.run.retry(game):
  _start()
  return
 dialog=""
 touch.set_active(false)
 primary=false
 secondary=false
 fx.reset()
 camera.reset()
 budget.reset()
 credit=0.
 optical_reset=3
 count=0.
 gui.remaining=0.
 game.sync_drives()
 _render(0.)

func _demo():
 _clear()
 state="reel"
 reel=Reel.new()
 game=reel.race
 game.event.connect(_event)
 camera.reset()
 gui.reel()
 _render(0.)

func _input(event:InputEvent):
 if is_node_ready() and pad.handle(self,event):get_viewport().set_input_as_handled()

func _pad_changed(id:int,connected:bool):
 if not connected and pad.unplug(id):
  gui.panel.queue_redraw()
  if state=="race" and not dialog:_pause()

func _lost_focus():
 pad.release()
 if auto_pause and state=="race" and not dialog:_pause()

func _pause():
 if lan:return
 pad.release()
 primary=false
 secondary=false
 camera.clear_glance()
 if game:
  game.me.charging=false
  game.me.charge=0.
  game.me.pop=0.
 dialog="pause"
 touch.set_active(false)
 sound.drive(0,0,false,false,1.)
 gui.pause(camera.mode,quality,muted)

func _resume():
 if state=="race" and mobile_power.severity>=4:
  _pause()
  return
 dialog=""
 if state=="menu":_menu()
 elif state=="race":gui.hud(game,camera.mode,count,hidden_ui)

func _mix_show():
 gui.mixer(sound.levels,mix_row,muted)

func _mix_set(value:int,preview:bool):
 sound.levels.set_level(mix_row,value)
 mix_dirty=true
 _mix_show()
 if preview:sound.audition(mix_row,selected,game.forest if game else woods)

func _mix_close():
 if mix_dirty:_save()
 sound.end_audition()
 if mix_from_settings:
  mix_from_settings=false
  command("settings",1)
 elif state=="race":_pause()
 else:_resume()

func _mix_key(k:int):
 if k in [KEY_N,KEY_ESCAPE,KEY_ENTER,KEY_P]:_mix_close()
 elif k==KEY_M:command("sound")
 elif k==KEY_R:command("mix_reset")
 elif k in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
  command("mix_row",posmod(mix_row+(1 if k in [KEY_DOWN,KEY_S] else -1),sound.levels.KEYS.size()))
 elif k in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
  _mix_set(sound.levels.value[mix_row]+(5 if k in [KEY_RIGHT,KEY_D] else -5),true)
 elif k==KEY_SPACE:sound.audition(mix_row,selected,game.forest if game else woods)

func _exit_tree():
 if lan:lan.close()
 if mobile_power.active:Engine.max_fps=0
 if mix_dirty:_save()

func _notification(what:int):
 if what==NOTIFICATION_WM_GO_BACK_REQUEST:
  if watch_id>=0:command("settle");return
  if lan:_lan_leave();return
  if dialog=="mix":_mix_close()
  elif dialog!="":command("back")
  elif state=="race":_pause()
  elif state in ["reel","results"]:_home()
  elif state=="menu":command("quit")

func command(cmd:String,value:int=0):
 if cmd=="watch":
  if _offer_watch():_follow(0)
  return
 if cmd=="follow":
  if watch_id>=0:_follow(value)
  return
 if cmd=="settle":
  if watch_id>=0:_stop_watching()
  elif not lan and state=="finish":finish_skip=true
  return
 if lan and cmd.begins_with("lan_"):
  if cmd=="lan_exit":_lan_leave()
  elif dialog=="lan" and not lan.ended:room.command(cmd,value)
  return
 if cmd in ["skill","alt"]:
  if state=="race" and not dialog and count<=0.:
   if cmd=="skill":primary=true
   else:secondary=true
  return
 if lan and cmd not in ["camera","sound","quality"]:
  if cmd in ["pause","back","home"]:_lan_leave()
  return
 if cmd in ["solo","discipline","quality","help","resume"] and not testing:sound.cue("click")
 match cmd:
  "tutorial":
   if state=="menu" and not dialog:_start(-1,null,true)
  "skip_tutorial":
   if tutorial and dialog in ["","pause"]:_home()
  "lan":_lan_open()
  "events":
   if state!="menu":return
   dialog="events"
   gui._page(dialog)
  "ranking":
   if state!="results":return
   dialog="ranking"
   gui._page(dialog)
  "ask_again","ask_home":
   if dialog!="pause":return
   dialog=cmd
   gui._page(dialog)
  "settings_tab":
   gui.pit.options_tab=value
   gui.panel.queue_redraw()
  "test_key":pass
  "back":
   if dialog=="ranking":
    dialog=""
    gui._page("results")
    return
   if dialog=="tour":
    while album.cursor>0 and not album.open(album.cursor):album.cursor-=1
   if state=="race" and dialog!="pause":_pause()
   else:_resume()
  "settings":
   if state not in ["menu","race"]:return
   if state=="race" and dialog not in ["pause","mix","settings"]:_pause()
   gui.pit.options_tab=value
   gui.cam_mode=camera.mode if state=="race" else maxi(0,preferred_camera)
   gui.mute=muted
   dialog="settings"
   gui.settings(quality)
  "auto","sensitivity","size","performance":
   if not touch.enabled:return
   if cmd=="performance":touch.performance=value
   elif cmd=="auto":touch.auto_throttle=bool(value)
   elif cmd=="size":touch.button_size=value
   else:touch.sensitivity=value
   _save()
   gui.settings(quality)
  "mix":
   if state not in ["menu","race"]:return
   mix_from_settings=dialog=="settings"
   if state=="race" and dialog not in ["pause","settings"]:_pause()
   dialog="mix"
   _mix_show()
  "mix_close":_mix_close()
  "mix_reset":
   sound.end_audition()
   sound.levels.reset()
   mix_dirty=true
   _mix_show()
  "mix_row":
   mix_row=clampi(value,0,sound.levels.KEYS.size()-1)
   sound.end_audition()
   _mix_show()
  "mix_drag","mix_drop":
   mix_row=clampi(int(value/101),0,sound.levels.KEYS.size()-1)
   _mix_set(value%101,cmd=="mix_drop")
  "quit":
   if theme:theme.silence(true)
   sound.toggle(true)
   get_tree().quit()
  "pace":
   album.pace=posmod(value,3)
   cfg.set_value(Album.GROUP,"pace",album.pace)
   _save()
   gui.panel.queue_redraw()
   sound.cue("click")
  "rematch":
   if state!="results" or not game:return
   var next:int=game.suggested_pace()
   if next<0:return
   command("pace",next)
   command("again")
  "relay":_relay_menu()
  "flavour":
   if dialog=="relay":
    gui.relay.cursor=clampi(value,0,1)
    gui.panel.queue_redraw()
    sound.cue("click")
  "relay_play":
   if dialog=="relay":_start(-1,gui.relay)
  "tour":_tour_menu()
  "stop":
   if value>=0 and value<Tour.STOPS.size():
    album.cursor=value
    sound.cue("click")
    _tour_menu()
  "tour_play":_start(album.cursor)
  "advance":
   if game and game.tour and game.tour.flags and album.open(game.tour.id+1):
    album.cursor=game.tour.id+1
    _start(album.cursor)
  "closet":_closet()
  "prize":
   _closet()
   if album.new_hat>0:command("look",album.new_hat)
  "look":
   if dialog=="closet":
    album.preview=posmod(value,Album.LABELS.size())
    _dress()
    sound.cue("click")
    gui.panel.queue_redraw()
  "wear":
   if dialog=="closet" and album.wear(cfg,selected,album.preview):
    _save()
    _resume()
    sound.car_select(selected)
  "home":_home()
  "start":_start()
  "again":
   if tutorial:
    _start(-1,null,true)
    return
   if game and game.relay and state=="results":
    _relay_menu()
    return
   _start(game.tour.id if game and game.tour else -1,game.relay if game else null)
   if state=="race" and not dialog and not game.cup:
    count=1.42 if game.caps else .68
    _render(0.)
  "checkpoint":_retry()
  "motion":
   _set_motion(value)
   _save()
   if dialog=="settings":gui.settings(quality)
   elif dialog=="pause":gui.pause(camera.mode,quality,muted)
  "assist":
   assist=posmod(value,3)
   gui.assist=assist
   if game:game.assist=assist
   _save()
   if dialog=="settings":gui.settings(quality)
   elif dialog=="pause":gui.pause(camera.mode,quality,muted)
   elif state=="menu":_menu()
   else:gui.flash("落地  "+gui.ASSISTS[assist])
  "reel":_demo()
  "course":
   if woods!=bool(value):sound.course_select(bool(value))
   woods=bool(value)
   _menu()
  "solo","discipline":
   discipline=posmod(value if cmd=="discipline" else discipline+1,Run.NAMES.size())
   _menu()
  "car":
   selected=value
   sound.car_select(selected)
   _menu()
  "camera":
   touch.cancel_look()
   camera.clear_glance()
   camera.mode=posmod(value,4)
   if dialog=="settings":
    gui.cam_mode=camera.mode
    if state=="menu":
     preferred_camera=camera.mode
     cfg.set_value("game","camera",preferred_camera)
     _save()
    gui.settings(quality)
   if dialog=="pause":gui.pause(camera.mode,quality,muted)
  "guide":
   gui.pit.guide=posmod(value,3)
   gui.panel.queue_redraw()
   sound.cue("click")
  "help":
   dialog="help"
   gui.help(selected)
  "pause":_pause()
  "resume":_resume()
  "quality","sound":
   if cmd=="quality":
    quality=clampi(value,0,2)
    _viewport_changed()
   else:
    muted=not muted
    sound.toggle(muted)
    if theme:theme.silence(muted)
   _save()
   gui.mute=muted
   if dialog=="mix":_mix_show()
   elif dialog=="settings":gui.settings(quality)
   elif dialog=="pause":gui.pause(camera.mode,quality,muted)
   elif state=="menu":gui.menu(selected,woods,solo,quality,muted,_best(),dialog=="events")
   else:gui.flash(QUALITY[quality] if cmd=="quality" else ("声音关" if muted else "声音开"))

var _restore_window_mode:=Window.MODE_WINDOWED

func _unhandled_key_input(e:InputEvent):
 if not (e is InputEventKey) or not e.pressed or e.echo or e.meta_pressed or e.ctrl_pressed:return
 var k=e.keycode
 if not dialog and (watch_id>=0 or gui.stage=="broadcast") and k not in [KEY_M,KEY_G,KEY_F11]:
  _broadcast_key(k)
  return
 if lan:
  if k==KEY_ESCAPE:_lan_leave();return
  if dialog and k in [KEY_ENTER,KEY_KP_ENTER]:
   if lan.ended:_lan_leave()
   elif not lan.seats.is_empty():room.command("lan_start" if lan.host else "lan_ready",0)
   return
  if dialog or k in [KEY_B,KEY_BACKSPACE,KEY_N,KEY_L]:return
 if k==KEY_F11:
  var w=get_window()
  if w.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]:
   w.mode=_restore_window_mode
  else:
   _restore_window_mode=w.mode
   w.mode=Window.MODE_FULLSCREEN
  return
 if k==KEY_L and dialog in ["","pause","settings"] and state in ["menu","race"]:
  command("assist",assist+1)
  return
 if dialog=="events":
  if k in [KEY_Q,KEY_E]:command("course",int(not woods))
  elif k==KEY_T:command("solo")
  elif k==KEY_J:command("tour")
  elif k==KEY_K:command("relay")
  elif k==KEY_Z:command("pace",album.pace+1)
  elif k in [KEY_ESCAPE,KEY_ENTER,KEY_P]:command("back")
  return
 if dialog in ["ask_home","ask_again"]:
  if k in [KEY_ENTER,KEY_KP_ENTER]:command("home" if dialog=="ask_home" else "again")
  elif k in [KEY_ESCAPE,KEY_P]:command("back")
  return
 if dialog=="relay":
  if k in [KEY_ESCAPE,KEY_P]:command("back")
  if k in [KEY_A,KEY_LEFT,KEY_1]:command("flavour",0)
  if k in [KEY_D,KEY_RIGHT,KEY_2]:command("flavour",1)
  if k in [KEY_ENTER,KEY_SPACE]:command("relay_play")
  return
 if dialog=="tour":
  if k in [KEY_ESCAPE,KEY_P]:command("back")
  if k in [KEY_ENTER,KEY_SPACE]:command("tour_play")
  if k in [KEY_A,KEY_LEFT,KEY_D,KEY_RIGHT,KEY_UP,KEY_DOWN]:
   var i=album.cursor
   var row=floori(i/4.)
   var col=i%4 if row!=1 else 3-i%4
   if k in [KEY_UP,KEY_DOWN]:row=clampi(row+(1 if k==KEY_DOWN else -1),0,2)
   else:col=clampi(col+(-1 if k in [KEY_A,KEY_LEFT] else 1),0,3)
   command("stop",4*row+(col if row!=1 else 3-col))
  return
 if dialog=="closet":
  if k in [KEY_ESCAPE,KEY_P]:command("back")
  if k in [KEY_ENTER,KEY_SPACE]:command("wear" if album.owns(album.preview) else "tour")
  if k in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:command("look",album.preview+(1 if k in [KEY_D,KEY_RIGHT] else -1))
  return
 if dialog=="help" and k in [KEY_LEFT,KEY_A,KEY_RIGHT,KEY_D]:
  command("guide",gui.pit.guide+(1 if k in [KEY_RIGHT,KEY_D] else -1))
  return
 if dialog=="mix":
  _mix_key(k)
  return
 if k==KEY_N and (dialog=="pause" or (state=="menu" and dialog=="")):
  command("mix")
  return
 if dialog=="pause" and k==KEY_M:
  command("sound")
  return
 if dialog:
  if k==KEY_ESCAPE or k==KEY_P or k==KEY_ENTER:command("back")
  return
 if k==KEY_G:command("quality",(quality+1)%3);return
 if k==KEY_M:command("sound");return
 if state=="reel":
  if k in [KEY_ESCAPE,KEY_ENTER,KEY_SPACE,KEY_V]:_home()
  elif k==KEY_H:gui.panel.visible=not gui.panel.visible
  return
 if state=="menu":
  if k in [KEY_ENTER,KEY_SPACE]:_start()
  elif k in [KEY_Q,KEY_E]:command("course",int(not woods))
  elif k==KEY_T:command("solo")
  elif k==KEY_V:_demo()
  elif k==KEY_I:command("lan")
  elif k==KEY_J:command("tour")
  elif k==KEY_K:command("relay")
  elif k==KEY_Y:command("closet")
  elif k==KEY_Z:command("pace",album.pace+1)
  elif k in [KEY_A,KEY_D,KEY_LEFT,KEY_RIGHT]:
   var d=1 if k in [KEY_D,KEY_RIGHT] else -1
   command("car",Race.LINE_UP[posmod(Race.LINE_UP.find(selected)+d,5)])
  elif k>=KEY_1 and k<=KEY_5:command("car",Race.LINE_UP[k-KEY_1])
  elif k==KEY_F1:command("help")
  elif k==KEY_F2:command("tutorial")
 elif state=="race":
  if tutorial and (k==KEY_ESCAPE or (tutorial.step==Race.Tutorial.DONE and k in [KEY_ENTER,KEY_KP_ENTER])):
   command("skip_tutorial")
   return
  if k==KEY_BACKSPACE:command("again");return
  if k==KEY_B:_retry();return
  if k==KEY_ESCAPE or k==KEY_P:_pause()
  if k==KEY_C:command("camera",camera.mode+1)
  if k>=KEY_1 and k<=KEY_4:command("camera",k-KEY_1)
  if k==KEY_H and not tutorial:hidden_ui=not hidden_ui
  if count<=0.:
   if k==KEY_SPACE:primary=true
   if k==KEY_F:secondary=true
 else:
  if state=="finish":return
  if k==KEY_ENTER:
   if game.tour and game.tour.flags and album.open(game.tour.id+1):command("advance")
   else:command("again")
  if k==KEY_BACKSPACE:command("again")
  if k==KEY_Z:command("rematch")
  if k==KEY_Y:command("prize")
  if k==KEY_J:command("tour")
  if k==KEY_ESCAPE:_home()

func _input_state():
 if testing and not pad.active:return fixed_inputs
 var kb_steer=float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
 var touch_on=touch.active
 return {"steer":clampf(kb_steer+pad.stick.x+(touch.driving_steer() if touch_on else 0.0),-1.0,1.0),
  "pitch":clampf(pad.stick.y+float(Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN))-float(Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP))+(touch.pitch if touch_on else 0.),-1.,1.),
  "throttle":pad.throttle or Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or (touch_on and touch.throttle),
  "cancel_charge":touch_on and touch.consume_cancel(),
  "brake":pad.brake or Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or (touch_on and touch.brake),
  "nitro":pad.boost or gui.pressed=="boost0" or Input.is_key_pressed(KEY_SHIFT) or (touch_on and touch.nitro),
  "skill":primary or pad.skill or Input.is_key_pressed(KEY_SPACE) or (touch_on and touch.consume_skill()),
  "alt":secondary or pad.alt or Input.is_key_pressed(KEY_F) or (touch_on and touch.consume_alt())}

func _event(kind:String,c:Dictionary,info):
 if watch_id>=0:
  _watch_event(kind,c,info)
  return
 var remote=lan!=null and lan.inputs.has(c.idx)
 if remote:c.bot=true
 _present_event(kind,c,info)
 if remote:c.bot=false

func _present_event(kind:String,c:Dictionary,info):
 if not reel and (game.me.lap!=c.lap or absf(game.me.s-c.s)>110.):return
 fx.event(kind,c,info,game)
 if not reel and state=="race":gui.dashboard.event(kind,c,info,game)
 if not c.bot and not testing and not reel:pad.rumble(kind)
 if kind=="note":
  if not reel:gui.flash(str(info))
  return
 if not c.bot or absf(game.me.s-c.s)<31. or reel:
  sound.event(kind,c,info,game)
 if not c.bot and kind in ["wall","hit","land","out","gate","tumble","snow","bump"]:
  camera.bump(clampf(c.impact*.027,.1,.42) if kind=="land" else .43 if kind in ["snow","bump"] else .71)
 if kind=="hint":gui.flash("右侧近道",2.3)

func _mobile_frame():
 var previous=mobile_power.severity
 var old_cap=mobile_power.cap
 var old_scale=mobile_power.resolution
 mobile_power.update(state,dialog,touch.performance)
 if old_cap!=mobile_power.cap or old_scale!=mobile_power.resolution:
  budget.reset()
  get_viewport().scaling_3d_scale=stage.scale_target*mobile_power.resolution
 if state=="race" and not dialog and mobile_power.severity>=4:
  _pause()
 if mobile_power.severity!=previous or old_cap!=mobile_power.cap:
  if OS.has_feature("android"):
   print("Rally power: ",state," cap=",mobile_power.cap," thermal=",mobile_power.severity," sensor=",mobile_power.power!=null)
  gui.heat=mobile_power.severity
  gui.panel.queue_redraw()
  if mobile_power.severity>=3 and state=="race" and not dialog:gui.flash("设备发热，已降低帧率",3.)

func _process(delta):
 if lan:lan.poll()
 if mobile_power.active:_mobile_frame()
 var dt=minf(.1,delta)
 if dialog=="lan":
  elapsed+=dt
  if lan.ended:
   finish_clock+=dt
   _cheer()
  else:_showroom(dt)
  return
 if dialog=="closet":
  elapsed+=dt
  _showroom(dt)
  return
 if state=="results" and not dialog:
  elapsed+=dt
  finish_clock+=dt
  _cheer()
 if dialog or state=="results":
  budget.suspend()
  return
 if state=="menu" or (state=="race" and (count>.42 or tutorial)):stage.prime()
 if state=="race" and count<=0. and quality>0 and adaptive and Engine.get_write_movie_path().is_empty():
  # An intentional 30/45 Hz cap is not a GPU stall.
  if not mobile_power.active or mobile_power.cap>=60:
   budget.sample(get_viewport(),stage.scale_target*mobile_power.resolution,game.me.s,quality==1 and not touch.enabled)
 elapsed+=dt
 if state=="menu":
  _showroom(dt)
  return
 if state=="reel":
  reel.step(dt)
  if reel.done:
   _home()
   return
 elif state=="race":
  if lan:
   _lan_frame(dt)
   return
  var live_dt=maxf(0.,dt-count)
  if count>0.:
   if game.caps:
    var down=bool(fixed_inputs.get("nitro",false)) if testing and not pad.active else pad.boost or gui.pressed=="boost0" or Input.is_key_pressed(KEY_SHIFT) or (touch.active and touch.nitro)
    if down and not launch_down and count<=.72:game.me.launch=1.26
    launch_down=down
   var old=ceili(count)
   count=maxf(0.,count-dt)
   if ceili(count)<old and count>0.:sound.cue("count")
  if count<=0.:
   if game.run.mode==Run.FREE and touch.active and touch.skill_latched:
    _retry()
    return
   credit+=live_dt
   var keys=_input_state() if credit+1.e-10>=TRACK_STEP else {}
   while credit+1.e-10>=TRACK_STEP and not game.done:
    if tutorial:_tutorial_tick(keys)
    else:game.step(TRACK_STEP,keys)
    credit=maxf(0.,credit-TRACK_STEP)
    primary=false
    secondary=false
   if game.done:
    if tutorial:
     _home()
     return
    camera.clear_glance()
    state="finish"
    if not game.solo:
     standings=Race.new()
     standings.copy_for_results(game)
    touch.set_active(false)
    gui.panel.visible=false
    pad.release()
    sound.drive(0,0,false,false,1.)
    sound.settle()
 elif state=="watch":
  _watch_frame(dt)
  return
 elif state=="finish":
  finish_clock+=dt
  # Retain an untouched continuation while the player chooses a camera.
  # Once the player has skipped the shot, give the remaining drivers a
  # larger simulation budget while still yielding to draw the waiting UI.
  if game.me.out and finish_clock>=WATCH_WINDOW:finish_skip=true
  var sim_budget=18000 if finish_skip else clampi(int(dt*250000.),1000,8500)
  var ready=not _offer_watch() and (not standings or standings.advance_results(sim_budget))
  if ready and (finish_skip or finish_clock>(3.2 if game.me.out else 1.98)):
   state="results"
   if standings:
    game.cars=standings.cars
    game.me=standings.me
    game.leaders=standings.leaders
    game.rank=standings.rank
    game.items.clear()
    standings=null
   var progress=album.score_run(cfg,game)
   if game.relay:
    progress=game.relay.settle(cfg,game) or progress
    if game.relay.course.expired:
     relay_seed=(relay_seed*1664525+1013904223)&0x7fffffff
   if Records.finish(cfg,game) or progress:
    _save()
   if game.cup:_cup_status()
   if album.new_hat>=0 or album.gained>0:sound.cue("prize")
   gui.results(game,game.relay.best if game.relay else album.best[game.tour.id] if game.tour else _best())
   return
 _render(dt)

func _race_feed():
 return game if lan else standings

func _offer_watch()->bool:
 if not game or dialog or finish_skip:return false
 if lan:return state=="race" and (game.me.out or game.me.finish>0.) and Spectator.available(game)
 return state=="finish" and game.me.out and finish_clock<WATCH_WINDOW and Spectator.available(standings)

func _follow(direction:int):
 var source=_race_feed()
 var next=spectator.choose(source,direction)
 if next<0:
  _stop_watching()
  return
 if next==watch_id:return
 if watch_id<0:
  spectator.previous_camera=camera.mode
  if not lan:
   state="watch"
   credit=0.
   if not source.event.is_connected(_watch_event):source.event.connect(_watch_event)
   source.set_block_signals(false)
 spectator.target=next
 spectator.capture(source)
 touch.set_active(false)
 fill.visible=false
 pad.release()
 camera.reset()
 fx.reset()
 rig_pending.fill(0.)
 optical_reset=3
 sound.cue("click")

func _watch_event(kind:String,c:Dictionary,info):
 if watch_id<0 or kind in ["note","hint"]:return
 var feed=spectator.frame
 var who:Dictionary=feed.cars[c.idx]
 if who.lap!=feed.me.lap or absf(who.s-feed.me.s)>54.:return
 fx.event(kind,who,info,feed)
 sound.event(kind,who,info,feed)

func _stop_watching():
 if watch_id<0:return
 camera.mode=spectator.previous_camera
 spectator.target=-1
 spectator.frame=Race.new()
 if not lan:
  standings.set_block_signals(true)
  state="finish"
  finish_skip=true
  finish_clock=3.3
  _clear_watch_view()
  _render(0.)
 else:_clear_watch_view()

func _clear_watch_view():
 camera.reset()
 fx.reset()
 optical_reset=3
 rig_pending.fill(0.)
 sound.drive(0,0,false,false,1.)
 sound.settle()
 pad.release()

func _watch_frame(dt):
 var steps:=0
 if not lan:
  credit+=dt
  steps=floori((credit+1.e-10)/TRACK_STEP)
  credit=maxf(0.,credit-steps*TRACK_STEP)
  if standings.advance_results(0,steps):
   _stop_watching()
   return
 _follow(0)
 if watch_id>=0:_render(dt)

func _broadcast_key(k:int):
 if watch_id>=0:
  if k in [KEY_A,KEY_LEFT,KEY_Q]:command("follow",-1)
  elif k in [KEY_D,KEY_RIGHT,KEY_E]:command("follow",1)
  elif k==KEY_C:command("camera",camera.mode+1)
  elif k>=KEY_1 and k<=KEY_4:command("camera",k-KEY_1)
  elif k in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE]:command("settle")
 elif k in [KEY_V,KEY_SPACE]:command("watch")
 elif lan and k==KEY_ESCAPE:_lan_leave()
 elif not lan and k in [KEY_ENTER,KEY_KP_ENTER,KEY_ESCAPE]:command("settle")

func _render(dt):
 var watching=watch_id>=0
 var feed=spectator.capture(_race_feed()) if watching else game
 var finishing=state=="finish" or (lan and not watching and (game.me.out or game.me.finish>0.))
 var driving_view=watching or (state=="race" and not finishing)
 var me=feed.me
 var track=feed.track
 if reel and last_clip!=reel.index:
  fx.reset()
  last_clip=reel.index
  stage.choose(feed.forest)
  stage.evening(reel.evening)
  optical_reset=3
 # Read the replicated lap even if the transition packet was dropped.
 if driving_view and rendered_lap!=me.lap:
  rendered_lap=me.lap
  # Rebase only the view direction. Retain the driver's glance, suspension,
  # boost FOV and chase distance as the timing straight changes coordinates.
  camera.previous=-1
  fx.reset()
  gui.dashboard.reset()
  gui.remaining=0.
  rig_pending.fill(0.)
  optical_reset=3
 var s=me.s
 if driving_view:lap_link.follow(feed,stage.dusk)
 else:lap_link.visible=false
 stage.drive(s,feed.open,me.alt,elapsed)
 Contact.update(feed)
 if gates.visible:gates.follow(feed)
 if signs.visible:signs.follow(me)
 if festival.visible:festival.follow(feed,elapsed)
 if tokens.visible:tokens.follow(feed,elapsed)
 if oranges.visible:oranges.follow(feed)
 if not ghost.samples.is_empty():ghost.follow(feed)
 camera.reverse=pad.rear or not testing and (Input.is_key_pressed(KEY_R) or (touch.active and touch.reverse))
 if state=="reel":
  var lens=reel.aim(camera,get_viewport().get_visible_rect().size.aspect())
  var action=reel.index in [2,4,6] and me.out and feed.time-me.outAt<1.37
  stage.portrait_shadow(lens)
  camera.focus(lens,.088 if reel.index==0 else (.034 if action else .131))
 elif finishing:camera.finish(feed,finish_clock,_hat_space() if not me.out else 0.)
 else:
  camera.racing(feed,count,dt,elapsed)
  if touch.active:
   if camera.reverse:touch.cancel_look()
   camera.free_look(feed,touch.look,dt)
  elif not camera.glance.is_zero_approx():camera.clear_glance()
 # Waiting stops the car and its effects, but camera controls still respond.
 var waiting=tutorial and tutorial.waiting
 if waiting:dt=0.
 var speed=0. if waiting else clampf(me.v/45.,0.,1.2)
 # Only continuous tracking shots have valid velocities across an entire
 # take. Close-ups with editorial cuts use focus and keep the shutter off.
 var tracking=state=="reel" and reel.index in [1,7,8]
 var driving=driving_view and not waiting and count<=0. and camera.mode!=3 and not camera.reverse
 var moving=camera.motion>.0 and quality!=2 and (driving or tracking)
 motes.follow(camera,elapsed,stage.last_tint,quality,speed*camera.motion if moving else .0)
 if previous_view!=camera.mode:
  previous_view=camera.mode
  optical_reset=3
 if not moving:optical_reset=3
 var permitted=moving and optical_reset<=0
 if optical_reset>0:optical_reset-=1
 var vectors=false
 if shutter:
  var disk=Shutter.light(camera,stage.sun.light_energy,stage.last_tint,stage.to_sun) if quality<2 else Vector4.ZERO
  vectors=shutter.update(dt,permitted,speed,camera.seat.visible,camera.boom,camera.near_miss,camera.flow_center,quality,disk,camera.motion)
 var fallback=permitted and not vectors
 var strength=camera.motion*(.028*speed*speed+.012*camera.boom+.011*camera.near_miss) if fallback else .0
 grade.set_shader_parameter("flow",Vector2(strength,camera.lateral_flow*camera.motion if fallback else .0))
 grade.set_shader_parameter("center",camera.flow_center)
 grade.set_shader_parameter("cockpit",float(camera.seat.visible))
 grade.set_shader_parameter("impulse",camera.shake*camera.motion if driving_view else .0)
 var protect_view=driving_view and count<=0. and not camera.seat.visible and not feed.solo
 var focus:Vector3=track.pose(s,me.u,me.alt,me.height+1.1) if protect_view else Vector3.ZERO
 var screen_focus:=Vector2.ZERO
 if protect_view:
  screen_focus=camera.unproject_position(focus)/get_viewport().get_visible_rect().size
 for c in feed.cars:
  var model=rigs[c.idx]
  var across_line=c.lap!=me.lap
  var render_s=c.s+(c.lap-me.lap)*Race.L
  var distance=absf(render_s-s)
  var down=feed.time-c.outAt+finish_clock
  c.retire_age=maxf(0.,down) if c.out else 0.
  # Keep nearby racers in sight through the link. Their race coordinates,
  # interactions and timing still belong to their actual laps.
  var in_link=lap_link.visible and not c.out and (c.s if c.lap>1 else Race.L-c.s)<lap_link.HALF
  var show_car=(not across_line or in_link) and not c.off and distance<135 and not (c.finish and c.bot)
  if c.out and down>5. and c.bot:show_car=false
  var inside=not c.bot and camera.seat.visible
  if not c.bot:model.cockpit_shadow(inside and quality<2)
  if inside and quality==2:show_car=false
  model.visible=show_car
  if not show_car:
   model.clear_sight_cut()
   rig_pending[c.idx]=0.
   continue
  if c.out:
   var scatter=Wreck.offset(c,down,track)
   var settled=track.rotation(c.s+scatter.y,c.alt)
   model.position=track.pose(c.s+scatter.y,c.u+scatter.x,c.alt,Wreck.lift(c.idx,down)+Contact.deck(feed.forest,c.s+scatter.y,c.u+scatter.x,c.alt))
   model.rotation=Vector3(settled.x,settled.y+Wreck.twist(c.idx,down),.0)
  else:
   var road=track.rotation(render_s,c.alt)
   var fall:float=c.crash/c.spec.recovery
   var tip:float=sin(PI*fall)
   var hop:float=.11*absf(sin(c.wobble*17.))*c.wobble
   var bank:float=c.roll_angle if c.air else c.contact_roll
   var yaw:float=c.steer*.17+c.slide*.32 if reel else c.yaw
   var pitch:float=road.x+c.slope+c.contact_pitch
   bank+=c.tumble*TAU*fall*(2. if c.idx==0 else 1.)+c.wobble*.24*sin(c.wobble*19.)
   yaw+=c.tumble*tip*(1.57 if c.idx==2 else .74)
   # Rotate around the centre of the chassis instead of a contact patch.
   var stand:float=1.05*tip+.88*(1.-cos(bank)*cos(c.flip if c.air else 0.))
   model.position=track.pose(render_s,c.u,c.alt,maxf(.0,c.height)+c.contact_heave+stand+hop)
   model.rotation=Vector3(pitch,road.y-yaw,bank)
  if protect_view and c.bot and distance<24.:
   model.update_sight_cut(camera.position,focus,screen_focus,dt)
  else:
   model.clear_sight_cut()
  model.driver_only(c.out,c.cause=="backfire")
  # Keep physics, root transforms and weapon timing at full rate. Only batch
  # the joints of cars well behind the current camera, including in reverse.
  var rig_dt=dt+rig_pending[c.idx]
  if mobile_power.active and driving_view and c.bot and not c.out and distance>18. and c.salvo<=0. and c.cast<=0.:
   if camera.basis.z.dot(model.position-camera.position)>8. and rig_dt<.065:
    rig_pending[c.idx]=rig_dt
    continue
  rig_pending[c.idx]=0.
  model.update_car(c,elapsed,rig_dt)
 if finishing:_cheer()
 fx.seat=camera.seat if camera.seat.visible else null
 fx.advance(feed,dt)
 if watching or finishing:
  touch.set_active(false)
  gui.broadcast(feed,camera.mode,finish_clock,_offer_watch(),lan!=null,watching,WATCH_WINDOW-finish_clock,finish_skip)
 elif state=="race":
  gui.hud(game,camera.mode,count,hidden_ui)
  touch.countdown=count
  var lesson_done=tutorial and tutorial.step==Race.Tutorial.DONE
  touch.set_active(not lesson_done and not pad.active and (count<=0. or (game.caps!=null and count<=1.3)) and dialog=="" and not hidden_ui,game)
 else:
  touch.set_active(false)
 if not finishing and not waiting:
  sound.motion(feed,dt,camera.mode if driving_view else 0)
  sound.drive(me.v,absf(me.steer),me.nitro or me.boost>0. or me.overdrive>0.,feed.forest,dt)
