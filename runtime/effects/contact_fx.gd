extends Node3D
## Transient materials left by wheel contact. All distances are metres,
## independent of render FPS. Do not draw a ribbon between a ramp and landing.
const Ground=preload("res://landscape/contact.gd")
const WATER=preload("res://runtime/effects/drops.gdshader")
const BALLISTIC=preload("res://runtime/effects/ballistic.gdshader")
const RUBBER=preload("res://runtime/effects/grounded.gdshader")
const ROUGH=preload("res://landscape/materials/weather.png")
const WIDTHS=[.166,.164,.104,.173,.091]
const DROP=0
const STONE=1
const LEAF=2
const MARK=3

class Pool:
 var field:=MultiMesh.new()
 var handle:=MultiMeshInstance3D.new()
 var shader:=ShaderMaterial.new()
 var head:=0
 var expires:=.0
 var life:=1.
 func init(layer:Node3D,id:int,mesh:Mesh,size:int):
  field.transform_format=MultiMesh.TRANSFORM_3D
  field.use_colors=true
  field.use_custom_data=true
  field.mesh=mesh
  field.instance_count=size
  field.visible_instance_count=0
  shader.shader=RUBBER if id==MARK else (WATER if id==DROP else BALLISTIC)
  if id==MARK:
   shader.set_shader_parameter("rough",ROUGH)
   life=6.34
   shader.render_priority=-3
  else:shader.set_shader_parameter("kind",id)
  handle.multimesh=field
  handle.material_override=shader
  handle.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
  handle.extra_cull_margin=7.
  handle.name=["Drops","Pebbles","Needles","Contact"][id]
  layer.add_child(handle)
 func reset():
  head=0
  expires=.0
  field.visible_instance_count=0
 func spawn(xf:Transform3D,color:Color,data:Color,t:float):
  var j:=head%field.instance_count
  field.set_instance_transform(j,xf)
  field.set_instance_color(j,color)
  field.set_instance_custom_data(j,data)
  head+=1
  expires=t+life
 func update(t:float):
  if head==0:return
  if t>expires:
   reset()
   return
  shader.set_shader_parameter("now",t)
  field.visible_instance_count=mini(head,field.instance_count)

var streams:Array[Pool]=[]
var feet:=[]
var stamp:=[]
var wet:=[]
var rng:=RandomNumberGenerator.new()
var clock:=.0

func _ready():
 var drop:=SphereMesh.new()
 drop.radial_segments=6
 drop.rings=2
 var flat:=PlaneMesh.new()
 flat.size=Vector2.ONE
 var kinds:=[drop,_debris(false),_debris(true),flat]
 for j in 4:
  var pool:=Pool.new()
  pool.init(self,j,kinds[j],[426,212,98,476][j])
  streams.append(pool)
 reset()

func _debris(leaf:bool)->Mesh:
 var mesh:=ArrayMesh.new()
 var verts:=PackedVector3Array([Vector3(-.51,-.18,-.12),Vector3(-.26,.14,.41),Vector3(.28,.25,.33),Vector3(.56,.055,-.147),Vector3(.18,-.17,-.42),Vector3(-.08,.397,-.09),Vector3(.07,-.36,.106)])
 var idx:=PackedInt32Array([0,1,5,1,2,5,2,3,5,3,4,5,4,0,5,0,6,1,1,6,2,2,6,3,3,6,4,4,6,0])
 if leaf:
  verts=PackedVector3Array([Vector3(-.16,.036,.28),Vector3(.01,-.061,.53),Vector3(.21,.084,.23),Vector3(.207,.02,-.152),Vector3(.01,.158,-.66),Vector3(-.18,.075,-.13),Vector3(.0,-.115,.03)])
  idx=PackedInt32Array([0,1,6,1,2,6,2,3,6,3,4,6,4,5,6,5,0,6])
 var arrays:=[]
 arrays.resize(Mesh.ARRAY_MAX)
 var norm:=PackedVector3Array()
 for v in verts:norm.append((v+Vector3.UP*(.43 if leaf else .0)).normalized())
 arrays[Mesh.ARRAY_VERTEX]=verts
 arrays[Mesh.ARRAY_NORMAL]=norm
 arrays[Mesh.ARRAY_INDEX]=idx
 mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
 return mesh

func reset():
 clock=.0
 rng.seed=80717
 for pool in streams:pool.reset()
 feet.resize(10)
 feet.fill(Vector3.ZERO)
 stamp.resize(5)
 stamp.fill(-5000.)
 wet.resize(10)
 wet.fill(.0)

func _mark(p:Vector3,axes:Basis,w:float,l:float,c:Color,kind:int,a:=.0,b:=.0,birth:=.0):
 var xf:=Transform3D(axes.scaled_local(Vector3(w,1.,l)),p)
 streams[MARK].spawn(xf,c,Color(clock-birth,kind,a,b),clock)

func _fleck(k:int,pos:Vector3,axes:Basis,launch:Vector3,d:float,color:Color,ttl:float):
 var xf:=Transform3D(axes.scaled_local(Vector3.ONE*d),pos)
 color.a=minf(.99,ttl)
 streams[k].spawn(xf,color,Color(launch.x,launch.y,launch.z,clock),clock)

func _ribbon(index:int,axes:Basis,spot:Vector3,s:float,alpha:float,tag:int):
 var prev:Vector3=feet[index]
 feet[index]=spot
 if prev==Vector3.ZERO or alpha<.027:return
 var z:=prev-spot
 var length:=z.length()
 if length<.11 or length>3.7:return
 z/=length
 var x:=axes.y.cross(z).normalized()
 var n:=z.cross(x)
 var color:=Color(.024,.014,.009,alpha) if tag else Color(.012,.011,.01,alpha)
 _mark((spot+prev)*.5+n*.012,Basis(x,n,z),WIDTHS[index>>1]*(1.44 if tag>0 else 1.02),length+.03,color,tag,s,s-length)

func event(kind:String,c:Dictionary,info:Variant,r):
 var road=r.track
 var surf:=Basis.from_euler(road.rotation(c.s,c.alt))
 var p:Vector3=road.pose(c.s,c.u,c.alt,.011+Ground.deck(r.forest,c.s,c.u,c.alt))
 if kind=="out":
  if c.idx==1:_mark(p,surf,5.7,4.1,Color(.014,.008,.006,.88),4)
  elif c.idx in [2,3]:_mark(p,surf,4.,3.61,Color(.151,.059,.018,.63) if c.idx==2 else Color(.035,.042,.044,.62),3)
  else:_mark(p,surf,2.54,2.08,Color(.023,.021,.018,.43),4)
 elif kind=="splash" and info.kind in ["soda","balloon"]:
  surf=Basis.from_euler(road.rotation(info.s,info.alt))
  p=road.pose(info.s,info.u,info.alt,.017+Ground.deck(r.forest,info.s,info.u,info.alt))
  var soda:bool=info.kind=="soda"
  _mark(p,surf,3.34 if soda else 2.5,3.19 if soda else 2.27,Color(.132,.044,.012,.86) if soda else Color(.036,.054,.058,.51),3)
 elif kind in ["land","wall"]:
  var side:=signf(c.u) if kind=="wall" else .0
  var wetness:=Ground.wet_at(c.s,c.u) if r.forest else .0
  var boost:float=.76+c.impact*.042 if kind=="land" else 1.2
  for i in (31 if r.forest else 12):
   var turn:=side if side else (1. if i%2 else -1.)
   var where:=p+surf.x*(.61*turn)+surf.z*rng.randf_range(-.87,.92)
   var dir:=Vector3(rng.randf_range(1.2,4.83)*turn,rng.randf_range(.51,4.9),-rng.randf_range(-.9,4.4))*boost
   var water:=wetness>.25 and rng.randf()<.58
   var debris:=DROP if water else (LEAF if r.forest and i%5==2 else STONE)
   var color:=Color(.277,.314,.337) if water else (Color(.15,.074,.028) if r.forest else Color(.22,.21,.2))
   _fleck(debris,where,surf,dir,rng.randf_range(.021,.071)*(1.72 if debris==LEAF else 1.),color,.72)

func _wheel(r,c:Dictionary,s:float,u:float,ax:Basis,side:float,index:int,gravel:float,level:int):
 var wetness:float=c.wet_left if side<0. else c.wet_right
 var dirt:bool=r.forest and not c.timber
 var slide:float=absf(c.slide)
 var impact:float=clampf(c.land*3.,.0,1.)
 var speed:float=clampf((c.v-3.)/29.,.0,1.42)
 var edge:float=smoothstep(.79,1.,absf(u)/r.track.half_width(s))
 var intensity:float=(slide*.78+c.drive.brake*.41+impact*.19)*speed
 var grit:float=maxf(gravel,edge)
 var spray:float=smoothstep(.035,.83,wetness)*speed
 wet[index]=maxf(spray,wet[index]-.063)
 var spot:Vector3=r.track.pose(s,u,c.alt,.005+Ground.deck(r.forest,s,u,c.alt))
 var alpha:=minf(.89,intensity+maxf(.32*wet[index],(.18 if dirt else .079*grit)))
 _ribbon(index,ax,spot,s,alpha,2 if wet[index]>.17 else (1 if dirt or grit>.41 else 0))
 if not dirt and intensity<.1 and grit<.16:return
 var odds:float=speed*(.61 if dirt else .34*grit)+edge*.32+slide*.7+impact*.54
 if c.bot:odds*=.59
 if level==2:odds*=.43
 var color:=Color(.074,.036,.012) if dirt else Color(.27,.198,.124)
 if rng.randf()<odds:
  var mulch:bool=dirt and rng.randf()<(.217+.27*edge)
  var size:=rng.randf_range(.076,.164) if mulch else rng.randf_range(.019,.052)
  var velocity:=Vector3(side*rng.randf_range(.38,1.97)-c.vu*.113,rng.randf_range(1.41,4.1)*speed,rng.randf_range(-4.5,1.37))
  if mulch:color=Color(.234,.117,.027).lerp(Color(.077,.069,.014),rng.randf())
  _fleck(LEAF if mulch else STONE,spot,ax,velocity,size,color,rng.randf_range(.48,.89))
 if spray<.049:return
 var count:=2+int(spray*(11. if c.bot else 21.)*[1.32,1.,.61][level])
 for k in count:
  var forward:=rng.randf_range(-15.4,2.19)
  var pos:=spot+ax.z*rng.randf_range(-.14,.57)+ax.y*rng.randf_range(.031,.297)
  var spread:=side*rng.randf_range(.81,4.78)*minf(1.,spray+.37)
  var velocity:=Vector3(spread,rng.randf_range(1.5,6.57)*sqrt(spray),forward)
  var tint:=Color(.126,.078,.035).lerp(Color(.47,.516,.538),rng.randf()*.86)
  _fleck(DROP,pos,ax,velocity,rng.randf_range(.006,.024),tint,rng.randf_range(.27,.57))

func advance(r,dt:float,level:int):
 clock+=dt
 for c in r.cars:
  var j:int=c.idx
  if c.lap!=r.me.lap or c.off or c.out or c.finish or c.v<4. or c.air or c.height>.045 or absf(c.s-r.me.s)>48.:
   if stamp[j]>-4000.:
    feet[j*2]=Vector3.ZERO
    feet[j*2+1]=Vector3.ZERO
    stamp[j]=-5000.
    wet[j*2]=.0
    wet[j*2+1]=.0
   continue
  if c.s-stamp[j]<.69 and c.s>=stamp[j]:continue
  stamp[j]=c.s
  var gravel:=smoothstep(472.,512.,c.s)*(1.-smoothstep(1148.,1196.,c.s)) if not r.forest else .0
  if not r.forest and not c.drive.brake and c.land<=.0 and absf(c.slide)<.04 and absf(c.u)<4.65 and gravel<.1:
   feet[j*2]=Vector3.ZERO
   feet[j*2+1]=Vector3.ZERO
   continue
  var s:float=c.s-Ground.REAR[j]
  var ax:=Basis.from_euler(r.track.rotation(s,c.alt))
  var u:float=c.u-(c.steer*.17+c.slide*.32)*Ground.REAR[j]
  _wheel(r,c,s,u-Ground.AXLES[j],ax,-1.,j*2,gravel,level)
  _wheel(r,c,s,u+Ground.AXLES[j],ax,1.,j*2+1,gravel,level)
 for pool in streams:pool.update(clock)
