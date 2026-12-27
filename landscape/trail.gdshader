shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
#include "res://landscape/grove/season.gdshaderinc"
uniform sampler2D loam : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D loam_nh : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D silt : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D silt_nh : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter_nh : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grit : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D moss : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D talus : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D watershed : filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D weather : filter_linear_mipmap,repeat_enable;
uniform sampler2D grove_ao: hint_default_white,filter_linear_mipmap,repeat_disable;
uniform bool fine=true;
varying vec2 meters;
varying vec3 world;
varying float slope;
void vertex(){
 meters=UV*vec2(3.27,3.58);
 vec3 bed=textureLod(watershed,field_uv(meters),2.45).rgb;
 // Coarse physical rut. The relief normal supplies the sub-triangle profile.
 float core=1.-smoothstep(.65,1.03,COLOR.b*2.);
 VERTEX.y+=(bed.r-.53)*.064*core;
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 slope=abs((MODEL_NORMAL_MATRIX*NORMAL).y);
}
void fragment(){
 float x=meters.x, s=meters.y;
 float range_m=distance(CAMERA_POSITION_WORLD,world);
 vec2 uv=field_uv(meters);
 vec3 bed=texture(watershed,uv).rgb;
 vec3 noise=texture(weather,world.xz*.023+world.yy*.013).rgb;
 vec3 macro=texture(weather,vec2(x,-s)*.055).rgb;
 vec2 shift=(noise.gb-.5)*.23;
 vec2 q=vec2(x,-s);
 vec2 q0=q*.344+shift;
 vec2 q1=q*.255+shift.yx-.17;
 vec2 q2=q*.273+shift.xx;
 vec3 soil=texture(loam,q0).rgb;
 vec3 loamN=texture(loam_nh,q0).rgb;
 vec3 clay=texture(silt,q1).rgb;
 vec3 clayN=texture(silt_nh,q1).rgb;
 vec3 leaf=texture(litter,q2).rgb;
 vec3 leafN=texture(litter_nh,q2).rgb;
 float rough_edge=.57*(macro.g-.49)+.53*(soil.r-.11)+.22*(leafN.b-.5);
 float stripe=COLOR.b*2.+rough_edge;
 float outskirt=smoothstep(.69,1.14,stripe);
 float bank=smoothstep(1.00,1.68,stripe);
 float damp=clamp(bed.b+.23*(noise.b-.5),.0,1.)*(1.-outskirt);
 float rut=1.-smoothstep(.07,.56,bed.r);
 float wet=smoothstep(.08,.87,bed.g+(clayN.b-.31)*.32-(loamN.b-.31)*.72)*(1.-outskirt);
 wet=smoothstep(.012,.84,wet);
 float waterline=(1.-smoothstep(.0,.29,abs(bed.g-.43)))*(1.-outskirt);
 float mixsoil=smoothstep(.2,.72,.53*noise.r+.27*damp+.45*rut-.16*loamN.b);
 float chips=smoothstep(.33,.78,macro.b+soil.r*.84-.11*bed.b-.31*rut);
 vec3 grains=texture(grit,q.yx*.61).rgb;
 vec3 albedo=mix(soil*vec3(1.17,1.18,1.24),clay*vec3(1.12,1.45,1.85),mixsoil);
 albedo=mix(albedo,grains*.73,.27*chips);
 float mul=1.06+.97*(noise.r-.44)+.43*macro.g;
 albedo*=mul*(.65+.67*bed.r)*(1.-.3*damp-.24*rut);
 vec2 normal_tex=mix(loamN.rg,clayN.rg,mixsoil)*2.-1.;
 float scatter=smoothstep(.49,.79,macro.r*.52+leafN.b*.48+.19*stripe+.14*chips);
 float litter_mix=clamp(scatter*(1.-wet)*.82+outskirt,.0,1.);
 vec3 herbs=texture(moss,q*.147).rgb;
 vec3 stones=texture(talus,q*.106+shift*.4).rgb;
 float soft=smoothstep(.32,.76,slope+.7*(noise.g-.53));
 vec3 mossy=luma(herbs)*vec3(.58,.79,.32)*(.41+noise.g*1.35);
 vec3 floor_cover=mix(leaf*vec3(2.52,2.85,3.03)+.005,mix(stones*vec3(.85,.95,.84),mossy,soft),bank);
 vec2 season=woodland_colour(world);
 floor_cover*=mix(vec3(1.),vec3(1.804,1.186,.59),season.x*(1.-bank));
 floor_cover*=mix(vec3(1.),vec3(2.316,.86,.4),season.y*(1.-bank));
 albedo=mix(albedo,floor_cover,litter_mix);
 normal_tex=mix(normal_tex,leafN.rg*2.-1.,litter_mix);
 float ash=texture(grove_ao,local_ao_uv(meters)).r;
 float shade=clamp(COLOR.r*2.02,.46,1.13);
 albedo*=vec3(1.052,1.046,1.074)*shade*mix(.26,1.,ash);
 // Wick moisture into the soil at the rim. Deeper brown pools reflect the canopy.
 albedo*=1.-waterline*.22;
 albedo=mix(albedo,vec3(.042,.026,.014)*(.68+.57*noise.g)+albedo*.149,wet);
 vec3 n=normalize(NORMAL);
 vec3 surface=detail_normal(n,VERTEX,q0,normal_tex,.78-.27*damp);
 if(fine){
  float close=1.-smoothstep(6.,24.,range_m);
  vec3 chip=texture(loam_nh,q1.yx*3.42).rgb;
  surface=detail_normal(surface,VERTEX,q1.yx*3.42,chip.rg*2.-1.,close*.245);
  surface=surface_bump(surface,VERTEX,bed.r,.044*(1.-outskirt));
 }
 // Retain the grade and perturb the thin water film independently of the mud.
 vec2 rip=texture(weather,q.yx*.117+vec2(.011,-.029)*TIME).gb-.5;
 vec3 water_n=detail_normal(n,VERTEX,q0,rip,.094);
 NORMAL=normalize(mix(surface,water_n,wet));
 ALBEDO=albedo;
 AO=clamp(ash*(.58+.42*smoothstep(.04,.5,bed.r)+.14*wet),.09,1.);
 AO_LIGHT_AFFECT=.34;
 SPECULAR=mix(.31,.56,wet);
 ROUGHNESS=mix(clamp(.915-.46*damp-.14*rut+.16*litter_mix+.26*(clayN.b-.25),.32,.98),.091+.074*noise.b,wet);
 CLEARCOAT=.52*wet;
 CLEARCOAT_ROUGHNESS=.14;
}
