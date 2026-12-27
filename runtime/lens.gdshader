shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen : hint_screen_texture,filter_linear,repeat_disable;
// Fallback for devices without velocity textures. The normal Forward+ path
// composites motion on the linear scene buffer and passes flow=0 here.
uniform vec2 flow=vec2(0.);
uniform vec2 center=vec2(.5,.46);
uniform float cockpit=0.;
uniform float impulse=0.;
uniform float recovery=0.;
void fragment(){
 vec2 p=SCREEN_UV;
 vec3 c=textureLod(screen,p,0.).rgb;
 if(recovery>.001){
  // Restore only in-range microcontrast after bilinear upscaling. Bound
  // the residual with the four-neighbour envelope to avoid outline halos.
  vec2 px=SCREEN_PIXEL_SIZE;
  vec3 a=textureLod(screen,p+vec2(px.x,0.),0.).rgb;
  vec3 b=textureLod(screen,p-vec2(px.x,0.),0.).rgb;
  vec3 d=textureLod(screen,p+vec2(0.,px.y),0.).rgb;
  vec3 e=textureLod(screen,p-vec2(0.,px.y),0.).rgb;
  vec3 low=min(min(a,b),min(d,e));
  vec3 high=max(max(a,b),max(d,e));
  vec3 detail=c-(a+b+d+e)*.25;
  float range=dot(high-low,vec3(.213,.715,.072));
  float k=recovery*(1.-smoothstep(.11,.47,range));
  c=clamp(c+detail*k,min(low,c)-.002,max(high,c)+.002);
 }
 vec2 axis=p-center;
 float peripheral=length(axis*vec2(2.07,1.46));
 float mask=smoothstep(.31,1.075,peripheral);
 // Fast-moving ground can blur while the helmet, instrument and dash stay fixed.
 float lower=.578;
 float safe=mix(.238,.354,cockpit);
 mask*=1.-smoothstep(lower,lower+.175,p.y)*(1.-smoothstep(safe-.052,safe+.126,abs(p.x-.5)));
 mask*=1.-cockpit*smoothstep(.702,.863,p.y);
 mask*=smoothstep(-.035,.256,p.y);
 vec2 blur=(flow.x*axis+vec2(flow.y,.0))*mask;
 if(dot(blur,blur)>.00000048){
  // Centred shutter, so the edges don't seem to drift out of the frame.
  vec3 streak=1.45*c;
  for(int i=1;i<=4;i++){
   vec2 stride=blur*(float(i)*.125);
   streak+=textureLod(screen,p-stride,.0).rgb+textureLod(screen,p+stride,.0).rgb;
  }
  c=mix(c,streak/9.45,.94);
 }
 vec2 v=2.*p-1.;
 float y=dot(c,vec3(.2126,.7152,.0722));
 // A gentle print curve. Coloured canopy shadows stay open, while
 // damp highlights keep their hue instead of clipping to grey.
 c+=c*(1.-c)*(.244*y-.109);
 vec3 shade=vec3(-.005,.004,.009)*(1.-smoothstep(.21,.56,y));
 vec3 sunlight=vec3(.013,.004,-.009)*smoothstep(.54,.87,y);
 c+=mix(shade,sunlight,smoothstep(.28,.71,y))*smoothstep(.035,.18,y)*(1.-smoothstep(.78,1.,y));
 c+=vec3(-.004,.001,.006)*(1.-smoothstep(.08,.44,y))*smoothstep(.01,.14,y);
 c*=1.-(.079+.15*impulse)*smoothstep(.26,1.93,dot(v,v));
 COLOR=vec4(c,1.);
}
