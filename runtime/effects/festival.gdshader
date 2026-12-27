shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;
void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = .91;
	// The cord, fabric and illuminated paper all share one draw call.
	EMISSION = COLOR.rgb * UV.x;
}
