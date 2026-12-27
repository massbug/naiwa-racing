shader_type spatial;
// Diffuse bounce, occluded skylight and the cast shadows from adjacent
// ridges are baked in world UV. Only the air column changes with the camera.
render_mode unshaded, cull_back, fog_disabled, shadows_disabled;
uniform sampler2D radiance_map:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D veins:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D shingle:source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform float cloud_time;
#include "res://landscape/alpine_air.gdshaderinc"
uniform float forest=0.;
varying vec3 world;
varying vec3 coords;
void vertex(){
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 coords=VERTEX;
}
void fragment(){
 vec3 ray=world-CAMERA_POSITION_WORLD;
 float dist=max(1.,length(ray));
 ray/=dist;
 float mu=max(0.,dot(ray,solar));
 // Recover the exact non-linear survey coordinates in the fragment.
 // This stays aligned with the light map at either tessellation density.
 vec2 s=coords.xz+vec2(.0,1400.);
 vec2 k=vec2(1420.,3280.);
 vec2 tex=.5+s/(k+sqrt(k*k+vec2(32440.,31120.)*abs(s)));
 tex=(tex*4096.+.5)/4097.;
 vec3 m=texture(radiance_map,tex).rgb*1.65;
 vec2 flow=vec2(.94,.27)*cloud_time;
 vec3 cover=texture(weather,(world.xz+flow)*.00027+.27).rgb;
 float cold=smoothstep(215.,1050.,world.y);
 float shadow=smoothstep(.43,.70,cover.r+.29*(cover.g-.5));
 // Windward scree and the steep cliff use independent, world-space
 // projections. The surveyed snow and sun bounce never swim on camera cuts.
 vec3 wv=texture(weather,coords.xz*.00263+coords.yy*.0019).rgb-.5;
 vec2 wall=vec2(coords.x+.569*coords.z,-coords.y+.176*coords.z-.074*coords.x);
 vec2 wall2=vec2(coords.z-.691*coords.x,.889*coords.y+.061*coords.x);
 vec3 ridge=texture(veins,wall*vec2(.0031,.0048)+wv.xy*.107).rgb;
 vec3 skew=texture(veins,wall2*vec2(.0087,.0091)-wv.yz*.18).rgb;
 float talus=dot(texture(shingle,coords.xz*.00676+wv.zx*.079).rgb,vec3(.4,.4,.2));
 float vein=dot(mix(ridge,skew,.436),vec3(.375,.437,.188));
 float cut=clamp((vein-.073)*5.5,-.327,.477);
 float grit=clamp((talus-.188)*1.93,-.274,.389);
 float strata=sin(coords.y*.413+coords.z*.037+coords.x*.077+wv.g*4.17);
 float dust=1.-smoothstep(.164,.711,m.g);
 float moss=smoothstep(.0,.063,m.g-.58*m.r-.409*m.b)*(1.-cold);
 float value=mix(cut+.03*strata,grit,.233+.47*moss);
 m*=1.+value*(.48+.51*dust);
 // Fresher snow adheres to gullies. The darkest seams remain exposed.
 m+=cold*smoothstep(.064,.232,m.b)*vec3(.047,.056,.082)*clamp(.1+cut+wv.b*.62,-.65,.41);
 m*=1.-shadow*(.47-.38*cold);
 // The survey stores actual topographic shade. Use the illuminated
 // ridges as a mask for alpenglow, leaving the opposing faces cool.
 float luminance=dot(m,vec3(.213,.715,.072));
 float exposed=smoothstep(.058,.49,luminance+wv.b*.016);
 float snow=smoothstep(.073,.34,m.b+.14*(wv.b+value))*cold;
 m=mix(m*.92,m*1.36,exposed);
 m+=snow*(.036+exposed*.096)*vec3(.78,.91,1.14);
 m*=mix(vec3(.79,.94,1.06),vec3(1.15,1.088,1.),exposed);
 vec3 sunset_tint=mix(vec3(.54,.625,.935),vec3(1.57,.671,.405),exposed);
 m*=mix(vec3(1.),sunset_tint,sunset);
 m+=sunset*pow(mu,8.)*vec3(.109,.029,.007)*smoothstep(820.,2590.,dist);
 m=valley_light(m,world,dist,cold,mu,forest,cover.g-.5);
 ALBEDO=mix(m,mix(vec3(.71,.858,.992),vec3(.851,.43,.375),sunset),smoothstep(9900.,12800.,dist)*.52);
}