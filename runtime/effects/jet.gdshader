shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled;
uniform sampler2D billow:filter_linear_mipmap,repeat_enable;
uniform float clock_s=0.;
varying vec2 jet;
varying float force;
varying float side;
varying float power;
varying flat float tier;
void vertex(){
 // The axle supplies both cross-sections. Adjacent strips use identical
 // vertices at their seam even as the vehicle banks or steers in the air.
 float f=VERTEX.y+.5;
 float across=2.*VERTEX.x;
 vec3 offset=mix(MODEL_MATRIX[0].xyz,INSTANCE_CUSTOM.xyz,f);
 vec3 pos=MODEL_MATRIX[3].xyz+MODEL_MATRIX[1].xyz*f+offset*across;
 VERTEX=(VIEW_MATRIX*vec4(pos,1.)).xyz;
 MODELVIEW_MATRIX=mat4(1.);
 jet=vec2(across,mix(COLOR.r,COLOR.g,f));
 force=COLOR.b;
 side=COLOR.a;
 tier=floor(INSTANCE_CUSTOM.w*.5);
 power=INSTANCE_CUSTOM.w-2.*tier;
}
void fragment(){
 float age=jet.y;
 vec2 uv=vec2(.19*jet.x+side*1.18,age*1.35-clock_s*2.14);
 vec2 air=texture(billow,uv).rg-.5;
 float n=air.r+.56*air.g;
 float twist=jet.x+(age*.66+.07)*n+.129*sin(age*14.-clock_s*9.+side*3.5)*age;
 float r=abs(twist);
 float lifetime=(1.-smoothstep(.18,1.,age))*smoothstep(-.07,.072,age);
 float pin=exp(-r*r*183.);
 float core=exp(-r*r*24.);
 float mist=exp(-r*r*4.3)*(.68+.82*n);
 float film=smoothstep(-.21,.27,air.g+air.r*.27+age*.18);
 float curl=exp(-pow(abs(twist-.48-.29*n)*15.,2.))*film;
 float edge=1.-smoothstep(.75,1.,abs(jet.x));
 vec3 blue=mix(vec3(.055,.38,1.),vec3(.066,.856,1.),power);
 vec3 tint=mix(blue,vec3(1.,.371,.077),side*.082);
 if(tier>.5) tint=tier>2.5?vec3(.64,.045,1.65):(tier>1.5?vec3(1.6,.31,.015):vec3(.02,.51,1.62));
 vec3 heat=vec3(1.77,2.21,2.43)*(pin*.79+core*.41)*(1.-smoothstep(.017,.54,age));
 vec3 fire=tint*(core*(.61+film*.42)+mist*(.45+.91*age)+curl*.32);
 ALBEDO=(heat+fire)*mix(.81,1.57,power);
 ALPHA=clamp(lifetime*edge*force*(.92+air.g*.42),.0,1.);
}

