shader_type spatial;
render_mode unshaded,blend_mix,cull_disabled,depth_draw_never,shadows_disabled;
uniform sampler2D turbulence: repeat_enable,filter_linear_mipmap;
uniform sampler2D ground : hint_depth_texture, filter_nearest,repeat_disable;
varying vec4 phase;
varying float width;
void vertex(){
 vec3 o=MODEL_MATRIX[3].xyz;
 vec3 x=INV_VIEW_MATRIX[0].xyz*length(MODEL_MATRIX[0].xyz);
 vec3 y=INV_VIEW_MATRIX[1].xyz*length(MODEL_MATRIX[1].xyz);
 MODELVIEW_MATRIX=VIEW_MATRIX*mat4(vec4(x,0.),vec4(y,0.),INV_VIEW_MATRIX[2],vec4(o,1.));
 width=length(MODEL_MATRIX[0].xyz);
 phase=INSTANCE_CUSTOM;
}
void fragment(){
 vec2 uv=UV-.5;
 float a=phase.z+phase.y*.47;
 uv=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)))*uv;
 vec2 offset=vec2(phase.z,phase.z*.35);
 vec2 flow=uv*.54+offset+vec2(.025,.14)*phase.y;
 float n=texture(turbulence,flow).r;
 float t=texture(turbulence,flow*2.54+vec2(n,-n)*.215-phase.y*.049).r;
 float d=length(uv)*2.16+(n-.47)*.62+(t-.48)*.33;
 float opacity=(1.-smoothstep(.15,1.,d))*COLOR.a;
 float heat=phase.x;
 vec3 haze=COLOR.rgb*(.51+.46*t+.72*n+.43*uv.y);
 vec3 fire=mix(vec3(2.35,.194,.006),vec3(6.4,3.13,1.07),smoothstep(.08,.8,1.-d)*heat);
 ALBEDO=mix(haze,fire,heat);
 float r=textureLod(ground,SCREEN_UV,.0).r;
 vec4 scene=INV_PROJECTION_MATRIX*vec4(SCREEN_UV*2.-1.,r,1.);
 float gap=VERTEX.z-scene.z/max(1e-5,scene.w);
 float edge=smoothstep(0.,min(.46,.217*width),gap);
 ALPHA=opacity*smoothstep(.09,.48,-VERTEX.z)*edge;
}
