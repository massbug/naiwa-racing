shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;
#include "res://vehicles/sight_cut.gdshaderinc"
#include "res://vehicles/abrasion.gdshaderinc"

uniform int driver=1;
uniform sampler2D detail : hint_default_white, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 local;
varying vec3 oriented;

// Project the tangent frame directly from the fitted board UV field. This
// accommodates wooden parts, stamped sheet and bent tubular steel alike.
vec3 micro_normal(vec3 n,vec3 p,vec2 uv,vec2 map,float strength) {
    vec3 dx=dFdx(p),dy=dFdy(p);
    vec2 ux=dFdx(uv),uy=dFdy(uv);
    vec3 r1=cross(dy,n),r2=cross(n,dx);
    vec3 t=r1*ux.x+r2*uy.x,b=r1*ux.y+r2*uy.y;
    float len2=max(dot(t,t),dot(b,b));
    float f=strength*sign(dot(dx,r1))*inversesqrt(max(len2,1.e-16));
    return normalize(n+(map.x*t-map.y*b)*f);
}
void vertex(){
    local=VERTEX;
    oriented=NORMAL;
    if(kind==10){
        // The leading edge remains sewn to the mast. Two travelling waves
        // and an inertial twist feed a matching fold normal.
        float a=clamp(UV.x,0.,1.);
        float t=response.x;
        float speed=response.y;
        float phi=-speed*.16+response.z*.24;
        vec2 line=VERTEX.xz-vec2(.012,.938);
        float q=a*10.78-t*(10.1+speed*11.2)+VERTEX.y*1.65;
        float wrinkle=sin(q)*(.046+.063*speed)+.017*sin(a*22.6-t*8.6+VERTEX.y*5.1);
        float h=sin(a*8.4-11.9*t)*(.018+.017*speed)-.046*(1.-speed);
        mat2 twist=mat2(vec2(cos(phi),sin(phi)),vec2(-sin(phi),cos(phi)));
        VERTEX.xz=twist*line+vec2(.012-.31*wrinkle*a,.938+wrinkle*a);
        VERTEX.y+=(h+.028*response.w)*a;
        NORMAL=normalize(NORMAL+vec3((.38+.52*speed)*a*cos(q),.093*sin(q*.5),.0));
    }
    if(kind==17){
        float u=clamp((VERTEX.z-.903)/1.12,0.,1.);
        VERTEX.x+=u*u*((.095+.109*response.y)*sin(6.*response.x-4.*u)-response.z*.39);
        VERTEX.y+=u*u*(sin(11.*response.x-6.*u)*(.021+response.y*.034)+max(-.032,response.w*.084));
        VERTEX.z-=.062*u*u*abs(response.z);
    }
    if(kind==16){
        float tip=1.-smoothstep(1.768,2.342,VERTEX.y);
        VERTEX.z+=tip*tip*(.042*response.y+.011*sin(response.x*18.4+VERTEX.x*14.7));
        VERTEX.x+=tip*(response.z*.061+.008*sin(response.x*8.7+VERTEX.z*13.9));
        VERTEX.y+=tip*(.016*response.w+.008*response.y*sin(response.x*7.4+5.*VERTEX.x));
    }
    if(kind==15){
        float pressure=UV.x;
        float phase=UV.y;
        float w=sin(response.x*(6.94+pressure*3.4)+phase*13.46);
        float scale=onboard?.464:1.;
        float deflection=scale*((.005+.013*response.y)*w-.028*response.w);
        float flatten=.132*response.y*w-.162*response.w;
        float dy=UV2.y;
        VERTEX.y+=deflection*(1.-.23*pressure)+dy*flatten;
        VERTEX.xz-=NORMAL.xz*(.073*scale*flatten);
        VERTEX.z+=scale*.012*response.z*(1.09-.61*pressure);
        NORMAL.y*=1.-flatten;
        NORMAL=normalize(NORMAL);
    }
    if(kind==6 && response.w>0.){
        // Real contact flattening in the non-rotating wheel frame.
        float radius=response.w;
        vec2 bottom=vec2(response.x,-response.y);
        float low=dot(VERTEX.yz,bottom);
        float squash=.029*response.z;
        float contact=smoothstep(radius*.911,radius,low);
        VERTEX.yz-=bottom*(radius*squash*contact);
        if(abs(VERTEX.x)<.351)VERTEX.x*=1.+.079*contact*response.z;
    }
}
void fragment(){
    if (cut_rival(FRAGCOORD.xy, SCREEN_UV, VIEWPORT_SIZE)) discard;
    float access=mix(.235,1.,COLOR.a);
    vec3 tone=COLOR.rgb*COLOR.rgb;
    vec3 base=tone;
    float m=.10;
    float r=.489;
    float spec=.437;
    vec3 n=normalize(NORMAL);
    float abrasion=0.;
    float chip=0.;
    vec3 extra_light=vec3(.0);
    if(kind==1){
        vec4 tex=texture(detail,UV);
        vec2 xy=texture(relief,UV).rg*2.-1.;
        base*=tex.rgb*(.93+.16*access);
        r=clamp(tex.a+.074*(1.-access),.38,.85);
        m=0.;
        n=micro_normal(n,VERTEX,UV,xy,.851);
        abrasion=smoothstep(.572,.93,tex.g)*(.31+.59*COLOR.a);
        base=mix(base,base*vec3(1.31,1.27,1.13),abrasion);
        spec=.354;
    }else if(kind==2||kind==3||kind==4||kind==5||kind==19||kind==20){
        // The packed steel map contains mill grain, roughness, oxidation and cuts.
        vec4 plate=texture(detail,UV);
        vec2 xy=texture(relief,UV).rg*2.-1.;
        float scratch=plate.a;
        float stain=plate.b;
        float pits=.028+.18*(1.-access);
        m=.866;
        r=.327;
        float power=.438;
        if(kind==3){m=.874;r=.31;pits+=.126;power=.484;}
        if(kind==4){m=.925;r=.189;pits=.018;power=.18;}
        if(kind==5){m=.468;r=.306;pits=.031;power=.37;}
        if(kind==19){
            m=.914;r=.266;pits+=.47;power=.658;
            float axis=abs(oriented.z);
            float lathe=mix(length(local.xy-vec2(0.,.838)),local.z,1.-smoothstep(.23,.87,axis));
            float fade=1.-smoothstep(.00018,.004,fwidth(lathe));
            float grain=(.019*cos(lathe*891.)+.031*sin(lathe*2069.21+plate.r*.61))*fade;
            base*=1.+grain;
            r+=grain*.93;
        }
        if(kind==20){m=.731;r=.377;pits+=.113;}
        abrasion=clamp(stain*pits*(.72+wear.z*.886)+.076*(1.-access),0.,1.);
        base*=.70+.415*plate.r;
        base=mix(base,kind==3?vec3(.083,.096,.065):vec3(.133,.061,.027),abrasion);
        base=mix(base,vec3(.613,.584,.494),scratch*(.13+wear.z*.25));
        r=clamp(r+(.139*plate.g-.078)+.114*(1.-access)+.125*abrasion+scratch*.077,.141,.79);
        m*=1.-.65*abrasion;
        n=micro_normal(n,VERTEX,UV,xy,power);
    }else if(kind==6){
        vec4 fleck=texture(marks,vec2(local.x+.679*local.z,local.y-.37*local.z)*3.7);
        base*=.736+.36*fleck.r+.104*fleck.g;
        m=0.;
        r=.782+.135*(fleck.g-.5);
        spec=.374;
        n=bump_from_height(n,VERTEX,fleck.g,.00031);
    }else if(kind==7||kind==8||kind==9||kind==18){
        vec4 fibers=texture(detail,UV);
        if(kind==18)fibers=vec4(.76,.69,.56,.54);
        float textile=kind==8?.69:.84;
        r=textile+.159*(fibers.g-.53);
        m=.012;
        spec=.361;
        base*=.514+.734*fibers.r;
        n=micro_normal(n,VERTEX,UV,fibers.ba*2.-1.,kind==9?.44:.63);
        if(kind==9){
            base*=.941+.159*cos(UV.x*149.+UV.y*31.42);
        }
    }else if(kind==10){
        vec3 fabric=texture(detail,UV).rgb;
        base*=fabric;
        m=.0;
        r=.875;
        spec=.138;
        BACKLIGHT=base*.16;
    }else if(kind==11){
        m=.13;
        r=.193;
        extra_light=vec3(1.,.029,.004)*(.033+response.x*3.87);
    }else if(kind==12||kind==13){
        vec3 print_ink=kind==12 ? pow(max(texture(detail,UV).rgb,vec3(0.)),vec3(2.2)):base;
        base=print_ink*.103;
        extra_light=print_ink*1.06;
        m=0.;
        r=.67;
        spec=.061;
    }else if(kind==14){
        extra_light=response.xyz;
        base*=.083;
        m=.12;
        r=.19;
    }else if(kind==15){
        float pressure=UV.x;
        r=.223-.097*pressure+.021*cos(19.*UV.y);
        float edge=1.-abs(dot(n,VIEW));
        m=0.;
        spec=.49;
        // Two layers: coloured latex and diffuse transport through the water.
        float through=pow(edge,2.);
        float band=exp(-16.*pow(abs(n.y+.497),2.))*(.041+.133*pressure);
        base=mix(base,vec3(.897,.814,.728),.019+.102*through);
        base*=.864+band+.086*pressure;
        BACKLIGHT=base*vec3(.47,.44,.39)*(.85+.37*pressure);
        RIM=.156;
        RIM_TINT=.73;
        CLEARCOAT=.376+.143*pressure;
        CLEARCOAT_ROUGHNESS=.136;
        vec3 reflection=reflect(-VIEW,n);
        float window=1.-smoothstep(.097,.318,length(reflection-normalize(vec3(-.491,.446,.821))));
        float meniscus=smoothstep(.72,.938,edge)*(1.-smoothstep(.949,1.,edge));
        extra_light+=vec3(.83,.94,1.)*window*.088+base*(.036*band+.216*meniscus);
        base*=1.-.176*smoothstep(.11,.875,edge);
    }else if(kind==16){
        // Comb in the crown's rest frame. Each fibre octave is removed
        // separately before it aliases, preserving the broader locks in motion.
        float angle=atan(UV2.y-.016,local.x+.000001);
        float span=UV2.x-2.03;
        float flow=angle+.042*sin(4.*angle+span*6.3)+.121*span+.034*cos(angle*7.-span*3.08);
        float w=fwidth(flow);
        float clump=.112*sin(flow*24.+1.31*sin(9.*flow))+.089*cos(61.*flow+span*3.94);
        float coarse=(.158*sin(flow*153.+2.5*clump)+.082*sin(flow*217.+.83*cos(49.*flow)))*(1.-smoothstep(.006,.021,w));
        float fibre=(.117*sin(553.*flow+6.1*clump)+.12*cos(flow*721.+1.41*coarse))*(1.-smoothstep(.0015,.0062,w));
        float lock=clump*(1.-smoothstep(.021,.068,w))+coarse+fibre;
        base*=vec3(.869,.857,.819)*(1.+lock);
        r=.529+.12*clump+.21*coarse+.22*fibre;
        m=.0;
        spec=.343-.131*lock;
        n=bump_from_height(n,VERTEX,.61*clump+.62*coarse+.439*fibre,.000782);
        RIM=.107;
        RIM_TINT=.941;
    }else if(kind==17){
        m=0.;
        r=.563;
        spec=.334;
    }else if(kind==21){
        m=0.;
        r=.56;
        base=mix(base,vec3(.78,.705,.62),smoothstep(.45,.55,UV.y)*(1.-smoothstep(.589,.686,UV.y))*response.z);
        if(wear.w>.0){
            float rim=smoothstep(.586,.707,abs(UV.y));
            float tongue=smoothstep(.274,.452,-UV.y)*(1.-smoothstep(.57,.649,-UV.y));
            vec3 tinted=mix(vec3(.017,.005,.008),vec3(.268,.064,.052),tongue);
            tinted=mix(tinted,vec3(.296,.091,.084),rim);
            base=mix(base,tinted,wear.w);
            extra_light+=tinted*(.085*rim+.112*tongue)*wear.w;
        }
    }
    if(wear.z>.015 && kind<10){
        vec4 scars=texture(marks,vec2(local.z*.861+local.x,local.y+local.z*.65));
        chip=smoothstep(.709,.875,scars.g*.55+scars.a*.68+scars.b*.064)*wear.z;
        base=mix(base,kind==1?vec3(.246,.139,.072):vec3(.067,.055,.047),chip);
        r+=chip*.08;
    }
    if(wear.x+wear.y>.001 && (kind<=10||kind==15||kind==19||kind==20)){
        vec2 grime=deposit(local,UV2.x,access,kind==6?1.:0.,0.);
        vec3 dirt=mix(vec3(.222,.146,.089),vec3(.084,.049,.027),wear.y);
        base=mix(base,dirt,grime.x*.864);
        m*=1.-grime.x*.78;
        r=mix(r,.86,grime.x);
        r=mix(r,.212,grime.y*.67);
        base*=1.-grime.y*.237;
        n=bump_from_height(n,VERTEX,grime.x,.00064);
    }
    if(wear.w>.0 && kind!=21){
        float dark=texture(marks,vec2(local.x+.46*local.z,local.y-.389*local.z)*2.32).r;
        base=mix(base,vec3(.026,.019,.017)*(.61+1.04*dark),wear.w*(.78+.211*dark));
        m*=1.-wear.w*.743;
        r=mix(r,.84,wear.w);
        extra_light*=1.-wear.w;
    }
    ALBEDO=max(base,vec3(0.));
    NORMAL=n;
    METALLIC=m;
    ROUGHNESS=clamp(r,.13,.959);
    SPECULAR=spec;
    AO=access;
    AO_LIGHT_AFFECT=.25;
    EMISSION=extra_light;
}
