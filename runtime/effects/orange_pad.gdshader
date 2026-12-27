shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never;
void fragment(){
	vec2 p = UV - .5;
	float d = length(p);
	float ring = smoothstep(.32,.35,d) * (1.-smoothstep(.38,.39,d));
	float dash = step(0.,sin(atan(p.x,p.y)*11.));
	ALBEDO = mix(vec3(.025,.002,.019),vec3(1.7,.18,.021),ring*dash);
	ALPHA = .66*(1.-smoothstep(.18,.42,d)) + .77*ring*dash;
}
