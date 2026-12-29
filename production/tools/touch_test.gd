extends SceneTree
## Run with --headless and NAIWA_TOUCH=1.
const Race=preload("res://race/race.gd")
const Touch=preload("res://ui/touch.gd")
const Launch=preload("res://ui/launch.gd")
var pad
var race=Race.new()

func _init():
 call_deferred("run")

func finger(index:int,point:Vector2,down:bool,cancel:=false):
 var event=InputEventScreenTouch.new()
 event.index=index
 event.position=point
 event.pressed=down
 event.canceled=cancel
 pad._input(event)

func drag(index:int,point:Vector2):
 var event=InputEventScreenDrag.new()
 event.index=index
 event.position=point
 pad._input(event)

func run():
 assert(Touch.is_touch_platform())
 pad=Touch.new()
 root.add_child(pad)
 await process_frame
 race.setup(2,false,false)
 pad.set_active(true,race)
 var count=0
 for view in [Vector2(1600,900),Vector2(1954,900),Vector2(1600,1200),Vector2(2100,900)]:
  assert(Launch.cover_rect(view,0.)==Launch.cover_rect(view,4.))
  var area=Rect2(Vector2(84,20),view-Vector2(130,58))
  for driver in Race.DRIVERS.size():
   pad.current=driver
   for auto in [true,false]:
    pad.auto_throttle=auto
    for preset in 3:
     pad.button_size=preset
     pad._layout(area)
     assert(pad._zones.has("alt")== (Race.DRIVERS[driver].alt!=""))
     assert(pad._zones.has("gas")!=auto)
     for key in pad._zones:
      var box:Rect2=pad._zones[key]
      var center=box.get_center()
      assert(area.encloses(box))
      assert(pad._hit_zone(center)==key)
      assert(not pad._inside(key,box.position,7.))
      for other in pad._zones:
       if other==key:continue
       var target:Rect2=pad._zones[other]
       var gap=center.distance_to(target.get_center())-(box.size.x+target.size.x)*.5
       assert(gap>=(19. if "stick" in [key,other] else 14.))
       if key=="nitro" and other in ["skill","alt"]:
        assert(gap>=48.) # Leave room for the tutorial ring even on the small preset.
     count+=1
 pad.current=2
 # The large preset must still clear the two-line relay panel.
 var leg=Race.Relay.new()
 leg.load_from(ConfigFile.new(),2,false,1617)
 leg.kept=Race.Relay.MINT
 race.setup(2,false,true,1617,-1,-1,leg)
 pad.button_size=2
 pad._layout(Rect2(0,0,1600,900))
 assert(pad._zones.skill.position.y>=292.)
 race.setup(2,false,false)
 pad.button_size=1
 pad.auto_throttle=true
 pad._compute_layout()
 var zones=pad._zones
 var center=zones.stick.get_center()
 finger(3,zones.reverse.get_center(),true)
 assert(pad.reverse)
 finger(3,zones.reverse.get_center(),false)
 assert(not pad.reverse)
 finger(2,center,true)
 drag(2,center+Vector2(5,80))
 assert(pad.steer==0. and pad.pitch>.6)
 drag(2,center+Vector2(55,-20))
 assert(pad.steer>0.2 and pad.steer<0.5)
 finger(4,zones.brake.get_center(),true)
 assert(pad.brake and not pad.throttle and pad.steer>0.2)
 drag(2,center-Vector2(310,280))
 assert(pad.steer==-1. and pad.pitch==-1. and pad.brake)
 drag(4,zones.skill.get_center())
 assert(not pad.consume_skill() and not pad.brake and pad.consume_cancel() and not pad.consume_cancel())
 finger(4,zones.skill.get_center(),false)
 finger(5,zones.skill.get_center(),true)
 finger(5,zones.skill.get_center(),false)
 assert(pad.consume_skill() and not pad.consume_skill())
 finger(2,center,false,true)
 assert(pad.steer==0. and pad.pitch==0. and pad._knob==Vector2.ZERO)
 finger(1,zones.alt.get_center(),true)
 finger(0,zones.nitro.get_center(),true)
 assert(pad.consume_alt() and pad.nitro)
 await process_frame
 pad.set_active(false)
 assert(not pad.nitro and not pad.consume_alt() and pad._fingers.is_empty())
 # Draw the manual pedal, active drift, cooldown and disabled states.
 pad.auto_throttle=false
 pad.set_active(true,race)
 finger(1,pad._zones.gas.get_center(),true)
 assert(pad.throttle)
 race.me.drift=.65
 race.me.cd=2.8
 race.me.jam=.2
 await process_frame
 race.me.cd=0.
 race.me.jam=0.
 race.me.energy=100.
 pad.set_active(true,race)
 await process_frame
 pad.set_active(false)
 var cfg=ConfigFile.new()
 pad.sensitivity=2
 pad.store_in(cfg)
 pad.sensitivity=0
 pad.read(cfg)
 assert(pad.sensitivity==2)
 print("Touch checks passed: ",count," layouts, multi-touch, latches, cancellation, reset, preferences")
 quit()
