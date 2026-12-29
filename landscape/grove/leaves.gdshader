shader_type spatial;
render_mode cull_disabled,diffuse_lambert_wrap,specular_schlick_ggx;
uniform sampler2D atlas : source_color,filter_linear_mipmap_anisotropic,repeat_disable;
#if CURRENT_RENDERER == RENDERER_MOBILE
#include "res://landscape/grove/lighting.gdshaderinc"
#endif
#include "res://landscape/grove/season.gdshaderinc"
#include "res://landscape/snowline.gdshaderinc"
uniform int kind;
uniform float clip_level=.32;
varying vec3 tint;
varying vec2 season;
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
    season=vec2(0.);
    if(kind==5){
        float winter=snowline(tree);
        float sky=clamp(.52+1.27*n.y+.32*(p.y-tree.y)/13.,.0,1.);
        float gust_line=sin(p.y*1.67+.39*p.x+.24*p.z)+.48*sin(p.z*2.6+p.y*.39);
        season.x=winter*clamp(.10+sky*.51+.29*gust_line,0.,1.);
    }
    if(kind==0 || kind==1 || kind==4){
        float variation=fract(dot(tree.xz,vec2(.3317,.4791)));
        float tip_colour=clamp(.59+tip*.41+variation*.43,.0,1.);
        vec2 zone=woodland_colour(tree);
        season=smoothstep(vec2(.05),vec2(.885),zone*tip_colour)*(kind==1?.72:1.);
    }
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
        float cap=smoothstep(.38,.83,season.x+leaf.g*.85-.08);
        vec3 rime=vec3(.36,.48,.581)*(.74+leaf.g+.3*tint.r);
        ALBEDO=mix(ALBEDO,rime,cap);
        BACKLIGHT=ALBEDO*vec3(.36,.45,.39);
        ROUGHNESS=.84;
        SPECULAR=.18;
        AO=.63+.37*min(1.,tint.g);
    }else if(kind<4){
        vec3 hue=kind==0?vec3(1.14,1.39,1.20):kind==1?vec3(1.11,1.26,1.07):kind==2?vec3(.97,1.13,1.10):vec3(1.27,1.27,1.19);
        ALBEDO=pigment*hue;
        if(kind<2){
            float lightness=dot(pigment,vec3(.21,.74,.05));
            ALBEDO=mix(ALBEDO,vec3(2.71,1.244,.10)*lightness,season.x);
            ALBEDO=mix(ALBEDO,vec3(2.8,.663,.092)*lightness,season.y);
        }
        BACKLIGHT=ALBEDO*vec3(.925,.842,.471);
        ROUGHNESS=.75;
        SPECULAR=.22;
        AO=.76+.24*min(1.,tint.g);
    }else{
        ALBEDO=pigment*mix(vec3(1.),vec3(1.73,1.02,.41),season.x);
        ALBEDO*=mix(vec3(1.),vec3(1.91,.66,.29),season.y);
        ROUGHNESS=.72;
        SPECULAR=.19;
    }
#if CURRENT_RENDERER == RENDERER_MOBILE
    ROUGHNESS=grove_roughness(ROUGHNESS,NORMAL,VIEW);
#endif
}
