extends RefCounted
## Same warped track-space coordinates as the surface shader. The game samples
## the low-resolution copy of the water column without a GPU readback.
const COVERAGE="res://landscape/materials/contact.rte"
const SPAN=12.8
const PERIOD=204.8
const REAR=[.818,.778,.917,.774,.279]
const AXLES=[.776,.789,.551,.772,.681]
const BRIDGES=[[302.,336.],[1028.,1074.],[1806.,1845.]]
static var _field:=PackedByteArray()

static func timber(s:float)->bool:
 for b in BRIDGES:
  if s>=b[0] and s<b[1]:return true
 return false

static func warp_x(s:float) -> float:
 return .31*sin(s*.049)+.226*cos(s*.132)

static func wet_at(s:float,u:float)->float:
 if absf(u)>4.25 or timber(s):return 0.
 if _field.is_empty():_field=FileAccess.get_file_as_bytes(COVERAGE)
 var a:float=((u+warp_x(s))/SPAN+.5)*256.-.5
 var b:float=(s+.87*sin(.082*s))*20.-.5
 var x:=floori(a)
 var y:=floori(b)
 var base:=((y&4095)<<8)+x
 var next:=(((y+1)&4095)<<8)+x
 var p:=lerpf(_field[base],_field[base+1],a-x)
 var q:=lerpf(_field[next],_field[next+1],a-x)
 return lerpf(p,q,b-y)/255.

static func update(r)->void:
 for c in r.cars:
  var live:bool=r.forest and not c.air and not c.out and not c.off and c.height<.45
  var width:float=AXLES[c.idx]
  var s:float=c.s-REAR[c.idx]
  var u:float=c.u-sin(c.yaw)*REAR[c.idx]
  var l:=wet_at(s,u-width) if live else .0
  var h:=wet_at(s,u+width) if live else .0
  c.wetness=maxf(l,h)
  c.wet_left=l
  c.wet_right=h
  c.timber=live and timber(s)
  _fit(r.track,c)

# Fifteen samples across each metre of the forest ribbon, including the
# displaced height used by the shader and that of each of the three bridges.
# The signed, millimetre-scale survey is visual only. Race collision, ramp
# triggers, times and lane selection stay entirely in the simulation.
const PROFILE="res://landscape/materials/ride.rte"
const FRONT_Z=[-.818,-.778,-.765,-.774,-.598]
const FRONT_X=[.776,.789,.551,.772,.548]
static var _profile:=PackedByteArray()

static func _row(offset:int,u:float)->float:
 var a:=clampf(7.+7000.*u/_profile.decode_u16(offset),.0,13.99999)
 var i:=int(a)
 var p:=offset+i*2+2
 return lerpf(_profile.decode_s16(p),_profile.decode_s16(p+2),a-i)

static func deck(woods:bool,s:float,u:float,alt:bool)->float:
 if not woods:
  if not alt:return .0
  return maxf(.0,-.025+.07*smoothstep(.0,15.,minf(s-1590.,2220.-s)))
 if _profile.is_empty():_profile=FileAccess.get_file_as_bytes(PROFILE)
 var f:=clampf(s+10.,.0,2429.999)
 var j:=int(f)
 return .001*lerpf(_row(j*32,u),_row(j*32+32,u),f-j)

static func _fit(track,c:Dictionary):
 var wood:bool=track.forest
 var id:int=c.idx
 var s:float=c.s
 var u:float=c.u
 var height:float=c.height
 var alt:bool=c.alt
 var air:bool=c.air
 var base:=deck(wood,s,u,alt)
 c.hub=Vector4.ZERO
 c.contact_pitch=.0
 c.contact_roll=.0
 c.contact_heave=.0
 c.surface_feedback=.0
 c.surface_lift=base
 if not wood and height>0. and not air:c.surface_lift=height+.014
 if c.out:return
 if not wood and s>=244. and s<=396. and u< -6.65:
  c.surface_lift=c.deck
  if not air:c.contact_roll=c.bank
  return
 if air or (wood and c.deck>0. and (absf(s-522.)<6. or absf(s-1528.)<6.)):return
 # Recover the four contact patches after steering/slip, using the actual
 # lateral road metric. The inside of a curve is shorter than the outside.
 var heading:float=-c.yaw
 var pitch:float=track.pitch(s,alt)+c.slope
 var curv:float=.0 if alt else track.curvature(s)
 var stretch:float=track.dz(s) if alt else (cos(track.pitch(s)) if wood else 1.)
 var centre:float=track.height(s)+height
 var quality:=Vector4.ZERO
 var x0:float=FRONT_X[id]
 var x1:float=AXLES[id]
 var z0:float=FRONT_Z[id]
 var z1:float=REAR[id]
 var road_lip:=not wood and height>.0001
 var a:=cos(heading)
 var b:=sin(heading)
 var terrain:=Vector4.ZERO
 for j in 4:
  var x:float=(x0 if j<2 else x1)*(1. if j%2==0 else -1.)
  var z:float=z0 if j<2 else z1
  var wheel_u:=u+x*a+b*z*cos(pitch)
  var ds:float=(b*x-a*z*cos(pitch))/maxf(.49,stretch-wheel_u*curv)
  var local:=deck(wood,s+ds,wheel_u,alt)
  var pa:float=track.height(s+ds)+local
  if road_lip:
   pa+=maxf(0.,height+ds*.13)+.014
  # Local height in the wheel frame. Absorb small scan errors and clamp
  # impossible outliers at an extreme off-camber verge or take-off edge.
  terrain[j]=pa-centre+z*sin(pitch)
  quality[j]=clampf(terrain[j],-.114,.151)
 var front:=.5*(quality.x+quality.y)
 var rear:=.5*(quality.z+quality.w)
 var lean:=clampf(.25*((quality.x-quality.y)/x0+(quality.z-quality.w)/x1),-.117,.117)
 var along:=clampf((front-rear)/(z1-z0),-.067,.067)
 var lift:=clampf(.5*(front+rear+(z0+z1)*along),-.086,.122)
 var w:=maxf(.82,cos(pitch))
 var support:=Vector4(x0,-x0,x1,-x1)*lean-Vector4(z0,z0,z1,z1)*along+Vector4.ONE*lift
 var offsets:=(quality-support)/w
 for j in 4:offsets[j]=clampf(offsets[j],-.063,.063)
 c.hub=offsets
 c.contact_pitch=along/w
 c.contact_roll=lean/w
 c.contact_heave=lift
 c.surface_feedback=clampf((front-rear)*.57+(lift-base+(height if wood else 0.))*.32,-.032,.032)
