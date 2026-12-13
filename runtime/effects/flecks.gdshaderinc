uniform float now;
uniform int kind=0;
varying float intensity;

// Local axes are wheel right, road normal, rear. A circular instance buffer
// retains birth times and initial velocity. CPU updates happen only on emit.
mat3 tumble(vec3 a,float angle){
 float c=cos(angle),s=sin(angle);
 mat3 skew=mat3(vec3(0.,a.z,-a.y),vec3(-a.z,0.,a.x),vec3(a.y,-a.x,0.));
 return mat3(1.)+s*skew+(1.-c)*skew*skew;
}
void vertex(){
 float t=now-INSTANCE_CUSTOM.a;
 float span=COLOR.a;
 float q=t/max(.002,span);
 vec3 v=INSTANCE_CUSTOM.xyz;
 float diameter=length(MODEL_MATRIX[0].xyz);
 float band=fract(v.y*37.07+v.x*5.8);
 float air=kind==2?2.6:.67;
 vec3 dx=v*((1.-exp(-t*air))/air);
 float g=kind==2?8.45:14.2;
 dx.y=t*(v.y-.5*g*t);
 float scale=1.-smoothstep(.52,1.,q);
 if(t<0. || q>=1. || dx.y<-.09){
  VERTEX=vec3(0.);
 }else{
  mat3 rot;
  if(kind==0){
   vec3 tangent=normalize((v-vec3(0.,g*t,0.))*vec3(1.,1.,.77));
   vec3 cross_axis=normalize(cross(vec3(.0,.0,1.),tangent));
   rot=mat3(cross_axis,tangent,cross(cross_axis,tangent));
   float anisotropy=1.27+1.71*band;
   VERTEX.y*=anisotropy;
   NORMAL.y/=anisotropy;
  }else{
   vec3 axis=normalize(vec3(.79+band,sin(band*61.4),cos(band*44.82)));
   rot=tumble(axis,band*6.283+t*(12.+7.*band));
   if(kind==2)dx+=vec3(.16,.091,.13)*sin(14.*t+v.x)*t;
  }
  VERTEX=rot*VERTEX*scale+dx/diameter;
  NORMAL=normalize(rot*NORMAL);
 }
 intensity=band;
}
