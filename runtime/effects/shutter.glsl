#[compute]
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
