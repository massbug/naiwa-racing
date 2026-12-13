shader_type spatial;
render_mode cull_disabled,diffuse_lambert_wrap,specular_schlick_ggx;
uniform sampler2D atlas : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
uniform int kind;
uniform float clip_level=.32;
varying vec3 tint;
varying vec3 facing;
varying float distance_m;
void vertex() {
    vec3 tree=MODEL_MATRIX[3].xyz;
    vec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
    float phase=p.x*.391+p.z*.253+tree.z*.57;
    float front=sin(TIME*.82+phase*.59);
    float gust=sin(TIME*1.57+phase)*.61+front*.39;
    float flutter=sin(4.13*TIME+dot(p.xz,vec2(3.15,3.47))+.75*p.y);
    float tip=COLOR.a;
    if(kind!=4){
        float ripple=(kind==0?.065:kind==1?.031:.013)*tip;
        VERTEX.x+=ripple*(gust+.22*flutter);
        VERTEX.y+=ripple*(.28*gust+.17*flutter);
        VERTEX.z+=ripple*(.46*gust+.11*flutter);
    }
    vec3 n=normalize(MODEL_NORMAL_MATRIX*NORMAL);
    facing=mat3(VIEW_MATRIX)*n;
    distance_m=distance(MAIN_CAM_INV_VIEW_MATRIX[3].xyz,p);
    tint=COLOR.rgb*2.;
}
void fragment() {
    vec4 leaf=texture(atlas,UV);
    float aperture=clip_level;
    // Compensate alpha coverage at the far silhouette only. The leaf
    // springs retain their negative space at driving distances.
    if(kind==0)aperture-=.113*smoothstep(21.,87.,distance_m);
    if(kind==5)aperture-=.133*smoothstep(62.,240.,distance_m);
    if(kind==2)aperture-=.12*smoothstep(13.,39.,distance_m);
    ALPHA=leaf.a;
    ALPHA_SCISSOR_THRESHOLD=aperture;
    // Normals describe each spray, independent of the camera.
    NORMAL=normalize(facing);
    vec3 pigment=leaf.rgb*tint;
    if(kind==5){
        ALBEDO=pigment*vec3(.81,.92,1.18);
        BACKLIGHT=ALBEDO*vec3(.36,.45,.39);
        ROUGHNESS=.84;
        SPECULAR=.18;
        AO=.63+.37*min(1.,tint.g);
    }else if(kind<4){
        vec3 hue=kind==0?vec3(1.14,1.39,1.20):kind==1?vec3(1.11,1.26,1.07):kind==2?vec3(.97,1.13,1.10):vec3(1.27,1.27,1.19);
        ALBEDO=pigment*hue;
        BACKLIGHT=ALBEDO*vec3(.82,.81,.46);
        ROUGHNESS=.75;
        SPECULAR=.22;
        AO=.76+.24*min(1.,tint.g);
    }else{
        ALBEDO=pigment;
        ROUGHNESS=.72;
        SPECULAR=.19;
    }
}
