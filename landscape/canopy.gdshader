shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform sampler2D tex:source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform bool pine;
varying vec3 shade;
void vertex(){
 vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
 float f=p.x*.25+p.z*.51;
 float tip=(1.-fract(UV.y*4.));
 VERTEX.x+=sin(TIME*1.3+f)*.043*tip;
 shade=COLOR.rgb*2.;
 NORMAL=normalize(vec3(.11*sin(f),1.,.17*cos(f)));
}
void fragment(){
 vec4 leaf=texture(tex,vec2(UV.x,1.-UV.y));
 ALPHA=leaf.a;
 ALPHA_SCISSOR_THRESHOLD=pine?.427:.36;
 ALBEDO=leaf.rgb*shade*(pine?.94:1.18);
 BACKLIGHT=ALBEDO*.43;
 ROUGHNESS=.92;
 SPECULAR=.16;
}
