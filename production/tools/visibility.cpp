// Conservative visibility and silhouette priorities for the pass surround.
// Independent of any single screenshot. Includes the full course, both
// directions of view, jump height, track width and trackside camera paths.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <stdexcept>
#include <vector>
using namespace std;
struct View {float x,y,z;};
constexpr int bearings=4096;
constexpr int bins=128;
int main(int argc,char**argv){
 int n=argc>1?atoi(argv[1]):4097;
 const int r=(n-1)/2+1;
 FILE*file=fopen("elevation.f32","rb");
 vector<float> elev(n*n);
 if(!file||fread(elev.data(),4,n*n,file)!=n*n) throw runtime_error("Missing elevation.f32");
 fclose(file);
 file=fopen("alps.f32","rb");
 vector<View> camera;
 array<float,8>a; int k=0;
 while(fread(a.data(),4,8,file)==8) {
  if((k++%94)==0 || (a[0]>2340&&k%70==0)){
   camera.push_back({a[1]+(k%3-1)*4.f,a[2]+(k%5==1?8.4f:3.7f),a[3]});
  }
 }
 fclose(file);
 vector<float> xs(r),zs(r);
 for(int i=0;i<r;i++){
   float t=float(i)*2/(r-1)-1;
   xs[i]=1420*t+8110*t*fabsf(t); zs[i]=-1400+3280*t+7780*t*fabsf(t);
 }
 vector<uint8_t> visible(r*r,0);
 vector<int> key(r*r);
 vector<float> angle(r*r),table(bearings*bins),crown(bearings);
 for(auto c:camera) {
  fill(table.begin(),table.end(),-6.f);
  for(int j=0;j<r;j++) {
   float z=zs[j]-c.z;
   for(int i=0;i<r;i++) {
    float x=xs[i]-c.x;
    float inv=1.f/max(.01f,fabsf(x)+fabsf(z));
    float d=sqrtf(x*x+z*z+1);
    int az=int(1024*(z>=0.f?(1.f+x*inv):(3.f-x*inv))) & (bearings-1);
    int layer=min(bins-1,int(sqrtf(d)*1.08f));
    int id=j*r+i,idx=layer*bearings+az;
    float a=(elev[2*j*n+2*i]-c.y)/d;
    key[id]=idx;
    angle[id]=a;
    table[idx]=max(table[idx],a);
   }
  }
  for(int b=0;b<bearings;b++){
   float horizon=-6;
   for(int d=0;d<bins;d++){
    int i=d*bearings+b;
    float top=max(table[i],horizon);
    table[i]=horizon;
    horizon=top;
   }
   crown[b]=horizon;
  }
  for(int h=0;h<r*r;h++){
   int idx=key[h],b=idx%bearings;
   float a=angle[h],prior=table[idx];
   if(a<prior-.064f || a<-.62f || a>.95f)continue;
   float horizon=crown[b];
   unsigned level=a>horizon-.008f?255u:(a>horizon-.025f?218u:(a>prior-.003f?172u:(a>prior-.019f?91u:26u)));
   visible[h]=max(visible[h],uint8_t(level));
  }
 }
 file=fopen("priority.u8","wb");
 fwrite(visible.data(),1,visible.size(),file);
 fclose(file);
 printf("Visibility sampled for %lu viewpoints\n",camera.size());
}
