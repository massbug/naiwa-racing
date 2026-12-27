extends Node3D
## Independent steering joints, a sprung chassis and a nine-joint seated driver.
## Axles rotate about their own hubs. Root placement is controlled by the course.
const CARS = [preload("Chassis0.scn"),preload("Chassis1.scn"),preload("Chassis2.scn"),preload("Chassis3.scn"),preload("Chassis4.scn")]
const PATCH = preload("patch.gdshader")
const AXLES = [[.776,-.818,.776,.818],[.789,-.778,.789,.778],[.551,-.765,.551,.917],[.772,-.774,.772,.774],[.548,-.598,.681,.279]]
# Neutral eye line and sphere radius taken from the same Blender fit as the lids.
const EYE_FIT=[Vector4(.152,1.909,.057,0.),Vector4(.154,2.079,.060,1.),Vector4(.157,2.105,.061,2.),Vector4(.129,2.017,.060,3.),Vector4(.173,1.688,.065,4.)]
const Prizes=preload("prizes.gd")
var hat:Prizes
const Puppet=preload("puppet.gd")
const Patina=preload("patina.gd")
var actor:Puppet
var surfaces:=Patina.new()
var rubber:Array=[]
var cushions:Array[MeshInstance3D]=[]
var index:int
var car:Node3D
var skeleton:Skeleton3D
var parts:Dictionary={}
var wheels:Array=[]
var shadow:MeshInstance3D
var hide_shell:=false
var shadow_parts:Array=[]
var sight_cut:=Vector3.ZERO
var _intrusion:=0.
var parasol:Node3D
var pitch:=Vector2.ZERO
var velocity:=Vector2.ZERO

func _remember(branch:Node3D):
	parts[String(branch.name)]=branch
	if branch is MeshInstance3D:
		shadow_parts.append([branch,branch.cast_shadow,branch.layers])
	surfaces.scan(branch)
	var finish=branch.get_meta("finish","")
	if finish=="balloon":cushions.append(branch)
	if finish=="skin" or finish=="lids":branch.set_instance_shader_parameter("features",EYE_FIT[index])
	if branch.has_meta("base"):
		wheels.append([branch,branch.get_node("Tyre"),float(branch.get_meta("side")),float(branch.get_meta("z")),float(branch.get_meta("track"))/float(branch.get_meta("base")),float(branch.get_meta("r")),branch.position.y])
	for child in branch.get_children():
		_remember(child)

func _set_sight_cut(value:Vector3):
	if sight_cut==value:return
	sight_cut=value
	# One pattern for the whole assembly. Leave the tyre contact patch on the road.
	for row in shadow_parts:
		row[0].set_instance_shader_parameter("sight_cut",value)

func clear_sight_cut():
	_intrusion=0.
	_set_sight_cut(Vector3.ZERO)

func update_sight_cut(eye:Vector3,focus:Vector3,screen_focus:Vector2,dt:float):
	# Measure along the actual boom so rear view and touch orbit use the same rule.
	var boom:=eye-focus
	var reach:=boom.length()
	var direction:=boom/maxf(.001,reach)
	var offset:=position+Vector3.UP*1.1-focus
	var depth:=offset.dot(direction)
	# Tall masts and heads can cross the boom even on a downhill slope.
	var separation:=offset-direction*depth
	separation.y*=.78
	var lateral:=separation.length()
	var overlap:=(1.-smoothstep(1.10,2.12,lateral))*smoothstep(.22,1.46,depth)
	overlap*=1.-smoothstep(reach+.65,reach+1.92,depth)
	# Open quickly, recover gently. A camera reversal must clear the new foreground.
	if depth<=0. or reach<1.:
		clear_sight_cut()
		return
	if overlap==0. and _intrusion==0.:return
	var rate:=42. if overlap>_intrusion else 19.
	_intrusion=lerpf(_intrusion,overlap,1.-exp(-dt*rate))
	if _intrusion<.012:
		if overlap==0.:clear_sight_cut()
		return
	var center:=screen_focus.snapped(Vector2.ONE/512.)
	_set_sight_cut(Vector3(center.x,center.y,snappedf(_intrusion,1./64.)))

func cockpit_shadow(active:bool):
	# Keep the live silhouette in the sun cascades. The true cockpit hands
	# and gauges occupy a separate camera-relative mesh, so the exterior
	# car contributes only depth to the shadow map while inside the car.
	if hide_shell==active:return
	hide_shell=active
	if hat:hat.visible=not active
	for row in shadow_parts:
		var obj:MeshInstance3D=row[0]
		if row[1]==GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			obj.layers=0 if active else row[2]
		else:
			obj.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if active else row[1]
	if shadow:shadow.layers=0 if active else 1

func setup(idx:int,scene_car:Node3D=null):
	clear_sight_cut()
	shadow_parts.clear()
	hide_shell=false
	detached=false
	actor=null
	surfaces.reset()
	cushions.clear()
	rubber.clear()
	charred=false
	parasol=null
	if car:
		for old in get_children():
			remove_child(old)
			old.queue_free()
		parts.clear()
		wheels.clear()
		pitch=Vector2.ZERO
		velocity=Vector2.ZERO
	index=idx
	if scene_car:
		car=scene_car
		car.reparent(self,false)
		car.transform=Transform3D.IDENTITY
	else:
		car=CARS[idx].instantiate()
		add_child(car)
	_remember(car)
	skeleton=parts["Rider"]
	actor=Puppet.new()
	actor.bind(parts,index)
	hat=Prizes.new()
	hat.bind(skeleton,idx)
	for wheel in wheels:
		for mesh in wheel[1].get_children():
			if mesh.has_meta("rolling"):
				rubber.append([mesh,wheel[1],wheel[5],wheel[1].position.y,wheel[2],wheel[3]])
	shadow=MeshInstance3D.new()
	shadow.name="Tyre contact"
	shadow.mesh=PlaneMesh.new()
	shadow.mesh.size=Vector2(3.12,4.12)
	shadow.mesh.subdivide_depth=5
	shadow.mesh.subdivide_width=4
	shadow.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat:=ShaderMaterial.new()
	mat.shader=PATCH
	var a:Array=AXLES[idx]
	mat.set_shader_parameter("front",Vector2(a[0],a[1]))
	mat.set_shader_parameter("rear",Vector2(a[2],a[3]))
	mat.set_shader_parameter("body",.74 if idx==4 else 1.)
	shadow.material_override=mat
	add_child(shadow)
	if idx==2:parasol=parts["Umbrella"]
	update_car({},0.,0.)

func _steer(s:float,slide:float,speed:float,dt:float):
	var caster:=index==2 or index==4
	var bend:=tan((.52 if caster else .39)*s-.26*slide)
	for item in wheels:
		var pivot:Node3D=item[0]
		var wheel:Node3D=item[1]
		var factor:float=1.-bend*item[4]*item[2]
		var lock:float=-atan(bend/factor) if item[3]<0 else (-.1*s+.23*slide if index==2 else 0.)
		pivot.rotation.y=lerpf(pivot.rotation.y,lock,1.-exp(-dt*(14. if caster else 23.)))
		var spin:=speed*factor/cos(pivot.rotation.y)
		if item[3]>0 and not caster: spin*=1.-.5*absf(slide)
		wheel.rotation.x=fmod(wheel.rotation.x-dt*spin/item[5],TAU)

func update_car(c:Dictionary,time:float,dt:float):
	if detached:
		var soot:=actor.retire(c,time+index*1.349,dt,shadow)
		surfaces.age(c,dt,soot if charred else 0.)
		return
	surfaces.age(c,dt)
	var d:Dictionary=c.get("drive",{})
	var gas:=float(d.get("throttle",0))
	var brake:=float(d.get("brake",0))
	var boost:=clampf(float(d.get("boost",c.get("nitro",0))),0.,1.)
	var accel:=float(d.get("accel",0))
	var speed:=float(c.get("v",d.get("speed",0)))
	if hat:hat.animate(time,speed)
	var s:=float(c.get("steer",d.get("steer",0)))
	var slide:=float(c.get("slide",d.get("slide",0)))
	var land:=float(c.get("land",d.get("land",0)))
	var air:=bool(c.get("air",false))
	var altitude:=float(c.get("height",0))
	var hit:=float(c.get("hit",0))
	var salvo:=float(c.get("salvo",d.get("salvo",0)))
	var cast:=float(c.get("cast",d.get("cast",0)))
	var back:=bool(d.get("back",false)) and cast==0.
	var side:=float(d.get("side",1)) if cast<=0 else 1.
	var lift:=clampf(minf(cast*3.,(1.69-cast)*6.),0.,1.) if cast>0 else (minf(1.,salvo*3.) if index in [0,2,3] else 0.)
	var v:=minf(1.,absf(speed)*.032)
	var t:=time+index*1.349
	var thrust:=clampf(.56*gas+.66*accel+.32*boost-1.06*brake,-1.33,1.3)
	var weight:=sin((.34-land)*20.)*minf(1.,land*4.) if land>0 else 0.
	var shock:=float(c.get("shock",0.))
	var wobble:=float(c.get("wobble",0.))
	weight*=clampf(float(c.get("impact",9.))*.107,.42,1.45)
	var stiffness:float=[1.,1.07,.63,.95,.56][index]
	var target:=Vector2(.048*thrust,.046*s+.024*slide)*stiffness
	target.x-=shock*.12
	target.y+=wobble*.18*sin(wobble*16.)
	if index==1:
		target.y+=sin(t*4.1)*(.018*v+.065*absf(slide))+.074*s+.07*weight
	elif index==4:
		target.x+=.115*maxf(0.,accel)*boost+.09*shock
		target.y+=shock*.16
	var left:=minf(dt,.1)
	while left>.000001:
		var step:=minf(left,1./120.)
		velocity+=((target-pitch)*Vector2(335,291)-velocity*Vector2(22,20))*step
		pitch+=velocity*step
		left-=step
	parts["Suspension"].position.y=stiffness*((sin(22.*t)*.004+sin(32.*t)*.003)*v-.041*weight) if not air else 0.
	parts["Suspension"].rotation=Vector3(pitch.x,.118*sin(hit*19.)*smoothstep(0.,.31,hit),pitch.y+.063*sin(hit*26.)*smoothstep(0.,.31,hit))
	parts["BrakeFX"].set_instance_shader_parameter("response",Vector4(brake,0,0,0))
	var ground:=float(c.get("surface_lift",0.))
	altitude=maxf(.0,altitude-ground) if air else .0
	var hub:Vector4=c.get("hub",Vector4.ZERO)
	for wheel in wheels:
		var j:=(0 if wheel[3]<0. else 2)+(0 if wheel[2]>0. else 1)
		wheel[0].position.y=wheel[6]+hub[j]
		if index==2:
			wheel[0].position.y+=.036*sin(t*54.+j*2.)*(shock+absf(weight)+.41*absf(slide))
	shadow.set_instance_shader_parameter("twist",hub)
	shadow.position.y=.024-altitude
	shadow.visible=altitude<1.66 and c.get("crash",0.)<=0 and not (air and c.get("tricking",false))
	if shadow.visible: shadow.set_instance_shader_parameter("ground_factor",1.-smoothstep(.03,1.66,altitude))
	_steer(s,slide,speed,dt)
	actor.ride(t,s,gas,brake,boost,slide,accel,land,air,side,lift,back,cast>0.,hit,v,parts["Suspension"].position.y,shock)
	for roll in rubber:
		var a:float=roll[1].rotation.x
		var side_load:float=.126*roll[4]*(s+slide*.42)
		var axle_load:float=.152*signf(roll[5])*thrust
		var load_factor:=clampf(.684+side_load+axle_load+.37*weight,.16,1.29) if not air else 0.
		roll[1].position.y=roll[3]-.024*load_factor*roll[2]
		roll[0].set_instance_shader_parameter("response",Vector4(-cos(a),-sin(a),load_factor,roll[2]))
	if parts.has("Handlebars"): parts["Handlebars"].rotation.y=-.265*s
	match index:
		0:
			parts["TailFX"].set_instance_shader_parameter("response",Vector4(t,v,s,thrust))
			parts["Sling"].visible=salvo>0
			parts["Sling"].position=Vector3(side*.46,1.41+.09*sin(salvo*4.),.183 if back else -.488)
			parts["Sling"].rotation=Vector3(.12*sin(10.*salvo),-side*(2.83 if back else .58),side*.096)
			parts["Dents"].visible=c.get("dmg",0)>0
			var lid:=float(c.get("hatch",0))
			parts["Trapdoor"].visible=lid>0
			parts["Cover"].rotation.x=1.76*minf(1.,minf(lid*5.,(.81-lid)*7.))
		1:
			parts["Helm"].rotation.z=-.93*s
			parts["FlagFX"].set_instance_shader_parameter("response",Vector4(t,v,s,thrust))
			var kick:=.098*maxf(0.,sin((1.81-salvo)*30.8)) if salvo>.56 else 0.
			for obj in [parts["Broadside -1"],parts["Broadside 1"]]:
				obj.position.z=-.996+kick
				obj.rotation.x=.095+kick*.71+float(c.get("jam",0))*.41
		2:
			var rack:Node3D=parts["Soda cargo"]
			rack.rotation=Vector3(.092*thrust+sin(t*28.)*v*.016,0.,s*.031)
			rack.position.y=.62+absf(s)*.016+.016*v*absf(sin(21.*t))
			rack.visible=salvo<.12 or salvo>.73
			for j in 4:
				var can:Node3D=parts["Soda "+str(j)]
				var phase:=t*(16.4+j*.371)+float(j)*1.751
				var rattle:=v*(.24+.68*absf(s))+.47*absf(weight)
				can.rotation=Vector3(.014*thrust+.021*sin(phase)*rattle,.032*cos(.43*phase)*v,.007*slide+.006*sin(.82*phase)*rattle)
				can.position.y=.62+.009*rattle*absf(sin(phase))+.012*absf(weight)*float(j%2)
			parts["Spray"].visible=boost>.15 or bool(d.get("jet",false))
			var shield:=float(c.get("shield",0))
			parasol.visible=shield>0 and c.get("umbrella",0.)>5.24 and c.get("overdrive",0.)<=0.
			if parasol.visible:
				var end:=1. if c.get("umbrellaDir",0)>0 else -1.
				parasol.rotation=Vector3(end*(.57+.014*sin(t*11.)),.038*slide,.024*s)
				parasol.position=Vector3(0.,2.16,end*.48)
				parasol.scale=Vector3.ONE*(.12+.88*smoothstep(0.,.18,shield)*(1.-smoothstep(1.56,1.74,shield)))
		3:
			weight=clampf(weight+.84*shock,-1.1,1.45)
			for mesh in cushions:mesh.set_instance_shader_parameter("response",Vector4(t,v,thrust,weight))
			for i in 4:
				var row:Node3D=parts["Bubble row %d"%i]
				var w:float=(i+1)*.25
				row.position=Vector3(-.054*s,sin(t*8.-i*.82)*(.006+.017*v)-.061*weight,.068*thrust)*w
				row.rotation.z=w*(.015*v*sin(9.*t-i*.6)+.042*s)

## Hide the chassis for the detached performance. The timed reaction is
## evaluated by Puppet, while the course owns the root and the debris.
var detached:=false
var charred:=false

func driver_only(active:bool,scorched:bool=false):
	if active==detached and scorched==charred:
		return
	detached=active
	charred=scorched
	var loaded:Node3D=parts["Suspension"]
	for group in car.get_children():
		if group!=loaded:group.visible=not active
	for part in loaded.get_children():
		if part!=skeleton: part.visible=not active
	skeleton.visible=true
	if parasol:parasol.visible=false
	actor.release(active)
	var mat:ShaderMaterial=shadow.material_override
	var a:Array=AXLES[index]
	mat.set_shader_parameter("front",Vector2(.55,-.62) if active and index!=4 else (Vector2(9,9) if active else Vector2(a[0],a[1])))
	mat.set_shader_parameter("rear",Vector2(9,9) if active else Vector2(a[2],a[3]))
	mat.set_shader_parameter("body",.52 if active else (.74 if index==4 else 1.))
	loaded.transform=Transform3D.IDENTITY
	shadow.position.y=.022
	shadow.set_instance_shader_parameter("twist",Vector4.ZERO)
	shadow.visible=true
	shadow.set_instance_shader_parameter("ground_factor",1.)
	pitch=Vector2.ZERO
	velocity=Vector2.ZERO
	update_car({},0.,0.)
