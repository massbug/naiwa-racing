shader_type canvas_item;
render_mode unshaded;

// One screen-space draw for the entire analogue scale and nitro cells.
// Width is expressed in HUD pixels. Derivatives keep it crisp on both
// high-density displays and windowed play at fractional canvas scales.
uniform vec2 telemetry; // speed and energy, each normalised to one
uniform vec4 accent : source_color;
uniform bool boosting;
uniform bool show_energy = true;

const float START = 2.57;
const float SWEEP = 4.28;
const vec3 IVORY = vec3(1.,.992,.969);
const vec3 RED = vec3(1.,.412,.341);

float edge(float x,float ramp) {
	return 1. - smoothstep(-ramp,ramp,x);
}
void fragment(){
	vec2 p = (UV-.5)*244.;
	float aa = clamp(fwidth(p.x)*.67,.24,3.);
	float r = length(p);
	vec3 rgb = IVORY;
	float alpha = 0.;
	if(r>85. && r<120.){
		float theta = mod(atan(p.y,p.x)-START+TAU,TAU);
		float scale = clamp(theta/SWEEP,0.,1.);
		float covered = edge((scale-telemetry.x)*SWEEP*109.,aa);
		float track = edge(abs(r-109.)-mix(2.,2.25,covered),aa);
		float index = round(scale*40.);
		float major = 1.-step(.5,mod(index,4.));
		float shift = abs(theta-SWEEP*index/40.)*r;
		float ticks = edge(max(shift-mix(.65,1.2,major),max(r-102.,mix(98.,92.,major)-r)),aa);
		float opacity = mix(.62,1.,major);
		if(index>35.) opacity = 1.;
		float rail = track*mix(.27,1.,covered)*edge((theta-SWEEP)*109.,aa);
		alpha = max(rail,ticks*opacity);
		if(boosting && rail>0.) rgb = mix(IVORY,accent.rgb,covered);
		if(index>35. && ticks>rail) rgb = RED;
		float head = START+SWEEP*telemetry.x;
		vec2 axis = vec2(cos(head),sin(head));
		vec2 local = vec2(dot(p,axis)-102.5,dot(p,vec2(-axis.y,axis.x)));
		float pointer = edge(max(abs(local.x)-13.5,abs(local.y)-2.5),aa);
		rgb = mix(rgb,accent.rgb,pointer);
		alpha = max(alpha,pointer);
	}
	if(show_energy && abs(p.y-70.5)<6. && abs(p.x)<80.){
		vec2 q = vec2(p.x+77.+(p.y-74.)*.3,p.y-70.5);
		float idx = clamp(floor(q.x/15.7),0.,9.);
		q.x -= idx*15.7;
		float fill = clamp(telemetry.y*10.-idx,0.,1.);
		float cell = edge(max(abs(q.x-6.)-6.,abs(q.y)-3.5),aa);
		float part = edge(q.x-12.*fill,aa)*step(.06,fill);
		alpha = max(alpha,cell*mix(.26,1.,part));
		rgb = mix(IVORY,accent.rgb,part);
	}
	COLOR = vec4(rgb,alpha);
}
