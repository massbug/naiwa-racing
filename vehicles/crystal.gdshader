shader_type spatial;
render_mode blend_mix, cull_disabled,depth_draw_never,specular_schlick_ggx;
#include "res://vehicles/sight_cut.gdshaderinc"
uniform bool instrument=false;
void fragment(){
    if (cut_rival(FRAGCOORD.xy, SCREEN_UV, VIEWPORT_SIZE)) discard;
    vec3 n=normalize(NORMAL);
    float ndv=max(0.,dot(VIEW,n));
    float edge=pow(1.-ndv,4.);
    vec3 mirrored=reflect(-VIEW,n);
    vec3 scenery=mat3(INV_VIEW_MATRIX)*mirrored;
    // The large reflection follows the sky, while a thin catchlight keeps
    // the curved tear film legible below the canopy. The direct glint and
    // the local specular environment are evaluated by Forward+.
    vec3 softbox=normalize(vec3(-.389,.562,.766));
    vec3 d=mirrored-softbox;
    float flash=1.-smoothstep(.054,.157,length(d*vec3(.853,1.19,1.)));
    flash+=.065*(1.-smoothstep(.046,.129,length(mirrored-normalize(vec3(-.069,.576,.812)))));
    float sky=smoothstep(.28,.67,scenery.y);
    float horizon=(1.-smoothstep(.032,.152,abs(scenery.y-.229)))*smoothstep(-.31,.87,mirrored.y);
    float gloss=.052*sky+.023*horizon;
    ALBEDO=vec3(.022,.029,.032);
    ROUGHNESS=instrument?.136:.087;
    SPECULAR=instrument?.612:.518;
    METALLIC=0.;
    ALPHA=instrument?.083:clamp(.171+.343*edge+.615*flash+sky*.118,.04,.93);
    EMISSION=instrument?vec3(.0):vec3(1.066,1.041,.985)*2.817*flash+vec3(.596,.759,1.)*gloss;
}
