shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never;
void fragment() {
	// Keep saturated edges and a bright centre under the race tonemapper.
	float core = smoothstep(0.26, 0.47, 0.5 - abs(UV.x - 0.5));
	ALBEDO = pow(COLOR.rgb,vec3(1.5)) * (1.75 + core * 1.3) + vec3(core * .18);
	ALPHA = .94;
}
