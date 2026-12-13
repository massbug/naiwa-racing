shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D boards:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D larch:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D larch_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform int use_case=0;
varying vec3 p;
varying float variation;
void vertex(){
 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 variation=fract(sin(float(INSTANCE_ID)*4.763)*212.44);
}
void fragment(){
 vec2 uv=vec2(UV.x,1.-UV.y);
 vec3 wood=texture(boards,uv).rgb;
 vec3 macro=texture(weather,p.xz*.061+p.y*.076).rgb-.5;
 float across=UV.y*32.;
 vec2 grain=vec2(across/10.,UV.x*1.53);
 float gap=.0;
 float nail=.0;
 float heel=.0;
 if(use_case==0){
  float key=fract(floor(across)*.4278);
  grain=vec2((floor(key*8.)+.067+.866*fract(across))/9.,UV.x*1.43+key);
  float a=min(.31,fwidth(across)*.71);
  gap=(1.-smoothstep(.034-a,.034+a,abs(fract(across+.5)-.5)))*min(1.,.13/(a+.007));
  float d=min(abs(abs(uv.x-.5)-.27),abs(abs(uv.x-.5)-.433));
  nail=1.-smoothstep(.015,.026,length(vec2(3.82*d,.343*(fract(across)-.47))));
  heel=1.-smoothstep(.026,.127,abs(abs(uv.x-.5)-.238));
 }else if(use_case==1){
  // A separate plank for each MultiMesh transform in the original boardwalk.
  grain=vec2((floor(variation*8.99)+.054+.88*UV.y)/9.,UV.x*2.21+variation);
  gap=.76*smoothstep(.432,.491,abs(UV.y-.5));
  float d=min(abs(abs(uv.x-.5)-.426),abs(abs(uv.x-.5)-.293));
  nail=1.-smoothstep(.012,.027,length(vec2(7.19*d,.51*(UV.y-.61))));
  heel=1.-smoothstep(.016,.124,abs(abs(uv.x-.5)-.111));
 }else if(use_case==2){
  grain=vec2(UV.y*.194,UV.x*.93);
 }else{
  grain=vec2(UV.x*.29+.14,UV.y*1.87);
  gap=smoothstep(.461,.496,abs(UV.x-.5));
 }
 vec3 scan=texture(larch,grain).rgb;
 vec3 relief=texture(larch_nh,grain).rgb;
 vec3 chips=texture(larch,grain*vec2(1.78,2.63)+.137).rgb;
 float m=luma(scan);
 float damp=clamp(.53+.93*macro.g+.17*heel,.03,.95);
 vec3 tint=mix(vec3(1.26,1.045,.802),vec3(.956,.991,.978),clamp(.44+macro.b*1.67,.0,1.));
 vec3 base=mix(wood*.67,tint*m*2.14,.635);
 if(use_case==0)base+=.36*max(vec3(.0),wood-.39);
 base*=.98+.58*macro.r+.27*macro.b+1.54*(chips.g-.047);
 base*=1.-.71*gap-.21*heel-(use_case==0?.14:.46)*damp;
 if(use_case==0){
  float down=UV.y*11.;
  float st=abs((UV.x-.5)*3.82);
  float heading=down+st*.79;
  float w=clamp(fwidth(heading)*.58,.01,.24);
  float cue=min(abs(heading-7.16),abs(heading-8.43));
  float ink=(1.-smoothstep(.154-w,.154+w,cue))*(1.-smoothstep(.82,.95,st));
  float trim=smoothstep(1.48,1.51,st)*(1.-smoothstep(1.58,1.61,st));
  float chip=clamp(.86+macro.b+.74*macro.g-.39*heel-.92*gap+(relief.b-.5)*.94,0.,1.);
  float up=max(.0,(INV_VIEW_MATRIX*vec4(normalize(NORMAL),0.)).y);
  base=mix(base,vec3(.67,.585,.433),max(ink,trim)*chip*smoothstep(.64,.93,up));
 }
 if(use_case==1)base*=1.14;
 if(use_case==3)base*=.812;
 ALBEDO=mix(base,vec3(.061,.057,.042),nail)*COLOR.rgb*2.;
 NORMAL=detail_normal(normalize(NORMAL),VERTEX,grain,relief.rg*2.-1.,1.16);
 NORMAL=surface_bump(NORMAL,VERTEX,(1.-gap)*.006+.0037*nail,.92);
 METALLIC=.74*nail;
 SPECULAR=.31+.12*damp;
 ROUGHNESS=clamp(.822-.17*heel-.234*damp+.24*macro.b-.14*nail,.234,.96);
 AO=1.-.58*gap;
}
