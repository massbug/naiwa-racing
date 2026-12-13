shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,blend_mix;
uniform float clock_s=0.;
varying float factor;
void vertex(){
 // Packed xyz carries the launch direction. Each droplet has a different
 // start time and lifetime. The broad mist layer is independent of this pass.
 float duration=max(COLOR.g*3.2,.17);
 float age=fract(COLOR.r+clock_s/duration);
 float t=age*duration;
 vec3 speed=NORMAL*(COLOR.b*8.);
 vec3 pt=VERTEX+speed*t-vec3(.0,4.905*t*t,.0);
 float width=.006+COLOR.a*.034;
 vec3 dir=speed-vec3(.0,9.81*t,.0);
 vec3 right=normalize(cross(dir,INV_VIEW_MATRIX[2].xyz));
 factor=(.19+.58*COLOR.a)*smoothstep(0.,.11,age)*(1.-smoothstep(.78,1.,age));
 VERTEX=pt+right*UV.x*width+(dir*.009+normalize(dir)*width)*UV.y;
}
void fragment(){
 ALBEDO=vec3(.95,1.06,1.12);
 ALPHA=max(0.,1.-dot(UV,UV))*factor;
}
