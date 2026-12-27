extends SceneTree
## Simulate five different tyre footprints over both tracks plus the tunnel.
## The reference is an independently transformed wheel-centre projection.
const Race=preload("res://race/race.gd")
const Ground=preload("res://landscape/contact.gd")
const Rig=preload("res://vehicles/rig.gd")
func _init():
 call_deferred("run")
func run():
 for phase in 3:
  var sampled:=PackedFloat32Array()
  var all_r:=PackedFloat32Array()
  var worst:=[0.]
  var t=Race.new()
  t.setup(1,phase==1,false,6655)
  var road=t.track
  for c in t.cars:
   var model=Rig.new()
   root.add_child(model)
   model.setup(c.idx)
   var footprint=Rig.AXLES[c.idx]
   c.alt=phase==2
   for k in range(1594 if phase==2 else 1,2216 if phase==2 else 2401,2):
    var s:=k+.4
    c.s=s
    c.v=37.
    c.u=sin(s*.036+c.idx)*(1.8 if phase==1 else (2.7 if phase==2 else 4.43))
    c.steer=sin(s*.117)*.46
    c.slide=sin(s*.061)*.19
    c.yaw=c.steer*.17+c.slide*.32
    c.height=road.takeoff(s)
    c.slope=atan2(road.takeoff(s+.1)-road.takeoff(s-.1),.2)
    if c.slope<-.1:continue
    Ground._fit(road,c)
    var rot=road.rotation(s,c.alt)
    model.position=road.pose(s,c.u,c.alt,c.height+c.contact_heave)
    model.rotation=Vector3(rot.x+c.slope+c.contact_pitch,rot.y-c.yaw,c.contact_roll)
    if k%157==1:model.update_car(c,s/37.,1./60.)
    for j in 4:
     var patch=Vector3(footprint[0 if j<2 else 2]*(1. if j%2==0 else -1.),c.hub[j],footprint[1 if j<2 else 3])
     var world:Vector3=model.global_transform*patch
     var station:float=s-patch.z
     var lane:float=c.u+patch.x
     for it in 3:
      var p:Vector3=world-road.pose(station,lane,c.alt)
      var za:Vector3=road.pose(station+.12,lane,c.alt)-road.pose(station-.12,lane,c.alt)
      var xa:Vector3=road.pose(station,lane+1.,c.alt)-road.pose(station,lane,c.alt)
      p.y=.0
      za.y=.0
      station+=.24*za.dot(p)/maxf(za.length_squared(),.0001)
      lane+=p.dot(xa)
     var error:float=1000.*absf(world.y-road.height(station)-Ground.deck(road.forest,station,lane,c.alt))
     if error>worst[0]:worst=[error,s,c.idx,lane,c.u]
     all_r.append(error)
     if absf(lane)<road.half_width(station)-.14:sampled.append(error)
   model.free()
  sampled.sort()
  all_r.sort()
  print("Pass ",phase," n=",sampled.size()," median=",snappedf(sampled[sampled.size()/2],.01)," mm p95=",snappedf(sampled[int(sampled.size()*.95)],.01)," mm p99=",snappedf(sampled[int(sampled.size()*.99)],.01)," mm max=",snappedf(sampled[-1],.01)," overall ",worst)
  assert(sampled[int(sampled.size()*.95)]<16.)
 quit()
