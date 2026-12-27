shader_type spatial;
render_mode cull_disabled,diffuse_burley,specular_schlick_ggx;
#include "res://vehicles/sight_cut.gdshaderinc"
instance uniform vec4 response=vec4(0.);
uniform bool brown=false;
void fragment(){
    if (cut_rival(FRAGCOORD.xy, SCREEN_UV, VIEWPORT_SIZE)) discard;
    float side=UV.x>1.5?1.:-1.;
    vec2 xy=2.*vec2(UV.x-(side>0.?2.:0.),1.-UV.y)-1.;
    vec2 pupil=vec2(-.137*side,-.073)+response.xy;
    // Projection of a ray through a tear layer onto the recessed iris. The
    // derivatives recover the two local axes on the moving, skinned eyeball.
    vec3 d0=dFdx(VERTEX),d1=dFdy(VERTEX);
    vec2 t0=dFdx(xy),t1=dFdy(xy);
    float orient=sign(t0.x*t1.y-t0.y*t1.x);
    vec3 u=(t1.y*d0-t0.y*d1)*orient, v=(t0.x*d1-t1.x*d0)*orient;
    vec2 ray=vec2(dot(VIEW,u),dot(VIEW,v))/max(vec2(length(u),length(v)),vec2(.00000001));
    vec2 p=xy-pupil+ray*.065*(1.-smoothstep(.48,.952,length(xy)));
    if(brown)p=vec2(p.x*1.527,(p.y+.067)*1.119);
    float r=length(p);
    float a=atan(p.y,p.x+.000001);
    float blur=clamp(fwidth(r)*.61,.006,.118);
    float center=(brown?.471:.589)+.061*response.z;
    float fade=1.-smoothstep(.012,.081,blur);
    float seed=2.741*response.w+side*.417;
    float bend=sin(16.*a+seed)+.538*cos(27.*a+3.*r-seed);
    float fold=sin(32.*a+1.073*bend-4.32*r+seed);
    float flare=cos(71.*a-5.618*r+bend*1.417);
    float detail=.23*fold+.163*flare+.187*sin(a*117.+3.1*bend-12.3*r);
    float rim=smoothstep(.59,.876,r);
    float limbus=brown?r:length(xy-.326*pupil);
    float band=smoothstep(center-.019,.812,r);
    vec3 middle=vec3(.087,.229,.131);
    if(response.w<.5) middle=vec3(.126,.169,.067);
    else if(response.w>3.5)middle=vec3(.174,.222,.081);
    else if(response.w>1.5)middle=vec3(.089,.174,.098);
    if(brown) middle=vec3(.284,.101,.031);
    vec3 amber=brown?vec3(.238,.072,.021):vec3(.254,.195,.053);
    vec3 iris=mix(vec3(.009,.033,.018),middle,band);
    float collar=1.-smoothstep(.026,.114,abs(r-center-.081-.017*bend-.017*fold*fade));
    iris=mix(iris,amber,collar*(.391+.212*fold*fade));
    iris*=clamp((1.+fade*detail)*(1.-.561*xy.y)*(1.-.158*rim),.279,2.08);
    iris=mix(iris,vec3(.012,.013,.008),1.-smoothstep(center-.062,center+.061,r));
    vec3 eye=mix(vec3(.0013,.0017,.0025),iris,smoothstep(center-blur,center+blur,r));
    eye=mix(eye,vec3(.010,.018,.014),smoothstep(.787-blur,.886+blur,limbus));
    vec3 ring=brown?vec3(.756,.671,.592):vec3(.265,.297,.182);
    eye=mix(eye,ring,smoothstep(.917-blur,.973+blur,limbus));
    float hood=.585*smoothstep(.13,.909,xy.y)+.26*smoothstep(.837,1.,length(xy));
    eye*=1.-hood;
    ALBEDO=eye;
    EMISSION=eye*.017;
    METALLIC=0.;
    SPECULAR=.036;
    ROUGHNESS=.53;
    AO=1.-.35*hood;
}
