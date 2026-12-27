shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
void fragment() {
	// Colour, fill light and polish are baked per vertex. This keeps the
	// stamped graphics and the enamel body in the same opaque pass.
	float rim = pow(1.0 - clamp(abs(dot(NORMAL, VIEW)), 0.0, 1.0), 3.0);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = UV.y;
	SPECULAR = .34;
	EMISSION = COLOR.rgb * (UV.x + rim * .32) + vec3(.032, .037, .042) * rim;
}
