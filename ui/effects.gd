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
 _make("cloud",QuadMesh.new(),235)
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
 b.use_custom_data=key=="cloud"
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
  "land","drift":
   _spray("haze",base+Vector3.UP*.13,base,n,7,4.,Color(.43,.32,.22,.34) if r.forest else Color(.55,.56,.59,.23))

func _advance_particle(q:Dictionary,dt:float) -> void:
 q.age+=dt
 var f:float=q.age/q.ttl
 var d:float=q.d
 var col:Color=q.col
 var v:Vector3=q.v
 var p:Vector3=q.p
 if q.k=="haze" or q.k=="fire":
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
   for j in 19:
    var p:=pos+Vector3(sin(j*3.73)*3.91*d,.49+(j%4)*.46+age*.23,1.66*cos(j*2.5))
    var c:=Color(.094,.088,.083,d*(.062 if o.owner.idx==r.me.idx and not r.exhibition else .72))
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
   if c.off or c.finish or absf(c.s-r.me.s)>64.:continue
   var axes:=Basis.from_euler(r.track.rotation(c.s,c.alt))
   if c.out:
    # A wisp of char dissipates while the captain catches their breath.
    if c.idx==1 and .69<c.retire_age and c.retire_age<3.2 and tick%3==0:
     var p:Vector3=r.track.pose(c.s+sin(clock*7.7)*.85,c.u+signf(sin(clock*11.))*(.53+rng.randf()*.56),c.alt,.24)
     var vel:=axes.x*.17+Vector3.UP*rng.randf_range(.58,1.13)
     _particle("haze",p,vel,1.27,rng.randf_range(.19,.67),Color(.141,.122,.114,.31),p,axes.y)
    continue
   if c.air or c.height>.087 or c.v<5.:continue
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
 for o in r.items:
  if absf(o.s-r.me.s)<155.: _item(o,r)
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
