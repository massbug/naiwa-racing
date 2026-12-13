#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <cstdint>
#include <algorithm>
#include <cassert>
#include <thread>
#include <vector>
#include <atomic>
#include <string>
using namespace std;
using uint = uint32_t;
constexpr float pi=M_PI;
constexpr int NCPU=6;
template<class F> void pfor(int count,F fn){
    atomic<int> idx(0);
    auto p=[&](){for(int i;(i=idx++)<count;)fn(i);};
    thread t[NCPU-1];
    for(auto &th:t) th=thread(p);
    p();
    for(auto &th:t) th.join();
}
struct V{
    float x,y,z;
    V(float x=0,float y=0,float z=0):x(x),y(y),z(z){}
    V operator*(float k)const{return V(x*k,y*k,z*k);}
    V operator*(V a)const{return V(x*a.x,y*a.y,z*a.z);}
    V operator+(V a)const{return V(x+a.x,y+a.y,z+a.z);}
    V operator-(V a)const{return V(x-a.x,y-a.y,z-a.z);}
    float dot(V a)const{return x*a.x+y*a.y+z*a.z;}
    float mag()const{return sqrtf(dot(*this));}
    V norm()const{return (*this)*(1.f/mag());}
};
V cross(V a,V b){return V(a.y*b.z-b.y*a.z,a.z*b.x-b.z*a.x,a.x*b.y-b.x*a.y);}
template<class T> T lerp(T a,T b,float k){return a+(b-a)*k;}
inline float sat(float x){return clamp(x,0.f,1.f);}
inline float sm(float x){return x*x*(3.f-2.f*x);}
inline float smooth(float a,float b,float x){return sm(sat((x-a)/(b-a)));}
inline float sq(float a){return a*a;}
uint hash32(uint n){n^=(n>>16);n*=0x7feb352d;n^=(n>>15);n*=0x846ca68b;n^=(n>>16);return n;}
float rand01(uint n){return hash32(n)*(1./4294967296.);}
float val(int i,int j){return rand01(uint(i)+uint(j)*15731u);}
constexpr int NN=128;
float table[NN*NN*NN];
float val(int i,int j,int k) {
   constexpr int m=NN-1;
   return table[(i&m)+(((j&m)+(k&m)*NN)*NN)];
}
float noise(float x,float y){
    int i=floorf(x),j=floorf(y);
    float u=sm(x-i),v=sm(y-j);
    return lerp(lerp(val(i,j),val(i+1,j),u),lerp(val(i,j+1),val(i+1,j+1),u),v);
}
float noise(V p){
    int i=floorf(p.x),j=floorf(p.y),k=floorf(p.z);
    float u=sm(p.x-i),v=sm(p.y-j),w=sm(p.z-k);
    auto l=[&](int t){return lerp(lerp(val(i,j,t),val(i+1,j,t),u),lerp(val(i,j+1,t),val(i+1,j+1,t),u),v);};
    return lerp(l(k),l(k+1),w);
}
int W,H;
float t2py(float theta){
    return float(W)*(.177f - theta/(1.f+abs(theta)*.27f)/(2*pi));
}
float py2t(float py){
    float a=(.177f - py/float(W))*2*pi;
    return a/(1.f-abs(a)*.27f);
}
V sun=V(-.86,.37,.77).norm();
float cloud(V pt,int detail){
    float h=pt.z-1.95f;
    if (h<=0.f||h>=1.3) return 0;
    pt.x+=1.3f;pt.y-=3.2f;
    float n=noise(.54f*pt.x,.54f*pt.y);
    float t=.1f*(1.f-sm(sat(4*h)))+.185f*h+.14f*sq(h-.45f);
    if(n<.16f)return 0;
    pt.z*=.86;
    float f=.42f*n+.29f*noise(pt*1.2f)+.145f*noise(pt*2.95f)+.145f*.5f-t;
    float limit=.509f;
    if(f<limit-.08)return 0;
    pt.z+=noise(pt*2.2f)*.08f;
    pt.y+=noise(pt*1.85f)*.13f;
    float a=.079f;
    pt=pt*6.7f;
    for(int i=0;i<detail;i++){
        f+=a*(noise(pt)-.5f);
        a*=.477f;pt=pt*2.22f;
    }
    return smooth(limit-.02f,limit+.04f,f)*smooth(0.f,.15f,h)*smooth(1.28f,.84f,h);
}
V sky(V d,float jitter){
    float mu=sat(sun.dot(d));
    float elev=sat(d.z);
    float glaze=expf(-4.25f*elev);
    V col=lerp(V(47,102,151),V(249,241,218),glaze);
    col=col+V(97,71,41)*powf(mu,4.f)+V(232,147,140)*powf(mu,75.f);
    if (elev<.115f) return col;
    float t=1.95f/elev,step=.018f+.022f*(1.f-elev);
    float alpha=1.f;
    V out;
    for(t+=jitter*step;t<3.24f/elev;t+=step){
        V p=d*t;
        float depth=cloud(p,5);
        if(depth<=0.f){t+=step*.6f;continue;}
        float a=1.f-expf(-depth*step*25.f);
        float sx=.012f;
        float shadow=0;
        for(int i=0;i<7;i++) {
           float dx=.022f+sx*.655f;
           shadow+=dx*cloud(p+sun*(sx+dx*.35f),2);
           sx+=dx;
        }
        float bright=lerp(.03f,.23f,sat((p.z-1.95f)*1.9f))+(.95f+.1f*mu)*expf(-6.85f*shadow);
        bright+=powf(mu,6.f)*.47f;
        V cl=lerp(V(126,151,186),V(255,246,227),sat(bright));
        cl=cl+V(35,29,15)*sat(bright-1.f);
        cl=lerp(cl,col,.016f+smooth(4.f,16.f,t)*.72f);
        out=out+cl*(alpha*a);alpha*=1.f-a;
        if(alpha<.006f)break;
    }
    return lerp(col,out+col*alpha,smooth(.115f,.221f,elev));
}
void write(string name,vector<V>&out){
    FILE *f=fopen((name+".ppm").c_str(),"wb");
    fprintf(f,"P6\n%d %d\n255\n",W,H);
    for(V c:out)for(float k:{c.x,c.y,c.z})fputc(clamp(int(k+.5f),0,255),f);
    fclose(f);
}
void skies(vector<V>&out) {
    pfor(H,[&](int j){
        float t=py2t(j+.5f),ct=cosf(t),st=sinf(t);
        for(int i=0;i<W;i++){
            float a=(float(i+.5f)/W-.5f)*(2*pi);
            out[j*W+i]=sky(V(ct*sinf(a),ct*cosf(a),st),rand01(j*W+i));
        }
    });
}
int main(int argc,char **argv){
    W=argc>1?atoi(argv[1]):2304;
    H=W*5/16;
    for(int i=0;i<NN*NN*NN;i++)table[i]=rand01(i);
    vector<V> out(W*H);
    string fn="skyc"+to_string(W);
    FILE *f=fopen((fn+".raw").c_str(),"rb");
    if(!f){
        skies(out);
        f=fopen((fn+".raw").c_str(),"wb");
        fwrite(out.data(),sizeof(V),W*H,f);
    }else fread(out.data(),sizeof(V),W*H,f);
    fclose(f);
    write("scene",out);
}
