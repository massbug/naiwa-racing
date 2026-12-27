shader_type spatial;
render_mode unshaded, cull_back, depth_draw_never, blend_mix;
void fragment() {
	float edge = pow(1. - max(0.,dot(VIEW,NORMAL)),1.55);
	float glint = smoothstep(.76,.92,dot(NORMAL,normalize(vec3(-.48,.63,.69))));
	ALBEDO = mix(COLOR.rgb*1.76,vec3(2.35),.74*edge+glint*.84);
	ALPHA = min(.97,.37+edge+.77*glint);
}
