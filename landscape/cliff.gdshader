shader_type spatial;
render_mode diffuse_burley,specular_schlick_ggx,cull_back;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D outcrop:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D outcrop_nh:filter_linear_mipmap,repeat_enable;
uniform sampler2D brook:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D brook_nh:filter_linear_mipmap,repeat_enable;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform sampler2D moss:source_color,filter_linear_mipmap,repeat_enable;
varying vec3 p;
varying vec3 n;
void vertex(){
 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 n=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
 vec3 a=abs(normalize(n));
 vec3 w=a*a;
 w*=w;
 w/=max(.001,w.x+w.y+w.z);
 vec3 blot=texture(weather,p.xz*.025+p.yy*.017).rgb-.5;
 vec2 grain=(blot.xy*.06);
 vec2 xy=vec2(p.x,-p.y+.063*p.x)*vec2(.193,.244)+grain;
 vec2 zy=vec2(p.z,-p.y-.11*p.z)*vec2(.163,.211)+grain;
 vec2 xz=p.xz*.242+grain;
 vec3 face=texture(outcrop,zy).rgb*w.x+texture(outcrop,xy).rgb*w.z+texture(brook,xz).rgb*w.y;
 vec3 q=texture(outcrop_nh,zy).rgb*w.x+texture(outcrop_nh,xy).rgb*w.z+texture(brook_nh,xz).rgb*w.y;
 vec3 s=texture(weather,xy*.21+zy*.231).rgb-.5;
 float streaks=texture(weather,vec2(.193*(p.x+p.z),-.04*p.y)+.053*s.bg).b;
 float wet=smoothstep(.17,.77,COLOR.g+.53*blot.r+.49*(streaks-.5));
 float fresh=smoothstep(.34,.98,COLOR.b+1.14*blot.g+.76*s.r+.41*n.y-.21*q.b);
 float coat=texture(moss,xz*.62+zy*.51).g;
 vec3 rock=mix(face,luma(face)*vec3(1.,1.006,1.016),.77);
 rock*=1.25+blot.b+.42*streaks+.75*s.g;
 vec3 grass=vec3(.39,.56,.21)*coat*(.78+.8*s.g+.44*streaks);
 vec3 fine=texture(outcrop,vec2(.91*p.z+.63*p.x,-p.y)*.71+blot.gb*.14).rgb;
 rock*=.66+3.52*luma(fine);
 vec3 c=mix(rock,grass,fresh);
 c*=.22+COLOR.r*1.09;
 c*=1.-.58*wet;
 ALBEDO=c;
 vec3 surf=detail_normal(normalize(NORMAL),VERTEX,vec2(p.z+.57*p.x,-p.y),q.rg*2.-1.,.94);
 NORMAL=surface_bump(surf,VERTEX,q.b,.046);
 AO=clamp(COLOR.r+.33*(q.b-.48)+.17,.04,1.);
 AO_LIGHT_AFFECT=.31;
 ROUGHNESS=clamp(.864+.39*s.b-.623*wet+.16*fresh,.163,.99);
 SPECULAR=.32+.2*wet;
}
