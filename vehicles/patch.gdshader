shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 front;
uniform vec2 rear;
uniform float body;
instance uniform float ground_factor=1.0;
instance uniform vec4 twist=vec4(.0);
void vertex(){
 float x=clamp(.5+VERTEX.x/(2.*max(.35,front.x)),.0,1.);
 float z=clamp((VERTEX.z-front.y)/max(.42,rear.y-front.y),.0,1.);
 VERTEX.y+=mix(mix(twist.y,twist.x,x),mix(twist.w,twist.z,x),z);
}
float tyre(vec2 offset,vec2 axle){
	vec2 d=offset-axle;
	vec2 near=d*vec2(8.2,5.3);
	vec2 far=d*vec2(3.95,2.88);
	return .68*exp(-dot(far,far))+.6*exp(-dot(near,near));
}
void fragment(){
	vec2 p=vec2(abs(UV.x-.5)*3.12,(UV.y-.5)*4.12);
	vec2 chassis=p*vec2(1.39,1.00/body);
	ALBEDO=vec3(.006,.004,.004);
	float area=exp(-dot(chassis,chassis));
	ALPHA=min(.946,.73*area+tyre(p,front)+tyre(p,rear))*ground_factor;
}
