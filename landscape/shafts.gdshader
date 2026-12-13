shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_add, fog_disabled, shadows_disabled;
varying float intensity;
varying vec3 world;
void vertex(){
 vec3 foot=MODEL_MATRIX[3].xyz;
 vec3 sun=vec3(-.86,.77,-.37)/.77;
 vec3 width=normalize(cross(sun,CAMERA_POSITION_WORLD-foot));
 vec3 center=foot+sun*(1.-UV.y)*INSTANCE_CUSTOM.y;
 world=center+width*(UV.x-.5)*INSTANCE_CUSTOM.x;
 POSITION=PROJECTION_MATRIX*VIEW_MATRIX*vec4(world,1.);
 float end=distance(CAMERA_POSITION_WORLD,foot);
 intensity=INSTANCE_CUSTOM.z*(1.-smoothstep(28.,69.,end))*smoothstep(2.,9.,end);
}
void fragment(){
 float u=UV.x*2.-1.;
 float radial=pow(max(0.,1.-u*u),3.);
 float haze=radial*(.68+.32*smoothstep(.29,.57,UV.x)) *smoothstep(.0,.32,UV.y)*(1.-smoothstep(.66,1.,UV.y));
 ALBEDO=vec3(1.,.857,.555);
 ALPHA=intensity*haze*smoothstep(1.,6.,distance(CAMERA_POSITION_WORLD,world));
}
