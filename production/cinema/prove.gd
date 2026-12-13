extends SceneTree
const Pilot=preload("res://production/cinema/pilot.gd")
const Race=preload("res://race/race.gd")
var r=Race.new()
var events={}
var focus={}
func _init():
 r.event.connect(note)
 for key in Pilot.RUNS:
  var tests=8 if key=="regatta" else 1
  for j in tests:
   events.clear()
   focus.clear()
   var ride=Pilot.new(key,j)
   r.setup(ride.cfg[0],ride.cfg[1],ride.cfg[2],1617)
   var time=.0
   for frame in range(7100):
    if r.done:break
    var keys=ride.controls(r)
    time+=1./60.
    while time>=1./90. and not r.done:
     r.step(1./90.,keys)
     time-=1./90.
   var c=r.me
   print(key," ",j," ",int(c.s),"m  ",snappedf(r.time,.01),"s  ",int(ride.max_speed*3.6),"km/h  P",r.rank,"  jumps ",c.flights,"  turns ",ride.total_steer," ",c.usedTunnel," ",c.cause," ",events," actors ",focus)
 quit()
func note(k,c,_info):
 if not c.bot and k in ["land","hit","jam","out","wall","skill","drift","block","strip"]:events[k]=events.get(k,0)+1
 if k=="out":focus[c.idx]=int(c.s)
