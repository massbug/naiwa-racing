shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D pour:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D pour_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D lichen:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D lichen_nh:filter_linear_mipmap,repeat_enable;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
varying vec3 p;
varying vec3 n;
void vertex(){
 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 n=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
 vec3 a=abs(normalize(n));
 vec2 uv=vec2(a.x>a.z?p.z:p.x,a.y>.65?p.z:-p.y);
 vec2 q=uv*vec2(.193,.244);
 vec3 cement=texture(pour,q).rgb;
 vec3 nh=texture(pour_nh,q).rgb;
 vec3 growth=texture(lichen,q*1.387).rgb;
 vec3 w=texture(weather,q*.46).rgb-.5;
 float stain=texture(weather,uv*vec2(.22,.023)).b;
 float base=p.y+(p.z> -2010.?266.39:310.18);
 float leak=smoothstep(.41,.83,stain+.51*w.r);
 float lower=1.-smoothstep(.1,2.63,base+1.36*w.g);
 float rim=smoothstep(7.12,8.98,base+.77*w.b);
 float organic=clamp(leak*(.155+rim*.77+lower*.69)+.62*lower+.54*rim-.3*w.g,.0,1.);
 float vertical=abs(fract(uv.x*.275)-.5);
 float joint=1.-smoothstep(.001,.008,vertical);
 float hole=length(abs(fract(uv*vec2(.55,.645))-.5)-vec2(.368,.377));
 float tie=1.-smoothstep(.011,.018,hole);
 vec3 c=mix(cement*vec3(.838,.907,.985),growth*vec3(1.1,1.075,.967),organic);
 ALBEDO=c*(1.-.28*leak-.42*joint-.83*tie-.1*lower);
 vec2 relief=mix(nh.xy,texture(lichen_nh,q*1.387).xy,organic);
 NORMAL=detail_normal(normalize(NORMAL),VERTEX,q,relief*2.-1.,.922);
 ROUGHNESS=.863-.142*leak+.19*w.b;
 AO=1.-.53*lower-.36*tie;
}
