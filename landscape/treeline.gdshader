shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
#include "res://landscape/alpine_air.gdshaderinc"
uniform float forest=0.;
uniform float cloud_time;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
varying vec3 colour;
void vertex(){
 // Distant stands have depth and parallax, with no view-facing cards.
 float height=VERTEX.y;
 float seed=INSTANCE_CUSTOM.w;
 VERTEX.x+=height*(.21*seed+.083*sin(7.*height+seed*6.));
 VERTEX.z+=.183*seed*seed*height;
 VERTEX.y+=.037*sin(9.*VERTEX.x+VERTEX.z*4.33+seed);
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 vec3 light=solar;
 vec3 n=mat3(MODEL_MATRIX)*vec3(NORMAL.x,.067*NORMAL.y,NORMAL.z);
 n=normalize(n);
 float key=max(.0,dot(n,light));
 float a=smoothstep(.029,.78,height);
 vec3 d=p-CAMERA_POSITION_WORLD;
 float dist=max(1.,length(d));
 float mu=max(0.,dot(d/dist,light));
 float cold=smoothstep(215.,1050.,p.y);
 vec3 cover=textureLod(weather,(p.xz+vec2(.94,.27)*cloud_time)*.00027+.27,2.).rgb;
 float shadow=smoothstep(.43,.70,cover.r+.29*(cover.g-.5));
 vec3 ambient=vec3(.0089,.019,.0191);
 vec3 diffuse=vec3(.056,.088,.047)*key;
 vec3 tree=(ambient+diffuse)*INSTANCE_CUSTOM.rgb*(.41+.83*a);
 tree*=1.-.47*shadow;
 tree*=mix(vec3(.975,1.13,1.09),mix(vec3(.65,.72,.94),vec3(1.27,.67,.4),key),sunset);
 colour=valley_light(tree,p,dist,cold,mu,forest,cover.g-.5);
}
void fragment(){ALBEDO=colour;}
