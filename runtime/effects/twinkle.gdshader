shader_type spatial;
render_mode unshaded, cull_disabled, blend_add, depth_draw_never, shadows_disabled, fog_disabled;
uniform float phase = 0.;
uniform bool star = false;
uniform float fade = 1.;
float twinkle(vec2 p, float r) {
	p = sqrt(abs(p) / r);
	return pow(1. - smoothstep(.12, 1., p.x + p.y), .8);
}
void fragment() {
	vec2 p = (UV-.5)*2.;
	float d = length(p);
	if (d >= 1.) discard;
	float light = .5+.5*sin(phase*3.);
	float sheen = twinkle(p-vec2(-.34,-.26),.16+.24*light)
		+ twinkle(p-vec2(.29,.29),.31-.19*light);
	// The additive pass must contribute zero at the edge, even in dense fog.
	float halo = (1.-d)*(1.-d)*1.12;
	float strength = max(halo,sheen);
	vec3 tint = star ? vec3(.16,.85,1.) : vec3(1.,.48,.052);
	ALBEDO = (tint*halo + vec3(2.15)*sheen)/max(.001,strength);
	ALPHA = fade*strength*(1.-smoothstep(45.,128.,-VERTEX.z));
}
