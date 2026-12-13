shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://runtime/effects/flecks.gdshaderinc"
void fragment(){
 NORMAL=FRONT_FACING?NORMAL:-NORMAL;
 ALBEDO=COLOR.rgb;
 SPECULAR=.21;
 ROUGHNESS=kind==1?.76:.67;
}
