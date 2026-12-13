shader_type spatial;
render_mode cull_disabled,depth_draw_never,blend_mix,diffuse_burley,specular_schlick_ggx;
uniform sampler2D weather:filter_linear_mipmap,repeat_enable;
uniform sampler2D brook_nh:filter_linear_mipmap,repeat_enable;
uniform float clock_s=0.;
varying vec3 p;
void vertex(){
 float k=UV.y-clock_s;
 float motion=.019+.087*COLOR.b;
 VERTEX+=vec3(sin(9.*k+UV.x*7.),0.,cos(9.6*k-UV.x*8.))*motion;
 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
}
void fragment(){
 // UV.y is travel time, not height. Preserve long silvery filaments at speed.
 float age=UV.y-clock_s;
 vec3 shift=texture(weather,vec2(.29*UV.x,.38*age)+COLOR.aa).rgb-.5;
 vec2 q=vec2(.366*UV.x,.158*age+COLOR.a*1.36)+.035*shift.rb;
 vec3 thread=texture(weather,q).rgb-.5;
 vec3 splash=texture(brook_nh,vec2(q.x*.59,q.y*2.1+.012*thread.g)).rgb;
 float bubbles=smoothstep(-.22,.37,thread.r+thread.g*.74+.61*shift.r+.43*(splash.b-.5));
 float filament=smoothstep(-.22,.18,thread.r+thread.b*.71+shift.b*.84+.19*COLOR.b);
 float shine=pow(1.-abs(dot(NORMAL,VIEW)),3.);
 vec3 foam=mix(vec3(.10,.184,.212),vec3(.551,.657,.721),bubbles);
 ALBEDO=foam;
 BACKLIGHT=foam*.34;
 EMISSION=foam*(.18+shine*.23+.15*filament);
 NORMAL_MAP=vec3((splash.rg-.5)*.42+.5,1.);
 ROUGHNESS=.33+.45*bubbles;
 SPECULAR=.48;
 float spray=texture(weather,vec2(1.51*UV.x,age*1.01)+.16*shift.xy).b;
 float tears=smoothstep(.18,.69,spray+.41*thread.r+.21*shift.g);
 ALPHA=clamp(COLOR.r*COLOR.g*(.057+.46*filament+.45*bubbles)*(.21+.79*tears),.0,.74);
}
