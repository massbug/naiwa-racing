shader_type spatial;
render_mode cull_disabled,diffuse_lambert_wrap;
varying vec3 facing;
void vertex(){
    vec3 p=MODEL_MATRIX[3].xyz;
    float wave=sin(TIME*1.55+.85*p.x+1.11*p.z)+.42*sin(TIME*2.45+p.z*.51+p.x*.47);
    float tip=COLOR.a*COLOR.a;
    VERTEX.x+=tip*(.04*wave+.009*sin(TIME*5.3+VERTEX.x*12.));
    VERTEX.z-=tip*(.016*wave);
    facing=mat3(VIEW_MATRIX)*(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
    NORMAL=normalize(facing);
    ALBEDO=COLOR.rgb*1.08;
    BACKLIGHT=ALBEDO*.51;
    SPECULAR=.14;
    ROUGHNESS=.925;
}
