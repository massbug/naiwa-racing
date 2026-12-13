shader_type spatial;
render_mode cull_back,depth_draw_never,blend_mix,shadows_disabled;
#include "res://runtime/effects/liquid.gdshaderinc"
void fragment(){
 vec4 tone=drop_finish(VIEW,NORMAL,COLOR.rgb,.81);
 ALBEDO=tone.rgb*.59+COLOR.rgb*.19;
 EMISSION=tone.rgb*.54;
 SPECULAR=.81;
 ROUGHNESS=.115;
 ALPHA=min(.91,tone.a+.04);
}
