shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
#include "res://landscape/snowline.gdshaderinc"
uniform sampler2D moss:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D talus:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D talus_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D outcrop:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D outcrop_nh:filter_linear_mipmap,repeat_enable;
uniform sampler2D grit:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grit_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform sampler2D grove_ao:hint_default_white,filter_linear_mipmap,repeat_disable;
uniform bool fine=true;
uniform bool portal=false;
varying vec3 world;
varying vec3 grade;
void vertex(){
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 grade=MODEL_NORMAL_MATRIX*NORMAL;
}
void fragment(){
 vec3 p=world;
 if(!portal&&p.z< -1750.61&&p.z> -2293.45&&abs(p.x-23.7629)<((p.z< -1809.92&&p.z> -2234.14)?5.71:4.67))discard;
 vec2 meters=UV*vec2(9.,10.);
 float u=meters.x,s=meters.y;
 float range_m=distance(p,CAMERA_POSITION_WORLD);
 vec3 g=abs(normalize(grade));
 float low=1.-smoothstep(-246.,34.,p.y);
 float forest=portal?0.:smoothstep(432.,519.,s)*(1.-smoothstep(1125.,1240.,s));
 vec2 soil_uv=portal?p.xz*.149:meters*vec2(.124,-.106);
 vec3 macro=texture(weather,p.xz*.0094+p.yy*.0087).rgb-.5;
 vec3 medium=texture(weather,soil_uv*.286).rgb-.5;
 float moisture=clamp(.29+low*.26+.85*macro.g+.56*medium.r+.28*forest,.0,1.);
 vec2 uv=soil_uv+.43*macro.rg;
 vec3 field=texture(moss,.61*uv+medium.xy*.11).rgb;
 vec3 rubble=texture(talus,uv).rgb;
 vec3 rubble_n=texture(talus_nh,uv).rgb;
 vec2 q=vec2(u,-s)*.425;
 vec2 qdx=dFdx(q),qdy=dFdy(q);
 // The shoulder mask ends at 1.68 m, including up to .216 m of grain relief.
 float edge=abs(u)-6.88-.93*medium.g;
 vec3 stones_n=vec3(0.);
 vec3 stones=vec3(0.);
 if(!portal && edge<1.90){
  stones_n=textureGrad(grit_nh,q,qdx,qdy).rgb;
  stones=textureGrad(grit,q,qdx,qdy).rgb;
 }
 edge-=.44*(stones_n.b-.51);
 float loose=portal?0.:1.-smoothstep(.13,1.68,edge);
 // Different projections on the rock wall keep the bedding off the UV seam.
 vec2 side=vec2(p.z+.13*p.x,-p.y+.12*p.z)*.124;
 vec2 end=vec2(p.x+.09*p.z,-p.y+.11*p.x)*.141;
 float slope=g.y+.58*medium.g+.28*macro.r+.51*(rubble_n.b-.39);
 float exposed=1.-smoothstep(.41,.83,slope);
 vec2 rock_uv=side+.14*medium.rg;
 vec2 rock_dx=dFdx(rock_uv),rock_dy=dFdy(rock_uv);
 vec2 end_dx=dFdx(end),end_dy=dFdy(end);
 vec3 wall=vec3(0.);
 if(exposed>0.){
  vec3 strata=textureGrad(outcrop,rock_uv,rock_dx,rock_dy).rgb;
  vec3 ribs=textureGrad(outcrop,end,end_dx,end_dy).rgb;
  float seam=smoothstep(.18,.81,g.z/(g.x+g.z+.001));
  wall=mix(strata,ribs,seam);
 }
 float sand=smoothstep(.015,.41,medium.g+.62*macro.b-.096*moisture+.76*(rubble_n.b-.41));
 vec3 old=texture(moss,soil_uv*2.38).rgb;
 float detail=clamp(.81+2.5*(luma(old)-.1)+.31*medium.b,.53,1.5);
 vec3 grass=mix(vec3(1.42,1.17,.551),vec3(.387,.71,.292),smoothstep(.065,.91,moisture+macro.r*.32+.72*(field.g-.115)));
 vec3 alpine=grass*(.023+.81*luma(field))*detail;
 vec3 gravel=mix(rubble,luma(rubble)*vec3(1.04,.955,.89),.62)*(.68+.42*medium.r);
 vec3 cover=mix(alpine,gravel,sand);
 vec3 ridge=mix(wall,vec3(luma(wall))*vec3(.91,1.01,1.124),.76);
 ridge*=1.49-.44*moisture+.88*medium.b+.43*macro.r;
 vec3 base=mix(cover,ridge,exposed);
 if(forest>.0){
  vec3 leaves=texture(litter,q*.62+medium.rg*.11).rgb;
  base=mix(base,mix(leaves*vec3(1.67,2.37,2.81),base,smoothstep(7.,15.,abs(u)+4.7*medium.r)),forest);
 }
 base=mix(base,stones*vec3(.56,.61,.686),loose);
 // Wind loads the downhill bank, leaving scree exposed through the
 // drift on steeper faces. Crystals follow the same micro-relief as rock.
 float winter=portal?0.:snowline(p);
 float wind=macro.b*.73+medium.r*.56+.38*(rubble_n.b-.39)+.139*medium.g;
 float accumulation=winter*.42+g.y*.61+wind-.059*g.x;
 float settle=smoothstep(.52,.726,accumulation)*winter;
 settle*=smoothstep(6.93,7.71,abs(u)+medium.g*.47);
 vec3 crust=vec3(.587,.693,.782)*(.86+.33*medium.b+.36*macro.b+.12*(detail-1.));
 base=mix(base,crust,settle);
 float ao=portal?1.:texture(grove_ao,local_ao_uv(meters)).r;
 float tint=clamp(COLOR.g*2.21,.48,1.13);
 float sky=clamp(.886+.21*g.y+.62*macro.r+.24*medium.b,.55,1.23);
 sky*=clamp(COLOR.a,.34,1.);
 ALBEDO=base*mix(.23,1.,ao)*sky*mix(.91,tint,.69);
 vec3 n=normalize(NORMAL);
 vec2 slope_map=(rubble_n.xy*2.-1.)*(.33+.49*sand);
 slope_map=mix(slope_map,stones_n.rg*2.-1.,loose);
 n=detail_normal(n,VERTEX,uv,slope_map,(1.-exposed)*(.83-.54*settle));
 if(fine){
  vec2 rock_n=texture(outcrop_nh,side+.14*medium.rg).rg*2.-1.;
  n=detail_normal(n,VERTEX,side,rock_n,exposed*.83);
  n=surface_bump(n,VERTEX,luma(base),.056*(1.-smoothstep(15.,64.,range_m)));
 }
 NORMAL=n;
 AO=clamp(ao*(.71+.29*slope+.39*(rubble_n.b-.31)),.075,1.);
 AO_LIGHT_AFFECT=.36;
 ROUGHNESS=clamp(.962-.28*moisture*exposed-.19*forest+.17*medium.r,.37,.99);
 ROUGHNESS=mix(ROUGHNESS,.691+.14*medium.g,settle);
 SPECULAR=.28+.12*exposed+.11*settle;
}
