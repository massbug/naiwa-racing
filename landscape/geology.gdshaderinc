// Tangent frame from the actual UV gradients. Route meshes have no tangents.
// Normal maps store OpenGL xy and linear scan elevation in b.
vec3 detail_normal(vec3 n,vec3 p,vec2 uv,vec2 nm,float strength) {
 vec3 a=dFdx(p), b=dFdy(p);
 vec2 du=dFdx(uv),dv=dFdy(uv);
 vec3 s1=cross(b,n),s2=cross(n,a);
 vec3 tangent=s1*du.x+s2*dv.x;
 vec3 binormal=s1*du.y+s2*dv.y;
 float scale=inversesqrt(max(max(dot(tangent,tangent),dot(binormal,binormal)),1e-18));
 return normalize(n+strength*scale*(nm.x*tangent-nm.y*binormal));
}
vec3 surface_bump(vec3 n,vec3 p,float h,float strength) {
 vec3 a=dFdx(p),b=dFdy(p);
 vec3 u=cross(b,n),v=cross(n,a);
 float det=dot(a,u);
 vec3 g=sign(det)*strength*(dFdx(h)*u+dFdy(h)*v);
 return normalize(n-g/max(1.e-8,abs(det)));
}
vec2 field_uv(vec2 meters) {
 meters+=vec2(.31*sin(meters.y*.049)+.226*cos(meters.y*.132),.87*sin(.082*meters.y));
 return vec2(.5,0.)+meters/vec2(12.8,204.8);
}
vec2 local_ao_uv(vec2 meters){
 return vec2(.5+meters.x/64.,(meters.y+128.)/2688.);
}
float luma(vec3 c){return dot(c,vec3(.2126,.7152,.0722));}
