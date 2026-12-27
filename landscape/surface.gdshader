shader_type spatial;
// The centreline, stone aggregate and weather repairs share track coordinates
// across the original 100 m chunks and through the two diverging routes.
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://landscape/geology.gdshaderinc"
uniform sampler2D road:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D road_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D repair:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D repair_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grit:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D grit_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D loam:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D litter:source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D loam_nh:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D resurfaced:filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform sampler2D grove_ao:hint_default_white,filter_linear_mipmap,repeat_disable;
uniform bool fine=true;
uniform bool bypass=false;
varying vec2 meters;
varying vec3 world;
void vertex(){
 meters=vec2((UV.x-.5)*13.8,UV.y*12.);
 world=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
float stripe(float d,float w,float footprint){
 return (1.-smoothstep(w-footprint,w+footprint,d))*min(1.,w/footprint);
}
void fragment(){
 float x=meters.x,s=meters.y;
 vec2 q=vec2(x,-s);
 vec3 macro=texture(weather,q*.015).rgb-.5;
 vec3 micro=texture(weather,q*.143).rgb-.5;
 vec2 uv=q*.265+macro.gb*.19;
 vec2 uv1=q*vec2(.169,.194)+vec2(.54,.65)+macro.bg*.32;
 vec3 stones=texture(road,uv).rgb;
 vec3 mineral=texture(road_nh,uv).rgb;
 vec3 rolled=texture(repair,uv1).rgb;
 // Compute gradients before the mask branches, including on their edges.
 vec2 patch_dx=dFdx(uv1),patch_dy=dFdy(uv1);
 vec2 grit_uv=q*.42;
 vec2 grit_dx=dFdx(grit_uv),grit_dy=dFdy(grit_uv);
 vec2 pattern=meters+vec2(1.07*sin(.011*s)+.38*cos(.037*s),3.46*cos(.013*s)+.16*x);
 vec3 mark=texture(resurfaced,vec2(.5,0.)+pattern/vec2(15.36,163.84)).rgb;
 float binder=luma(rolled);
 float quartz=luma(stones);
 float pave=clamp(.45+.25*macro.g+.35*micro.g+1.6*(binder-.048),.07,.88);
 vec3 stone=quartz*vec3(.46,.49,.516)+.043*(stones-quartz);
 vec3 dark=binder*vec3(1.35,1.44,1.54)+rolled*.108;
 vec3 albedo=mix(stone,dark,.21+.24*pave);
 albedo*=1.02+.29*macro.r+.18*micro.g+.46*(mineral.b-.41);
 vec2 slope=mineral.rg*2.-1.;
 float patch=mark.r*.87;
 float scar=mark.g*(1.-.38*mark.r);
 float rubber=mark.b;
 float t=abs(x+.15*sin(.086*s)+.19*sin(.054*s))-(2.92+.17*cos(.11*s));
 float lane=abs(abs(t)-.796)+.28*micro.b+.096*(mineral.b-.38);
 float worn=(1.-smoothstep(.07,.56,lane))*(.68+.93*macro.g+.145*cos(.17*s+1.6*x));
 // A worn expansion joint. The width fades as the pixel footprint grows.
 float aa=clamp(fwidth(x)*.58,.001,.57);
 float join=abs(x-.009*sin(s*.35)-.034*micro.r-.053*macro.r);
 scar=max(scar,.32*stripe(join,.015,aa));
 float cover=smoothstep(.15,.79,patch+.11*micro.g);
 albedo=mix(albedo,dark*.89+stone*.12,cover);
 if(cover>0.){
  vec2 repair_slope=textureGrad(repair_nh,uv1,patch_dx,patch_dy).rg;
  slope=mix(slope,repair_slope*2.-1.,cover);
 }
 albedo*=clamp(1.-.23*worn-.56*scar-.77*rubber,.13,1.);
 float rough=.756-.223*worn-.212*cover-.225*scar-.112*rubber+.19*macro.b+.16*micro.b+.84*(mineral.b-.406);
 // Dark rolled aggregate and the paired wheel paths catch light at
 // different angles. Retain a dry, high-contrast central lane.
 float open_road=bypass?0.:1.;
 float polished=smoothstep(.28,.92,worn+.35*cover-.21*micro.r);
 albedo*=mix(vec3(1.),vec3(.657,.713,.787),open_road);
 albedo*=1.-.142*polished;
 // Run-off follows the verge below the two real cascades. The distance
 // term limits the film of water to the spray footprint and its outflow.
 float waterfall=min(abs(s-366.),abs(s-1445.));
 float run_off=1.-smoothstep(5.,35.,waterfall+6.4*macro.r+3.6*micro.r);
 float shore=smoothstep(-6.,5.46,x+macro.r*2.84+micro.b*.68);
 float puddle=smoothstep(.025,.28,macro.b+.44*micro.g-.56*(mineral.b-.418));
 float wet_road=run_off*shore*(.52+.48*puddle);
 float thaw=smoothstep(.128,.455,macro.b+.26*micro.r-.1*mineral.b);
 wet_road=max(wet_road,thaw*.421*smoothstep(2.93,6.78,abs(x)))*open_road;
 albedo*=1.-.41*wet_road;
 slope*=1.-.65*wet_road;
 rough=mix(rough,.192+.094*micro.r,wet_road);
 // The continuous edge turns to gravel before the white thermoplastic wears out.
 // The largest possible grain height raises the edge by .1265 m.
 // Skip both gravel layers on clean asphalt. The forest still uses grit.
 float forest=smoothstep(472.,512.,s)*(1.-smoothstep(1148.,1196.,s));
 float edge=abs(x)+macro.g*.19+micro.b*.22;
 vec3 grains_n=vec3(0.);
 if(edge+.127+macro.r>4.7){
  grains_n=textureGrad(grit_nh,grit_uv,grit_dx,grit_dy).rgb;
 }
 edge+=(grains_n.b-.45)*.23;
 float turnout=bypass?1.:(1.-smoothstep(14.,47.,min(abs(s-1590.),abs(s-2220.))))*step(.0,x);
 float shoulder=smoothstep(6.32,6.98,edge)*(1.-turnout);
 float loose=clamp(shoulder+.23*smoothstep(4.7,6.7,edge+macro.r)*smoothstep(.32,.67,grains_n.b),.0,1.);
 vec3 pebbles=vec3(0.);
 if(loose>0. || forest>0.)pebbles=textureGrad(grit,grit_uv,grit_dx,grit_dy).rgb;
 albedo=mix(albedo,pebbles*vec3(.56,.60,.69),loose);
 slope=mix(slope,grains_n.xy*2.-1.,loose);
 rough=mix(rough,.91,loose);
 float edge_dist=abs(abs(x)-6.415)+.031*micro.r+.04*(mineral.b-.4);
 float white=stripe(edge_dist,.091,aa)*(1.-turnout);
 float long_aa=clamp(fwidth(s)*.54,.007,2.);
 float dash=stripe(abs(fract((s+2.)/9.)-.5)*9.,1.52,long_aa);
 float mid=stripe(abs(x+micro.r*.026),.063,aa)*dash;
 mid*=bypass?.0:smoothstep(6.,24.,s)*(1.-smoothstep(2366.,2398.,s));
 float worn_paint=clamp(.88+.33*macro.g+.66*micro.g+1.05*(mineral.b-.42)-.74*cover-.9*scar-.27*rubber,.0,1.);
 // Split chevrons lead into the fork. Paint on both road meshes is
 // derived from the same world-space reference in their overlap.
 float route=.0;
 if(s>1506. && s<1652.){
  float st=-world.z-1750.61;
  float xx=world.x-23.763;
  float to_edge=abs(xx-4.051+.042*micro.r);
  float width=clamp(fwidth(world.x)*.62,.005,.37);
  route=max(route,stripe(to_edge,.069,width)*smoothstep(3.,19.,st));
  float sep=xx+3.23+.64*smoothstep(-30.,5.,st);
  route=max(route,stripe(abs(sep+micro.r*.06),.091,width)*dash*smoothstep(-52.,-26.,st)*(1.-smoothstep(31.,42.,st)));
  for(int j=0;j<3;j++){
   float axial=st+38.-float(j)*14.;
   float across=abs(xx+(j==0?1.36:(j==1?.98:.65))-axial*.093);
   float head=stripe(abs(axial+.14+across*2.68),.41,long_aa)*stripe(across,.92,width);
   float tail=stripe(across,.217,width)*stripe(abs(axial+2.65),2.39,long_aa);
   route=max(route,max(head,tail));
  }
 }
 float paint=max(max(white*.913,.795*mid),route*.93)*worn_paint;
 albedo=mix(albedo,vec3(.69,.675,.59)*(.55+1.76*quartz),paint);
 rough=mix(rough,.62-.21*wet_road,paint);
 // Alternating painted aprons on the inside of the sharper bends. No
 // raised kerb that could imply a collision surface or cover a fork.
 float right=max(1.-smoothstep(21.,26.,abs(s-82.)),1.-smoothstep(16.,24.,abs(s-1465.)));
 right=max(right,1.-smoothstep(19.,27.,abs(s-1704.)));
 float left=max(1.-smoothstep(19.,26.,abs(s-405.)),1.-smoothstep(18.,28.,abs(s-1215.)));
 left=max(left,max(1.-smoothstep(24.,31.,abs(s-1959.)),1.-smoothstep(14.,22.,abs(s-2304.))));
 float apron=mix(left,right,step(0.,x))*open_road;
 float rumble=stripe(abs(abs(x)-6.017+.017*micro.r),.226,aa)*apron;
 float section=stripe(abs(fract((s+.062*micro.b)/4.6)-.5)*4.6,1.138,long_aa);
 vec3 apron_paint=mix(vec3(.71,.725,.678),vec3(1.,.137,.023),section);
 float wear=rumble*clamp(worn_paint+.055,.0,1.)*(.731+.154*micro.g);
 albedo=mix(albedo,apron_paint*(.57+1.76*quartz),wear);
 rough=mix(rough,.61,wear);
 // The pine wood on the pass uses a compacted gravel track for 670 m.
 if(forest>.0){
  vec2 mud_uv=q*.312+macro.bg*.28;
  vec3 damp=texture(loam,mud_uv).rgb;
  vec3 organic=texture(litter,q*.254+macro.rg*.29).rgb;
  vec3 dirt_n=texture(loam_nh,mud_uv).rgb;
  float verge=smoothstep(2.7,6.6,abs(x)+macro.g*1.84+micro.r*.52);
  vec3 trail=mix(damp*vec3(1.14,1.13,1.12),organic*vec3(1.7,2.14,2.41),verge);
  trail=mix(trail,pebbles*.51,.22+.54*micro.g);
  trail*=.94+macro.r*.71+.39*micro.b-.36*worn;
  float curb=1.-smoothstep(.0,.49,abs(abs(abs(x+.32*sin(.13*s))-.84)-2.31));
  albedo=mix(albedo,trail*(1.-curb*.25),forest);
  slope=mix(slope,dirt_n.rg*2.-1.,forest);
  rough=mix(rough,.82-.24*worn-.16*curb+.38*macro.g,forest);
 }
 if(bypass){
  float in_tunnel=smoothstep(1642.,1664.,s)*(1.-smoothstep(2138.,2161.,s));
  float seep=smoothstep(.21,.47,macro.r+.46*macro.g+.35*micro.b+.093*worn)*in_tunnel;
  float damp=clamp(.49*in_tunnel+.49*seep+.031*worn,.0,.89);
  rough=mix(rough,.192+.27*macro.g,damp);
  albedo*=1.-damp*.32;
 }
 float occlusion=bypass?1.:texture(grove_ao,local_ao_uv(meters)).r;
 vec3 n=normalize(NORMAL);
 n=detail_normal(n,VERTEX,uv,slope,.84-.18*worn+.17*forest);
 if(fine){
  float close=1.-smoothstep(7.,31.,distance(CAMERA_POSITION_WORLD,world));
  vec2 granules=texture(road_nh,q.yx*.87).rg*2.-1.;
  n=detail_normal(n,VERTEX,q.yx*.87,granules,.45*close);
  float heights=.0036*patch-.006*scar-.0057*worn+.011*loose+.0041*paint+.0067*macro.g;
  n=surface_bump(n,VERTEX,heights,close);
 }
 ALBEDO=albedo*COLOR.rgb*2.*mix(.32,1.,occlusion);
 AO=clamp(occlusion*(.93+.17*mineral.b-.25*scar),.09,1.);
 AO_LIGHT_AFFECT=.42;
 NORMAL=n;
 ROUGHNESS=clamp(rough,.306-.143*wet_road,.98);
 SPECULAR=.329+.089*worn+.148*wet_road;
}
