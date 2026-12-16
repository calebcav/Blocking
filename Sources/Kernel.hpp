// The preview kernel and CPU reference use the same geometry, materials and
// direct lighting. Build the runtime source by concatenating this file and Room.metal,
// substituting Forms.hpp at the include below.
#ifdef __METAL_VERSION__
#include <metal_stdlib>
using namespace metal;
using V = float3;
#define GLOBAL device
#define LOCAL thread
#define PROFILE constant
#define fabsf fabs
#define sinf sin
#define cosf cos
#define atan2f atan2
#define sqrtf sqrt
#define copysignf copysign
#define expf exp
#define powf pow
#define fmodf fmod
#define floorf floor
#define roundf round
static V low(V a,V b){return min(a,b);}
static V high(V a,V b){return max(a,b);}
static V root3(V v){return sqrt(v);}
#else
#define GLOBAL
#define LOCAL
#define PROFILE
using V = float __attribute__((ext_vector_type(3)));
static float dot(V a,V b) { V q=a*b;return q.x+q.y+q.z; }
static V cross(V a,V b) {return a.yzx*b.zxy-a.zxy*b.yzx;}
static V low(V a,V b){return __builtin_elementwise_min(a,b);}
static V high(V a,V b){return __builtin_elementwise_max(a,b);}
static V root3(V v){return __builtin_elementwise_sqrt(v);}
#endif
static V unit(V a){return a/sqrtf(max(dot(a,a),1e-12f));}
static float biggest(V a){return max(a.x,max(a.y,a.z));}
static float smallest(V a){return min(a.x,min(a.y,a.z));}
static V rotate(V p,float c,float s){return V{p.x*c+p.z*s,p.y,p.z*c-p.x*s};}
static V pitch(V p,float c,float s){return V{p.x,p.y*c-p.z*s,p.z*c+p.y*s};}
#include "Forms.hpp"
struct Ray { V o,d,inv; Ray(V a,V b):o(a),d(b),inv(1.f/(b+1.e-12f)){} };
struct Hit { float t; V n,color;float glow;int owner;int texture; };
struct Shape {
    V p,r,col,extent;
    float c,s,glow;
    float form;int gear;int owner;float ct,st;int texture;float cp,sp,cy,sy;
};
struct Node {V lo,hi;int first,last,left,skip;};
static V material(V col,int texture,V local,V normal,float offsetZ=0){
            if(texture==1 || texture==2){
                float line=local.z+local.y;
                float grain=sinf(line*87.f+sinf(local.x*2.3f+line*11.f)*2.2f);
                col*=1.f+.042f*grain+.031f*sinf(line*30.f+local.x*.85f);
                if(texture==2 && normal.y>.99f){
                    float plank=floorf((local.z+offsetZ)*1.6f);
                    float seam=(local.z+offsetZ)*1.6f-plank;
                    float offset=local.x*.175f+plank*.391f;
                    col*=seam<.032f || offset-floorf(offset)<.004f ? .77f:1.f+.055f*sinf(plank*32.3f);
                }
            }
    if(texture>=3){
        float u=fabsf(normal.x)>.7f?local.z:local.x;
        float v=fabsf(normal.y)>.7f?local.z:local.y;
        if(texture==3) col*=1.f+.047f*sinf(78*u)*cosf(82*v)+.031f*cosf(39*(u-v));
        if(texture==4) {
            float veins=sinf(6*u+3*v+1.7f*sinf(3*v+u)+.2f*cosf(19*u-9*v));
            col*=.98f+.046f*veins-.18f*expf(-veins*veins*220.f);
        }
        if(texture==8){
            float x=u*3.f,y=v*3.f;
            float bands=(x-floorf(x)<.5f?.5f:0.f)+(y-floorf(y)<.5f?.5f:0.f);
            col=col*(1.f-.46f*bands)+V{.41f,.37f,.32f}*bands;
        }
        if(texture==9){
            float band=u*2.4f;
            if(band-floorf(band)<.31f)col=col*.54f+V{.37f,.35f,.31f};
        }
        if(texture==10){
            float i=floorf(u),j=floorf(v);
            bool vertical=fmodf(fabsf(i+j),2.f)>.5f;
            float along=vertical?v:u,across=(vertical?u:v)*4.f;
            float seam=min(along-floorf(along),across-floorf(across));
            col*=seam<.019f?.63f:1.f+.12f*cosf(5.f*floorf(across)+3.f*floorf(along))+.05f*sinf(across*35.f+2.f*sinf(along*5.f));
        }
        if(texture==5){
            float a=u-floorf(u),b=v-floorf(v);
            col*=min(a,b)<.025f?.68f:.98f+.04f*cosf(29*floorf(u)+7*floorf(v));
        }
    }
    return col;
}
struct Triangle { V a,e,f; int texture; };
struct Tree {
    GLOBAL const Node *nodes;
    GLOBAL const Shape *items;
    GLOBAL const Triangle *triangles;
    template<bool shadow> bool trace(int idx,Ray ray,LOCAL Hit &hit,int emitter=-2) const {
        bool found=false;
        int stop=nodes[idx].skip;
        while(idx<stop){
            GLOBAL const Node &n=nodes[idx];
            V a=(n.lo-ray.o)*ray.inv,b=(n.hi-ray.o)*ray.inv;
            if(max(0.f,biggest(low(a,b)))>min(hit.t,smallest(high(a,b)))){idx=n.skip;continue;}
            ++idx;
            if(n.left>=0)continue;
            for(int i=n.first;i<n.last;i++){
                GLOBAL const Shape &o=items[i];
                if(shadow && (o.gear || o.owner==emitter))continue;
                if(o.form==100){
                    GLOBAL const Triangle &face=triangles[o.texture];
                    V p=cross(ray.d,face.f),s=ray.o-face.a;
                    float det=dot(face.e,p);
                    if(fabsf(det)<1e-10f)continue;
                    float u=dot(s,p)/det;
                    if(u<-.000001f || u>1.000001f)continue;
                    V r=cross(s,face.e);
                    float v=dot(ray.d,r)/det;
                    if(v<-.000001f || u+v>1.000001f)continue;
                    float t=dot(face.f,r)/det;
                    if(t<.0002f || t>=hit.t)continue;
                    if(shadow)return true;
                    V n=unit(cross(face.e,face.f));
                    if(dot(n,ray.d)>0)n=-n;
                    found=true;hit={t,n,material(o.col,face.texture,ray.o+ray.d*t,n),0,o.owner,face.texture};continue;
                }
                V q=ray.o-o.p,dir=ray.d,normal;
                if(o.sp!=0 || o.sy!=0){
                    q=pitch(rotate(q,o.cy,-o.sy),o.cp,-o.sp);
                    dir=pitch(rotate(dir,o.cy,-o.sy),o.cp,-o.sp);
                }
                q=rotate(q,o.c,-o.s);dir=rotate(dir,o.c,-o.s);
                if(o.st!=0){q=pitch(q,o.ct,-o.st);dir=pitch(dir,o.ct,-o.st);}
                float t;
                if(o.form>=2){
                    V inv=1.f/(dir+1.e-12f),u=(-o.r-q)*inv,v=(o.r-q)*inv;
                    if(max(0.f,biggest(low(u,v)))>min(hit.t,smallest(high(u,v))))continue;
                    t=hit.t;
                    bool ok=o.form>=10 ? lathe(int(o.form),q,dir,o.r,t,normal):barrel(int(o.form),q,dir,o.r,t,normal);
                    if(!ok || t>=hit.t)continue;
                    if(shadow)return true;
                }else if(o.form==1){
                    V u=q/o.r,v=dir/o.r;
                    float B=dot(u,v),A=dot(v,v); V closest=u-v*(B/A); float D=A*(1-dot(closest,closest));
                    if(B>=0 || D<=0)continue;
                    t=(-B-sqrtf(D))/A;
                    if(t<0.0002f || t>=hit.t)continue;
                    if(shadow)return true;
                    normal=unit((u+t*v)/o.r);
                }else{
                    V inv=1.f/(dir+1.e-12f),u=(-o.r-q)*inv,v=(o.r-q)*inv,near=low(u,v);
                    t=biggest(near);
                    if(t<0.0002f || t>=hit.t || t>smallest(high(u,v)))continue;
                    if(o.form<0){
                        if(!bevel(q,dir,o.r,-o.form,min(hit.t,smallest(high(u,v))),t,normal) || t>=hit.t)continue;
                    }else{
                        int k=t==near.x?0:t==near.y?1:2;
                        normal=V(0.f);normal[k]=dir[k]>0?-1.f:1.f;
                    }
                    if(shadow)return true;
                }
                V col=o.form==10 ? portrait((q+dir*t)/o.r,o.col):o.col;
                if(o.form==11){
                    V p=(q+dir*t)/o.r;
                    // A small stitched sun on the sweater, fixed in garment space.
                    float x=(p.x-.419f)*.755f, y=(p.y-.381f)*.965f;
                    float radius=sqrtf(x*x+y*y);
                    if(o.texture==6 && p.z>0){
                        float stripe=fabsf(p.x);
                        if(stripe<.075f)col*=.71f;
                        if(stripe<.024f && p.y<.88f)col=V{.88f,.69f,.33f};
                        if(stripe>.34f && stripe<.66f && fabsf(p.y+.66f-.55f*stripe)<.022f)col*=.62f;
                    }else if(p.z>0 && (radius<.039f || (radius<.069f && radius>.051f && cosf(8*atan2f(y,x))>.54f)))col=V{1.f,.77f,.385f};
                }
                if(o.texture==7){
                    // A pair of glints makes the front legible in the catalog
                    // and 3D room. Both camera modes trace the pane separately.
                    V uv=(q+dir*t)/o.r;
                    float stripe=uv.y-uv.x*.57f;
                    col*=.88f+.11f*uv.y;
                    if(fabsf(stripe-.36f)<.085f || fabsf(stripe-.16f)<.023f)col=V{.90f,.97f,1.f};
                } else if(o.texture)col=material(col,o.texture,q+dir*t,normal,o.r.z);
                normal=rotate(pitch(normal,o.ct,o.st),o.c,o.s);
                if(o.sp!=0 || o.sy!=0)normal=rotate(pitch(normal,o.cp,o.sp),o.cy,o.sy);
                found=true;hit={t,normal,col,o.glow,o.owner,o.texture};
            }
        }
        return found;
    }
};
struct WindowLight { V center,normal,right; float width,height,power; int treatment; float opening; };
struct Practical {V center,normal,right,color; float width,height,power; int owner;};
struct Softbox {V light,beam,u,v,tint;float radius,power;V curve;};
struct Illumination {
    float fill;
    int keyCount,windowCount,practicalCount;
    V sun,sunColor;
    float fog;
    int directCount;
};
struct ViewData {
    V origin,axis,right,up;
    Illumination lights;
    float scale;
    int width,height,samples,selected,lit;
};
struct Lighting {
    Tree w;
    GLOBAL const WindowLight *windows;
    GLOBAL const Practical *practicals;
    GLOBAL const Softbox *keys;
    Illumination setup;
    int samples;
    // Deterministic area samples. The luminous side faces local +Z.
    V daylight(V p,V n,float offset=.5f,float phase=.27f) const {
        float sum=0;
        for(int i=0;i<setup.windowCount;i++){
            WindowLight win=windows[i];
            if(win.treatment==1)win.width*=win.opening;
            if(win.treatment>=2)win.power*=win.opening;
            if(win.width<=0 || win.power<=0)continue;
            V to=win.center-p;
            float facing=-dot(win.normal,to);
            if(facing<=0)continue;
            int count=min(samples,12);
            float total=0;
            for(int k=0;k<count;k++){
                float a=(k+offset)/count-.5f;
                float b=count==1 ? 0.f:fmodf(k*.618034f+phase,1.f)-.5f;
                V d=to+win.right*(a*win.width)+V{0,b*win.height,0};
                float cosine=dot(n,d);
                if(cosine<=0)continue;
                Hit limit{.999f};
                if(w.trace<true>(0,Ray(p,d),limit))continue;
                float d2=dot(d,d)+.05f;
                total+=cosine*facing/(d2*d2);
            }
            sum+=win.power*min(1.65f,total*win.width*win.height/count);
        }
        // Relative sky radiance at 100% (the slider is not calibrated lux).
        return sum*2.6f*V{.76f,.94f,1.16f};
    }

    // Project the sun ray onto the actual opening. The sky remains
    // diffuse even when an opaque slat cuts through the direct beam.
    V sunlight(V p,V n) const {
        float cosine=dot(n,setup.sun);
        if(cosine<=0 || setup.sun.y<=0)return V(0.f);
        for(int i=0;i<setup.windowCount;i++){
            WindowLight win=windows[i];
            float facing=dot(win.normal,p-win.center),den=-dot(win.normal,setup.sun);
            if(facing<=0 || den<=.00001f || win.treatment==3)continue;
            V d=setup.sun*(facing/den),q=p+d-win.center;
            float u=dot(q,win.right)/win.width,v=q.y/win.height;
            if(fabsf(u)>=.5f || fabsf(v)>=.5f)continue;
            if(win.treatment==1 && fabsf(u)>=.5f*win.opening)continue;
            if(win.treatment==2 && fabsf(fmodf((v+.5f)*12.f,1.f)-.5f)<=.5f*(1-win.opening))continue;
            Hit limit{.999f};
            if(!w.trace<true>(0,Ray(p,d),limit))return setup.sunColor*(win.power*cosine);
        }
        return V(0.f);
    }

    V spill(V p,V n,int owner,int x,int y) const {
        // Stratify the panel width, then rotate samples per pixel to soften
        // individual shadow edges without flicker between identical frames.
        unsigned seed=unsigned(x)*2891336453u+unsigned(y)*747796405u;
        seed=(seed^(seed>>16))*2246822519u;
        float offset=samples==1 ? .5f:float(seed&65535u)/65536.f;
        float phase=samples==1 ? .5f:float(seed>>16)/65536.f;
        V sum=V(0.f);
        for(int j=0;j<setup.directCount;j++){
            Practical light=practicals[j];
            if(owner==light.owner)continue;
            V to=light.center-p;
            bool lamp=light.width==0;
            float facing=-dot(light.normal,to);
            if(!lamp && facing<=0)continue;
            int count=min(samples,8);
            float total=0;
            for(int k=0;k<count;k++){
                float a=(k+offset)/count-.5f;
                float b=fmodf(k*.618034f+phase,1.f)-.5f;
                V d=to+light.right*(a*light.width)+V{0,b*light.height,0};
                float cosine=dot(n,d);
                if(cosine<=0)continue;
                Hit limit{.999f};
                if(w.trace<true>(0,Ray(p,d),limit,light.owner))continue;
                float d2=dot(d,d)+.16f;
                total+=lamp ? cosine/(d2*sqrtf(d2)):cosine*facing*light.width*light.height/(d2*d2);
            }
            sum+=light.color*(light.power*min(2.f,total/count));
        }
        return sum;
    }
    V direct(Softbox key,V p,V n,int x,int y,int ignore=-2) const {
        const V light=key.light,beam=key.beam,u=key.u,v=key.v;
        const float radius=key.radius;
        float sum=0;
        float ideal=0,distance2=max(.01f,dot(light-p,light-p));
        if(dot(light-p,n)>-radius){
            unsigned int hash=(unsigned)x*2891336453u+(unsigned)y*747796405u;
            hash=(hash^(hash>>16))*2246822519u;
            float phase=(hash&65535)*.0000958738f;
            for(int i=0;i<samples;i++){
                float r=samples==1?0:radius*sqrtf((i+.5f)/samples);
                float angle=phase+i*2.399963f;
                V d=light-p+r*(u*cosf(angle)+v*sinf(angle));
                float d2=max(dot(d,d),.01f);
                if(key.curve.x>0){
                    float onAxis=distance2+r*r;
                    ideal+=distance2/(onAxis*(onAxis+.2f));
                }
                float weight=max(0.f,dot(d,n))*max(0.f,-dot(d,beam))/d2;
                if(weight>0){
                    Hit test{.999f};
                    if(!w.trace<true>(0,Ray(p,d),test,ignore))sum+=weight/(d2+.2f);
                }
            }
        }
        if(key.curve.x>0){
            // Divide out the unobscured disk response. Preserve aim,
            // receiver cosine, penumbra and occlusion at the measured level.
            float m=max(.1f,sqrtf(distance2)*.3048f);
            float lux=key.curve.x*powf(min(m,2.f),-key.curve.y);
            if(m>2)lux*=powf(m*.5f,-key.curve.z);
            return key.tint*(lux/250.f*sum/max(ideal,1.e-9f));
        }
        return key.tint*(sum*key.power/samples);
    }
    V rebound(V p,V n,V fill,int x,int y) const {
        V reflected=V(0.f);
        float transmission=1;
        unsigned seed=unsigned(x)*2891336453u+unsigned(y)*747796405u;
        seed=(seed^(seed>>16))*2246822519u;
        for(int j=setup.directCount;j<setup.practicalCount;j++){
            Practical panel=practicals[j];
            V d=panel.center-p;
            float cosine=dot(n,d),facing=-dot(panel.normal,d);
            if(cosine<=0 || facing<=0)continue;
            float area=panel.width*panel.height,r2=dot(d,d)+.01f;
            float factor=cosine*facing*area/(r2*(r2+area*.31831f));
            if(factor<.001f)continue;
            // A small stratified footprint softens secondary shadows.
            int count=samples==1 ? 1:2;
            float visible=0;
            for(int k=0;k<count;k++){
                V target=d;
                if(count>1){
                    float u=(float(seed&65535u)/65536.f+k)*.5f-.5f;
                    float v=fmodf(float(seed>>16)/65536.f+.5f*k,1.f)-.5f;
                    target+=panel.right*(panel.width*u*.75f)+V{0,v*panel.height*.75f,0};
                }
                Hit limit{.999f};
                if(!w.trace<true>(0,Ray(p,target),limit))visible+=1.f/count;
            }
            if(panel.owner==-4)transmission*=1.f-min(.97f,panel.power*visible*factor*.48f);
            else reflected+=panel.color*(factor*visible);
        }
        return (fill+reflected)*transmission;
    }
    V atmosphere(V color,V eye,V p,int x,int y) const {
        V path=p-eye;
        float depth=setup.fog*sqrtf(dot(path,path));
        float trans=expf(-depth);
        Lighting probe=*this;
        probe.samples=1;
        unsigned seed=unsigned(x)*2891336453u+unsigned(y)*747796405u;
        seed=(seed^(seed>>16))*2246822519u;
        int count=samples==1 ? 1:min(8,samples);
        float phase=count==1 ? .5f:float(seed&65535u)/65536.f;
        V scatter=V(0.f);
        for(int k=0;k<count;k++){
            float t=(k+phase)/count;
            V q=eye+t*path;
            V incoming=V(setup.fill*.54f);
            if(setup.sun.y>0)incoming+=sunlight(q,setup.sun)*.29f;
            for(int j=0;j<setup.keyCount;j++)
                incoming+=probe.direct(keys[j],q,unit(keys[j].light-q),x,y)*.085f;
            if(setup.windowCount)incoming+=probe.daylight(q,V{0,1,0})*.11f;
            if(setup.directCount)incoming+=probe.spill(q,unit(-path),-2,x,y)*.12f;
            scatter+=incoming*expf(-t*depth);
        }
        return color*trans+scatter*(depth/count);
    }
    V radiance(V p,LOCAL const Hit &hit,int x,int y,float skyU=.5f,float skyV=.27f) const {
        V energy=setup.fill*(.72f+.26f*hit.n.y-.19f*hit.n.x)*V{.78f,.9f,1.12f};
        if(setup.practicalCount>setup.directCount)energy=rebound(p,hit.n,energy,x,y);
        if(setup.sun.y>0)energy+=sunlight(p,hit.n);
        for(int j=0;j<setup.keyCount;j++)energy+=direct(keys[j],p,hit.n,x,y);
        energy+=hit.glow;
        if(setup.windowCount)energy+=daylight(p,hit.n,skyU,skyV);
        if(setup.directCount)energy+=spill(p,hit.n,hit.owner,x,y);
        return hit.color*hit.color*energy;
    }
    static V develop(V linear) {
        V mapped=linear*(2.51f*linear+.03f)/(linear*(2.43f*linear+.59f)+.14f);
        return root3(high(mapped,V(0.f)));
    }
    V shade(V p,LOCAL const Hit &hit,int x,int y) const {
        return develop(radiance(p,hit,x,y));
    }
};

// A single ray per pixel while moving. The CPU also uses this routine for
// each subpixel of the anti-aliased settled frame.
static V roomPixel(LOCAL const ViewData &frame, LOCAL const Lighting &lighting,int x,int y,LOCAL int &owner) {
    V origin=frame.origin,axis=frame.axis,right=frame.right,up=frame.up;
    int width=frame.width,height=frame.height,samples=frame.samples,selected=frame.selected;
    float scale=frame.scale;
    bool lit=frame.lit!=0;
    const Tree world=lighting.w;
    int i=y*width+x;
    owner=-2;
    V eye=origin+scale*(right*(x+.5f-width*.5f)+up*(height*.5f-y-.5f));
    Hit hit{500};
    if(!world.trace<false>(0,Ray(eye,axis),hit)){
        return V(0.f);
    }
    owner=hit.owner;
    V n=hit.n,pos=eye+axis*hit.t+n*.002f;
    V pigment=hit.color;
    if(hit.owner==-1 && n.y>.99f && fabsf(pos.y)<.01f && fabsf(pigment.x-195.f/255.f)<.0001f){
        float plank=floorf(pos.z*1.6f);
        float seam=pos.z*1.6f-plank;
        float offset=pos.x*.175f+plank*.391f;
        pigment*=seam<.032f || offset-floorf(offset)<.004f ? .77f:1.f+.045f*sinf(plank*32.3f);
    }
    float exposure=1;
    if(samples>1 && !lit){
        V u=unit(cross(n,fabsf(n.y)>.85f ? V{1,0,0}:V{0,1,0})),v=cross(n,u);
        unsigned hash=((unsigned)i*2654435769u);
        hash=(hash^(hash>>16))*2246822519u;
        float phase=(hash&65535)*.0000958738f;
        for(int k=0;k<samples;k++){
            float r=(k+.5f)/samples,theta=k*2.399963f+phase;
            V d=n*sqrtf(1-r)+sqrtf(r)*(u*cosf(theta)+v*sinf(theta));
            Hit test{1.9f};
            if(world.trace<true>(0,Ray(pos,d),test)) exposure-=.62f/samples;
        }
    }
    V sky=unit(up+V{0,1.4f,0}-right*.62f-axis*.68f);
    float light=.74f+.43f*dot(n,sky)+.15f*dot(n,-axis);
    V value=pigment*sqrtf(max(.12f,light*exposure+hit.glow));
    if(lit){
        hit.color=pigment;
        value=lighting.radiance(pos,hit,x,y);
        if(frame.lights.fog>0)value=lighting.atmosphere(value,pos-axis*4.f,pos,x,y);
        value=Lighting::develop(value);
    }
    if(hit.owner==selected && selected>=0)value=value*.96f+V{.01f,.044f,.048f};
    return value;
}
