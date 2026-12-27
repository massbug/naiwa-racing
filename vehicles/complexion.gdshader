shader_type spatial;
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx, sss_mode_skin;
#else
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
varying vec4 pigment;
#endif
#include "res://vehicles/sight_cut.gdshaderinc"
#include "res://vehicles/abrasion.gdshaderinc"
instance uniform vec4 features=vec4(.154,2.079,.060,1.);
varying vec3 place;
void vertex(){
#if CURRENT_RENDERER != RENDERER_FORWARD_PLUS
    pigment=vec4(COLOR.rgb*COLOR.rgb,COLOR.a);
#endif
    place=VERTEX;
    if(kind==3){
        float tip=smoothstep(1.912,2.368,VERTEX.y);
        float bend=smoothstep(.26,.61,abs(VERTEX.x));
        float lag=(.62*tip+.38*bend);
        float wave=sin(response.x*12.4+VERTEX.x*5.4-tip*1.31);
        float follow=lag*lag*(.127*response.y+.029*wave*response.y+.051*response.w);
        VERTEX.z+=follow;
        VERTEX.x+=lag*(response.z*.067+.021*wave);
        VERTEX.y+=lag*(.022*wave-.022*response.y+.029*response.w);
        NORMAL.xy-=NORMAL.z*vec2(.68*follow*sign(VERTEX.x),1.76*follow);
        NORMAL=normalize(NORMAL);
    }
}
void fragment(){
    if (cut_rival(FRAGCOORD.xy, SCREEN_UV, VIEWPORT_SIZE)) discard;
#if CURRENT_RENDERER != RENDERER_FORWARD_PLUS
    // Keep the painted mesh colours on mobile without the screen-space skin pass.
    vec3 q=vec3(kind==0?UV.x:place.x,UV2);
    vec2 coords=vec2(q.x+.517*q.z,q.y+.227*q.z);
    vec3 grain=texture(marks,coords*1.338).rgb;
    float access=mix(.31,1.,pigment.a);
    vec3 base=pigment.rgb*(.94+.12*grain.g);
    if(wear.x+wear.y>.001){
        vec2 grime=deposit(q,UV2.x,access,0.,1.);
        base=mix(base,mix(vec3(.213,.134,.076),vec3(.078,.041,.019),wear.y),grime.x);
    }
    base=mix(base,vec3(.046,.038,.035),wear.w*(.68+.31*grain.r));
    ALBEDO=base;
    ROUGHNESS=.56+.12*grain.b;
    SPECULAR=.25;
    AO=access;
    AO_LIGHT_AFFECT=.318;
    RIM=.065;
    RIM_TINT=.79;
#else
    float access=mix(.31,1.,COLOR.a);
    vec3 base=COLOR.rgb*COLOR.rgb;
    // Rest projection prevents the skin grain from shimmering during motion.
    vec3 q=vec3(kind==0?UV.x:place.x,UV2);
    vec2 a=vec2(q.x+.517*q.z,q.y+.227*q.z);
    vec2 b=vec2(q.z-.362*q.y,q.x+.663*q.y);
    vec4 tissue=texture(marks,1.338*a);
    vec4 grain=texture(marks,3.578*b);
    // Mesoscopic variation survives rides. Pore relief disappears with distance
    // through trilinear filtering and never alters the character's silhouette.
    vec3 pores=texture(marks,6.035*(a+.21*b)+vec2(.371,.317)).rgb;
    float roughness=.599+.137*(tissue.x-.5)+.159*(grain.g-.5)+.126*(pores.b-.5);
    float warmth=(tissue.r-.5)*.222+(grain.b-.5)*.173;
    base*=vec3(1.+.741*warmth,1.-.801*warmth,1.-.456*warmth);
    base*=.908+.071*grain.g+.059*tissue.g+.045*pores.g;
    float scatter=.139;
    float spec=.262;
    float depth=.051;
    vec3 n=normalize(NORMAL);
    n=bump_from_height(n,VERTEX,tissue.g*.57+grain.g*.29+pores.g*.14,.000319);
    if(kind==0||kind==1){
        // The two sockets follow the neutral sculpt, even when the neck turns.
        vec2 orbit=vec2(abs(q.x)-features.x,q.y-features.y)/max(.048,features.z);
        if(kind==1)orbit.x=sign(q.x)*UV.x*(1.+.319*UV.y);
        float face=1.-smoothstep(-.25,-.048,q.z);
        float eye=length(orbit*vec2(1.,1.114));
        float socket=(1.-smoothstep(1.023,1.635,eye))*face;
        float rim=(1.-smoothstep(.91,1.157,eye))*face;
        float flush=exp(-dot((orbit-vec2(.36,-1.66))*vec2(.64,.856),(orbit-vec2(.36,-1.66))*vec2(.64,.856)))*face;
        float tissue_tone=flush*(.82+.32*tissue.b+.197*(grain.r-.5));
        // Capillary colour gathers below the orbit. The soft fold and tear rim
        // get separate roughness so highlights roll over the face naturally.
        base*=vec3(1.+.053*tissue_tone,1.-.231*tissue_tone,1.-.159*tissue_tone);
        base*=vec3(1.-.076*socket,1.-.183*socket,1.-.136*socket);
        access*=1.-.365*rim-.114*socket;
        roughness+=.043*socket-.061*tissue_tone-.067*rim;
        spec+=.016*tissue_tone+.065*rim;
        scatter+=.047*tissue_tone;
        float freckle=smoothstep(.724,.851,grain.b+.058*(pores.g-.5)+.051*(tissue.g-.5))*flush;
        base*=vec3(1.-.069*freckle,1.-.163*freckle,1.-.162*freckle);
    }
    if(kind==1){
        float lid=1.-smoothstep(.026,.171,UV.y);
        roughness-=.15*lid;
        spec+=.077*lid;
        scatter=mix(scatter,.064,lid);
    }
    if(kind==2){
        float leather=1.-smoothstep(.13,.278,base.r);
        spec=mix(.291,.352,leather);
        roughness+=.083*leather;
        scatter*=1.-leather;
    }
    if(kind==3){
        scatter=.115;
        depth=.091;
        roughness+=.062;
    }
    if(wear.x+wear.y>.001){
        vec2 grime=deposit(q,UV2.x,access,0.,1.);
        base=mix(base,mix(vec3(.213,.134,.076),vec3(.078,.041,.019),wear.y),grime.x);
        roughness+=grime.x*.11-grime.y*.233;
        scatter*=1.-grime.x;
    }
    if(wear.w>.0001){
        // Carbon settles on outward-facing surfaces. A sheltered patch of
        // colour remains around the muzzle, between the arms and on the toes.
        vec2 side=vec2(.497*q.y+.24*q.x-q.z,q.x-.38*q.y);
        vec2 drift=(grain.br-.5)*.019+(tissue.ar-.5)*.029;
        vec4 ash1=texture(marks,a*.477+vec2(.578,.089)+drift);
        vec4 ash2=texture(marks,side*.515+vec2(.712,.364)-drift.yx);
        vec4 ash=mix(ash1,ash2,.32+.21*smoothstep(.28,.659,abs(q.x)));
        vec4 flakes=texture(marks,b*1.83+vec2(.167,.236));
        float wisps=.68*ash.r+.163*ash.a+.117*flakes.b+.044*tissue.b;
        float noise=.139*(flakes.r-.5)+.153*(grain.r-.5)+.087*(tissue.r-.5);
        float plume=smoothstep(.371,.784,wisps+noise);
        float forward=1.-smoothstep(-.286,-.117,q.z);
        vec2 muzzle=vec2(q.x/.156,(q.y-1.961+.021*q.x)/.084);
        vec2 breast=vec2((q.x+.061)/.318,(q.y-1.139-.362*q.x)/.43);
        float soft=forward*(1.-smoothstep(.329,1.19,length(muzzle)+1.42*noise));
        float warm=forward*(1.-smoothstep(.164,1.211,length(breast)+1.83*noise));
        float shelter=.307*soft+.186*warm;
        float gaps=smoothstep(.513,.836,wisps+1.337*noise);
        float exposed=.011+.061*plume+.29*gaps+shelter*(.66+.72*ash.r);
        float soot=wear.w*clamp(1.-exposed,.412,.997);
        vec3 coal=mix(vec3(.023,.020,.021),vec3(.092,.069,.064),clamp(.157+.69*ash.b+.24*flakes.b,0.,1.));
        coal*=.73+.27*grain.g+.216*tissue.r;
        base*=mix(vec3(1.),vec3(1.,.556,.663),warm*wear.w);
        base=mix(base,coal,soot);
        roughness=mix(roughness,.849,soot);
        spec*=1.-.47*soot;
        scatter*=1.-.86*soot;
    }
    ALBEDO=max(base,vec3(0.));
    float soft_rim=pow(1.-max(0.,dot(NORMAL,VIEW)),2.8);
    EMISSION=ALBEDO*access*(.078+.16*soft_rim) + vec3(.023,.035,.045)*soft_rim;
    NORMAL=n;
    ROUGHNESS=clamp(roughness,.287,.935);
    SPECULAR=spec;
    METALLIC=0.;
    AO=access;
    AO_LIGHT_AFFECT=.318;
    SSS_STRENGTH=scatter;
    SSS_TRANSMITTANCE_COLOR=vec4(base*vec3(1.,.452,.268),scatter*.79);
    SSS_TRANSMITTANCE_DEPTH=depth;
    SSS_TRANSMITTANCE_BOOST=.11;
    RIM=.078*(1.-.67*wear.w);
    RIM_TINT=.79;
#endif
}
