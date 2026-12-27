shader_type spatial;
render_mode unshaded, shadows_disabled, fog_disabled, depth_draw_never;
uniform sampler2D route : source_color, filter_linear_mipmap, repeat_disable;
uniform float cover = 0.;
varying vec3 surface;
varying flat vec3 eye;

void vertex() {
	surface = VERTEX;
	eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}

void fragment() {
	// Reproject the baked view onto the road, shoulders and distant treeline.
	// Capture eye is 2.25 m above the track, 16 m behind the tunnel exit.
	vec2 p = surface.xy + vec2(0.,1.52);
	vec2 ray = (surface.xy-eye.xy)/max(5.,eye.z);
	float road = max(p.y,0.)/max(.001,-ray.y);
	float verge = (9.-sign(ray.x)*p.x)/max(.001,abs(ray.x));
	float ahead = min(65.,min(road,verge));
	vec2 projected = (p + ray*ahead - vec2(0.,2.25)) * (16./(16.+ahead));
	vec2 uv = vec2(.5) + projected/vec2(28.,-10.5);
	vec3 rgb = texture(route,uv).rgb;
	ALBEDO = rgb*(1.+.8*rgb) + vec3(.008,.012,.015);
	ALPHA = cover;
}
