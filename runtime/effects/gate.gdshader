shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec2 opening;
uniform float phase;
uniform float fade;
uniform bool high;
uniform bool rare;

void fragment() {
	// Chamfered race arch. Dark backing keeps the luminous inner edge
	// visible against both the sunlit road and the dark rock gallery.
	vec2 p = (UV - .5) * (opening + .8) * 2.;
	vec2 q = abs(p) - opening;
	float edge = max(max(q.x, q.y), (q.x + q.y + .45) * .7071);
	float aa = clamp(fwidth(edge), .006, .1);
	float d = abs(edge);
	vec3 ink = rare ? vec3(2.5, .73, .022) : vec3(.012, 1.56, 2.28);
	vec3 hot = rare ? vec3(4., 2.8, .66) : vec3(.96, 3.4, 3.7);
	float rail = 1. - smoothstep(.095-aa, .115+aa, d);
	float core = 1. - smoothstep(.023-aa, .04+aa, d);
	float halo = exp2(-9. * d);
	float base = 1. - smoothstep(.145-aa, .167+aa, d);
	float sweep = smoothstep(.68,.97,fract((p.y+phase*1.2)*.51));
	vec3 col = mix(ink * .59,vec3(.009,.029,.05),base);
	col = mix(col,ink,rail);
	col = mix(col,hot,core*(.67+.33*sweep));
	float alpha = max(base,halo*.85);
	// Suspended diamonds at the crown and arrows pointing to the opening.
	float crown = abs(p.x) + abs(p.y+opening.y);
	float gem = 1. - smoothstep(.35-aa,.365+aa,crown);
	col = mix(col,mix(hot,ink*.11,smoothstep(.07,.19,abs(crown-.2))),gem);
	alpha = max(alpha,gem);
	vec2 a = vec2(-q.x-.38,abs(p.y+.1));
	if (high) a = vec2(opening.y-p.y-.48,abs(p.x));
	float arrow = max(abs(a.x+.7*a.y-.14)-.061,a.y-.38);
	float stripe = 1. - smoothstep(-aa,aa,arrow);
	col = mix(col,hot,stripe);
	alpha = max(alpha,stripe);
	ALBEDO = col;
	ALPHA = alpha*fade*smoothstep(.7,2.8,-VERTEX.z);
}
