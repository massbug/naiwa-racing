shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
// The same forward material is shared by the cable stations and track
// furniture. Alpha stores the finish index. All surfaces, even cloth and
// tinted windows, remain in the opaque depth and motion-vector passes.
uniform sampler2D livery: source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform float clock_s;
varying vec3 wp;
void vertex(){
 int kind=int(COLOR.a*16.+.5);
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 if(kind==5){
  // Keep the steel haul rope above the subpixel flicker threshold.
  float reach=distance(wp,MAIN_CAM_INV_VIEW_MATRIX[3].xyz);
  VERTEX+=NORMAL*UV.y*clamp(.00072*reach-.032,0.,.079);
 }
 if(kind==6 || kind==7 || kind==8 || kind==9){
  float free_edge=(kind==6||kind==8)?UV.x:(1.-UV.x);
  float phase=dot(wp,vec3(.49,.56,.27));
  float wave=.18*sin(5.7*clock_s+phase+free_edge*2.31)
             +.075*sin(9.8*clock_s+phase*2.-free_edge*4.9);
  float pull=free_edge*(1.-smoothstep(.86,1.,UV.y));
  VERTEX+=NORMAL*pull*wave;
  NORMAL=normalize(NORMAL+vec3(free_edge*wave*.59,pull*wave*.74,.0));
 }
}
void fragment(){
 int kind=int(COLOR.a*16.+.5);
 vec3 dye=COLOR.rgb;
 float steel=.055;
 float rough=.74;
 vec3 radiance=vec3(0.);
 if(kind==1){
  steel=.77;
  rough=.337;
 }
 if(kind==2){
  radiance=dye*3.74;
  rough=.19;
 }
 if(kind==3){
  // Sky-reflecting panoramic glass with a dark ceramic frit at the sill.
  float horizon=clamp(.7-UV.y,.0,1.);
  dye*=.33+1.86*horizon;
  steel=.54;
  rough=.105;
 }
 if(kind==4){
  steel=.31;
  rough=.219;
 }
 if(kind==5){
  steel=.57;
  rough=.419;
 }
 if(kind>=6 && kind<=13){
  vec2 st;
  vec2 mark=vec2(UV.x,1.-UV.y);
  if(kind<10)st=vec2(float((kind-6)/2)*.25,0.)+vec2(.25,1.)*clamp(mark,.013,.987);
  else st=vec2(.50,float(kind-10)*.25)+vec2(.50,.25)*clamp(mark,.012,.988);
  dye=texture(livery,st).rgb;
  float fabric=(kind<10)?1.:0.;
  dye*=1.-fabric*(.076+.063*sin(UV.x*22.+wp.y*.93+clock_s*3.));
  radiance=dye*(.208+.118*fabric);
  rough=.316+.48*fabric;
 }
 if(kind==14){
  // Reflective orange and white guide paddles. The illuminated area
  // faces the oncoming rider, so the backward view stays subdued.
  radiance=dye*(.72+1.67*pow(max(0.,dot(VIEW,NORMAL)),5.));
  rough=.234;
 }
 if(kind==15){
  rough=.17;
  radiance=dye*7.35;
 }
 ALBEDO=dye;
 ROUGHNESS=rough;
 METALLIC=steel;
 EMISSION=radiance;
 SPECULAR=.43;
}

