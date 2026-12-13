shader_type spatial;
render_mode unshaded,blend_mix,depth_draw_never,depth_test_disabled,cull_front,shadows_disabled;
// The cube is drawn from its exit surface. Reject the segment beyond the
// opaque depth buffer, including the driver, broken planks and the road.
uniform sampler3D cloud : filter_linear, repeat_disable;
uniform sampler3D curl : filter_linear, repeat_enable;
uniform sampler2D ground : hint_depth_texture, filter_nearest, repeat_disable;
uniform float age=0.;
uniform int taps=44;
varying vec3 back;
varying flat vec3 eye;
varying flat float extent;
void vertex(){
 back=VERTEX+vec3(.5);
 eye=(inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz+vec3(.5);
 extent=length(MODEL_MATRIX[0].xyz);
}
vec3 corner(float frame){
 return vec3(mod(frame,4.),mod(floor(frame*.25),4.),floor(frame*.0625))*.25;
}
void fragment(){
 vec3 ray=normalize(back-eye);
 vec3 inv=sign(ray)/max(abs(ray),vec3(.000001));
 vec3 entry=-eye*inv;
 vec3 exit_t=(vec3(1.)-eye)*inv;
 vec3 near_t=min(entry,exit_t);
 vec3 far_t=max(entry,exit_t);
 float a=max(0.,max(near_t.x,max(near_t.y,near_t.z)));
 float b=min(far_t.x,min(far_t.y,far_t.z));
 float depth=textureLod(ground,SCREEN_UV,0.).x;
 vec4 point=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,depth,1.);
 b=min(b,length(point.xyz)/max(.000001,point.w)/extent);
 if(a>=b)discard;
 float t=min(age*24.,62.999);
 vec3 frame_a=corner(floor(t)),frame_b=corner(floor(t)+1.);
 float phase=fract(t);
 vec2 xy=floor(FRAGCOORD.xy);
 float jitter=fract(52.982*fract(dot(xy,vec2(.06711056,.00583715))));
 float stride=(b-a)/float(taps);
 vec3 dir=ray*stride;
 vec3 p=eye+ray*(a+stride*jitter);
 vec3 energy=vec3(0.);
 float vis=1.;
 float phase_out=1.-smoothstep(.41,1.21,age);
 float clear_ground=smoothstep(.52,1.03,age);
 float swell=.33+.67*(1.-exp(-8.16*age));
 vec3 source=vec3(.5,.153,.5);
 vec3 shift=vec3(.04,-.298,.068)*age;
 float fade=1.-smoothstep(.625,1.125,age);
 for(int i=0;i<taps;i++){
  vec3 local=(p-source)/swell;
  vec4 wind=textureLod(curl,local*1.69+shift,.0)-.5;
  vec3 offset=wind.xyz*(.256*swell);
  vec3 uv=clamp(p+offset,vec3(.0091),vec3(.9909))*.25;
  vec4 field=mix(textureLod(cloud,uv+frame_a,0.),textureLod(cloud,uv+frame_b,0.),phase);
  if(field.r>.031){
   vec4 fine=textureLod(curl,local*3.98+offset*.87+shift*2.11,.0)-.5;
   float noise=wind.a*1.36+fine.g*.47-.31*fine.a;
   float core=max(.0,field.g+noise*(.128+.61*field.g));
   float column=field.r+.25*noise;
   float smoke=column*column*smoothstep(.134,.498,column)*clamp(1.+noise*1.8,.16,1.33);
   smoke*=1.-clear_ground*(1.-smoothstep(.165,.477,p.y))*.97;
   smoke*=.47+.53*fade;
   float alpha=1.-exp(-smoke*stride*extent*(4.92+2.17*phase_out));
   float light=pow(clamp(field.b+.22*noise,0.,1.),.85);
   vec3 tint=mix(vec3(.007,.006,.006),vec3(.126,.107,.094),light);
   tint=mix(tint,tint*1.69+vec3(.022,.025,.027),clear_ground);
   float hot=smoothstep(.265,.589,core);
   vec3 ember=mix(vec3(.65,.025,.002),vec3(3.19,.271,.004),smoothstep(.29,.63,core));
   ember=mix(ember,vec3(9.3,4.47,.71),smoothstep(.54,1.03,core));
   vec3 heat=ember*hot+vec3(.86,.057,.001)*pow(field.a,3.4);
   energy+=(tint*(1.-hot*.72)+heat)*vis*alpha;
   vis*=1.-alpha;
   if(vis<.012)break;
  }
  p+=dir;
 }
 ALPHA=1.-vis;
 ALBEDO=energy/max(.001,1.-vis);
}
