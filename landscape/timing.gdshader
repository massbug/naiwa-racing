shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;

uniform sampler2D banner : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D boards : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D fence : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform sampler2D weather : filter_linear_mipmap,repeat_enable;
uniform float clock_s;
varying float kind;
varying vec3 space;
varying float strain;

void vertex(){
 kind=floor(COLOR.g*16.+.5);
 space=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float breeze=sin(1.82*clock_s+.214*space.z+space.x*.45);
 float snap=sin(UV.x*29.+clock_s*4.21+UV.y*3.65);
 strain=COLOR.r;
 float shift=(breeze*.093+.035*snap)*strain;
 VERTEX+=NORMAL*shift;
}
void fragment(){
 vec3 grain=texture(weather,vec2(space.x+.41*space.z,-space.y)*.276).rgb-.5;
 vec3 ink;
 if(kind<.5)ink=texture(banner,UV).rgb;
 else if(kind<4.5)ink=texture(boards,vec2((kind-1.+.996*UV.x+.002)*.25,UV.y)).rgb;
 else ink=texture(fence,UV).rgb;
 // Rolled hems with a restrained selvedge and a slight change of sheen
 // at the weave. Flex is weighted per vertex so the corners stay tied.
 float sewn=step(kind,.5)+step(4.5,kind);
 float k=min(UV.y,1.-UV.y);
 float edge=1.-smoothstep(.007,.022,k);
 float wave=sin(3.2*UV.y+54.*UV.x+.92*grain.b);
 ink*=clamp(.89+grain.r*.24+grain.b*.11-.32*edge+.1*strain*wave,.38,1.1);
 float mud=smoothstep(.72,.99,UV.y+.29*grain.g)*step(4.5,kind);
 ink=mix(ink,vec3(.115,.075,.044),.42*mud);
 ALBEDO=ink;
 ROUGHNESS=.53+.23*sewn+.084*grain.r;
 SPECULAR=.286;
 EMISSION=ink*(.114+.195*(1.-sewn));
}
