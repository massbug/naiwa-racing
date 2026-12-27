extends Node3D

## World-space arcade effects. Bounded geometry batches and two reusable
## light sources keep the effect budget constant through chained hits.
var quality=1
var vapor:=preload("res://runtime/effects/billow.gd").new()
var marks:=preload("res://runtime/effects/contact_fx.gd").new()
var debris:=preload("res://runtime/wreckage.gd").new()
var seat
var boat
var rng := RandomNumberGenerator.new()
var batches := {}
var cursors := {}
var particles: Array[Dictionary] = []
var bursts: Array[Dictionary] = []
var lamps: Array[OmniLight3D] = []
var lamp_time := [0.,0.]
var lamp_power := [0.,0.]
var clock := 0.
var last_tick := -1
var trails: Array = [[],[],[],[],[]]
var exhaust:=ShaderMaterial.new()
const Handling=preload("res://race/handling.gd")
const GOLD := Color(1.,.48,.095)
const COAL := Color(.122,.114,.102)
const PLUME=preload("res://runtime/effects/puffs.gdshader")

func _ready() -> void:
 add_child(debris)
 add_child(vapor)
 add_child(marks)
 _prop("drink",2,"Drink1",18)
 for j in 4:_prop("ball"+str(j),3,"Balloon%02d"%(j+1),24)
 rng.seed=18173
 var sphere := SphereMesh.new()
 sphere.radial_segments=16
 sphere.rings=8
 var cyl := CylinderMesh.new()
 cyl.radial_segments=22
 cyl.rings=1
 cyl.height=1.
 var ring := TorusMesh.new()
 ring.inner_radius=.46
 ring.outer_radius=.54
 ring.rings=32
 ring.ring_segments=9
 _make("orb",sphere,190,.24,.09)
 _make("piece",BoxMesh.new(),144,.72,.09)
 _make("tin",cyl,56,.28,.55)
 _make("ring",ring,40,.55,.05)
 _make("spray",sphere,270,.12,.25)
 _make("ember",BoxMesh.new(),254,.55,.04,true)
 _make("spark",BoxMesh.new(),190)
 var sparks:=ShaderMaterial.new()
 sparks.shader=preload("res://runtime/effects/skid.gdshader")
 get_node("spark").material_override=sparks
 get_node("spark").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _make("cloud",QuadMesh.new(),235)
 _make("paper",BoxMesh.new(),150)
 _make("foam",sphere,145,.24,.07)
 var fizz:=ShaderMaterial.new()
 fizz.shader=preload("res://runtime/effects/foam.gdshader")
 get_node("foam").material_override=fizz
 get_node("foam").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _make("jet",QuadMesh.new(),196)
 exhaust.shader=preload("res://runtime/effects/jet.gdshader")
 exhaust.set_shader_parameter("billow",preload("res://landscape/materials/weather.png"))
 get_node("jet").material_override=exhaust
 get_node("jet").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 _make("wake",BoxMesh.new(),128)
 var wind:MultiMeshInstance3D=get_node("wake")
 wind.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 wind.material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 wind.material_override.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
 get_node("paper").material_override.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
 get_node("paper").cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 for j in 2:
  var light:=OmniLight3D.new()
  light.light_color=Color("ff913f")
  light.visible=false
  light.omni_range=8.5
  light.shadow_enabled=false
  add_child(light)
  lamps.append(light)

func _prop(key:String,id:int,part:String,capacity:int):
 var obj:MeshInstance3D=debris.clusters[id].get_node(part)
 _make(key,obj.mesh,capacity)
 get_node(key).material_override=obj.get_active_material(0)

func _make(key:String,mesh:Mesh,capacity:int,rough:=.4,metal:=0.,bright:=false) -> void:
 var node:=MultiMeshInstance3D.new()
 var b:=MultiMesh.new()
 b.transform_format=MultiMesh.TRANSFORM_3D
 b.use_colors=true
 b.use_custom_data=key=="cloud" or key=="jet"
 b.instance_count=capacity
 b.visible_instance_count=0
 b.mesh=mesh
 node.multimesh=b
 if key=="spray":
  var water:=ShaderMaterial.new()
  water.shader=preload("res://runtime/effects/spray.gdshader")
  water.render_priority=2
  node.material_override=water
  node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 elif key=="cloud":
  var noise:=FastNoiseLite.new()
  noise.frequency=.054
  noise.fractal_octaves=5
  noise.fractal_gain=.62
  var m:=ShaderMaterial.new()
  m.shader=PLUME
  m.set_shader_parameter("turbulence",ImageTexture.create_from_image(noise.get_image(196,196)))
  node.material_override=m
  node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 else:
  var mat:=StandardMaterial3D.new()
  mat.vertex_color_use_as_albedo=true
  mat.roughness=rough
  mat.metallic=metal
  if bright:
   mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
   mat.emission_enabled=true
   mat.emission=Color("ff9b4b")
   mat.emission_energy_multiplier=3.55
   node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  node.material_override=mat
 node.name=key
 add_child(node)
 batches[key]=b
 cursors[key]=0

func reset() -> void:
 marks.reset()
 vapor.reset()
 debris.reset()
 particles.clear()
 bursts.clear()
 for path in trails:path.clear()
 for b in batches.values(): b.visible_instance_count=0
 for lamp in lamps: lamp.visible=false
 lamp_time=[0.,0.]
 last_tick=-1
 rng.seed=18173
 clock=0.

func _put(k:String,pos:Vector3,size:Vector3,col:Color,rot:=Basis.IDENTITY,extra:=Color()) -> void:
 var b:MultiMesh=batches[k]
 var j:int=cursors[k]
 if j>=b.instance_count: return
 b.set_instance_transform(j,Transform3D(rot*Basis.from_scale(size),pos))
 b.set_instance_color(j,col)
 if k=="cloud": b.set_instance_custom_data(j,extra)
 cursors[k]=j+1

func _line(k:String,a:Vector3,b:Vector3,width:float,col:Color) -> void:
 var d:=b-a
 if d.length_squared()<.000001: return
 _put(k,(a+b)*.5,Vector3(width,d.length(),width),col,Basis(Quaternion(Vector3.UP,d.normalized())))

func _cloud(pos:Vector3,d:float,col:Color,heat:float,age:float,seed_:float) -> void:
 if col.a<=.003 or d<.002: return
 _put("cloud",pos,Vector3.ONE*d,col,Basis.IDENTITY,Color(heat,age,seed_,1))

func _light(pos:Vector3,power:float,duration:float) -> void:
 var j:=0 if lamp_time[0]<lamp_time[1] else 1
 lamp_time[j]=duration
 lamp_power[j]=power
 lamps[j].position=pos
 lamps[j].omni_range=10. if power>5. else 4.

func _particle(k:String,p:Vector3,v:Vector3,ttl:float,d:float,col:Color,base:Vector3,n:Vector3) -> void:
 if particles.size()>590: return
 particles.append({"k":k,"p":p,"v":v,"age":0.,"ttl":ttl,"d":d,"col":col,"base":base,"n":n,"seed":rng.randf()*11.,"rot":rng.randf()*TAU})

func _spray(k:String,p:Vector3,base:Vector3,n:Vector3,count:int,power:float,col:Color) -> void:
 for j in count:
  var vec:=Vector3(rng.randfn(0,1),rng.randfn(.85,.8),rng.randfn(0,1)).normalized()
  var speed:=rng.randf_range(.22,1.)*power
  var dur:=rng.randf_range(.27,.87)
  var d:=rng.randf_range(.017,.059)
  var c:=col
  match k:
   "piece":
    dur=3.6
    d=rng.randf_range(.046,.112)
    c=col.lightened(rng.randf()*.056)
   "ember":
    d*=.204
    dur*=.81
   "haze","fire":
    dur*=3.55 if k=="haze" else .66
    d=rng.randf_range(1.4,3.2)
    speed*=.68
   "spray":
    d*=.86
    c=c.lightened(rng.randf()*.44)
  if k=="fire" and count>9:
   d*=1.67
   dur*=1.22
   vec.y=absf(vec.y)*.84
  if k=="haze" and count>9:
   d*=1.31
   vec.y=absf(vec.y)*1.22
  _particle(k,p,vec*speed,dur,d,c,base,n)

func event(kind:String,c:Dictionary,info:Variant,r) -> void:
 if not r or c.is_empty() or absf(c.s-r.me.s)>145.: return
 marks.event(kind,c,info,r)
 var base:Vector3=r.track.pose(c.s,c.u,c.alt)
 var n:Vector3=Basis.from_euler(r.track.rotation(c.s,c.alt)).y
 var p:=base+Vector3.UP*(.92+float(c.height))
 match kind:
  "pop","rocket","smash","orange","cap","magnet","triple":
   if c.bot and absf(c.s-r.me.s)>20.:return
   var juice:=kind in ["smash","orange"]
   var picking:=kind in ["cap","triple"]
   if picking and c.bot:return
   var tint:=Color("ff9c23") if juice else Color("ffdc58") if picking and not info.star else Color("26f5de")
   var axes:=Basis.from_euler(r.track.rotation(c.s,c.alt))
   var amount:=36 if juice else 5 if kind=="cap" else 13 if picking else 23
   if c.bot or quality==2:amount=ceili(amount*.58)
   if picking:p=r.track.pose(info.s,info.u,info.alt,info.height)
   for i in amount:
    var t:=i*2.39996
    var ray:Vector3=axes.x*cos(t)+axes.y*sin(t)
    var pos:Vector3=p+ray*(.52 if picking else .86)
    var push:float=6. if picking else 11.
    var vel:Vector3=ray*rng.randf_range(.36,1.)*push-axes.z*c.v*rng.randf_range(.4,1.05)
    var col:=tint.lerp(Color.WHITE,rng.randf_range(.0,.62))
    _particle("foam",pos,vel,rng.randf_range(.19,.47),rng.randf_range(.08,.29)*(.5 if picking else 1.),col,base,n)
   if juice:
    _spray("spray",p,base,n,18,10.,tint)
   if kind in ["pop","smash","rocket"]:
    for i in (10 if c.bot else 22):
     var speed:=rng.randf_range(3.,10.)
     var vel:Vector3=axes.x*(speed*pow(-1.,i))+axes.y*rng.randf_range(.2,7.)-axes.z*c.v*.73
     _particle("paper",p,vel,rng.randf_range(.26,.65),rng.randf_range(.06,.16),tint if i%2 else GOLD,base,n)
  "line","light":
   if c.bot or r.exhibition:return
   var goal:=kind=="line"
   var festive:Color=GOLD if goal or info.gold else Color("34dcff")
   var axis:=Basis.from_euler(r.track.rotation(c.s,c.alt))
   for j in (110 if goal else 24):
    var side:float=1. if j%2==0 else -1.
    var spread:=side*(4.3 if goal else 1.5)
    var start:=p+axis.x*spread-axis.z*rng.randf_range(.1,4.)
    var velocity:=axis.y*rng.randf_range(3.,10. if goal else 6.)-axis.x*spread*rng.randf_range(.42,1.6)
    velocity-=axis.z*rng.randf_range(-4.,6. if goal else 19.)
    var shade:Color=[festive,Color("ffe8ab"),Color("42d5ef") if goal else festive,Color.WHITE][j%4]
    _particle("paper",start,velocity,1.95 if goal else .49,rng.randf_range(.051,.116),shade,base,n)
  "launch":
   if info.kind=="pair":
    bursts.append({"c":c,"side":info.side,"age":0.})
    _light(r.track.pose(info.s,info.u,info.alt,info.h),3.9,.147)
  "out":
   match c.idx:
    0:
     # A split seam and a pressure release. Keep the flying mouse visible.
     _spray("haze",p,base,n,11,4.8,Color(.24,.24,.237,.38))
     _spray("ember",p,base,n,44,14.,GOLD)
     _light(p,3.2,.13)
    1:
     if vapor.available:
      vapor.light_up(c,base,Basis.from_euler(r.track.rotation(c.s,c.alt)))
     else:
      _spray("fire",p,base,n,14,9.,Color.WHITE)
      _spray("haze",p,base,n,17,5.,COAL)
     _spray("ember",p,base,n,78,17.,GOLD)
     _light(p,14.,.47)
    2:
     _spray("spray",p,base,n,86,9.6,Color("ae5c23"))
     _spray("haze",base+n*.54,base,n,8,4.7,Color(.49,.28,.17,.34))
     _spray("ember",base+n*.31,base,n,12,7.,GOLD)
    3:
     _spray("spray",p,base,n,127,9.6,Color("acc6ce"))
     _spray("haze",base+n*.57,base,n,9,6.,Color(.59,.69,.71,.23))
    4:
     _spray("ember",base+n*.28,base,n,57,11.,GOLD)
     _spray("haze",base+n*.29,base,n,12,4.6,Color(.32,.28,.23,.49))
  "gate":
   base=r.track.pose(1650.,0.,true)
   p=base+Vector3.UP*1.41
   _spray("piece",p,base,n,35,11.,Color("703d21"))
   _spray("ember",p,base,n,37,15.,GOLD)
   _spray("haze",p,base,n,9,6.,Color(.42,.31,.22,.55))
  "snow":
   _spray("haze",p,base,n,9,5.1,Color(.79,.88,.97,.47))
   _spray("spray",p,base,n,14,5.8,Color("def3fa"))
  "land":
   if c.landing==3:_spray("ember",base+n*.24,base,n,9,5.,GOLD)
  "wall","hit","jam":
   if kind=="hit" and info.kind in ["balloon","soda"]: return
   if kind=="wall":
    p+=Vector3.UP*-.46
    p+=Basis.from_euler(r.track.rotation(c.s,c.alt)).x*signf(c.u)*.68
   _spray("ember",p,base,n,29,13.,GOLD)
   _spray("haze",p,base,n,5,4.,Color(.25,.22,.19,.38))
  "splash":
   p=r.track.pose(info.s,info.u,info.alt,info.h)
   base=r.track.pose(info.s,info.u,info.alt)
   n=Basis.from_euler(r.track.rotation(info.s,info.alt)).y
   if info.kind in ["soda","balloon"]:
    _spray("spray",p,base,n,41,7.3,Color("ab6833") if info.kind=="soda" else Color("bad8df"))
   elif info.kind=="pair":
    _light(p,4.,.128)
    _spray("ember",p,base,n,14,10.,GOLD)
    _spray("fire",p,base,n,3,3.,Color(1,1,1,.64))
  "drift_stage","drift":
   if absf(c.s-r.me.s)<36. and not c.air:
    _tyres(r,c,Basis.from_euler(r.track.rotation(c.s,c.alt)),c.release_tier if kind=="drift" else int(info),true)
  "land":
   _spray("haze",base+Vector3.UP*.13,base,n,7,4.,Color(.43,.32,.22,.34) if r.forest else Color(.55,.56,.59,.23))

# Rear tyre contact points, including the yaw of the chassis. Sparks
# inherit forward speed, then slow down independently on the road.
func _tyres(r,c:Dictionary,axes:Basis,tier:int,burst:bool) -> void:
 var rear:float=marks.Ground.REAR[c.idx]
 var yaw:float=c.yaw
 var origin:Vector3=r.track.pose(c.s,c.u,c.alt,c.height+.095)
 var wheel:=axes*Basis(Vector3.UP,-yaw)
 var sparse:bool=c.bot or quality==2
 var dust:=Color(.58,.61,.65,.29)
 if c.surface in ["powder","ice","snow"]:dust=Color(.77,.9,1.,.48)
 elif c.surface in ["mud","grass","gravel"]:dust=Color(.43,.25,.105,.38)
 if c.get("wetness",0.)>.36:dust=Color(.57,.74,.81,.27)
 for side in [-1,1]:
  var point:Vector3=origin+wheel.z*rear+wheel.x*side*marks.Ground.AXLES[c.idx]
  var wash:Vector3=axes.x*(side*1.36-c.vu*.17)+axes.y*.72-axes.z*c.v*.16
  if burst or not sparse or last_tick%2==0:
   _particle("haze",point,wash,.39 if sparse else .54,1.08+.22*tier,dust,point,axes.y)
  if tier<=0:continue
  var tone:Color=Handling.TINT[tier]
  var count:int=(4+tier*2 if burst else 1+int(tier==3))
  if sparse:count=ceili(count*.55)
  for i in count:
   var vel:Vector3=axes.y*rng.randf_range(1.2,3.6)+axes.x*(side*rng.randf_range(.8,4.)-c.vu*.12)-axes.z*c.v*rng.randf_range(.28,.74)
   var ttl:=rng.randf_range(.10,.18)+.025*tier
   _particle("spark",point,vel,ttl,rng.randf_range(.027,.049),tone,point,axes.y)

func _advance_particle(q:Dictionary,dt:float) -> void:
 q.age+=dt
 var f:float=q.age/q.ttl
 var d:float=q.d
 var col:Color=q.col
 var v:Vector3=q.v
 var p:Vector3=q.p
 if q.k=="spark":
  v=(v-Vector3.UP*dt*20.)*exp(-dt*3.6)
  p+=v*dt
  var h:float=(p-q.base).dot(q.n)
  if h<0.:
   p-=q.n*h
   v=v.bounce(q.n)*.51
  _line("spark",p,p+v*.028,d*(1.-smoothstep(.38,1.,f)),col)
 elif q.k=="foam":
  v*=exp(-dt*.62)
  v.y-=dt*4.
  p+=v*dt
  d*=1.-smoothstep(.23,1.,f)
  _put("foam",p,Vector3.ONE*d,col)
 elif q.k=="paper":
  var a:float=q.seed+q.age*9.
  v*=exp(-dt*1.26)
  v.y-=dt*7.6
  p+=(v+Vector3(sin(a),.47*cos(a),cos(a)))*dt
  d*=1.-smoothstep(.46,1.,f)
  _put("paper",p,Vector3(d*1.7,d*.74,.005),col,Basis.from_euler(Vector3(a,q.rot+a*.35,q.seed)))
 elif q.k=="haze" or q.k=="fire":
  var hot:bool=q.k=="fire"
  v*=exp(-dt*.76)
  v.y+=dt*(1.36 if hot else 1.7)
  p+=v*dt
  d*=.17+sqrt(f)*1.31
  col.a*=1.-smoothstep(.04,.98,f)
  _cloud(p,d,col,(1.-f*f) if hot else 0.,q.age,q.seed)
 else:
  v.y-=dt*17.8
  p+=v*dt
  var n:Vector3=q.n
  var gap:float=(p-q.base).dot(n)-d*.43
  if gap<0:
   p-=gap*n
   v=v.slide(n)*.72-n*minf(0.,v.dot(n))*.39
   if v.length()<.7: v=Vector3.ZERO
  var spin:float=q.rot+dt*v.length()*2.
  q.rot=spin
  var rot:=Basis.from_euler(Vector3(spin*.41,spin,q.seed))
  d*=1.-smoothstep(.66,1.,f)
  match q.k:
   "piece":
    rot=Basis.from_euler(Vector3(sin(spin)*minf(1.,v.length()*.26),spin,0.))
    _put("piece",p,Vector3(d*(2.+q.seed*.39),d*.81,d*1.33),col,rot)
   "ember": _line("ember",p,p-v*.025,d,col)
   "spray":
    var along:=Basis(Quaternion(Vector3.UP,v.normalized())) if v.length_squared()>.0001 else rot
    _put("spray",p,Vector3(d,d*clampf(.81+.148*v.length(),.97,2.46),d),col,along)
 q.v=v
 q.p=p

func _item(o:Dictionary,r) -> void:
 var pos:Vector3=r.track.pose(o.s,o.u,o.alt,o.h)
 var age:float=o.total-o.life
 var b:=Basis.from_euler(r.track.rotation(o.s,o.alt))
 match o.kind:
  "smoke":
   var d:float=o.density
   if age<.41: _put("orb",pos,Vector3.ONE*.36,COAL)
   # A trail that fills the entire gap between lens and driver should
   # still leave a silhouette to steer by. Retain the distant plume.
   var opacity:=.72
   if not r.exhibition:
    opacity=.062 if o.owner.idx==r.me.idx else lerpf(.19,.72,smoothstep(1.,9.,o.s-r.me.s))
   for j in 19:
    var p:=pos+Vector3(sin(j*3.73)*3.91*d,.49+(j%4)*.46+age*.23,1.66*cos(j*2.5))
    var c:=Color(.094,.088,.083,d*opacity)
    _cloud(p,(3.91+2.1*pow(cos(4*j),2))*(.23+d),c,0,age,j*.73)
  "stone": _put("orb",pos,Vector3(.196,.18,.21),Color("706355"))
  "balloon":
   var flex:float=sin(age*16.12+o.n)*.093
   var rot:=Basis.from_euler(Vector3(age*3.,o.n,age*4.7))
   _put("ball"+str(int(o.n)%4),pos,Vector3(1.-flex*.36,1.+flex,1.-flex*.36),Color.WHITE,rot)
  "soda":
   var a:=Basis.from_euler(Vector3(age*12.,o.n*1.64,age*8.))
   _put("drink",pos,Vector3.ONE,Color.WHITE,a)
  "spill":
   # Contact persists in the ground pool for exactly the simulated 2.65 s.
   pass
  "pair":
   var dir:Vector3=(r.track.pose(o.s+.6,o.u+.6*(o.ux-o.x0)/maxf(1.,o.sx-o.s0),o.alt,o.h)-pos).normalized()
   var sz:=1.
   if seat and not o.owner.bot:
    var port=_anchor(r,o.owner,o.side)
    var factor:=smoothstep(0.,.129,age)
    pos=(port[0]+port[1]*.36).lerp(pos,factor)
    sz=.18+.82*factor
   _put("orb",pos,Vector3.ONE*.175*sz,COAL)
   _line("ember",pos,pos-dir*1.07*sz,.026*sz,GOLD)
  "rope":
   var c:Dictionary=o.owner
   var hand:Vector3=r.track.pose(c.s+.33,c.u+.54,c.alt,1.69+c.height)
   var reach:=smoothstep(.27,.65,age)
   pos+=Vector3(.48*cos(age*18.),.39,.45*sin(age*18.))*(1.-reach)
   var diameter:=lerpf(1.37,.82,smoothstep(.57,.77,age))
   _put("ring",pos,Vector3.ONE*diameter,Color("ac7a46"),Basis.from_euler(Vector3(.25+.17*sin(age*9),.12,.26*cos(age*3))))
   var prev:=hand
   for j in range(1,13):
    var f:=j/12.
    var pt:=hand.lerp(pos,f)+Vector3(.1*sin(f*PI),-.31*sin(f*PI),.35*f)
    _line("tin",prev,pt,.051,Color("aa7b50"))
    prev=pt

func _anchor(r,c:Dictionary,side:int) -> Array:
 var on_dash:bool=seat!=null and not c.bot
 var part=null
 if on_dash: part=seat.parts.get("Port0" if side<0 else "Port1")
 elif boat: part=boat.parts.get("Fire "+str(side))
 if part:
  return [part.global_position,-part.global_basis.z.normalized()]
 return [r.track.pose(c.s+1.43,c.u+.351*side,c.alt,c.height+1.469),-Basis.from_euler(r.track.rotation(c.s,c.alt)).z]

func advance(r,dt:float) -> void:
 if not r: return
 marks.advance(r,dt,quality)
 vapor.advance(quality)
 debris.advance(r)
 clock+=dt
 for k in batches: cursors[k]=0
 for j in 2:
  lamp_time[j]=maxf(0.,lamp_time[j]-dt)
  lamps[j].visible=lamp_time[j]>0.
  lamps[j].light_energy=lamp_power[j]*smoothstep(0.,.119,lamp_time[j])
 var tick:=floori(clock*32.)
 if tick!=last_tick:
  last_tick=tick
  for c in r.cars:
   if c.lap!=r.me.lap or c.off or c.finish or absf(c.s-r.me.s)>64.:continue
   var axes:=Basis.from_euler(r.track.rotation(c.s,c.alt))
   if c.out:
    # A wisp of char dissipates while the captain catches their breath.
    if c.idx==1 and .69<c.retire_age and c.retire_age<3.2 and tick%3==0:
     var p:Vector3=r.track.pose(c.s+sin(clock*7.7)*.85,c.u+signf(sin(clock*11.))*(.53+rng.randf()*.56),c.alt,.24)
     var vel:=axes.x*.17+Vector3.UP*rng.randf_range(.58,1.13)
     _particle("haze",p,vel,1.27,rng.randf_range(.19,.67),Color(.141,.122,.114,.31),p,axes.y)
    continue
   if c.air or c.v<5.:continue
   if c.drift>0. and absf(c.s-r.me.s)<36.:
    _tyres(r,c,axes,c.tier,false)
    continue
   if c.surface in ["powder","snow"] and tick%2==0:
    var puff=r.track.pose(c.s-.76,c.u,c.alt,c.height+.21)
    _particle("haze",puff,axes.y*1.1-axes.x*c.vu*.21,.43,.44,Color(.69,.79,.85,.31),puff,axes.y)
   if c.height>.087:continue
   var grit:float=smoothstep(472.,512.,c.s)*(1.-smoothstep(1148.,1196.,c.s)) if not r.forest else .0
   var slide:float=absf(c.slide)
   var scrub:float=maxf(slide,smoothstep(.77,.987,absf(c.u)/r.track.half_width(c.s)))
   var airborne_dust:=maxf(scrub,grit*.62)
   var soil:bool=r.forest and not c.timber
   if soil:airborne_dust=maxf(airborne_dust,.19+.13*absf(c.steer))
   if c.timber or (airborne_dust<.05 and c.wetness<.1):continue
   for side in [-1,1]:
    var wet:float=c.wet_left if side<0 else c.wet_right
    var dose:=maxf(airborne_dust,wet)
    if rng.randf()>dose*(.57 if c.bot else 1.):continue
    var origin:Vector3=r.track.pose(c.s-.86,c.u+side*marks.Ground.AXLES[c.idx],c.alt,.129)
    var dusty:=Color(.246,.183,.121,.193) if soil or grit>.1 else Color(.395,.416,.428,.247)
    var col:=dusty.lerp(Color(.248,.246,.231,.137),wet)
    var v:Vector3=axes.y*(.34+wet*1.1)+axes.x*(side*(.72+wet*.52)-c.vu*.17)-axes.z*(c.v*.139)
    _particle("haze",origin,v,lerpf(.68,.29,wet),(.63+.73*dose)*rng.randf_range(.66,1.16),col,origin,axes.y)
 if not r.exhibition:
  exhaust.set_shader_parameter("clock_s",clock)
  for c in r.leaders:
   if c.overdrive>0. or c.launch>0. or c.boost>0. or c.nitro or not trails[c.idx].is_empty():_soda(r,c)
 if not r.solo and not r.exhibition:
  for c in r.cars:
   if c.lap==r.me.lap and absf(c.s-r.me.s)<36. and (c.sling>0. or not c.bot):_stream(r,c)
 for o in r.items:
  if o.owner.lap==r.me.lap and absf(o.s-r.me.s)<155.: _item(o,r)
 for i in range(bursts.size()-1,-1,-1):
  var a:Dictionary=bursts[i]
  a.age+=dt
  if a.age>.157 or a.c.out:
   bursts.remove_at(i)
   continue
  var factor:=1.-smoothstep(.039,.157,a.age)
  var port:=_anchor(r,a.c,a.side)
  var power:=.41 if seat and not a.c.bot else 1.
  for j in 6:
   var size:float=(.4+.18*sin(PI*j/5.))*power
   var p:Vector3=port[0]+port[1]*(.05+j*.144)*power*factor
   _cloud(p,size*factor,Color(1,1,1,factor),1.-j*.063,a.age,7.6*j+clock)
 for i in range(particles.size()-1,-1,-1):
  var q:Dictionary=particles[i]
  _advance_particle(q,dt)
  if q.age>=q.ttl: particles.remove_at(i)
 for k in batches: batches[k].visible_instance_count=cursors[k]

# Tapered twin streamlines bracket the wake, then peel out behind a
# launching car. The nose and tail follow the road grade independently.
func _stream(r,c:Dictionary) -> void:
 if c.air or c.out or c.finish or c.crash>0:return
 var flying:bool=c.sling>0.
 if not flying and (c.bot or c.wake<.08 or c.tow<0):return
 var other:Dictionary=c if flying else r.cars[c.tow]
 var reach:float=-5.2 if flying else clampf(other.s-c.s,2.,20.)
 var amount:float=smoothstep(.0,.26,c.sling) if flying else c.wake
 var tint:=Color("ffb33b") if flying else Color("4ff6ff")
 var width:float=.066 if flying else .044
 for side in [-1.,1.]:
  var prev:=Vector3.ZERO
  for i in 13:
   var t:=i/12.
   var flare:=sin(t*PI)
   var lane:float=lerpf(c.u,other.u,t)+side*(lerpf(c.spec.width,other.spec.width,t)+.32+.49*flare)
   if flying:lane+=t*(side*.39-.1*c.vu)
   var pos:Vector3=r.track.pose(c.s+reach*t,lane,c.alt,.29+.31*flare+.065*sin(t*6.+clock*8.))
   if i:
    var pulse:float=.6+.4*cos(clock*14.+t*13.)
    var col:=tint.lerp(Color.WHITE,pulse*.8)
    col.a=amount*(.37+.53*pulse)
    _line("wake",prev,pos,width*(.24+flare)*(.45+.8*amount),col)
   prev=pos

# Record the actual rear axle over the last fraction of a second. Two
# continuous strips share a single MultiMesh even when all five cars fire.
func _soda(r,c:Dictionary)->void:
 var path:Array=trails[c.idx]
 if c.lap!=r.me.lap or absf(c.s-r.me.s)>55. or c.out or c.finish or c.crash>0 or (seat and not c.bot):
  path.clear()
  return
 var pop:float=maxf(c.overdrive,c.launch)
 var amount:=maxf(pop,maxf(c.boost,.47 if c.nitro else .0))
 if amount<=0. and path.is_empty():return
 var rot:=Basis.from_euler(r.track.rotation(c.s,c.alt))*Basis(Vector3.UP,-c.yaw)
 var origin:Vector3=r.track.pose(c.s,c.u,c.alt,c.height+.39)+rot.z*(.82 if c.idx!=1 else 1.18)
 var offset:Vector3=rot.x*marks.Ground.AXLES[c.idx]
 if not path.is_empty() and (origin.distance_squared_to(path[0].p)>25. or clock-path[0].time>.097):
  path.clear()
 var tier:int=c.release_tier if c.drift_flash>0. and pop<=0. else 0
 var strength:=maxf(smoothstep(.0,.146,pop),smoothstep(0.,.17,c.drift_flash)*.74)
 if amount>0. and (path.is_empty() or clock-path[0].time>.008):
  path.push_front({"p":origin,"x":offset,"up":rot.y,"time":clock,"pop":strength,"tier":tier,"drive":smoothstep(.0,.11,amount)})
 while not path.is_empty() and clock-path[-1].time>.168:path.pop_back()
 if path.size()<2:return
 var batch:MultiMesh=batches["jet"]
 var j:int=cursors["jet"]
 for side in [-1.,1.]:
  var start:=Vector3.ZERO
  var previous_edge:=Vector3.ZERO
  var last:=.0
  for i in mini(path.size(),18):
   var point:Dictionary=path[i]
   var hero:float=point.pop
   var age:=clampf((clock-point.time)/(.109+.054*hero),.0,1.)
   var p:Vector3=point.p+point.x*side*(1.+age*(.34+.18*hero))
   p+=point.up*(.034+.16*age*age)
   var bend:=.22*age*sin(13.*point.time+side*1.17)
   var edge:Vector3=(point.x+.21*point.up*side+point.up*bend).normalized()
   edge*=(.159+.113*hero+.173*age)*(.79 if c.bot else 1.)
   if i>0 and j<batch.instance_count:
    var span:=p-start
    if span.length_squared()>.00001:
     var tr:=Transform3D(Basis(previous_edge,span,previous_edge.cross(span).normalized()),start)
     var gain:float=point.drive*(.51+.48*hero)*(.64 if c.bot else 1.)
     batch.set_instance_transform(j,tr)
     batch.set_instance_color(j,Color(last,age,gain,.5+.5*side))
     batch.set_instance_custom_data(j,Color(edge.x,edge.y,edge.z,hero+2.*point.tier))
     j+=1
   if age>=1.:break
   last=age
   start=p
   previous_edge=edge
  if pop<=0.:continue
  var count:=11 if not c.bot and quality!=2 else 5
  for i in count:
   var f:=fposmod(i*.387+clock*(3.8 if i%2 else 5.2),1.)
   var t:float=i*2.9+side*.7
   var pos:Vector3=origin+offset*side*(.98+f*.78)+rot.z*4.62*f
   pos+=rot.y*(.086+f*(.35+sin(t)*.59))+rot.x*f*cos(t)*.65
   var size:=.167*(1.-f)*(.71+.29*sin(t))*strength
   _put("foam",pos,Vector3.ONE*size,Color("6ce1ff") if i%5 else Color("ffcd72"))
 cursors["jet"]=j
