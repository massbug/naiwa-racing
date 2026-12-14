extends Node3D
const Race=preload("res://race/race.gd")
const Reel=preload("res://race/reel.gd")
const Rig=preload("res://vehicles/rig.gd")
const Shutter=preload("res://runtime/effects/shutter.gd")
const Wreck=preload("res://runtime/wreckage.gd")
const Contact=preload("res://landscape/contact.gd")
const QUALITY=["极致画质","高画质","流畅画质"]
const TRACK_STEP=1./90.
const SETTINGS="user://rally.cfg"
@onready var stage=$Stage
@onready var camera=$Camera
var gui=preload("res://ui/hud.gd").new()
var touch=preload("res://ui/touch.gd").new()
var sound=preload("res://ui/audio.gd").new()
var fx=preload("res://ui/effects.gd").new()
var rigs=[]
var preview=Race.Track.new()
var _previews:Dictionary={}
var staging:=false
var theme:AudioStreamPlayer
var mix_row:=0
var mix_dirty:=false
var game
var reel
var state="menu"
var dialog=""
var cfg=ConfigFile.new()
var selected=1
var woods=false
var solo=false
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
var budget=preload("res://runtime/frame_budget.gd").new()
var grade=ShaderMaterial.new()
var shutter:Shutter
var optical_reset=0
var previous_view=-1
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
 cfg.load(SETTINGS)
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
 add_child(fx)
 fx.boat=rigs[1]
 add_child(sound)
 _lens()
 add_child(gui)
 add_child(touch)
 gui.action.connect(command)
 get_window().size_changed.connect(_viewport_changed)
 get_window().focus_exited.connect(_lost_focus)
 sound.toggle(muted)
 _viewport_changed()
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

func open_menu():
 staging=false
 _home()
 gui.visible=true
 process_mode=Node.PROCESS_MODE_INHERIT

func _viewport_changed():
 budget.reset()
 stage.set_quality(quality)
 camera.hq=quality!=2
 fx.quality=quality
 if shutter:shutter.enabled=quality!=2
 if glass_layer:glass_layer.visible=quality!=2
 grade.set_shader_parameter("recovery",.46 if quality==1 else .0)
 optical_reset=3

func _record():
 return ("trail" if woods else "pass")+("_solo" if solo else "_race")
func _best():
 return cfg.get_value("records",_record(),0.0)
func _save():
 if not testing:
  cfg.set_value("game","muted",muted)
  cfg.set_value("game","quality",quality)
  cfg.set_value("game","quality_format",2)
  sound.levels.store_in(cfg)
  cfg.save(SETTINGS)
  mix_dirty=false

func _clear():
 budget.reset()
 var vp=get_viewport()
 if absf(vp.scaling_3d_scale-stage.scale_target)>.001:vp.scaling_3d_scale=stage.scale_target
 dialog=""
 fx.reset()
 previous_view=-1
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
  rig.cockpit_shadow(false)
  rig.driver_only(false)
 sound.drive(0,0,false,false,1.)
 elapsed=0.
 hidden_ui=false
 credit=0.
 last_clip=-1
 finish_clock=0.
 count=0.
 game=null
 reel=null

func _home():
 _clear()
 state="menu"
 _menu()

func _menu():
 preview=_route(woods)
 stage.choose(woods)
 sound.showroom(woods)
 gui.menu(selected,woods,solo,quality,muted,_best())
 _showroom(0.)

func _showroom(dt):
 var s=12.49 if woods else 1346.
 stage.drive(s,false,false,elapsed)
 var order=[selected]
 for idx in [1,3,2,4,0]:
  if idx!=selected:order.append(idx)
 for i in 5:
  var obj=rigs[order[i]]
  var base=s-[0.,4.4,9.9,15.5,22.3][i]
  var lane=[0.,-4.25,4.6,1.4,-3.9][i]
  obj.visible=true
  obj.position=preview.pose(base,lane)
  obj.rotation=preview.rotation(base)+Vector3(0.,[.034 if woods else -.14,.01,-.13,.04,-.09][i],0.)
  obj.update_car({"steer":sin(.77*elapsed+.8*i)*.064},elapsed,dt)
 camera.showroom(preview,s,elapsed)

func _start():
 _clear()
 state="race"
 game=Race.new()
 game.setup(selected,woods,solo,1617 if testing else randi()&0x7fffffff)
 game.event.connect(_event)
 stage.choose(woods)
 camera.mode=2 if woods else 0
 count=3.2
 sound.cue("start")
 _render(0.)

func _demo():
 _clear()
 state="reel"
 reel=Reel.new()
 game=reel.race
 game.event.connect(_event)
 stage.choose(false)
 gui.reel()
 _render(0.)

func _lost_focus():
 if auto_pause and state=="race" and not dialog:_pause()

func _pause():
 dialog="pause"
 touch.set_active(false)
 sound.drive(0,0,false,false,1.)
 gui.pause(camera.mode,quality,muted)

func _resume():
 dialog=""
 if state=="menu":_menu()
 elif state=="race":gui.hud(game,camera.mode,count,hidden_ui)

func _mix_show():
 gui.mixer(sound.levels,mix_row,muted)

func _mix_set(value:int,preview:bool):
 sound.levels.set_level(mix_row,value)
 mix_dirty=true
 _mix_show()
 if preview:sound.audition(mix_row,selected,woods)

func _mix_close():
 if mix_dirty:_save()
 sound.end_audition()
 if state=="race":_pause()
 else:_resume()

func _mix_key(k:int):
 if k in [KEY_N,KEY_ESCAPE,KEY_ENTER,KEY_P]:_mix_close()
 elif k==KEY_M:command("sound")
 elif k==KEY_R:command("mix_reset")
 elif k in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
  command("mix_row",posmod(mix_row+(1 if k in [KEY_DOWN,KEY_S] else -1),sound.levels.KEYS.size()))
 elif k in [KEY_LEFT,KEY_RIGHT,KEY_A,KEY_D]:
  _mix_set(sound.levels.value[mix_row]+(5 if k in [KEY_RIGHT,KEY_D] else -5),true)
 elif k==KEY_SPACE:sound.audition(mix_row,selected,woods)

func _exit_tree():
 if mix_dirty:_save()

func _notification(what:int):
 if what==NOTIFICATION_WM_GO_BACK_REQUEST:
  if dialog=="mix":_mix_close()
  elif dialog!="":command("resume")
  elif state=="race":_pause()
  elif state in ["reel","results"]:_home()

func command(cmd:String,value:int=0):
 if cmd in ["solo","quality","help","resume"] and not testing:sound.cue("click")
 match cmd:
  "mix":
   if state not in ["menu","race"]:return
   if state=="race" and dialog!="pause":_pause()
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
  "home":_home()
  "start","again":_start()
  "reel":_demo()
  "course":
   if woods!=bool(value):sound.course_select(bool(value))
   woods=bool(value)
   _menu()
  "solo":
   solo=not solo
   _menu()
  "car":
   selected=value
   sound.car_select(selected)
   _menu()
  "camera":
   camera.mode=posmod(value,4)
   if dialog=="pause":gui.pause(camera.mode,quality,muted)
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
   if dialog=="mix":_mix_show()
   elif dialog=="pause":gui.pause(camera.mode,quality,muted)
   elif state=="menu":gui.menu(selected,woods,solo,quality,muted,_best())
   else:gui.flash(QUALITY[quality] if cmd=="quality" else ("声音关" if muted else "声音开"))

var _restore_window_mode:=Window.MODE_WINDOWED

func _unhandled_key_input(e:InputEvent):
 if not (e is InputEventKey) or not e.pressed or e.echo or e.meta_pressed or e.ctrl_pressed:return
 var k=e.keycode
 if k==KEY_F11:
  var w=get_window()
  if w.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN]:
   w.mode=_restore_window_mode
  else:
   _restore_window_mode=w.mode
   w.mode=Window.MODE_FULLSCREEN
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
  if k==KEY_ESCAPE or k==KEY_P or k==KEY_ENTER:command("resume")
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
  elif k in [KEY_A,KEY_D,KEY_LEFT,KEY_RIGHT]:
   var d=1 if k in [KEY_D,KEY_RIGHT] else -1
   command("car",Race.LINE_UP[posmod(Race.LINE_UP.find(selected)+d,5)])
  elif k>=KEY_1 and k<=KEY_5:command("car",Race.LINE_UP[k-KEY_1])
  elif k==KEY_F1:command("help")
 elif state=="race":
  if k==KEY_ESCAPE or k==KEY_P:_pause()
  if k==KEY_C:command("camera",camera.mode+1)
  if k>=KEY_1 and k<=KEY_4:command("camera",k-KEY_1)
  if k==KEY_H:hidden_ui=not hidden_ui
  if count<=0.:
   if k==KEY_SPACE:primary=true
   if k==KEY_F:secondary=true
 else:
  if k==KEY_ENTER:_start()
  if k==KEY_ESCAPE:_home()

func _input_state():
 if testing:return fixed_inputs
 var kb_steer=float(Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT))-float(Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT))
 var touch_on=touch.active
 return {"steer":clampf(kb_steer+(touch.steer if touch_on else 0.0),-1.0,1.0),
  "throttle":Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or (touch_on and touch.throttle),
  "brake":Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or (touch_on and touch.brake),
  "nitro":Input.is_key_pressed(KEY_SHIFT) or (touch_on and touch.nitro),
  "skill":primary or Input.is_key_pressed(KEY_SPACE) or (touch_on and touch.consume_skill()),
  "alt":secondary or Input.is_key_pressed(KEY_F) or (touch_on and touch.consume_alt())}

func _event(kind:String,c:Dictionary,info):
 if absf(game.me.s-c.s)>110. and not reel:return
 fx.event(kind,c,info,game)
 if kind=="note":
  if not reel:gui.flash(str(info))
  return
 if not c.bot or absf(game.me.s-c.s)<31. or reel:
  sound.event(kind,c,info,game)
 if not c.bot and kind in ["wall","hit","land","out","gate"]:
  camera.bump(.28 if kind=="land" else .81)
 if kind=="hint":gui.flash("右侧近道",2.3)

func _process(delta):
 var dt=minf(.1,delta)
 if dialog or state=="results":
  budget.suspend()
  return
 if state=="menu" or (state=="race" and count>.42):stage.prime()
 if state=="race" and count<=0. and quality>0 and adaptive and Engine.get_write_movie_path().is_empty():
  budget.sample(get_viewport(),stage.scale_target,game.me.s)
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
  if count>0.:
   var old=ceili(count)
   count=maxf(0.,count-dt)
   if ceili(count)<old and count>0.:sound.cue("count")
  if count<=0.:
   credit+=dt
   var keys=_input_state()
   while credit>=TRACK_STEP and not game.done:
    game.step(TRACK_STEP,keys)
    credit-=TRACK_STEP
    primary=false
    secondary=false
   if game.done:
    state="finish"
    touch.set_active(false)
    gui.panel.visible=false
    sound.drive(0,0,false,false,1.)
    sound.settle()
 elif state=="finish":
  finish_clock+=dt
  if finish_clock>(3.2 if game.me.out else 1.98):
   state="results"
   game.settle_results()
   if game.me.finish>0. and (_best()==0. or game.me.finish<_best()):
    cfg.set_value("records",_record(),game.me.finish)
    _save()
   gui.results(game,_best())
   return
 _render(dt)

func _render(dt):
 var me=game.me
 var track=game.track
 if reel and last_clip!=reel.index:
  fx.reset()
  last_clip=reel.index
 var s=me.s
 stage.drive(s,game.open,me.alt,elapsed)
 Contact.update(game)
 camera.reverse=not testing and (Input.is_key_pressed(KEY_R) or (touch.active and touch.reverse))
 if state=="reel":
  var lens=reel.aim(camera,get_viewport().get_visible_rect().size.aspect())
  var action=reel.index in [2,4,6] and me.out and game.time-me.outAt<1.37
  stage.portrait_shadow(lens)
  camera.focus(lens,.088 if reel.index==0 else (.034 if action else .131))
 elif state=="finish":camera.finish(game,finish_clock)
 else:camera.racing(game,count,dt,elapsed)
 var speed=clampf(me.v/45.,0.,1.2)
 var moving=quality!=2 and state=="race" and count<=0. and camera.mode!=3 and not camera.reverse
 if previous_view!=camera.mode:
  previous_view=camera.mode
  optical_reset=3
 if not moving:optical_reset=3
 var permitted=moving and optical_reset<=0
 if optical_reset>0:optical_reset-=1
 var vectors=false
 if shutter:
  var disk=Shutter.light(camera,stage.sun.light_energy,stage.last_tint) if quality<2 else Vector4.ZERO
  vectors=shutter.update(dt,permitted,speed,camera.seat.visible,camera.boom,camera.near_miss,camera.flow_center,quality,disk)
 var fallback=permitted and not vectors
 var strength=(.028*speed*speed+.012*camera.boom+.011*camera.near_miss) if fallback else .0
 grade.set_shader_parameter("flow",Vector2(strength,camera.lateral_flow if fallback else .0))
 grade.set_shader_parameter("center",camera.flow_center)
 grade.set_shader_parameter("cockpit",float(camera.seat.visible))
 grade.set_shader_parameter("impulse",camera.shake if state=="race" else .0)
 for c in game.cars:
  var model=rigs[c.idx]
  var distance=absf(c.s-s)
  var down=game.time-c.outAt+finish_clock
  c.retire_age=maxf(0.,down) if c.out else 0.
  var show_car=not c.off and distance<135 and not (c.finish and c.bot)
  if c.out and down>5. and c.bot:show_car=false
  var inside=not c.bot and camera.seat.visible
  if not c.bot:model.cockpit_shadow(inside and quality<2)
  if inside and quality==2:show_car=false
  if c.bot and state=="race" and count<=0. and show_car:
   # A rival behind the driver must never fill the follow camera.
   var ray=camera.position-track.pose(s,me.u,me.alt,me.height+1.)
   var v=track.pose(c.s,c.u,c.alt,c.height+1.)-track.pose(s,me.u,me.alt,me.height+1.)
   var projected=ray.dot(v)/maxf(.001,ray.length_squared())
   if projected>.13 and projected<1.4 and (v-ray*projected).length()<1.72:show_car=false
  model.visible=show_car
  if not show_car:continue
  if c.out:
   var scatter=Wreck.offset(c,down,track)
   var settled=track.rotation(c.s+scatter.y,c.alt)
   model.position=track.pose(c.s+scatter.y,c.u+scatter.x,c.alt,Wreck.lift(c.idx,down)+Contact.deck(game.forest,c.s+scatter.y,c.u+scatter.x,c.alt))
   model.rotation=Vector3(settled.x,settled.y+Wreck.twist(c.idx,down),.0)
  else:
   var road=track.rotation(c.s,c.alt)
   model.position=track.pose(c.s,c.u,c.alt,maxf(.0,c.height)+c.contact_heave)
   model.rotation=Vector3(road.x+c.slope+c.contact_pitch,road.y-c.steer*.17-c.slide*.32,clampf(-.1*c.slide-.11*c.steer,-.15,.15) if c.air else c.contact_roll)
  model.driver_only(c.out,c.cause=="backfire")
  model.update_car(c,elapsed,dt)
 fx.seat=camera.seat if camera.seat.visible else null
 fx.advance(game,dt)
 if state=="race":
  gui.hud(game,camera.mode,count,hidden_ui)
  touch.set_active(count<=0. and dialog=="" and not hidden_ui,game)
 else:
  touch.set_active(false)
 if state!="finish":
  sound.motion(game,dt,camera.mode if state=="race" else 0)
  sound.drive(me.v,absf(me.steer),me.nitro or me.boost>0.,game.forest,dt)
