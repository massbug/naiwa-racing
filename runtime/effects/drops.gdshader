shader_type spatial;
render_mode cull_back,depth_draw_never,blend_mix,shadows_disabled;
#include "res://runtime/effects/flecks.gdshaderinc"
#include "res://runtime/effects/liquid.gdshaderinc"
void fragment(){
 vec4 tone=drop_finish(VIEW,NORMAL,COLOR.rgb,intensity);
 ALBEDO=tone.rgb*.6;
 EMISSION=tone.rgb*.55;
 SPECULAR=.67;
 ROUGHNESS=.13;
 ALPHA=tone.a;
}
