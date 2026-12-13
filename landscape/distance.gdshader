shader_type sky;
// Only atmosphere lives here. The ridges and valley are world-space meshes.
uniform sampler2D cumulus: source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D cirrus: filter_linear_mipmap,repeat_enable;
uniform sampler2D sky_light: filter_linear_mipmap,repeat_enable;
uniform sampler2D gallery_light:filter_linear_mipmap,repeat_enable;
uniform float shelter=0.;
uniform sampler2D tree_light: filter_linear_mipmap,repeat_enable;
uniform vec3 sun=vec3(-.86,.77,-.37);
uniform float veil=0.0;
void sky() {
 vec3 ray=EYEDIR;
 float az=atan(-ray.x,ray.z)/6.2831853;
 float v=.5-asin(clamp(ray.y,-1.,1.))/3.14159265;
 if (AT_CUBEMAP_PASS) {
  // Light probes are matched to their surroundings. Limit the solar disk:
  // direct sunlight and moving shadows already come from the cascade light.
  vec3 alp=min(vec3(6.),textureLod(sky_light,vec2(az+.285,v),0.).rgb);
  vec3 woods=min(vec3(3.2),textureLod(tree_light,vec2(az+.019,v),0.).rgb);
  vec3 exterior=mix(alp*vec3(1.22,1.19,1.10),woods*vec3(.754,.784,.819),veil);
  vec3 local=textureLod(gallery_light,vec2(az,v),.0).rgb;
  COLOR=mix(exterior,local*1.24,shelter);
 }else{
  float mu=max(0.,dot(ray,normalize(sun)));
  vec3 real_sky=textureLod(cirrus,vec2(az+.285,clamp(v,.002,.499)),.05).rgb;
  float elevation=asin(clamp(ray.y,-.9999,.9999));
  float strip=(.177-elevation/(6.2831853*(1.+.27*abs(elevation))))*(7680./1440.);
  vec3 bank=textureLod(cumulus,vec2(az,clamp(strip,.001,.996)),.15).rgb*2.54;
  vec3 horizon=vec3(.79,.91,1.071)+vec3(.54,.36,.19)*pow(mu,4.);
  vec3 c=mix(bank*vec3(1.04,1.20,1.43),real_sky*vec3(.67,.83,1.12),.13);
  c=mix(horizon,c,smoothstep(-.061,.215,ray.y));
  c+=vec3(1.,.72,.42)*(.14*pow(mu,6.)+.24*pow(mu,35.)+6.2*pow(mu,680.));
  c=min(c,vec3(48.,46.,39.));
  vec3 mist=mix(vec3(.59,.705,.73),vec3(.41,.56,.69),smoothstep(.05,.46,ray.y));
  COLOR=mix(c,mist+min(c,vec3(3.))*.24,veil);
 }
}
