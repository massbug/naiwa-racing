shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled;
#include "res://landscape/grove/season.gdshaderinc"
uniform float phase;
uniform float speed;
uniform float canopy;
uniform float density;
varying vec4 tone;
varying float leaf;

void vertex() {
	vec4 seed = INSTANCE_CUSTOM;
	float k = seed.w*39.;
	leaf = smoothstep(.68,.8,seed.w)*canopy;
	vec2 season = woodland_colour(CAMERA_POSITION_WORLD);
	float tick = phase * (.7 + seed.x*1.4) + k;
	vec3 span = vec3(54.,26.,54.);
	vec3 flow = vec3(.77*phase+sin(tick)*.67,-phase*(.43+seed.z*.43+leaf*.57)+.35*cos(tick),.41*sin(tick*1.45));
	vec3 local = mod((seed.xyz+.5)*span + flow - CAMERA_POSITION_WORLD,span)-.5*span;
	float dist = length(local);
	float vis = smoothstep(2.,6.,dist)*(1.-smoothstep(17.,26.,dist));
	float size = (.038+.072*seed.w+leaf*.114) * (.84+.16*sin(tick));
	vec2 corners = VERTEX.xy*size;
	corners.y *= mix(.84, .14+.46*abs(sin(2.3*tick)),leaf);
	float a = tick*1.37;
	corners = mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*corners;
	vec3 pos = local + CAMERA_POSITION_WORLD;
	// Translucent particles do not write velocity. Project their short
	// exposure onto the local direction of travel; leave the road apex clear.
	vec3 at=(VIEW_MATRIX*vec4(pos,1.)).xyz;
	vec2 axis=at.xy/max(1.,-at.z);
	float near_pass=(1.-smoothstep(4.,24.,dist))*smoothstep(.13,.72,length(axis))*speed;
	float trail=near_pass*(.21+.17*seed.z)*(1.-.41*leaf);
	vec2 stretch=axis*trail*VERTEX.x;
	VERTEX=at+vec3(corners+stretch,0.);
	MODELVIEW_MATRIX = mat4(1.);
	vec3 tint = mix(vec3(1.9,2.18,2.4),vec3(2.8,1.94,.72),canopy);
	vec3 maple=mix(vec3(.83,.423,.078),vec3(2.06,1.05,.062),season.x);
	maple=mix(maple,vec3(1.856,.307,.024),season.y);
	tone = vec4(mix(tint,maple,leaf),density*vis*(.33+.181*sin(2.*tick)+.32*leaf)/(1.+trail*4.7));
}
void fragment() {
	vec2 p = abs(UV*2.-1.);
	float shape = mix(dot(p,p),p.x*p.x+p.y,leaf);
	ALBEDO=tone.rgb;
	ALPHA=tone.a*(1.-smoothstep(.23,1.,shape));
}
