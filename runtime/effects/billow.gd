extends MeshInstance3D
## A single 56 cubed frame per 1/24 second, 4 x 4 x 4 frames per volume.
## The same instance is reused when the exhibition loops or a race restarts.
const EDGE=224
const PAGE=EDGE*EDGE*4
var arrival:Dictionary={}
var ink:=ShaderMaterial.new()
var driver:Dictionary={}
var available:=false

func _ready():
 visible=false
 cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
 if DisplayServer.get_name()=="headless":return
 var bytes:PackedByteArray=arrival["cloud"] if arrival.has("cloud") else preload("res://runtime/arrival.gd").volume()
 arrival.erase("cloud")
 if bytes.size()!=EDGE*PAGE:
  push_warning("No volume data. Using the particle fallback.")
  return
 var images:Array[Image]=[]
 for slice in EDGE:
  images.append(Image.create_from_data(EDGE,EDGE,false,Image.FORMAT_RGBA8,bytes.slice(slice*PAGE,(slice+1)*PAGE)))
 var tex:=ImageTexture3D.new()
 if tex.create(Image.FORMAT_RGBA8,EDGE,EDGE,EDGE,false,images)!=OK:return
 ink.shader=preload("res://runtime/effects/billow.gdshader")
 ink.set_shader_parameter("cloud",tex)
 var noise:=ImageTexture3D.new()
 var ripple:=FileAccess.get_file_as_bytes("res://runtime/effects/swirl.rte")
 var frames:Array[Image]=[]
 for z in 80:frames.append(Image.create_from_data(80,80,false,Image.FORMAT_RGBA8,ripple.slice(z*25600,(z+1)*25600)))
 if noise.create(Image.FORMAT_RGBA8,80,80,80,false,frames)!=OK:return
 ink.set_shader_parameter("curl",noise)
 ink.render_priority=1
 material_override=ink
 mesh=BoxMesh.new()
 scale=Vector3.ONE*7.6
 available=true

func reset():
 visible=false
 driver={}

func light_up(c:Dictionary,origin:Vector3,orientation:Basis):
 if not available:return
 driver=c
 transform=Transform3D(orientation.scaled(Vector3.ONE*7.6),origin+orientation.y*3.72)
 visible=true

func advance(level:int):
 if not visible:return
 var t:float=driver.retire_age
 if t>=2.62 or not driver.out:
  reset()
  return
 ink.set_shader_parameter("taps",[46,19,12][level])
 ink.set_shader_parameter("age",t)
