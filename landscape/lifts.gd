@tool
extends Node3D
## Absolute animation time keeps the cable cars in the same place across
## cuts, pause and photo mode. No path nodes or physics per cable segment.
const ROOT="res://landscape/features/"
var lines:Array=[]
var carriers:Array=[]
var built:=false

func build(loader):
 if built:return
 built=true
 lines=JSON.parse_string(FileAccess.get_file_as_string(ROOT+"lift_paths.json"))
 var packed=preload("res://runtime/arrival.gd").unpack(ROOT+"gondola.rte")
 var cabin=loader.unpack(packed,4,loader.shader(7))[0]
 for line in lines:
  var x=Vector3(line.axis[0],0.,line.axis[2]).normalized()
  line.origin=Vector3(line.origin[0],line.origin[1],line.origin[2])
  line.frame=Basis(x,Vector3.UP,x.cross(Vector3.UP))
  var stops:Array=line.stops
  line.length=stops[-1][0]-stops[0][0]
  var count=roundi(line.length/line.pitch)
  for side in [-1.,1.]:
   for j in count:
    var shell=MeshInstance3D.new()
    shell.mesh=cabin
    shell.visible=false
    add_child(shell)
    carriers.append([line,shell,side,(float(j)+(.73 if side>0 else .13))/count])

func drive(s:float,t:float):
 for row in carriers:
  var line:Dictionary=row[0]
  var node:MeshInstance3D=row[1]
  var delta:float=s-line.s
  node.visible=delta> -368. and delta<204.
  if not node.visible:continue
  var side:float=row[2]
  var stops:Array=line.stops
  var joint:Basis=line.frame
  var span:float=line.length
  var run:=fposmod(row[3]*span+side*t*5.8,span)+float(stops[0][0])
  var j:=1
  while j<stops.size()-1 and run>stops[j][0]:j+=1
  var a:Array=stops[j-1]
  var b:Array=stops[j]
  var h:float=lerpf(a[1],b[1],inverse_lerp(a[0],b[0],run))-float(line.sag)*(run-a[0])*(b[0]-run)
  var swing:=.009*sin(run*.286+t*1.27)+side*.014*cos(t*.92+row[3]*9.)
  node.transform=Transform3D(joint*Basis(Vector3.RIGHT,swing),line.origin+joint*Vector3(run,h,side*line.sep))

