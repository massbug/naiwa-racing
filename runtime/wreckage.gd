extends Node3D
## Non-interactive debris. The race sim retains the last legal centre-line
## coordinate. All displacement, orientation and bounces use race seconds.
## Every fracture has the local pivot of the intact assembly in Blender.
const PARTS=[
 preload("res://vehicles/salvage/Salvage0.scn"),preload("res://vehicles/salvage/Salvage1.scn"),
 preload("res://vehicles/salvage/Salvage2.scn"),preload("res://vehicles/salvage/Salvage3.scn"),
 preload("res://vehicles/salvage/Salvage4.scn")]
const Actor=preload("res://vehicles/puppet.gd")
const THROW=[Vector2(.52,1.72),Vector2(.16,.25),Vector2(-.78,.94),Vector2(.52,1.24),Vector2(.12,.68)]
const TWIST=[.21,-.104,-.28,.11,-.21]
const LIFT=[.0,.179,.0,.0,.083]
var clusters:Array[Node3D]=[]
var pieces:Array[Array]=[]
var age_cache:=[-1.,-1.,-1.,-1.,-1.]

static func offset(c:Dictionary,age:float,track)->Vector2:
 var id:int=c.idx
 var flight:=clampf(age/Actor.CONTACT[id],0.,1.)
 var slide:=clampf((age-Actor.CONTACT[id])/(Actor.REST[id]+.137-Actor.CONTACT[id]),0.,1.)
 var d:Vector2=THROW[id]
 var width:float=track.half_width(c.s)-.69
 if absf(c.u+d.x)>width:d.x=-d.x
 return d*(.876*flight+.124*slide*(2.-slide))

static func twist(id:int,age:float)->float:
 return TWIST[id]*smoothstep(.12,Actor.REST[id],age)

static func lift(id:int,age:float)->float:
 return LIFT[id]*smoothstep(.18,Actor.CONTACT[id],age)

func _ready():
 var rng:=RandomNumberGenerator.new()
 for i in 5:
  rng.seed=5078+i*11077
  var group:Node3D=PARTS[i].instantiate()
  group.visible=false
  clusters.append(group)
  add_child(group)
  var collection:=[]
  for node in group.get_children():
   if node is MeshInstance3D:
    collection.append(_fracture(i,node,rng))
  pieces.append(collection)

func _fracture(id:int,node:MeshInstance3D,rand:RandomNumberGenerator)->Dictionary:
 var n:=String(node.name)
 var start:=node.position
 var side:=signf(start.x) if absf(start.x)>.09 else (-1. if rand.randf()<.5 else 1.)
 var spin:=Vector3(rand.randfn(),rand.randfn(),rand.randfn()).normalized()
 var ext:=node.get_aabb().size*.5
 var axis:=Vector3.ZERO
 axis[ext.min_axis_index()]=1. if rand.randf()<.5 else -1.
 if axis.y!=0.:axis=Vector3.UP
 # Lay the thinnest dimension on the surface. Round parts roll first.
 var yaw:=rand.randf_range(-1.85,1.85)
 var flat:=Basis(Quaternion(axis,Vector3.UP))
 var travel:=Vector2(side*rand.randf_range(.47,2.3),-start.z*rand.randf_range(.27,.78)+rand.randf_range(-.43,1.36))
 var duration:=rand.randf_range(.41,.91)
 var elasticity:=rand.randf_range(.14,.31)
 var loft:=rand.randf_range(.35,1.71)
 var torque:=rand.randf_range(.61,1.43)
 var soot:=.0
 var crush:=Vector3.ONE
 if n.begins_with("Wheel") or n.begins_with("Cap") or n.begins_with("Rim"):
  travel*=1.47
  travel.y+=rand.randf_range(-1.6,1.45)
  elasticity=.32
  spin=Vector3.RIGHT if n.begins_with("Wheel") else Vector3.BACK
  torque=1.6
 if n.begins_with("Balloon"):
  duration+=.21
  elasticity=.59
  travel*=1.62
  loft*=1.27
 if n.begins_with("Drink"):
  loft*=1.86
  travel.y+=2.5
  elasticity=.41
 if n.begins_with("Plank"):
  soot=rand.randf_range(.55,1.)
  travel.x*=rand.randf_range(.32,1.48)
  duration+=.09
  loft*=1.47
  if n.ends_with("B"):travel.y-=.88
 if n.begins_with("Sheet") or n.begins_with("Hoop"):
  travel.y-=.88
  yaw*=.78
  travel.x*=1.64
 if id==1:
  soot=maxf(soot,rand.randf_range(.28,.82))
  if n=="Stem":travel=Vector2(-2.35,1.4)
  if n=="Mast" or n=="Stern" or n=="Flag":
   travel.x=-.61 if n=="Stern" else 1.7
   travel.y=-.85
 if id==0:
  if n in ["Cuff","Deck","Seat","BearerFront","Grips"]:travel.y-=1.58
  if n in ["CapFront","RimFront"]:travel.x=-2.35
 if id==2 and (n.begins_with("Carrier") or n=="Floor"):
  travel=Vector2(.48,-.54)
  yaw=.27
  loft=.06
  torque=.0
  duration=.31
 if id==4 and n.begins_with("Frame"):
  travel=Vector2(1.71 if n.ends_with("R") else -1.71,-.82)
  yaw*=.36
 if (id==1 and n=="Deck") or (id==4 and n=="Seat"):
  travel=Vector2(.1,.42) if id==1 else Vector2(.12,.67)
  flat=Basis.IDENTITY
  loft=.038
  yaw=TWIST[id]
  duration=.36
  torque=.0
  elasticity=.08
  crush.y=.62
  if id==1:soot=.92
 var last:=Basis(Vector3.UP,yaw)*flat
 var final_q:=last.get_rotation_quaternion()
 node.set_instance_shader_parameter("wear",Vector4(.16,.48 if id==3 else .0,.96,soot))
 return {"node":node,"origin":start,"half":ext,"delta":travel,"axis":spin,"omega":torque,"jump":duration,"loft":loft,
   "bounce":elasticity,"final":final_q,"rot":last,"scale":crush,"rubber":n.begins_with("Balloon")}

func reset():
 for j in 5:
  clusters[j].visible=false
  age_cache[j]=-1.

func advance(r):
 for c in r.cars:
  var id:int=c.idx
  var on:bool=c.lap==r.me.lap and c.out and not c.off and absf(r.me.s-c.s)<106. and (not c.bot or c.retire_age<5.3)
  if clusters[id].visible!=on:
   clusters[id].visible=on
   age_cache[id]=-1.
  if not on:continue
  var t:=minf(3.,c.retire_age)
  if t==age_cache[id]:continue
  age_cache[id]=t
  for b in pieces[id]:_at(r.track,c,b,t)

func _at(track,c:Dictionary,b:Dictionary,t:float):
 var p:Vector3=b.origin
 var ext:Vector3=b.half
 var u:=minf(1.,t/b.jump)
 var after:=maxf(0.,t-b.jump)
 var loss:float=b.bounce
 var bounce:=.0
 var tap:=.0
 var span:float=b.jump*loss
 var height:float=(b.loft+.46*p.y)*loss*loss
 for j in 4:
  if after<span:
   var x:=after/span
   bounce=height*(4.*x*(1.-x))
   tap=(1.-smoothstep(.0,minf(.126,span*.4),after))*pow(loss,j)
   break
  after-=span
  height*=loss*loss
  span*=loss
 var settle:=smoothstep(.39,1.+loss*.87,t/b.jump)
 var frac:float=clampf(t/(b.jump*(1.+loss*.87)),0.,1.)
 var rot:Basis=b.rot
 if settle<1.:
  var turns:float=roundf(b.omega)
  var arc:=Quaternion(b.axis,(1.-pow(1.-frac,1.46))*turns*TAU)
  rot=Basis(Quaternion.IDENTITY.slerp(b.final,settle)*arc)
 var sc:Vector3=Vector3.ONE.lerp(b.scale,u)
 if b.rubber:sc*=Vector3(1.+tap*.28,1.-tap*.41,1.+tap*.28)
 rot=rot.scaled_local(sc)
 var rest:=Vector3(rot.x.y,rot.y.y,rot.z.y).abs().dot(ext)
 var h:float=lerpf(p.y,rest,u)+4.*u*(1.-u)*b.loft+bounce
 var run:=u*(1.12-.32*u)+.2*(1.-exp(-4.5*maxf(0.,t-b.jump)))
 var distance:float=c.s-p.z+b.delta.y*run
 var w:float=track.half_width(distance)-.19
 var lane:float=clampf(c.u+p.x+b.delta.x*run,-w,w)
 var road:=Basis.from_euler(track.rotation(distance,c.alt))
 var point:Vector3=track.pose(distance,lane,c.alt,.014 if track.forest else .004)
 b.node.transform=Transform3D(road*rot,point+road.y*maxf(rest,h))
