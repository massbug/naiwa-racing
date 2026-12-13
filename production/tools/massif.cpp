// Offline terrain baker. See massif.py for the original elevation data,
// coordinate system, licence, DEM preparation and binary mesh packing.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <vector>
#include <thread>
#include <stdexcept>
using namespace std;
struct v3 {
 float x,y,z;
 v3 operator+(v3 a)const{return {x+a.x,y+a.y,z+a.z};}
 v3 operator-(v3 a)const{return {x-a.x,y-a.y,z-a.z};}
 v3 operator*(v3 a)const{return {x*a.x,y*a.y,z*a.z};}
 v3 operator*(float f)const{return {x*f,y*f,z*f};}
 float dot(v3 a)const{return x*a.x+y*a.y+z*a.z;}
 v3 norm()const{return *this*(1.f/sqrtf(dot(*this)));}
};
template<typename T> inline T mix(T a,T b,float f){return a+(b-a)*f;}
template<typename F>void rows(int n,F f){
 atomic<int> next{0};
 auto pump=[&](){for(int j;(j=next.fetch_add(1))<n;)f(j);};
 thread a(pump),b(pump),c(pump);
 pump();
 a.join();b.join();c.join();
}
inline float saturate(float a){return min(1.f,max(a,0.f));}
inline float sm(float a){return a*a*(3.f-2.f*a);}
inline float step(float a,float b,float x){return sm(saturate((x-a)/(b-a)));}
inline float sq(float a){return a*a;}
inline uint32_t hashof(uint32_t p){p^=p>>16;p*=0x7feb352d;p^=p>>15;p*=0x846ca68b;p^=p>>16;return p;}
inline float rnd(int x,int y){return hashof(uint32_t(x)+uint32_t(y)*25013u)*(1.f/4294967296.f);}
inline float N(float x,float y){
 int a=floorf(x),b=floorf(y);
 float u=sm(x-a),v=sm(y-b);
 return mix(mix(rnd(a,b),rnd(a+1,b),u),mix(rnd(a,b+1),rnd(a+1,b+1),u),v);
}
inline float fb(float x,float z,int layers){
 float n=0.f,k=.535f;
 for(int i=0;i<layers;i++){
  n+=(N(x,z)-.5f)*k;
  k*=.521f;
  float a=x*1.74f+z*1.17f;
  z=1.74f*z-1.17f*x;
  x=a;
 }
 return n;
}
int n;
vector<float> dem,route,heightmap,xx,zz;
float bed_lat=46.625f,bed_lon=7.958f,az=22.f,amplitude=.98f,zoom=1.246f;
const float z0=-1400;
inline float x_at(float t){return 1420*t+8110*t*abs(t);}
inline float z_at(float t){return z0+3280*t+7780*t*abs(t);}
inline float inv(float p,float k,float a){return copysignf(2.f*abs(p)/(sqrtf(sq(k)+4.f*a*abs(p))+k),p);}
inline float cubic(float a,float b,float c,float d,float x){
 float m=(c-a)*.5f,n=(d-b)*.5f;
 return b+x*(m+x*(3*(c-b)-2*m-n+x*(2*(b-c)+m+n)));
}
inline float sample(float x,float z) {
 // +Z north, +X west. A modest rotation frames the snow peaks from the crest.
 float r=az*.0174532925f, cr=cosf(r), sr=sinf(r);
 z-=z0;
 float east=(-x*cr-z*sr)*zoom;
 float south=(x*sr-z*cr)*zoom;
 float a=((bed_lon-7.f)+east/76400.f)*3600.f;
 float b=((47.f-bed_lat)+south/111150.f)*3600.f;
 int i=clamp(int(a),1,7198),j=clamp(int(b),1,3598);
 float u=a-i,v=b-j;
 auto at=[&](int k){auto p=&dem[k*7201+i];return cubic(p[-1],p[0],p[1],p[2],u);};
 return cubic(at(j-1),at(j),at(j+1),at(j+2),v);
}
inline float shape(float x,float z,float pathx,float pathy){
 float yy=z0-z;
 float u=x-pathx;
 float d=abs(u),end=max(max(46.f+z,-2665.f-z),.0f);
 float radius=sqrtf(u*u+.78f*end*end);
 float wx=fb(.00208f*x+26,z*.0025f,5),wz=fb(.00251f*z+571,x*.0022f,4);
 float q=x+78*wx, r=z+103*wz;
 float mountain=(sample(q,r)-1930)*amplitude;
 // Break long regular contours into near-vertical fissures and craggy arêtes.
 float tip=step(90.f,1210.f,mountain);
 float ridge=0.,freq=.0032f,amp=1.f,norm=.0f;
 float a=q+wz*51.f, b=r+wx*73.f;
 for(int l=0;l<7;l++){
  float f=1.f-abs(2*N(a*freq+17,b*freq-.00029f*mountain)-1.f);
  ridge+=f*f*amp;
  norm+=amp;
  amp*=.526f;
  float tmp=a*1.93f+b*.841f;
  b=b*1.93f-a*.841f;
  a=tmp;
 }
 float crags=(ridge/norm-.454f);
 // A broadly folding primary ridge with a thin hard carbonate cap.
 // Keep the high-frequency displacement subordinate to the surveyed DEM.
 float joint=fb(.0106f*q-.0022f*r,.0024f*q+.0115f*r,4);
 mountain+=(61+124*tip)*crags+31*wx+18*joint+9*tip*fb(.014f*r,.007f*q,3);
 // Carve through the foothills, respecting both the road and its straight bypass.
 float bench=-25.f+wx*18;
 float trench=pathx-322+46*sinf(.0054f*z)+116*wx;
 float rift=abs(x-trench);
 float riverbed=pathy-242-.041f*min(1200.f,-z);
 float erosion=fb(q*.012f,r*.0089f,5);
 float flank=riverbed+min(1.f,rift/420.f)*162.f+rift*.245f;
 flank+=step(24.f,320.f,rift)*(27*erosion+74*wx+81*crags);
 flank+=.35f*max(.0f,rift-410.f);
 float spur=pathy-37.f+max(u-53.f,0.f)*(.52f+.64f*wx+.26f*crags)+29*erosion;
 float local=mix(flank,spur,step(-15.f,25.f,u));
 local+=step(0.,415.,end)*(max(0.f,z+220.f)*.32f-min(230.f,max(0.f,-z-2200)*.23f));
 // Stop the DEM from making a wall at either end of the course.
 float mountain_blend=step(415.f,1780.f,radius+203*wx);
 float mtn=mix(local,mountain,mountain_blend);
 float protect=min(radius+1.f, max(abs(x-23.7629f),max(z+1744.f,-2315.f-z)));
 float safe=pathy+bench-min(d*.24f,24.f);
 mtn=mix(safe,mtn,step(20.f,66.f,protect));
 if(u<0&&end<260.f){
  float chute=pathy-10.f-d*(.95f-.16f*wx)+9*erosion;
  mtn=mix(mtn,max(mtn,chute),step(19.f,57.f,d)*step(295.f,163.f,d)*step(260.f,3.f,end));
 }
 // Low base closes the horizon from below even on the steepest descent.
 return max(mtn,-1240.f);
}
inline float hm(int i,int j){return heightmap[clamp(j,0,n-1)*n+clamp(i,0,n-1)];}
inline float hm_world(float x,float z) {
 float u=(.5f+.5f*inv(x,1420.f,8110.f))*(n-1);
 float v=(.5f+.5f*inv(z-z0,3280.f,7780.f))*(n-1);
 int i=clamp(int(u),0,n-2),j=clamp(int(v),0,n-2);
 float *p=&heightmap[j*n+i];
 return mix(mix(p[0],p[1],u-i),mix(p[n],p[n+1],u-i),v-j);
}
template<typename T> void dump(const char *name,vector<T>&v){
 FILE*f=fopen(name,"wb");if(!f)throw runtime_error(name);fwrite(v.data(),sizeof(T),v.size(),f);fclose(f);
}
template<typename T> void readb(const char *name,vector<T>&v){
 FILE*f=fopen(name,"rb");if(!f)throw runtime_error(name);
 fseek(f,0,SEEK_END);size_t size=ftell(f);fseek(f,0,SEEK_SET);
 v.resize(size/sizeof(T));if(fread(v.data(),sizeof(T),v.size(),f)!=v.size())throw runtime_error(name);fclose(f);
}
void make_heights(){
 readb("swiss.f32",dem);readb("alps.f32",route);
 xx.resize(n);zz.resize(n);heightmap.resize(n*n);
 for(int i=0;i<n;i++){
  float t=float(i)*2/(n-1)-1.f;
  xx[i]=x_at(t);zz[i]=z_at(t);
 }
 rows(n,[&](int j){
  const float z=zz[j];
  int k=0,limit=int(route.size())/8-2;
  while(k<limit&&route[(k+1)*8+3]>z)k++;
  float *r=&route[8*k];
  float blend=saturate((r[3]-z)/(r[3]-r[11]));
  float road_x=mix(r[1],r[9],blend),road_y=mix(r[2],r[10],blend);
  for(int i=0;i<n;i++)heightmap[j*n+i]=shape(xx[i],z,road_x,road_y);
 });
 dump("elevation.f32",heightmap);
}
struct rgb{uint8_t r,g,b;};
inline uint8_t encode(float f){return uint8_t(255*saturate(1.055f*powf(max(.0f,f/1.65f),1.f/2.4f)-.055f)+.5f);}
void radiance() {
 vector<rgb> out(n*n);
 vector<uint8_t> stand(n*n);
 v3 sun=v3{-.86f,.77f,-.37f}.norm();
 rows(n,[&](int j){
  float z=zz[j],step_z=(zz[min(j+1,n-1)]-zz[max(0,j-1)])*.5f;
  for(int i=0;i<n;i++){
   float x=xx[i],h=hm(i,j);
   float step_x=(xx[min(i+1,n-1)]-xx[max(0,i-1)])*.5f;
   float dx=(hm(i+1,j)-hm(i-1,j))/(2*step_x);
   float dz=(hm(i,j+1)-hm(i,j-1))/(2*step_z);
   v3 normal=v3{-dx,1,-dz}.norm();
   // Ambient occlusion: local sky visibility at metre, talus and ridge scales.
   float concave=0.f;
   for(int r:{1,3,11,28}){
    float cu=hm(i+r,j)+hm(i-r,j)-2*h;
    float cv=hm(i,j+r)+hm(i,j-r)-2*h;
    concave+=clamp((cu/step_x+cv/step_z)*.25f/r,-.45f,.45f);
   }
   float ao=clamp(.92f-.37f*concave,.28f,1.f);
   v3 large_slope=v3{(hm(i-4,j)-hm(i+4,j))/(8*step_x),1,(hm(i,j-4)-hm(i,j+4))/(8*step_z)}.norm();
   float slope=.57f*normal.y+.43f*large_slope.y;
   float face=large_slope.dot(sun);
   float snow_shadow=0.f;
   float jump=1.7f*max(step_x,step_z);
   float key=max(.0f,normal.dot(sun));
   if(key>.01f){
    float horizon=-10;
    for(float d=jump;d<4500;d=d*1.148f+1.f){
     float occ=hm_world(x+sun.x*d,z+sun.z*d);
     horizon=max(horizon,(occ-h-1.f)/d);
     if(horizon>sun.y+.12f)break;
    }
    snow_shadow=step(sun.y-.034f,sun.y+.055f,horizon);
   }
   float lit=powf(max(.0f,key*.73f+.27f*face),.78f)*(1.-.92f*snow_shadow);
   float streak=fb(.014f*x-.004f*h,.012f*z+.0027f*h,4);
   float fine=fb(.083f*x+.011f*h,.061f*z,3);
   float patch=fb(x*.0031f,z*.0028f,5);
   float stratum=step(.43f,.64f,N(h*.044f+.0022f*x,.003f*z+.003f*x));
   float cliff=1.f-normal.y;
   float leaf=step(20.f,-270.f,h+patch*200);
   // Wind strips loose ice from the arêtes. The bowls keep old snow
   // on the cold face well below the summer snow line.
   float crown=h+148*patch+97*streak+66*fine;
   float icy=step(265.f,1070.f,crown);
   float lift=step(370.f,1710.f,crown)*.242f;
   float windward=.076f*face+.041f*key;
   float stable=slope+.17f*concave+lift-.43f*windward+.37f*streak+.17f*fine+.15f*patch;
   float snow=step(.622f,.738f,stable)*step(395.f,890.f,crown+185.f*concave-103*face);
   snow=max(snow,step(1350.f,1770.f,crown)*step(.329f,.66f,stable));
   snow=max(snow,.91f*step(735.f,1110.f,crown)*step(.64f,.94f,large_slope.y+.19f*concave));
   float green=step(.57f,.895f,slope+.32f*patch+.32f*streak-.06f*concave)*step(629.f,120.f,h+200*streak);
   float mottled=step(.24f,.82f,.46f+patch*.95f+streak*.27f+.23f*fine);
   v3 rock=mix(v3{.091f,.093f,.089f},v3{.245f,.226f,.204f},saturate(.31f+.32f*stratum+.54f*streak+.52f*fine+.5f*patch));
   v3 meadow=mix(v3{.058f,.108f,.058f},v3{.212f,.206f,.086f},mottled);
   float density=patch*.53f+.57f*streak+.24f*fine+.33f*leaf-.12f+.23f*step(160.f,-170.f,h);
   float timber=step(-.105f,.14f,density)*step(.57f,.768f,normal.y)*step(327.f,76.f,h+126.f*streak);
   // The same coverage drives both the baked understorey and the
   // three-dimensional tree line. Protected high bowls stay open.
   float tree=saturate(timber*green);
   stand[i+j*n]=uint8_t(255*tree+.5f);
   float lit_tree=.747f+.23f*N(x*.156f,z*.177f)+.314f*fine;
   meadow=mix(meadow,v3{.024f,.056f,.035f}*lit_tree,timber);
   v3 base=mix(rock,meadow,green);
   base=base*(.83f+.48f*streak+.32f*fine-.08f*concave+.11f*stratum);
   base=mix(base,mix(v3{.61f,.70f,.770f},v3{.91f,.94f,.978f},saturate(.61f+fine*1.2f-.84f*concave)),snow);
   float foglight=.60f+.4f*slope;
   float up=step(213.f,1190.f,h);
   v3 light=mix(v3{.163f,.225f,.285f},v3{.299f,.439f,.721f},up)*(foglight*(.57f+.43f*ao));
   light=light+v3{1.412f,1.24f,1.044f}*(lit*(.66f+.34f*ao));
   v3 color=base*light*mix(ao,.95f,.47f*snow)+v3{.008f,.009f,.010f}*max(0.f,normal.y);
   out[i+j*n]={encode(color.x),encode(color.y),encode(color.z)};
  }
 });
 dump("radiance.rgb",out);dump("stand.u8",stand);
}
int main(int argc,char**argv) {
 n=argc>=2?atoi(argv[1]):4097;
 if(argc>=7){bed_lat=atof(argv[2]);bed_lon=atof(argv[3]);az=atof(argv[4]);amplitude=atof(argv[5]);zoom=atof(argv[6]);}
 make_heights();
 puts("Ready: height");fflush(stdout);
 radiance();
 puts("Ready: radiance");
}
