extends CompositorEffect
## HDR shutter integration in the Forward+ velocity buffer. RenderingDevice
## runs this callback after the 3D transparent pass and before the 2D HUD.
## The source is copied once. Each invocation owns a single output pixel,
## avoiding a read/write race between adjacent workgroups.
const BUFFER=&"naiwa_optics"
const COPY=&"exposure"
const CODE="""
#version 450
layout(local_size_x=8,local_size_y=8,local_size_z=1) in;
layout(set=0,binding=0) uniform sampler2D scene_in;
layout(set=0,binding=1) uniform sampler2D velocity;
layout(set=0,binding=2) uniform sampler2D depth_in;
layout(rgba16f,set=0,binding=3) uniform writeonly image2D scene_out;
layout(push_constant,std430) uniform Params {
 vec4 lens; // exposure in frames, cockpit, boost and near-miss impulse
 vec4 focus; // vanishing point, max pixel travel at 1080p, quality
 vec4 sun; // projected sun position, projected radius and illuminance
} params;
shared float aperture;

float visibility(vec2 axis,float r){
 // Reverse-Z. A rock, pine needle or bridge blocks the source even if it
 // is itself a very bright material. Average a small projected solar disc.
 float value=0.;
 vec2 radial=vec2(.971,.239);
 const mat2 twist=mat2(-.73737,.67549,-.67549,-.73737);
 for(int i=0;i<15;i++){
  vec2 tap=params.sun.xy+radial*sqrt((float(i)+.41)/15.)*r/axis;
  value+=1.-smoothstep(.0000003,.000002,textureLod(depth_in,tap,0.).x);
  radial=twist*radial;
 }
 return value/15.;
}

vec3 optics(vec2 uv,vec2 axis){
 vec2 d=(uv-params.sun.xy)*axis;
 float a=max(.00002,length(d));
 float r=params.sun.z;
 float veil=.106/(1.+212.*a*a);
 float ring=r*2.05;
 float core=1.-smoothstep(.76*r,1.11*r,a);
 vec3 glow=vec3(1.,.842,.628)*(5.1*core+veil+.75*ring*ring/(a*a+ring*ring));
 // A faint six-bladed aperture trace and internal reflections remain in
 // linear scene light. No alteration of HUD pixels, vignette or RGB split.
 vec2 unit=d/a;
 float tri=abs(unit.x*(unit.x*unit.x-3.*unit.y*unit.y));
 glow+=vec3(.32,.262,.186)*pow(clamp(tri,0.,1.),193.)*min(1.,ring*2.72/a)*exp(-14.*a);
 vec2 normal=(uv-.5)*axis;
 vec2 offset=(params.sun.xy-.5)*axis;
 vec2 ghost=normal+offset*.555;
 float g=length(ghost);
 float stop=1.-smoothstep(.020,.026,g);
 float fringe=1.-smoothstep(.0,.005,abs(g-.024));
 float ref=length(normal+offset*.868);
 float disk=1.-smoothstep(.048,.061,ref);
 glow+=vec3(.004,.009,.006)*(stop+1.28*fringe);
 glow+=vec3(.0082,.0041,.002)*disk;
 return glow*aperture*params.sun.w;
}
void main(){
 ivec2 pos=ivec2(gl_GlobalInvocationID.xy);
 ivec2 size=textureSize(scene_in,0);
 vec2 axis=vec2(float(size.x)/float(size.y),1.);
 bool lit=params.sun.z>.0001;
 if(lit){
  if(gl_LocalInvocationIndex==0)aperture=visibility(axis,params.sun.z);
  barrier();
 }
 if(any(greaterThanEqual(pos,size)))return;
 if(params.lens.x<0.){
  imageStore(scene_out,pos,texelFetch(scene_in,pos,0));
  return;
 }
 vec2 uv=(vec2(pos)+.5)/vec2(size);
 vec3 flare=vec3(0.);
 if(lit&&aperture>.001){
  flare=optics(uv,axis);
  vec4 base=texelFetch(scene_in,pos,0);
  imageStore(scene_out,pos,vec4(base.rgb+flare,base.a));
 }
 if(params.lens.x<.0001)return;
 vec2 center=uv-params.focus.xy;
 float radius=length(center*vec2(2.16,1.61));
 float peripheral=smoothstep(.165,.919,radius);
 float cockpit=params.lens.y;
 float gauge=1.-smoothstep(.265,.445,abs(uv.x-.5));
 float protect=1.-cockpit*smoothstep(.57,.82,uv.y)*(.68+.32*gauge);
 float open=peripheral*protect;
 if(open<.01)return;
 // Godot stores the delta to the last frame in UV units, already de-jittered.
 float z=texelFetch(depth_in,pos,0).x;
 if(z<.000041 || (cockpit>.5&&z>.045))return;
 vec2 v=texelFetch(velocity,pos,0).xy;
 vec2 pixels=v*params.lens.x*vec2(size);
 float travel=length(pixels);
 if(travel<.81)return;
 // Far ridges stay legible during yaw. Keep a narrow shutter near the apex,
 // responsive to the actual parallax of each trunk, rail and road texel.
 float range=smoothstep(.000084,.00159,z);
 float clip_px=params.focus.z*float(size.y)/1080.;
 float channel=open*(.155+.845*range)*(1.+params.lens.z*.32+params.lens.w*.165);
 float distance_px=min(travel,clip_px)*channel;
 if(distance_px<.72)return;
 vec2 stride=pixels/vec2(size)*(distance_px/max(.1,travel));
 vec4 original=texelFetch(scene_in,pos,0);
 float total=1.16;
 vec3 accum=original.rgb*total;
 // A short trace covers only a few texels. Sample fewer bilinear pairs
 // on balanced quality and retain the full integration on long streaks.
 int pairs=distance_px>13.?(params.focus.w>.5?8:5):3;
 if(params.focus.w<.5 && distance_px<5.5)pairs=distance_px<2.4?1:2;
 float footprint=pairs==1?.40:(pairs==2?.47:.50);
 float shake=fract(52.982*fract(dot(vec2(pos),vec2(.06711056,.00583715))));
 float jitter=.38*(shake-.5);
 for(int i=1;i<=pairs;i++){
  float f=(float(i)+jitter)/float(pairs);
  vec2 offset=footprint*f*stride;
  for(int s=-1;s<=1;s+=2){
   vec2 tap=uv+offset*float(s);
   float depth=textureLod(depth_in,tap,.0).x;
   float silhouette=abs(z-depth)/max(z,depth);
   // Never drag the opaque dash or a bright passing rider across the sky.
   float w=mix(1.,.04,smoothstep(.23,.64,silhouette))*(1.-.19*f*f);
   vec3 c=textureLod(scene_in,tap,.0).rgb;
   accum+=c*w;
   total+=w;
  }
 }
 vec3 color=mix(original.rgb,accum/total,smoothstep(.72,2.91,distance_px));
 imageStore(scene_out,pos,vec4(color+flare,original.a));
}
"""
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
 var src:=RDShaderSource.new()
 src.set_stage_source(RenderingDevice.SHADER_STAGE_COMPUTE,CODE)
 var spirv:=device.shader_compile_spirv_from_source(src)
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
