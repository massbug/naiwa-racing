extends RefCounted
## Runtime animation of the nine-bone Blender rig. The torso deforms with the
## sprung load, while the wrists remain locked to the steering hardware.
## Eyelids have four fitted in-between shapes to follow the corneal surface.

const CONTACT=[.70,.54,.63,.58,.48]
const REST=[.98,.75,.86,.85,.82]
const HOP=[.175,.092,.107,.247,.142]
const LOFT=[.894,.517,.665,.606,.389]
var id:int
var joints:Skeleton3D
var neutral:PackedVector3Array
var grip_pivot:=Vector3.ZERO
var lids:MeshInstance3D
var mouth:MeshInstance3D
var iris:MeshInstance3D
var tufts:MeshInstance3D
var feet:MeshInstance3D
var hip:float
var last_face:=Vector4(-1.,-1.,-1.,-1.)
var release_clock:=0.

func bind(parts:Dictionary,index:int):
	id=index
	joints=parts["Rider"]
	lids=parts["Lids"]
	mouth=parts["Mouth"]
	iris=parts["Iris"]
	tufts=parts.get("Ears",parts.get("Locks",null))
	feet=parts.get("Seated",null)
	hip=joints.get_meta("hip")
	for i in range(joints.get_bone_count()):
		neutral.append(joints.get_bone_rest(i).origin)
	grip_pivot=.5*(neutral[3]+neutral[4])
	if feet:feet.hide()

func release(active:bool):
	release_clock=0.
	joints.transform=Transform3D.IDENTITY
	if feet:feet.visible=active
	joints.reset_bone_poses()
	last_face=Vector4(-1.,-1.,-1.,-1.)

func _joint(index:int,move:Vector3,twist:Vector3):
	joints.set_bone_pose_position(index,neutral[index]+move)
	joints.set_bone_pose_rotation(index,Quaternion.from_euler(twist))

func _blink(t:float)->float:
	# Asymmetric closure, occasional double blink, different phase on each face.
	var p:=fposmod(t+float(id)*.527+(.357 if id==1 else 0.),9.37)
	var q:=minf(absf(p-3.168),minf(absf(p-6.871),absf(p-7.177)))
	var late:=p>3.168 and p<5. or p>6.871 and p<7.034 or p>7.177
	return 1.-smoothstep(.013,.126 if late else .081,q)

func _face(gaze:Vector3,expression:Vector4):
	if not iris.is_visible_in_tree():return
	iris.set_instance_shader_parameter("response",Vector4(gaze.x,gaze.y,gaze.z,float(id)))
	# Normalized shape keys share a unit budget.
	var pose:=expression.clamp(Vector4.ZERO,Vector4.ONE)
	var total:=maxf(1.,pose.y+pose.z+pose.w)
	pose=Vector4(pose.x,pose.y/total,pose.z/total,pose.w/total).snapped(Vector4.ONE*.005)
	if pose==last_face:return
	if pose.x!=last_face.x:
		for k in 4:
			lids.set_blend_shape_value(k,maxf(0.,1.-absf(4.*pose.x-(1.+k))))
	if pose.y!=last_face.y:mouth.set_blend_shape_value(0,pose.y)
	if pose.z!=last_face.z:mouth.set_blend_shape_value(1,pose.z)
	if pose.w!=last_face.w:
		mouth.set_blend_shape_value(2,pose.w)
		mouth.set_instance_shader_parameter("response",Vector4(0.,0.,pose.w,0.))
	last_face=pose

func ride(t:float,s:float,gas:float,brake:float,boost:float,slide:float,accel:float,land:float,air:bool,side:float,lift:float,back:bool,casting:bool,hit:float,v:float,bounce:float,shock:=0.):
	var inhale:=sin(t*2.54-.27)+.146*sin(t*5.08+.57)
	var arc:=clampf(s+.26*slide,-1.2,1.2)
	var jump:=1. if air else 0.
	var flinch:=smoothstep(.0,.327,hit)
	var duck:=clampf(.158*gas+.076*boost+.042*accel-.196*brake,-.217,.233)
	var settle:=sin((.34-land)*17.)*minf(1.,land*3.7) if land>0. else 0.
	var startle:=flinch*sin(hit*19.)
	var speed:=smoothstep(.39,.954,v)
	var look:=lift*side*(.96 if back else .25)
	var shift:=Vector3(.023*startle,.0128*inhale-.054*gas-.038*boost+.026*brake-.081*settle+.023*jump-.024*flinch-.27*bounce,.0)
	var twist:=Vector3(-duck-.059*jump-.046*settle+.012*inhale+.151*startle,-.09*s-lift*side*(.573 if back else .107),-.237*arc+.081*flinch)
	shift.z-=.124*shock
	shift.y+=.067*shock
	twist.x-=.38*shock
	_joint(1,shift,twist)
	var peek:=smoothstep(.13,.806,absf(s))
	var eyes:=.022*sin(1.764*t)+.013*sin(3.591*t)
	var cranial:=Vector3(.562*duck+.018*sin(3.17*t)+.106*jump-.074*settle-.051*startle,-.218*s+.036*eyes-look-.025*arc*peek,.071*arc+.017*sin(2.14*t)+.036*startle)
	_joint(2,Vector3(0.,-.018*settle-.009*flinch,.0),cranial)
	if id!=4:
		var rotation:=Basis.IDENTITY
		if id==1:rotation=Basis(Vector3(0.,.21237,.97719).normalized(),-.93*s)
		elif id==0 or id==3:rotation=Basis(Vector3.UP,-.265*s)
		for k in 2:
			var hand_sign:=float(k*2-1)
			var delta:=neutral[3+k]-grip_pivot
			var grip:=rotation*delta-delta
			var reach:=lift if hand_sign*side>0. else .0
			grip+=Vector3(.068*side,.356 if casting else .166,.263 if back else .041)*reach
			joints.set_bone_pose_position(3+k,neutral[3+k]+grip)
			var curl:=Basis.from_euler(Vector3(.18*reach,-.26*side*reach,-.098*reach*side))
			joints.set_bone_pose_rotation(3+k,(rotation*curl).get_rotation_quaternion())
			var elbow:=grip*.411+Vector3(.028*s+.022*reach*side,.63*shift.y-.017*arc*hand_sign-.014*flinch,-.13*duck+.086*reach)
			_joint(5+k,elbow,Vector3(-.27*duck,-.032*s,-.086*s))
	if tufts:tufts.set_instance_shader_parameter("response",Vector4(t,v,arc,settle-startle))
	var squint:=.035+.46*shock+.061*speed+.092*absf(arc)+.131*boost+.227*flinch
	var shut:=maxf(_blink(t),maxf(squint,.77*maxf(.0,settle)))
	var grin:=(.53*boost+.485*jump)*(.78+.22*sin(t*8.))
	var tense:=(.286*brake+.289*absf(slide)+.047*speed)*(1.-jump)
	var focus:=Vector3(clampf(.129*s+eyes+.055*lift*side,-.214,.214),.014*sin(2.67*t)-.077*jump-.093*settle-.032*speed,.27+.286*speed+.387*flinch)
	_face(focus,Vector4(shut,.681*flinch,tense,grin))

func retire(c:Dictionary,t:float,dt:float,shadow:MeshInstance3D)->float:
	release_clock+=dt
	var age:=maxf(0.,float(c.get("retire_age",release_clock)))
	var touch:float=CONTACT[id]
	var hop:float=REST[id]
	var p:=clampf(age/touch,0.,1.)
	var q:=clampf((age-touch)/(hop-touch),0.,1.)
	var fly:=4.*p*(1.-p)
	var ricochet:=4.*q*(1.-q)
	var h:float=hip*(1.-p)+LOFT[id]*fly+HOP[id]*ricochet
	var elapsed:=maxf(0.,age-touch)
	var sit:=smoothstep(touch,hop+.227,age)
	var loose:=smoothstep(.0,.163,age)
	var shock:=smoothstep(touch-.069,touch+.017,age)*(1.-smoothstep(touch+.021,touch+.161,age))
	var jolt:=sin(elapsed*23.6)*exp(-elapsed*6.43)
	var sway:=sin(elapsed*11.7)*exp(-elapsed*2.91)
	var breathe:=sin(t*2.077)
	var slump:=.0
	var roll:=.0
	var yaw:=.0
	var surprise:=.0
	var gesture:=.0
	match id:
		0: # The can releases the mouse high, twisting before the first bounce.
			slump=.614*fly-.391*shock-.259*ricochet+.13*jolt+.024*sit
			roll=-.574*fly+.26*ricochet-.072*sway
			yaw=1.111*fly-.307*ricochet
			surprise=.94-.492*sit
			gesture=.222
		1: # Brief blast recoil, heavy plop, then a stunned head tilt.
			slump=.269*fly-.162*shock+.094*ricochet+.071*jolt-.083*sit
			roll=.158*fly-.079*ricochet-.052*sway+.039*sit
			yaw=-.278*fly+.222*ricochet
			surprise=.927-.19*sit
			gesture=.093
		2: # The displaced cart tips the frog over an outside shoulder.
			slump=.198*fly-.263*shock+.128*jolt
			roll=.513*fly-.209*ricochet-.104*sway
			yaw=.482*fly-.133*ricochet
			surprise=.75-.291*sit
			gesture=.163
		3: # A last elastic bounce as the water cushions give way.
			slump=-.237*fly+.153*ricochet+.083*jolt
			roll=-.191*fly+.183*ricochet+.171*sway
			yaw=-.451*fly+.274*ricochet
			surprise=.696-.423*sit
			gesture=.178
		4: # The egg rocks on its base and gradually returns upright.
			slump=.381*fly-.168*ricochet+.107*jolt
			roll=.561*fly-.31*ricochet+.258*sway
			yaw=.703*fly+.563*ricochet
			surprise=.871-.58*sit
	var compress:=clampf(.109*shock+.034*jolt-.021*fly,-.031,.154)
	var pivot:=Vector3(.0,hip+.154,.0)
	var mat:=Basis.from_euler(Vector3(slump,yaw,roll)).scaled_local(Vector3(1.+compress*.398,1.-compress,1.+compress*.312))
	joints.transform=Transform3D(mat,Vector3(0.,h-hip,.0)+pivot-mat*pivot)
	_joint(1,Vector3(0.,.012*breathe-.037*shock,.0),Vector3(.073*fly-.03*sit,.0,-roll*.131+.036*sway))
	var check:=smoothstep(hop+.142,hop+.563,age)
	var glance:=sin(4.574*elapsed+.642)*check
	var nod:=.18*shock+.149*ricochet+.074*jolt+.037*breathe-.067*sit
	var tilt:=(-.136 if id==1 else .116)*check+.128*sway
	_joint(2,Vector3.ZERO,Vector3(nod,-.218*glance-.117*fly,tilt))
	if id!=4:
		for k in 2:
			var sign_x:=float(k*2-1)
			var fling:float=(1.-sit)*loose*(1.+.292*sign_x*sin(age*16.))
			var move:=Vector3(sign_x*(.126*loose+.088*fling),gesture*fling-.181*sit-.057*shock+.018*glance*sign_x,.052*sit-.043*fly)
			_joint(3+k,move,Vector3(.577*fling+.215*sit,.317*sign_x*loose,.294*sign_x*fling))
			_joint(5+k,Vector3(.032*sign_x*loose,.48*move.y-.036*shock,.041*sit),Vector3(-.087*fling,.071*sign_x,.069*roll))
			_joint(7+k,Vector3(0.,.023*fly+.017*ricochet,.0),Vector3(.284*fly+.141*ricochet+.123*sign_x*fly,-.071*sign_x*fly,.062*sign_x*ricochet))
	if tufts:tufts.set_instance_shader_parameter("response",Vector4(t,.63*fly,roll*1.56,shock+sway))
	var blink:=maxf(shock,maxf(1.-smoothstep(.035,.157,absf(elapsed-.647)),1.-smoothstep(.025,.149,absf(elapsed-.987))))
	var droop:=sit*(.262+.073*breathe) if id!=3 else sit*.085
	var pupil:=Vector3(.107*glance,.023+.041*fly-.047*sit,.91)
	_face(pupil,Vector4(maxf(droop,maxf(blink,_blink(t)*sit)),surprise,.273*shock+.281*sit if id==3 else .063*sit,.0))
	shadow.set_instance_shader_parameter("ground_factor",1.-smoothstep(.018,1.53,h))
	return smoothstep(.0,.122,age)

func celebrate(clock: float,t: float,won: bool) -> void:
	# Move the shoulder, elbow and paw together. Fade out of the last steering
	# pose and then settle into a slower breathing and blinking pose.
	var u := smoothstep(.13,.74,clock)
	var phase := clock-.36
	var cheer := (1.-smoothstep(3.27,4.3,clock))*(1. if won else .36)
	var sway := sin(phase*7.8)
	var hop := (.5+.5*sin(phase*6.97))*.057*cheer
	var bob := sin(t*2.69)*.014
	var lean := (.126 if id==4 else .056)*sway*cheer
	_blend_joint(1,Vector3(0.,bob+hop,.0),Vector3(.016*sin(t*3.11),-.063,lean),u)
	_blend_joint(2,Vector3(.0,bob*.37,0.),Vector3(-.063+.049*cos(phase*7.)*cheer,.013+.047*sin(t*2.09),-.066+.066*cheer*sway),u)
	if id!=4:
		for k in 2:
			var raised := k==0 or id==3 and won
			var side := float(k*2-1)
			var motion := cheer*(.85+.16*sway) if raised else 0.
			var palm := Vector3(side*(.177+.09*cos(phase*9.)),.384,.113)*motion
			var elbow := Vector3(.102*side,.148,.067)*motion
			_blend_joint(3+k,palm,Vector3(.13,.046*side,-side*(.18+.28*sway))*motion,u)
			_blend_joint(5+k,elbow+Vector3.UP*(bob+hop)*.5,Vector3(.061,0.,-.16*side)*motion,u)
	var grin := clampf((.47 if won else .12)+(.22+.19*sway)*cheer,0.,.98)
	var face := Vector4(maxf(_blink(t),.08*cheer),0.,0.,grin)
	if u>.0: _face(Vector3(.024*sin(2.15*t),-.021,.16),last_face.lerp(face,u))

func _blend_joint(index: int,offset: Vector3,twist: Vector3,weight: float) -> void:
	var old := joints.get_bone_pose_position(index)
	var turn := joints.get_bone_pose_rotation(index)
	joints.set_bone_pose_position(index,old.lerp(neutral[index]+offset,weight))
	joints.set_bone_pose_rotation(index,turn.slerp(Quaternion.from_euler(twist),weight))
