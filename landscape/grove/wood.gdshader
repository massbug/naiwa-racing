shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Contact, growth and occlusion are baked in the mesh's own coordinates.
// Tangent frames are recovered from the actual UVs, even on curved roots.
uniform sampler2D color_map : source_color,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D normal_map : hint_normal,filter_linear_mipmap_anisotropic,repeat_enable;
uniform sampler2D lichen : source_color,filter_linear_mipmap,repeat_enable;
uniform sampler2D lichen_normal : hint_normal,filter_linear_mipmap,repeat_enable;
#include "res://landscape/snowline.gdshaderinc"
#if CURRENT_RENDERER == RENDERER_MOBILE
#include "res://landscape/grove/lighting.gdshaderinc"
#endif
uniform bool alpine=false;
uniform int kind;
uniform bool fine=true;
varying vec3 wpos;
varying vec3 wnorm;
void vertex() {
    // Root tips follow the mesh under *this* tree, including banks where
    // the gradient reverses. The four samples are relative world heights.
    if(kind==5){
        float u=clamp(VERTEX.x,0.,1.)*4.;
        vec4 h=INSTANCE_CUSTOM;
        vec4 f=clamp(u-vec4(0.,1.,2.,3.),0.,1.);
        vec4 diff=h-vec4(0.,h.xyz);
        VERTEX.y+=dot(diff,f);
        float derivative=dot(diff,1.-clamp(abs(u-vec4(.5,1.5,2.5,3.5)),0.,1.));
        NORMAL.x-=4.*derivative*NORMAL.y;
    }
    wpos=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
    wnorm=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
vec3 cotangent(vec3 n,vec3 p,vec2 uv,vec2 gradient,float amount) {
    vec3 a=cross(dFdy(p),n);
    vec3 b=cross(n,dFdx(p));
    vec2 dx=dFdx(uv);
    vec2 dy=dFdy(uv);
    vec3 t=a*dx.x+b*dy.x;
    vec3 s=a*dx.y+b*dy.y;
    float inv=inversesqrt(max(1.e-15,max(dot(t,t),dot(s,s))));
    return normalize(n+amount*inv*(gradient.x*t-gradient.y*s));
}
void fragment() {
    vec3 base=texture(color_map,UV).rgb;
    vec2 relief=texture(normal_map,UV).rg*2.-1.;
    float power=.76;
    float height=COLOR.a;
    float wet=0.;
    vec3 c=COLOR.rgb*2.;
    vec2 st=vec2(wpos.x*.67+wpos.z*.57,wpos.y*-.83+wpos.z*.21);
    vec3 rock=texture(lichen,st*.518).rgb;
    float value=rock.r*.35+rock.g*.65;
    float pockets=smoothstep(.065,.34,value+.047*wnorm.y+.042*(wnorm.x+.5*wnorm.z));
    if(kind<2||kind==5) {
        // Interleave weathered seams and local colonies of damp bryophytes.
        float slope=smoothstep(-.31,.63,wnorm.y);
        float moss=smoothstep(.3,.95,pockets*.93+height*.57+.12*slope-.14*base.r)*(.1+.9*height);
        vec3 wet_bark=base*(kind==1?vec3(2.17,2.13,2.10):vec3(1.36,1.32,1.29));
        vec3 spores=(rock*.23+wet_bark*.78)*vec3(.84,1.36,.43);
        base=mix(wet_bark,spores,moss*.83);
        wet=moss*.66+height*.26;
        power=1.04;
    } else if(kind==2) {
        float moss=smoothstep(.31,.93,pockets+.42*height)*(.17+.83*height);
        vec3 spores=vec3(.68,1.03,.4)*(.42*rock+.56*base);
        base=mix(base,spores,moss*.78);
        wet=.32+.48*moss;
        power=.91;
    } else {
        base*=1.31;
        wet=height*.62;
    }
    vec3 surface=cotangent(normalize(NORMAL),VERTEX,UV,relief,power);
    if(fine){
        // Micro-relief changes from fissures in the bark to soft lichen on
        // wet caps. Each layer uses its own UV derivative frame.
        vec2 pores=texture(normal_map,UV*3.75).rg*2.-1.;
        vec2 cap=texture(lichen_normal,st*.518).rg*2.-1.;
        float close=1.-smoothstep(4.,16.,length(VERTEX));
        surface=cotangent(surface,VERTEX,UV,pores,.24*close*(1.-wet*.46));
        surface=cotangent(surface,VERTEX,st,cap,.57*close*wet);
    }
    NORMAL=surface;
    ALBEDO=base*c;
    if(alpine && kind==2){
        float snow=snowline(wpos)*smoothstep(.37,.82,wnorm.y+.64*(value-.07)+.157*relief.g);
        ALBEDO=mix(ALBEDO,vec3(.419,.51,.619)*(.78+.54*c.g+.52*value),snow);
        NORMAL=normalize(mix(surface,mat3(VIEW_MATRIX)*wnorm,snow*.58));
    }
    ROUGHNESS=clamp(.895+.20*(value-.07)-wet*.22,.46,.98);
#if CURRENT_RENDERER == RENDERER_MOBILE
    if(kind==2) ROUGHNESS=grove_roughness(ROUGHNESS,NORMAL,VIEW);
#endif
    SPECULAR=.25+wet*.1;
    AO=clamp(.72+.28*c.g,.57,1.);
    AO_LIGHT_AFFECT=.17;
}
