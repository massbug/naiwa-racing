shader_type spatial;
render_mode cull_disabled;
uniform sampler2D tex : source_color, hint_default_white,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D relief : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform int kind;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
varying vec3 p;
void vertex(){
 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 vec2 uv=vec2(UV.x,1.-UV.y);
 vec4 m=texture(tex,uv);
 vec3 c=m.rgb*COLOR.rgb*2.;
 ALBEDO=c;
 ROUGHNESS=.84;
 if(kind==1){
  vec3 detail=texture(weather,vec2(UV.x*2.7,UV.y*1.2)).rgb-.5;
  float rivet=length(vec2(fract(UV.x*1.25)-.5,UV.y*1.38-.412));
  float bolt=(1.-smoothstep(.023,.05,rivet));
  METALLIC=.811;
  vec3 zinc=mix(vec3(.38,.407,.428),vec3(.082,.066,.044),smoothstep(.19,.44,detail.r+.17*detail.g));
  ALBEDO=c*zinc*3.16*(1.-.44*bolt);
  ROUGHNESS=clamp(.314+.26*detail.g+.32*detail.r+.13*bolt,.219,.75);
 }
 if(kind==2){NORMAL_MAP=texture(relief,uv).rgb;NORMAL_MAP_DEPTH=.67;ALBEDO*=1.38;}
 if(kind==3){
  float wear=texture(weather,p.xz*.839).b;
  if(m.a<.39+.13*wear)discard;
  ALBEDO*=.57+.246*wear;
  ROUGHNESS=.774;
 }
 if(kind==4){EMISSION=c*(UV.x==0.&&UV.y==0.?1.44:4.08);}
 if(kind==5){
  float s=UV.y*7.;
  vec3 fall=texture(weather,vec2(p.x*.21+p.z*.116,p.y*.028)).rgb-.5;
  float channel=smoothstep(.05,.39,fall.g+.38*fall.r);
  float lamp=pow(max(.0,cos((s-1653.)*6.2831853/22.)),3.);
  float foot=1.-smoothstep(.0,.31,min(UV.x,2.167-UV.x));
  vec3 pale=mix(c,vec3(dot(c,vec3(.2126,.7152,.0722))),.51)*vec3(.89,.968,1.026);
  ALBEDO=pale*2.11*(1.-channel*.47);
  ROUGHNESS=mix(.859,.286,channel);
  SPECULAR=.365;
  EMISSION=pale*(.13+.76*lamp+.12*foot);
  NORMAL_MAP=texture(relief,uv).rgb;
  NORMAL_MAP_DEPTH=.72;
 }
 if(kind==6){ALBEDO*=1.31;BACKLIGHT=c*.4;SPECULAR=.11;}
}
