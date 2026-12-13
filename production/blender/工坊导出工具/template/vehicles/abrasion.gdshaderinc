// Shared slot order across the two opaque material families.
// wear = accumulated dust, fresh spray, structural damage, soot.
// response is specific to each independent moving mesh.
instance uniform vec4 response = vec4(0.0);
instance uniform vec4 wear = vec4(0.0);
uniform sampler2D marks : filter_linear_mipmap, repeat_enable;
uniform bool onboard = false;
uniform int kind = 0;

vec3 bump_from_height(vec3 n, vec3 p, float h, float amount){
    vec3 dx=dFdx(p),dy=dFdy(p);
    vec3 a=cross(dy,n),b=cross(n,dx);
    float det=dot(dx,a);
    vec3 slope=(dFdx(h)*a+dFdy(h)*b)*(amount*sign(det))/max(abs(det),1e-9);
    return normalize(n-slope/max(1.,length(slope)*3.8));
}
vec2 deposit(vec3 p,float y,float access,float rubber,float skin){
    // Rest coordinates lock splash patterns to the chassis instead of the road.
    vec2 q=vec2(p.x+p.z*.617,p.y+p.z*.253);
    vec4 a=texture(marks,q*.918);
    vec4 b=texture(marks,q*2.13+vec2(.16,.86));
    float band=1.-smoothstep(.24,1.32,y+.18*(a.x-.5));
    float amount=clamp(wear.x*(.48+.46*band)+.42*wear.y,0.,1.);
    float height=onboard?.42:mix(band,1.,rubber);
    float coverage=height*(.33+.57*a.a+.13*b.r);
    float spot=smoothstep(.51,.696,coverage*amount+.28*b.g+.113*a.b);
    float spray=spot*(.32+.68*height);
    float haze=(.064+.29*height+.22*(1.-access))*a.r*amount;
    float dirt=clamp(haze+.87*spray,0.,.93);
    return vec2(dirt*(1.-.47*skin),wear.y*(.19+.81*height)*(.69*spot+.31*a.b));
}
