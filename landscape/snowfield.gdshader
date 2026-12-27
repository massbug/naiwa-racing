shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D weather : repeat_enable, filter_linear_mipmap;
uniform sampler2D planks : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
varying vec3 wp;
void vertex() {
 wp=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 float s=UV.x, u=UV.y;
 vec3 bank=texture(weather,UV*vec2(.049,.138)).rgb-.5;
 vec3 snow=texture(weather,UV*vec2(.212,.746)+.127*bank.rg).rgb-.5;
 vec3 ice=texture(weather,UV*.37+snow.rg*.066).rgb-.5;
 // Alignment is shared with Terrain.kind() and the timber traction model.
 float track=abs(u-10.55-.85*sin((s-277.)*.063));
 float wheel=abs(track-.84+.071*bank.b);
 float rut=(1.-smoothstep(.036,.178,wheel))*(.46+.43*bank.g);
 float powder=.0,wet=.0,wood=.0;
 float height=.021*snow.g+.047*bank.b-.029*rut;
 float reflection=.278;
 float rough=.769+.27*ice.g;
 vec3 col=vec3(.487,.629,.752)*(.83+bank.g*.42+snow.b*.24+.13*ice.g);
 if(s>=270. && s<=364.){
  if(track<1.96){
   float grid=fract(s*2.4);
   float seam=1.-smoothstep(.032,.079,min(grid,1.-grid));
   wood=1.;
   col=texture(planks,UV.yx*vec2(.28,.61)).rgb;
   col*=vec3(.67,.58,.49)*(.96+bank.b*.32+.27*ice.g);
   col*=1.-.52*seam-.34*rut;
   height=.016*ice.g-.021*seam;
   reflection=.461;
   rough=.551-.14*rut+.223*snow.b;
   if(track>1.78)col=mix(vec3(.867,.142,.015),vec3(.79,.78,.674),step(.5,fract(s*.4)))*(.73+.38*snow.r);
  }else if(u>=13.6 && u<=19.6 && (s<=291. || s>=339.)){
   // Fissures below the translucent blue surface, covered with a
   // granular film at the edge of the ice.
   float crack=1.-smoothstep(.003,.028,abs(ice.r+snow.b*.35+bank.g*.43));
   float frost=smoothstep(.148,.38,bank.r+snow.b*.75+.16*ice.g+.12*crack);
   vec3 blue=mix(vec3(.023,.122,.205),vec3(.173,.436,.517),.53+bank.b+.42*ice.b);
   col=mix(blue+vec3(.161,.215,.251)*crack,vec3(.53,.773,.82),frost);
   height=.007*ice.g+.023*frost;
   rough=.126+.24*frost+.104*snow.b;
   reflection=.61;
   wet=1.-frost;
  }else if(u<13.6 || u>19.6 || (s>312. && s<339.)){
   powder=1.;
   col*=1.09;
   height+=.034*snow.b;
  }
 }
 // The actual lip and landing zone retain their rally paint.
 if(s>292. && s<307. && abs(u-17.)<1.86 && fract((s+abs(u-17.)*.74)*.28)>.74)col=vec3(.97,.161,.013);
 if(s>339. && s<364. && abs(abs(u-15.0)-2.)<.12)col=vec3(.96,.27,.015);
 vec3 n=normalize(cross(dFdx(wp),dFdy(wp)));
 n=normalize(mat3(VIEW_MATRIX)*(n.y<0.?-n:n));
 NORMAL=surface_bump(n,VERTEX,height,1.-smoothstep(18.,59.,length(VERTEX)));
 ALBEDO=col*COLOR.rgb;
 ROUGHNESS=rough;
 SPECULAR=reflection;
 CLEARCOAT=wet*.54;
 CLEARCOAT_ROUGHNESS=.135;
 BACKLIGHT=col*(.069+.038*powder)*(1.-wood);
}

