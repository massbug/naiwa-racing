// Offline animation for the boat's cartoon backfire. Semi-Lagrangian buoyant
// dye with vorticity confinement. Hand-authored radial expansion is split
// from the pressure-projected turbulent motion. See billow.py for packing.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <random>
#include <vector>
using namespace std;
constexpr int N=80, M=56, C=N*N*N, Y=N, Z=N*N;
constexpr float W=7.60f, dx=W/N;
constexpr int F=64;
float sat(float x){return clamp(x,0.f,1.f);}
float ramp(float a,float b,float x){float k=sat((x-a)/(b-a));return k*k*(3-2*k);}
struct V{
 float x,y,z;
 V operator+(V b)const{return {x+b.x,y+b.y,z+b.z};}
 V operator-(V b)const{return {x-b.x,y-b.y,z-b.z};}
 V operator*(float f)const{return {x*f,y*f,z*f};}
 float len()const{return sqrtf(x*x+y*y+z*z);}
 V unit()const{return *this*(1.f/(len()+.0001f));}
 V cross(V b)const{return {y*b.z-z*b.y,z*b.x-x*b.z,x*b.y-y*b.x};}
};
template<class L> L mix(L a,L b,float f){return a+(b-a)*f;}
template<class L> L sample(const L *a,V p){
 float x=clamp(p.x,0.f,N-1.001f),y=clamp(p.y,0.f,N-1.001f),z=clamp(p.z,0.f,N-1.001f);
 int i=int(x)+int(y)*N+int(z)*N*N;
 x-=int(x);y-=int(y);z-=int(z);a+=i;
 return mix(mix(mix(a[0],a[1],x),mix(a[Y],a[Y+1],x),y),mix(mix(a[Z],a[Z+1],x),mix(a[Z+Y],a[Z+Y+1],x),y),z);
}
#define CELLS for(int z=1;z<N-1;z++)for(int y=1;y<N-1;y++)for(int x=1;x<N-1;x++)
#define INDEX int i=x+N*(y+z*N); V o={float(x),float(y),float(z)};
template<class L>L sum6(const L*a,int i){return a[i+1]+a[i-1]+a[i+Y]+a[i-Y]+a[i+Z]+a[i-Z];}
V grad(float *a,int i){return {a[i+1]-a[i-1],a[i+Y]-a[i-Y],a[i+Z]-a[i-Z]};}
V dye[C],vel[C],nextv[C],temp[C],curlv[C],drift[C],light[C];
float divg[C],q[C],p[C],omega[C];
const V source={N*.5f-.5f,12.f,N*.5f-.5f};
V origin(float t){return source+V{.09f*t,.11f*t,.07f*t}*(1.f/dx);}
void project(float dt){
 for(int i=Z;i<C-Z;i++)divg[i]=-.5f*(vel[i+1].x-vel[i-1].x+vel[i+Y].y-vel[i-Y].y+vel[i+Z].z-vel[i-Z].z);
 for(int j=0;j<5;j++){
  for(int i=Z;i<C-Z;i++)q[i]=(divg[i]+sum6(p,i))*(1.f/6.f);
  for(int i=Z;i<C-Z;i++)p[i]=(divg[i]+sum6(q,i))*(1.f/6.f);
 }
 for(int i=Z;i<C-Z;i++)vel[i]=vel[i]-grad(p,i)*.5f;
}
void start(){
 mt19937 rng(51132);
 auto u=[&](){return uniform_real_distribution<float>(0.f,1.f)(rng);};
 vector<V> loc;
 vector<float> radius;
 for(int j=0;j<34;j++){
  V l=V{u()-.5f,u()-.46f,u()-.5f}.unit();
  loc.push_back(l*(1.2f+u()*4.9f));
  radius.push_back(1.2f+2.1f*u());
 }
 CELLS{
  INDEX
  V r=o-source;
  float cloud=1-r.len()/5.05f,hot=1-r.len()/6.0f;
  for(int j=0;j<int(loc.size());j++){
   float power=1.f-(r-loc[j]).len()/radius[j];
   cloud=max(cloud,power);hot=max(hot,power*(j%4==0?.59f:.85f));
  }
  float nn=(u()-.5f)*.16f;
  dye[i]={ramp(.011f,.48f,cloud+nn),ramp(-.012f,.32f,hot+nn)*(.7f+.3f*u()),0};
  V a=o*.49f,b=o*.217f;
  vel[i]=(V{sinf(b.y+b.z),sinf(b.z+b.x),sinf(b.x+b.y)}*.93f+
    V{cosf(1.1f*a.y-.8f*a.z),sinf(a.x+1.2f*a.z),cosf(a.y*1.2f+a.x*.8f)}*.94f+
    V{u()-.5f,u()-.5f,u()-.5f}*1.13f);
 }
 project(.01f);
}
float expand(float t){return 1.f+2.61f*(1.f-expf(-8.16f*t));}
void step(float t,float dt){
 float er=expand(t)/expand(t+dt);
 for(int i=Z;i<C-Z;i++){
  V a=vel[i+1]-vel[i-1],b=vel[i+Y]-vel[i-Y],c=vel[i+Z]-vel[i-Z];
  curlv[i]=V{b.z-c.y,c.x-a.z,a.y-b.x}*(.5f/dx);
  omega[i]=curlv[i].len();
 }
 float rise=1.f-expf(-7.2f*t);
 CELLS{
  INDEX
  V swirl=grad(omega,i).unit().cross(curlv[i]);
  V lift={.26f*dye[i].x,dye[i].x*7.1f+dye[i].y*5.9f,.22f*dye[i].x};
  V r=(o-origin(t))*dx;
  float mag=r.len();
  float side=ramp(-.68f,.07f,r.y)*ramp(3.45f,1.25f,mag);
  V roll=V{r.z*.38f,.81f-r.x*r.x-.73f*r.z*r.z,-r.x*.59f}*(side*2.18f*rise);
  V force=swirl*(dx*.72f)+lift+roll;
  if(y<4)force.y+=max(0.f,-vel[i].y)*12.f;
  nextv[i]=(vel[i]+force*dt)*(1.f-.47f*dt);
  drift[i]=(o-origin(t))*(1.f-er)+vel[i]*(dt/dx);
 }
 float fade=expf(-dt*(.12f+.89f*ramp(.54f,1.93f,t)));
 float cool=(1.f+3.58f*ramp(.17f,.74f,t))*dt;
 CELLS{
  INDEX
  V back=o-drift[i];
  V ink=sample(dye,back);
  vel[i]=sample(nextv,back);
  temp[i]=ink;
 }
 // Limited forward/backward error compensation keeps the wisps.
 CELLS{
  INDEX
  if(temp[i].x<.0001f&&temp[i].y<.0001f){dye[i]={}; continue;}
  V v=temp[i]+(dye[i]-sample(temp,o+drift[i]))*.357f;
  v.x=sat(clamp(v.x,temp[i].x*.67f,temp[i].x*1.33f)*fade);
  v.y=sat(clamp(v.y,0.f,temp[i].y*1.31f)*(1.f-cool*(1.94f-v.x)));
  dye[i]=v;
 }
 project(dt);
}
void bake(int f,float t){
 for(int i=0;i<C;i++)light[i]=dye[i];
 for(int j=0;j<10;j++){
  for(int i=Z;i<C-Z;i++)temp[i]=light[i]*.26f+sum6(light,i)*(.74f/6.f);
  for(int i=Z;i<C-Z;i++)light[i]=temp[i];
 }
 vector<unsigned char> vox(M*M*M*4);
 double mass=0,hot=0;
 for(int z=1;z<M-1;z++)for(int y=1;y<M-1;y++)for(int x=1;x<M-1;x++){
  V o=(V{float(x),float(y),float(z)}+V{.5f,.5f,.5f})*(N/float(M))-V{.5f,.5f,.5f};
  V d=sample(dye,o),l=sample(light,o);
  float mask=ramp(1,5,y)*ramp(M-1,M-11,y)*ramp(M*.5f,M*.5f-6,abs(x-M*.5f))*ramp(M*.5f,M*.5f-6,abs(z-M*.5f));
  float sigma=d.x*mask*ramp(2.63f,1.78f,t);
  if(sigma<.001f)continue;
  float oc=0.f;
  V ray=o;
  for(int j=0;j<24;j++){
   ray=ray+V{-1.19f,1.53f,-.78f};
   if(ray.y>N-1||ray.x<1||ray.z<1)break;
   oc+=sample(dye,ray).x;
  }
  float brightness=expf(-oc*.586f);
  mass+=sigma;hot+=d.y;
  int i=(x+M*(y+M*z))*4;
  vox[i]=roundf(255*sqrtf(sat(sigma)));
  vox[i+1]=roundf(255*sat(d.y*mask));
  vox[i+2]=roundf(255*brightness);
  vox[i+3]=roundf(255*sat(l.y));
 }
 fwrite(vox.data(),1,vox.size(),stdout);
 if(f%6==0)fprintf(stderr,"f=%d t=%.2f dye=%.0f heat=%.0f\n",f,t,mass,hot);
}
int main(){
 start();float t=0;
 for(int f=0;f<F;f++){
  float to=f/24.f;
  while(t+1.e-6f<to){float dt=min(to-t,t<.31f?1.f/120.f:1.f/72.f);step(t,dt);t+=dt;}
  bake(f,t);
 }
}
