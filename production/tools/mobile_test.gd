extends SceneTree
## NAIWA_TOUCH=1 and --headless. Do not persist scores or preferences.
const Governor=preload("res://runtime/mobile_power.gd")
const ThemePlayer=preload("res://ui/theme.gd")
var game
var pad

func _init():
 call_deferred("run")

func pointer(i:int,p:Vector2,kind:String):
 var e=InputEventScreenDrag.new() if kind=="drag" else InputEventScreenTouch.new()
 e.position=pad.panel.get_global_transform_with_canvas()*p
 e.index=i
 if kind!="drag":e.pressed=kind=="press"
 root.push_input(e,true)

func thermal():
 var governor=Governor.new()
 for state in ["menu","reel","race","results"]:
  governor.plan(state,"")
  assert(governor.cap=={"menu":30,"reel":30,"race":60,"results":15}[state])
 governor.plan("race","pause")
 assert(governor.cap==15)
 for level in [0,1,2,3,4]:
  governor.sample(level,0)
  governor.plan("race","")
  assert(governor.cap==[60,60,45,30,15][level])
 governor.sample(0,1000)
 governor.sample(0,14000)
 assert(governor.severity==4)
 governor.sample(0,17000)
 assert(governor.severity==3)
 governor.mode=0
 governor.sample(0,18000)
 governor.sample(0,34000)
 governor.plan("race","")
 assert(governor.cap==30)

func run():
 thermal()
 change_scene_to_file("res://launch.tscn")
 for i in 1600:
  await process_frame
  if current_scene and current_scene.name=="NaiwaRacing":break
 game=current_scene
 pad=game.touch
 assert(pad.enabled)
 if game.tutorial!=null:
  game.testing=true
  game.command("skip_tutorial")
  game.testing=false
  assert(game.state=="menu" and game.tutorial==null)
 var music=ThemePlayer.new()
 root.add_child(music)
 music.start(false,1.)
 music.follow(game)
 game.command("start")
 for i in 30:music._process(.016)
 assert(not music.playing and music.gain==0.)
 game.count=0.
 await process_frame
 await process_frame
 for i in 100:music._process(.016)
 assert(music.stream==ThemePlayer.RACE_SONG and music.stream.loop and music.playing and music.gain>.2)
 var car=game.game.me
 var original=car.s
 car.s=2050.
 music._process(.016)
 var cruise=music.gain
 assert(music.pitch_scale==1. and absf(cruise-music.RACE_GAIN)<.001)
 car.lap=2
 for i in 30:music._process(.016)
 assert(music.pitch_scale==1. and music.gain>cruise+.02)
 car.lap=1
 car.s=original
 music.silence(true)
 assert(not music.playing)
 music.silence(false)
 music._process(.016)
 assert(music.playing)
 var area=pad._look_area
 var origin=area.get_center()
 pointer(0,pad._zones.stick.get_center()+Vector2(60.,0.),"press")
 pointer(1,origin,"press")
 pointer(1,pad._zones.skill.get_center(),"drag")
 assert(pad.steer>.1 and pad.look.x>.1 and not pad.skill_held and not pad.consume_skill())
 pointer(1,origin,"release")
 pointer(0,origin,"release")
 assert(pad.look==Vector2.ZERO)
 for mode in 4:
  game.command("camera",mode)
  pointer(1,origin,"press")
  pointer(1,origin+Vector2(320,-102),"drag")
  for i in 8:await process_frame
  assert(absf(game.camera.glance.x)>.4 and game.camera.transform.is_finite())
  pointer(1,origin,"release")
  for i in 30:await process_frame
  assert(game.camera.glance.length()<.03)
 game.command("pause")
 assert(pad.look==Vector2.ZERO and game.camera.glance==Vector2.ZERO)
 for i in 30:music._process(.016)
 assert(music.playing and music.gain<.18 and game.sound._score_tone.cutoff_hz<1700.)
 game.command("home")
 for i in 100:music._process(.016)
 assert(music.stream==ThemePlayer.SONG and music.playing)
 game.stage.drive(842.,false,false,0.)
 assert(game.stage.env.fog_density<.005)
 game.command("course",1)
 game.command("start")
 game.count=0.
 for i in 100:music._process(.016)
 assert(music.stream==ThemePlayer.FOREST_SONG and music.stream.loop and music.playing)
 game.sound.levels.set_level(0,0)
 for i in 30:music._process(.016)
 assert(not music.playing)
 game.sound.levels.reset()
 game.command("pause")
 game.command("home")
 music.silence(true)
 for i in 16:await process_frame
 print("PASS mobile power, HUD, multi-touch, camera modes, music, fog")
 quit()
