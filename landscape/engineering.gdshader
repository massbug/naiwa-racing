shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform sampler2D grit:source_color,filter_linear_mipmap,repeat_enable;
varying vec3 p;
void vertex(){p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;}
void fragment(){
 int type=int(COLOR.a*16.+.5);
 vec3 n=normalize(NORMAL);
 float retro=pow(clamp(dot(VIEW,n),.0,1.),7.);
 vec2 plane=vec2(p.x+.76*p.z,p.y+p.z*.097);
 vec3 fleck=texture(weather,plane*.26).rgb-.5;
 float dust=luma(texture(grit,plane*1.72).rgb);
 vec3 c=COLOR.rgb;
 float steel=.0;
 float rough=.71;
 vec3 radiance=vec3(.0);
 float aa=min(.23,max(.001,fwidth(UV.x)*.68));
 float scuff=.95+.149*fleck.r+.53*(dust-.24);
 if(type==1){
  c*=.87+.31*fleck.g;
  steel=.83;
  rough=.351+.47*fleck.r+.32*(dust-.21);
  radiance=c*.017;
 }else if(type==2){
  radiance=c*(.78+2.2*retro);
  rough=.28;
 }else if(type==3||type==4){
  vec2 xy=UV*2.-1.;
  float side=type==3?xy.x:-xy.x;
  float offset=side+abs(xy.y)*.93;
  float inner=max(abs(xy.x),abs(xy.y));
  float arrow=1.-smoothstep(.335-aa,.335+aa,abs(offset-.327));
  float edge=smoothstep(.843-aa,.843+aa,inner)*(1.-smoothstep(.939-aa,.939+aa,inner));
  vec3 red=vec3(.561,.039,.018);
  c=mix(vec3(.748,.731,.635),red,max(arrow,edge));
  c*=1.-.58*smoothstep(.954,1.,inner);
  radiance=c*(.04+.19*retro);
  rough=.49;
 }else if(type==6){
  vec3 pour=texture(weather,plane*.52).rgb-.5;
  float stain=smoothstep(-.12,.27,pour.g+.62*fleck.r);
  c*=.68+.39*stain+.53*fleck.r;
  float gap=smoothstep(.006,.013,abs(fract(UV.y+.005)-.5));
  c*=mix(.62,1.,gap);
  rough=.776;
 }else if(type==7||type==8||type==10){
  float diag=(type==10?UV.x:UV.y)*6.4+(type==8?1.:-1.)*(type==10?UV.y:UV.x)*.75;
  float h=fwidth(diag);
  float line=1.-smoothstep(.22-h*.42,.22+h*.42,abs(fract(diag+.5)-.5));
  c=mix(vec3(.028,.024,.015),vec3(.967,.471,.047),line);
  radiance=c*(.06+.19*retro);
  rough=.535;
 }else if(type==11){
  // Anti-slip composite, interrupted reflective strips and pin scratches.
  float d=fract(UV.y*8.+UV.x*.091);
  float width=clamp(.63*fwidth(UV.y*8.),.008,.24);
  float pad=1.-smoothstep(.243-width,.243+width,abs(d-.5));
  float peel=clamp(.94+1.57*fleck.r+.64*(dust-.24),.0,1.);
  c=mix(vec3(.042,.046,.051),vec3(.886,.429,.049),pad*peel);
  c*=.37+.63*smoothstep(.01,.24,min(UV.x,1.-UV.x));
  radiance=c*pad*(.03+.18*retro);
  rough=.61;
 }else if(type==9){
  // An abstract tunnel symbol on a blue enamel header.
  vec2 v=(UV-.5)*vec2(7.47,1.);
  float border=max(abs(v.x)*.267,abs(v.y)*2.);
  float arch=length(vec2(v.x,max(.0,v.y)));
  float icon=step(.226,arch)*(1.-step(.389,arch))*step(-.33,v.y);
  float bar=step(.73,abs(v.x))*step(abs(v.x),3.2)*step(abs(v.y),.042);
  c=mix(vec3(.016,.068,.121),vec3(.73,.736,.635),max(max(icon,bar),smoothstep(.922,.96,border)));
  radiance=c*.39;
 }
 ALBEDO=c*scuff;
 ROUGHNESS=clamp(rough,.176,.97);
 METALLIC=steel;
 EMISSION=radiance;
 SPECULAR=.44;
}
