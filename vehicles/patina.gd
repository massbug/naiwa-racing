extends RefCounted
## Surface state is measured along the race, so game, replay and deterministic
## captures all pick up dirt in the same places. A wet film drains over time.
## Updates are quantized to keep static paint out of the per-frame command list.

var receivers:Array[MeshInstance3D]=[]
var last:=Vector4(-1.,-1.,-1.,-1.)
var film:=0.
var travelled:=0.

func reset():
	receivers.clear()
	last=Vector4(-1.,-1.,-1.,-1.)
	film=0.
	travelled=0.

func scan(item:Node3D):
	if item is MeshInstance3D and item.has_meta("finish"):
		if item.get_meta("finish") not in ["glass","cornea","iris","led","dial","needle"]:
			receivers.append(item)

func age(c:Dictionary,dt:float,ash:float=0.):
	var road:Dictionary=c.get("drive",{})
	var dirt:=bool(road.get("dirt",false))
	var p:=maxf(0.,float(c.get("s",0.)))
	var water:=clampf(float(c.get("wetness",0.)),0.,1.)
	if p<travelled-64. or p<.5:
		film=0.
	travelled=p
	film=maxf(water,film-maxf(dt,0.)*(.163 if dirt else .24))
	var dust:=(1.-exp(-p/(863. if dirt else 1383.)))*(.92 if dirt else .49)
	var damage:=clampf(float(c.get("dmg",0.))*.25,0.,1.)
	var value:=Vector4(snappedf(dust,.02),snappedf(film,.04),damage,snappedf(ash,.02))
	if last==value:return
	last=value
	for mesh in receivers:
		mesh.set_instance_shader_parameter("wear",value)
