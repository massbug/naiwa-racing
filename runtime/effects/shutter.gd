extends CompositorEffect
## HDR shutter integration in the Forward+ velocity buffer. RenderingDevice
## runs this callback after the 3D transparent pass and before the 2D HUD.
## The source is copied once. Each invocation owns a single output pixel,
## avoiding a read/write race between adjacent workgroups.
const BUFFER=&"naiwa_optics"
const COPY=&"exposure"
# Import GLSL as SPIR-V once for all rendering devices.
const COMPUTE:RDShaderFile=preload("res://runtime/effects/shutter.glsl")
var device:RenderingDevice
var program:=RID()
var pipeline:=RID()
var linear:=RID()
var point:=RID()
var lock:=Mutex.new()
var data:=PackedFloat32Array()
var active:=false
var failed:=false
var diagnostic:=false
var inspected:=false

func _init():
 effect_callback_type=CompositorEffect.EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
 needs_motion_vectors=true
 access_resolved_color=true
 access_resolved_depth=true
 diagnostic=OS.get_environment("NAIWA_DIAG")=="1"
 if DisplayServer.get_name()!="headless" and RenderingServer.get_rendering_device()!=null:
  RenderingServer.call_on_render_thread(_initialize)

func _failure(message:String):
 lock.lock()
 failed=true
 active=false
 lock.unlock()
 push_warning("Shutter unavailable, using screen-space fallback. "+message)

func _initialize():
 device=RenderingServer.get_rendering_device()
 if not device:return
 if not COMPUTE.base_error.is_empty():
  _failure(COMPUTE.base_error)
  return
 var spirv:=COMPUTE.get_spirv()
 if not spirv:
  _failure("Missing SPIR-V bytecode")
  return
 var error:=spirv.get_stage_compile_error(RenderingDevice.SHADER_STAGE_COMPUTE)
 if not error.is_empty():
  _failure(error)
  return
 program=device.shader_create_from_spirv(spirv,"Naiwa temporal shutter")
 if not program.is_valid():
  _failure("Missing SPIR-V program")
  return
 pipeline=device.compute_pipeline_create(program)
 var sampler:=RDSamplerState.new()
 point=device.sampler_create(sampler)
 sampler.min_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
 sampler.mag_filter=RenderingDevice.SAMPLER_FILTER_LINEAR
 linear=device.sampler_create(sampler)
 lock.lock()
 active=pipeline.is_valid() and point.is_valid() and linear.is_valid()
 lock.unlock()

const SUN_DIR=Vector3(-.88,.79,-.66)
## Treat the source as a disk of angular diameter about half a degree.
## Return early for rear-facing or overcast shots, before scheduling any GPU work.
static func light(camera:Camera3D,sun_energy:float,veil:float,direction:Vector3=SUN_DIR)->Vector4:
 if sun_energy<.62:return Vector4.ZERO
 var ray:=camera.global_basis.transposed()*direction.normalized()
 if ray.z>=-.22:return Vector4.ZERO
 var aspect:=camera.get_viewport().get_visible_rect().size.aspect()
 var span:float=-2.*ray.z*tan(deg_to_rad(camera.fov)*.5)
 var near_uv:=Vector2(.5+ray.x/(aspect*span),.5-ray.y/span)
 var clearance:=minf(minf(near_uv.x,.999-near_uv.x),minf(near_uv.y,.999-near_uv.y))
 if clearance<.001:return Vector4.ZERO
 var radius:=clampf(.00462/span,.0016,.021)
 var exposure:=smoothstep(.001,.056,clearance)*clampf(sun_energy/3.32,.0,1.)*(1.-clampf(veil,.0,1.)*.49)
 return Vector4(near_uv.x,near_uv.y,radius,exposure)

func update(dt:float,moving:bool,speed:float,seat:bool,boost:float,close:float,center:Vector2,level:int,sun:Vector4=Vector4.ZERO,motion:=1.)->bool:
 var strength:=.0
 if moving and dt>.0001 and level<2:
  # Weight each velocity vector by an exposure time in seconds. A slower
  # render should generate the same length of streak as a fast one.
  var seconds:=lerpf(.011,.022,smoothstep(.37,1.15,speed))
  strength=motion*clampf(seconds/dt,.0,3.8)*smoothstep(.09,.52,speed)
 lock.lock()
 data=PackedFloat32Array([strength,float(seat),boost,close,center.x,center.y,52. if level==0 else 38.,float(level==0),sun.x,sun.y,sun.z,sun.w])
 var valid:=active
 lock.unlock()
 return valid

func _texture(slot:int,tex:RID,state:RID)->RDUniform:
 var uniform:=RDUniform.new()
 uniform.uniform_type=RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
 uniform.binding=slot
 uniform.add_id(state)
 uniform.add_id(tex)
 return uniform

func _render_callback(type:int,render_data:RenderData):
 if type!=effect_callback_type:return
 lock.lock()
 var run:=active and data.size()==12 and (data[0]>.001 or data[10]>.0001)
 var args:=data
 lock.unlock()
 if not run:return
 var buffers:=render_data.get_render_scene_buffers() as RenderSceneBuffersRD
 if not buffers:return
 var size:=buffers.get_internal_size()
 if size.x<2 or size.y<2 or buffers.get_view_count()!=1:return
 var color:=buffers.get_color_layer(0)
 var vel:=buffers.get_velocity_layer(0)
 var depth:=buffers.get_depth_layer(0)
 if not vel.is_valid() or not color.is_valid() or not depth.is_valid():return
 if not inspected:
  inspected=true
  var fmt:=device.texture_get_format(color)
  if diagnostic:
   print("OPTICS HDR=",fmt.format," flags=",fmt.usage_bits," motion=",device.texture_get_format(vel).format," motion_flags=",device.texture_get_format(vel).usage_bits," depth=",device.texture_get_format(depth).format," render=",size)
  if fmt.format!=RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT or not (fmt.usage_bits&RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT) or not (fmt.usage_bits&RenderingDevice.TEXTURE_USAGE_STORAGE_BIT):
   _failure("Unsupported render target format")
   return
 if not buffers.has_texture(BUFFER,COPY):
  var usage:=RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT|RenderingDevice.TEXTURE_USAGE_STORAGE_BIT
  buffers.create_texture(BUFFER,COPY,RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,usage,RenderingDevice.TEXTURE_SAMPLES_1,size,1,1,true,false)
 var scratch:=buffers.get_texture(BUFFER,COPY)
 if not scratch.is_valid():return
 # The Metal HDR target has storage and sampling, without CAN_COPY_FROM.
 # The first dispatch is a lossless copy using a second write-only binding.
 var to_scratch:=_binding(color,scratch,vel,depth)
 var to_scene:=_binding(scratch,color,vel,depth)
 var list:=device.compute_list_begin()
 device.compute_list_bind_compute_pipeline(list,pipeline)
 device.compute_list_bind_uniform_set(list,to_scratch,0)
 var copy:=PackedFloat32Array([-1.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.,0.])
 device.compute_list_set_push_constant(list,copy.to_byte_array(),48)
 device.compute_list_dispatch(list,(size.x+7)>>3,(size.y+7)>>3,1)
 device.compute_list_add_barrier(list)
 device.compute_list_bind_uniform_set(list,to_scene,0)
 device.compute_list_set_push_constant(list,args.to_byte_array(),48)
 device.compute_list_dispatch(list,(size.x+7)>>3,(size.y+7)>>3,1)
 device.compute_list_end()

func _binding(src:RID,dst:RID,vel:RID,depth:RID)->RID:
 var image:=RDUniform.new()
 image.uniform_type=RenderingDevice.UNIFORM_TYPE_IMAGE
 image.binding=3
 image.add_id(dst)
 var uniforms:Array[RDUniform]=[_texture(0,src,linear),_texture(1,vel,point),_texture(2,depth,point),image]
 return UniformSetCacheRD.get_cache(program,0,uniforms)

func _notification(what):
 if what!=NOTIFICATION_PREDELETE or not device:return
 for rid in [program,linear,point]:
  if rid.is_valid():device.free_rid(rid)
