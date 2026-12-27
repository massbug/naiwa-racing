shader_type sky;
// Only atmosphere lives here. The ridges and valley are world-space meshes.
uniform sampler2D cumulus: source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D cirrus: filter_linear_mipmap,repeat_enable;
uniform sampler2D sky_light: filter_linear_mipmap,repeat_enable;
uniform sampler2D gallery_light:filter_linear_mipmap,repeat_enable;
uniform float shelter=0.;
uniform sampler2D tree_light: filter_linear_mipmap,repeat_enable;
uniform vec3 sun=vec3(-.88,.79,-.66);
uniform float veil=0.0;
uniform float dusk=0.;
void sky() {
 vec3 ray=EYEDIR;
 float az=atan(-ray.x,ray.z)/6.2831853;
 float v=.5-asin(clamp(ray.y,-1.,1.))/3.14159265;
 if (AT_CUBEMAP_PASS) {
  // Light probes are matched to their surroundings. Limit the solar disk:
  // direct sunlight and moving shadows already come from the cascade light.
  vec3 alp=min(vec3(6.),textureLod(sky_light,vec2(az+.285,v),0.).rgb);
  vec3 woods=min(vec3(3.2),textureLod(tree_light,vec2(az+.019,v),0.).rgb);
  vec3 exterior=mix(alp*vec3(1.08,1.165,1.263),woods*vec3(.70,.88,1.04),veil);
  vec3 local=textureLod(gallery_light,vec2(az,v),.0).rgb;
  exterior*=mix(vec3(1.),vec3(.66,.726,1.09),dusk);
  exterior+=dusk*pow(max(0.,dot(ray,sun)),15.)*vec3(1.84,.533,.052);
  COLOR=mix(exterior,local*1.24,shelter);
 }else{
  float mu=max(0.,dot(ray,normalize(sun)));
  vec3 real_sky=textureLod(cirrus,vec2(az+.285,clamp(v,.002,.499)),.05).rgb;
  float elevation=asin(clamp(ray.y,-.9999,.9999));
  float strip=(.177-elevation/(6.2831853*(1.+.27*abs(elevation))))*(7680./1440.);
  vec3 bank=textureLod(cumulus,vec2(az,clamp(strip,.001,.996)),.15).rgb*2.54;
  vec3 horizon=vec3(.767,1.058,1.472)+vec3(.575,.354,.149)*pow(mu,4.);
  vec3 clouds=mix(bank*vec3(.98,1.19,1.47),real_sky*vec3(.68,.89,1.17),.166);
  float blue=clamp(clouds.b-clouds.r*1.147,0.,1.);
  vec3 c=clouds*mix(vec3(1.14,1.106,1.05),vec3(.57,.847,1.17),blue);
  c=mix(horizon,c,smoothstep(-.054,.248,ray.y));
  float high=smoothstep(.0,.436,ray.y);
  float toward=pow(mu,9.);
  vec3 evening=mix(vec3(1.115,.497,.18),vec3(.166,.182,.408),high);
  evening*=mix(vec3(.73,.74,.96),vec3(1.24,.778,.56),toward);
  vec3 detail=clamp(clouds-vec3(.6,.72,1.05),vec3(.0),vec3(8.));
  evening+=detail*mix(vec3(.81,.39,.278),vec3(.538,.513,.56),high);
  evening+=vec3(2.4,.81,.186)*toward*(1.-.51*high);
  c=mix(c,evening,dusk);
  // Tight white solar core, then a coloured aureole. The compositor
  // checks the disc against scene depth before adding lens reflections.
  c+=mix(vec3(1.,.845,.629),vec3(1.3,.682,.215),dusk)
     *(.16*pow(mu,6.)+.41*pow(mu,41.)+5.7*pow(mu,615.)+20.*smoothstep(.999969,.999995,mu));
  vec3 mist=mix(vec3(.55,.779,.878),vec3(.267,.552,.80),high);
  mist*=mix(vec3(1.),vec3(1.17,.779,.95),dusk);
  COLOR=mix(min(c,vec3(48.,46.,39.)),mist+min(c,vec3(4.))*.225,veil);
 }
}