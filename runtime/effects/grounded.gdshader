shader_type spatial;
render_mode cull_disabled,depth_draw_never,blend_mix,shadows_disabled;
uniform sampler2D rough : filter_linear_mipmap,repeat_enable;
uniform float now;
varying flat vec4 data;
varying vec3 surface;
void vertex(){
 data=INSTANCE_CUSTOM;
 surface=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float age=now-data.x;
 if(age>6.3)VERTEX=vec3(0.);
}
void fragment(){
 float t=now-data.x;
 float tag=data.y;
 vec2 p=UV*2.-1.;
 vec3 n=texture(rough,surface.xz*.143+surface.yy*.071).rgb-.5;
 float opa=COLOR.a;
 float sheen=.0;
 vec3 tone=COLOR.rgb;
 float fog=1.-smoothstep(1.8,4.5,t);
 if(tag<2.5){
  float path=mix(data.z,data.w,UV.y);
  float gap=abs(p.x);
  float cut=1.-smoothstep(.66,.99,gap+.32*n.z);
  float tread=smoothstep(.13,.76,cos(59.*path+abs(p.x)*4.76));
  float channel=1.-smoothstep(.029,.12,abs(gap-.42));
  float tire=clamp(.7+.74*n.z+.22*n.g-.14*channel-.14*tread,.16,.99);
  opa*=cut*tire;
  sheen=smoothstep(.9,2.,tag);
 }else{
  float r=length(p);
  float distance=r+.26*n.g+.25*n.r+.14*n.b;
  if(tag<3.5){
   fog=smoothstep(0.,.15,t)*(1.-smoothstep(2.19,2.65,t));
   float wave=.674+.041*sin(p.y*29.+p.x*16.-t*9.)*exp(-t*3.);
   float rim=1.-smoothstep(.0,.081,abs(distance-wave));
   float body=1.-smoothstep(wave-.056,wave+.009,distance);
   float bead=smoothstep(.825,.907,texture(rough,surface.xz*1.175).g)*(1.-smoothstep(.62,.86,r));
   opa*=clamp(body*.68+rim*.36+.63*bead,.0,1.);
   tone+=rim*vec3(.091,.044,.018);
   sheen=.97;
  }else{
   // A scalloped carbon ring at the break-up point; no residual UI decal.
   fog=smoothstep(.0,.163,t)*(1.-smoothstep(4.73,6.3,t));
   float grains=texture(rough,surface.xz*.47).b;
   opa*=(1.-smoothstep(.29,.93,distance))*(.48+.54*grains);
  }
 }
 ALBEDO=tone;
 ALPHA=clamp(opa*fog,0.,.91);
 SPECULAR=.12+.51*sheen;
 ROUGHNESS=mix(.947,.145,sheen);
 NORMAL=normalize(NORMAL+vec3(n.y,n.z,.0)*(.103*sheen));
}
