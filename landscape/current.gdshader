shader_type spatial;
render_mode cull_disabled,blend_mix,diffuse_burley,specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform sampler2D brook:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D brook_nh:filter_linear_mipmap,repeat_enable;
uniform float clock_s=0.;
void fragment(){
 vec2 q=UV;
 vec2 d=vec2(.041,-.38)*clock_s;
 vec3 tide=texture(weather,q*.193+d*.191).rgb-.5;
 vec3 s=texture(brook_nh,q*.418+d*1.51+.029*tide.rb).rgb;
 vec2 ripple=s.rg-.5;
 vec3 bed=texture(brook,q*.371+.041*ripple).rgb;
 float flow=smoothstep(.072,.395,tide.r+.68*tide.g+.29*ripple.x+.24*COLOR.b);
 float gloss=pow(1.-clamp(dot(VIEW,NORMAL),.0,1.),3.);
 vec3 water=mix(bed*.59,vec3(.024,.092,.089),COLOR.g);
 vec3 foam=vec3(.49,.601,.625);
 float aerated=flow*(.35+.56*COLOR.a);
 ALBEDO=mix(water,foam,aerated);
 EMISSION=vec3(.057,.111,.135)*(.23+.72*gloss)+foam*.38*aerated;
 NORMAL=detail_normal(normalize(NORMAL),VERTEX,q,ripple+tide.rb*.5,.319+.423*flow);
 ALPHA=COLOR.r*(.35+.31*gloss+.33*COLOR.g+.01*flow);
 ROUGHNESS=.138+.33*flow;
 SPECULAR=.54;
}
