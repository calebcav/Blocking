// Coordinates in feet. Y is up. Camera forward at zero pan is toward the subject.
#include <algorithm>
#include <atomic>
#include <cmath>
#include <vector>
#include <dispatch/dispatch.h>
using namespace std;
#include "Bridge.h"
#include "Kernel.hpp"
static_assert(sizeof(Node)==48 && sizeof(Shape)==128 && sizeof(Triangle)==64);
static_assert(sizeof(WindowLight)==80 && sizeof(Practical)==80 && sizeof(Softbox)==112 && sizeof(ViewData)==160);

struct World {
    vector<Triangle> triangles;
    vector<Shape> items;
    vector<Node> nodes;
    void load(const float *rows,int count,World *rig=nullptr){
        items.reserve(count);
        for(int i=0;i<count;i++){
            const float *p=rows+i*18;
            if(p[11]==100){
                V a={p[0],p[1],p[2]},b={p[3],p[4],p[5]},c={p[6],p[10],p[14]};
                V lo=low(a,low(b,c)),hi=high(a,high(b,c));
                Shape sh{};
                sh.p=(lo+hi)*.5f;sh.extent=(hi-lo)*.5f+.0001f;
                sh.col=V{p[7],p[8],p[9]};sh.owner=int(p[13]);sh.form=100;
                sh.texture=(int)triangles.size();
                triangles.push_back({a,b-a,c-a,int(p[15])});items.push_back(sh);
                continue;
            }
            float c=cosf(p[6]),s=sinf(p[6]),ct=cosf(p[14]),st=sinf(p[14]);
            V r={p[3]*.5f,p[4]*.5f,p[5]*.5f};
            float depth=fabsf(st)*r.y+fabsf(ct)*r.z;
            V extent={fabsf(c)*r.x+fabsf(s)*depth,fabsf(ct)*r.y+fabsf(st)*r.z,fabsf(c)*depth+fabsf(s)*r.x};
            float cp=cosf(p[16]),sp=sinf(p[16]),cy=cosf(p[17]),sy=sinf(p[17]);
            if(p[16]!=0 || p[17]!=0){
                float parentDepth=fabsf(sp)*extent.y+fabsf(cp)*extent.z;
                extent=V{fabsf(cy)*extent.x+fabsf(sy)*parentDepth,
                         fabsf(cp)*extent.y+fabsf(sp)*extent.z,
                         fabsf(cy)*parentDepth+fabsf(sy)*extent.x};
            }
            // The active camera is always item zero. Give it a separate tree
            // so the lens and tripod are only visible to reflection rays.
            auto &dest=rig && p[12]>0 && p[13]==0 ? rig->items:items;
            dest.push_back({V{p[0],p[1],p[2]},r,V{p[7],p[8],p[9]},extent,c,s,p[10],p[11],p[12]>0,int(p[13]),ct,st,int(p[15]),cp,sp,cy,sy});
        }
        split(0,int(items.size()));
        if(rig && !rig->items.empty())rig->split(0,int(rig->items.size()));
    }
    int split(int l,int r){
        Node n{V(1.e6f),V(-1.e6f),l,r,-1,-1};
        for(int i=l;i<r;i++){
            auto &a=items[i];n.lo=low(n.lo,a.p-a.extent);n.hi=high(n.hi,a.p+a.extent);
        }
        int idx=(int)nodes.size();nodes.push_back(n);
        if(r-l>4){
            V d=n.hi-n.lo;
            int k=d.x>d.y?0:1;if(d.z>d[k])k=2;
            int mid=(l+r)/2;
            nth_element(items.begin()+l,items.begin()+mid,items.begin()+r,[k](auto &a,auto &b){return a.p[k]<b.p[k];});
            n.left=split(l,mid);split(mid,r);nodes[idx]=n;
        }
        nodes[idx].skip=int(nodes.size());
        return idx;
    }
    Tree tree() const {return {nodes.data(),items.data(),triangles.data()};}
};

struct BlockingStop {
    atomic<bool> requested{false};
    mutable atomic<int> done{0},total{1};
    void begin(int rows) const {done.store(0);total.store(max(rows,1));}
    void advance(int rows=1) const {done.fetch_add(rows,memory_order_relaxed);}
    bool cancelled() const {return requested.load(memory_order_relaxed);}
};
extern "C" BlockingStop *blockingCreateStop(){return new BlockingStop;}
extern "C" void blockingCancel(BlockingStop *stop){stop->requested.store(true,memory_order_relaxed);}
extern "C" int blockingCancelled(const BlockingStop *stop){return stop && stop->cancelled();}
extern "C" float blockingProgress(const BlockingStop *stop){
    return stop ? clamp(float(stop->done.load())/stop->total.load(),0.f,1.f):0.f;
}
extern "C" void blockingReleaseStop(BlockingStop *stop){delete stop;}

// Setup.lightParameters packs seven fixed values and a softbox count,
// then 11 floats per softbox including the individual aim point.
constexpr int lightHeader=8,softboxStride=11;
struct Pass {
    const BlockingStop *stop=nullptr;
    World w,rig;
    const unsigned char *mirrors=nullptr;
    static int surfaceIndex(const Hit &h) {
        return h.owner>=0 ? h.owner+3:(h.n.y>.99f ? 0:h.n.y<-.99f ? 2:1);
    }
    bool reflectedHit(Ray ray,Hit &h) const {
        bool found=w.tree().trace<false>(0,ray,h);
        if(!rig.nodes.empty() && rig.tree().trace<false>(0,ray,h))return true;
        return found;
    }
    bool mirror(const Hit &h) const {
        return h.texture==7 || (mirrors && mirrors[surfaceIndex(h)] && h.glow<=0);
    }
    // In Standard, a mirror replaces the ordinary surface shading with one
    // scene lookup. Skip glossy sampling, indirect paths and mirror recursion.
    V standard(const Lighting &lights,V p,V direction,const Hit &h,int x,int y) const {
        if(!mirror(h))return lights.radiance(p,h,x,y);
        V ray=direction-2*dot(direction,h.n)*h.n;
        Hit other{500};
        if(!reflectedHit(Ray(p,ray),other) || mirror(other))return V(0.f);
        V q=p+ray*other.t+other.n*.001f;
        V value=lights.radiance(q,other,x,y);
        if(lights.setup.fog>0)value=lights.atmosphere(value,p,q,x,y);
        return .96f*value;
    }
    vector<Softbox> keys;
    vector<WindowLight> windows;
    vector<Practical> practicals;
    ViewData frame{};
    V camera,right,up,axis;
    float scale;
    int width=0,height=0,samples=1;
    float *rgb;
    void record(int x,int y,V color) const {
        float *out=rgb+3*(width*y+x);
        for(int j=0;j<3;j++)out[j]=color[j];
    }
    Lighting lighting() const {return {w.tree(),windows.data(),practicals.data(),keys.data(),frame.lights,samples};}
    void configure(const float* args,bool directOnly=false,bool cinematic=false){
        Illumination &l=frame.lights;
        l.fill=args[6];
        l.keyCount=int(args[lightHeader-1]);
        const float *src=args+lightHeader;
        for(int i=0;i<l.keyCount;i++,src+=softboxStride){
            Softbox key{};
            key.light={src[0],src[1],src[2]};
            V target={src[3],src[4],src[5]};
            key.beam=unit(target-key.light);
            key.u=unit(cross(key.beam,V{0,1,0}));
            if(dot(key.u,key.u)<.01f)key.u=V{1,0,0};
            key.v=cross(key.u,key.beam);
            key.radius=src[6];key.power=src[7];
            key.tint={src[8],src[9],src[10]};
            keys.push_back(key);
        }
        l.sun={src[0],src[1],src[2]};
        l.sunColor={src[3],src[4],src[5]};
        l.fog=src[6];src+=7;
        for(auto &key:keys){
            key.curve={src[0],src[1],src[2]};
            src+=3;
        }
        l.windowCount=int(*src++);
        for(int i=0;i<l.windowCount;i++,src+=9){
            const float *win=src;
            float c=cosf(win[3]),s=sinf(win[3]);
            windows.push_back({V{win[0],win[1],win[2]},V{s,0,c},V{c,0,-s},win[4],win[5],win[6],int(win[7]),win[8]});
        }
        int surfaces=int(*src++);
        const float *rest=src+12*surfaces;
        l.practicalCount=int(*rest++);
        for(int i=0;i<l.practicalCount;i++,rest+=11){
            float c=cosf(rest[3]),s=sinf(rest[3]);
            practicals.push_back({V{rest[0],rest[1],rest[2]},V{s,0,c},V{c,0,-s},V{rest[7],rest[8],rest[9]},rest[4],rest[5],rest[6],int(rest[10])});
        }
        l.directCount=l.practicalCount;
        if(!directOnly && surfaces>0)bounce(src,surfaces,cinematic);
    }
    // Estimate incident irradiance once per panel, before shading pixels.
    // Keeping the secondary sources separate prevents recursive lighting.
    void bounce(const float *src,int count,bool cinematic){
        Lighting probe=lighting();
        probe.samples=4;
        vector<Practical> walls,modifiers;
        for(int i=0;i<count;i++,src+=12){
            if(stop && stop->cancelled())return;
            int role=int(src[10]);
            if(cinematic && role==0)continue; // Cinema traces actual walls.
            V normal={sinf(src[3]),0,cosf(src[3])},right={normal.z,0,-normal.x};
            V center={src[0],src[1],src[2]};
            float offset=src[11]*.5f+.02f;
            Practical panel{center+offset*normal,normal,right,V(1.f),src[4],src[5],src[9],-4};
            if(role==3){modifiers.push_back(panel);continue;}
            V face=role==2 ? -normal:normal;
            V incident=V(0.f);
            constexpr int nx=5,ny=4;
            for(int a=0;a<nx;a++)for(int b=0;b<ny;b++){
                V p=center+face*offset+right*(((a+.5f)/nx-.5f)*src[4])+V{0,((b+.5f)/ny-.5f)*src[5],0};
                for(const auto &key:keys)incident+=probe.direct(key,p,face,a,b);
                if(frame.lights.windowCount)incident+=probe.daylight(p,face)+probe.sunlight(p,face);
                if(frame.lights.directCount)incident+=probe.spill(p,face,-2,a,b);
            }
            panel.color=incident*V{src[6],src[7],src[8]}*(src[9]*.31831f/(nx*ny));
            if(biggest(panel.color)<.00001f)continue;
            panel.owner=-3;
            (role==0 ? walls:modifiers).push_back(panel);
        }
        if(walls.size()>12){
            auto score=[](const Practical &p){return biggest(p.color)*p.width*p.height;};
            stable_sort(walls.begin(),walls.end(),[&](auto &a,auto &b){return score(a)>score(b);});
            walls.resize(12);
        }
        practicals.insert(practicals.end(),walls.begin(),walls.end());
        practicals.insert(practicals.end(),modifiers.begin(),modifiers.end());
        frame.lights.practicalCount=int(practicals.size());
    }
    void cameraBasis(const float *args,int width){
        camera={args[0],args[1],args[2]};
        float a=args[3],t=args[4];
        axis={sinf(a)*cosf(t),sinf(t),cosf(a)*cosf(t)};
        right={-cosf(a),0,sinf(a)};
        up=cross(right,axis);
        scale=2*tanf(args[5]*.5f)/width;
    }
    void row(int y) const{
        if(stop && stop->cancelled())return;
        for(int x=0;x<width;x++){
            V dir=axis+right*((x+.5f-width*.5f)*scale)+up*((height*.5f-y-.5f)*scale);
            Hit hit{500};
            V value=V(.0053f); // Matches the original 10/255 background.
            if(w.tree().trace<false>(0,Ray(camera,dir),hit)){
                V p=camera+dir*hit.t+hit.n*.001f;
                value=standard(lighting(),p,dir,hit,x,y);
                if(frame.lights.fog>0)value=lighting().atmosphere(value,camera,p,x,y);
            }
            record(x,y,value);
        }
        if(stop)stop->advance();
    }
};
#include "Cinema.hpp"

extern "C" void blockingMeasure(const float *args,const float *rows,int count,float x,float y,float z,int subject,float *result){
    Pass pass;
    pass.w.load(rows,count);
    pass.configure(args,true);
    pass.samples=48;
    V p={x,y,z};
    for(auto key:pass.keys){
        key.curve={250,0,0};
        key.tint=V(1.f);
        *result++=clamp(pass.lighting().direct(key,p,unit(key.light-p),0,0,subject).x,0.f,1.f);
    }
}

extern "C" void blockingCapture(const float *args,const float *rows,int count,const unsigned char *mirrors,int width,int height,int samples,float *dst,const BlockingStop *stop){
    if(stop && stop->cancelled())return;
    Pass pass;
    pass.stop=stop;
    pass.mirrors=mirrors;
    pass.w.load(rows,count,&pass.rig);
    pass.cameraBasis(args,width);
    pass.configure(args);
    pass.width=width;pass.height=height;pass.samples=samples;pass.rgb=dst;
    if(stop)stop->begin(height);
    dispatch_apply_f(height,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),&pass,
        [](void *arg,size_t row){static_cast<const Pass*>(arg)->row((int)row);});
}

// A ray with unit axial component returns the perpendicular distance to
// the focus plane, including at the edges of the monitor.
extern "C" float blockingFocusDepth(const float *args,const float *rows,int count,float u,float v){
    Pass eye;
    eye.w.load(rows,count);
    eye.cameraBasis(args,1);
    V d=eye.axis+eye.right*((u-.5f)*eye.scale)+eye.up*((.5f-v)*eye.scale*args[6]);
    Hit hit{500};
    return eye.w.tree().trace<false>(0,Ray(eye.camera,d),hit) ? hit.t : -1.f;
}

struct LensPass: Pass {
    struct Sample {float x,y,dx,dy;};
    vector<Sample> pattern;
    float inverseFocus;
    void row(int y) const {
        if(stop && stop->cancelled())return;
        const Lighting lights=lighting();
        const Tree tree=w.tree();
        for(int x=0;x<width;x++){
            // Rotate a stratified disk per pixel. The seed stays fixed while
            // pulling focus, avoiding a different noise pattern each frame.
            unsigned hash=unsigned(x)*2891336453u+unsigned(y)*747796405u;
            hash=(hash^(hash>>16))*2246822519u;
            float angle=(hash&65535u)*.0000958738f;
            float c=cosf(angle),s=sinf(angle);
            V center=axis+right*((x+.5f-width*.5f)*scale)+up*((height*.5f-y-.5f)*scale);
            V sum=V(0.f);
            int i=0;
            for(const auto &sample:pattern){
                V offset=right*(sample.x*c-sample.y*s)+up*(sample.x*s+sample.y*c);
                // All pupil rays for a given subpixel meet in the same plane.
                V origin=camera+offset;
                V dir=center+right*sample.dx+up*sample.dy-offset*inverseFocus;
                Hit hit{500};
                if(tree.trace<false>(0,Ray(origin,dir),hit)){
                    V p=origin+dir*hit.t+hit.n*.001f;
                    V value=standard(lights,p,dir,hit,x+i*23,y+i*47);
                    if(frame.lights.fog>0)value=lights.atmosphere(value,origin,p,x+i*23,y+i*47);
                    sum+=value;
                }else sum+=V(.005f);
                i++;
            }
            record(x,y,sum/float(pattern.size()));
        }
        if(stop)stop->advance();
    }
};
extern "C" void blockingLens(const float *args,const float *rows,int count,const unsigned char *mirrors,int width,int height,int samples,float focus,float radius,float *dst,const BlockingStop *stop){
    if(stop && stop->cancelled())return;
    LensPass pass;
    pass.mirrors=mirrors;
    pass.w.load(rows,count,&pass.rig);
    pass.cameraBasis(args,width);
    pass.configure(args);
    pass.width=width;pass.height=height;pass.rgb=dst;pass.stop=stop;
    pass.inverseFocus=1.f/focus;
    pass.samples=samples>=20 ? 4:samples>=8 ? 3:2;
    int rays=clamp(samples,3,64);
    for(int i=0;i<rays;i++){
        float r=radius*sqrtf((i+.5f)/rays);
        float t=i*2.399963f;
        float dx=(i+.5f)/rays-.5f;
        float dy=((i*5)%rays+.5f)/rays-.5f;
        pass.pattern.push_back({r*cosf(t),r*sinf(t),dx*pass.scale,dy*pass.scale});
    }
    if(stop)stop->begin(height);
    dispatch_apply_f(height,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),&pass,
        [](void *arg,size_t y){static_cast<const LensPass*>(arg)->row(int(y));});
}

// Apply the camera response before tone mapping. The all-sharp path
// retains its original 2x2 display-space resolve for existing projects.
struct Development {
    const float *rgb;
    unsigned char *dst;
    int width,scale;
    V gain;
    const BlockingStop *stop;
    V pixel(int x,int y) const {
        const float *p=rgb+3*(y*width*scale+x);
        V color=Lighting::develop(V{p[0],p[1],p[2]}*gain);
        return 255.f*low(V(1.f),color);
    }
    void row(int y) const {
        if(stop && stop->cancelled())return;
        auto output=dst+4*y*width;
        for(int x=0;x<width;x++,output+=4){
            if(scale==1){
                V color=pixel(x,y);
                for(int j=0;j<3;j++)output[j]=(unsigned char)color[j];
            }else{
                V a=pixel(x*2,y*2), b=pixel(x*2+1,y*2);
                V c=pixel(x*2,y*2+1), d=pixel(x*2+1,y*2+1);
                for(int j=0;j<3;j++)output[j]=(int(a[j])+int(b[j])+int(c[j])+int(d[j])+2)/4;
            }
            output[3]=255;
        }
    }
};
extern "C" void blockingDevelop(const float *rgb,int width,int height,int scale,float red,float green,float blue,unsigned char *dst,const BlockingStop *stop){
    if(stop && stop->cancelled())return;
    Development pass{rgb,dst,width,scale,V{red,green,blue},stop};
    dispatch_apply_f(height,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),&pass,
        [](void *arg,size_t y){static_cast<const Development*>(arg)->row(int(y));});
}

struct RoomPass: Pass {
    unsigned char *rgba;
    vector<int> owners;
    RoomPass(const float *args,const float *rows,int count) {
        w.load(rows,count);
        frame.origin={args[0],args[1],args[2]};
        float a=args[3],t=args[4];
        frame.axis={sinf(a)*cosf(t),sinf(t),cosf(a)*cosf(t)};
        frame.right={-cosf(a),0,sinf(a)};
        frame.up=cross(frame.right,frame.axis);
    }
    void prepare(const float *args,int width,int height,int n){
        samples=n;frame.samples=n;frame.width=width;frame.height=height;
        frame.lit=args[7]>0;
        if(frame.lit)configure(args+8);
        frame.scale=args[5];frame.selected=int(args[6]);
    }
    void row(int y){
        if(stop && stop->cancelled())return;
        Lighting lights=lighting();
        for(int x=0;x<frame.width;x++){
            int i=y*frame.width+x;
            V value=roomPixel(frame,lights,x,y,owners[i]);
            auto out=rgba+4*i;
            for(int j=0;j<3;j++)out[j]=(unsigned char)(255*clamp(value[j],0.f,1.f));
            out[3]=owners[i]==-2?0:255;
        }
    }
};
extern "C" void blockingOutline(int selected,int width,int height,const int *owners,unsigned char *pixels) {
        if(selected<0)return;
        for(int y=1;y<height-1;y++)for(int x=1;x<width-1;x++){
            int i=y*width+x;
            if(owners[i]==selected)continue;
            if(owners[i-1]==selected || owners[i+1]==selected || owners[i-width]==selected || owners[i+width]==selected){
                auto p=pixels+4*i;p[0]=105;p[1]=232;p[2]=230;p[3]=255;
            }
        }
}
extern "C" int blockingPick(const float *args,const float *rows,int count){
    RoomPass room(args,rows,count);
    Hit hit{500};
    return room.w.tree().trace<false>(0,Ray(room.frame.origin,room.frame.axis),hit) ? hit.owner:-1;
}
static void roomFrame(const float *args,const float *rows,int count,int width,int height,int samples,unsigned char *dst,const BlockingStop *stop,float factor=1){
    RoomPass room(args,rows,count);
    if(stop && stop->cancelled())return;
    room.stop=stop;
    room.prepare(args,width,height,samples);
    room.frame.scale*=factor;
    room.rgba=dst;
    room.owners.resize(width*height);
    dispatch_apply_f(height,dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),&room,
        [](void *arg,size_t y){static_cast<RoomPass*>(arg)->row((int)y);});
    if(!stop || !stop->cancelled())blockingOutline(room.frame.selected,width,height,room.owners.data(),dst);
}

// Resolve premultiplied pixels before passing the frame to Swift. Quick
// interaction frames stay at native resolution and incur no extra allocation.
static void resolveRoom(const float *args,const float *rows,int count,int width,int height,int samples,unsigned char *dst,const BlockingStop *stop=nullptr){
    if(stop && stop->cancelled())return;
    if(samples<8){
        roomFrame(args,rows,count,width,height,samples,dst,stop);
        return;
    }
    vector<unsigned char> buffer(size_t(width)*height*16);
    roomFrame(args,rows,count,2*width,2*height,max(4,samples/3),buffer.data(),stop,.5f);
    for(int y=0;y<height;y++){
        if(stop && stop->cancelled())return;
        const auto *top=buffer.data()+16*width*y;
        const auto *bottom=top+8*width;
        for(int x=0;x<width;x++){
            for(int k=0;k<4;k++){
                int i=8*x+k;
                dst[4*(y*width+x)+k]=(top[i]+top[i+4]+bottom[i]+bottom[i+4]+2)/4;
            }
        }
    }
}
extern "C" void blockingRoomStill(const float *args,const float *rows,int count,int width,int height,int samples,unsigned char *dst,const BlockingStop *stop){
    resolveRoom(args,rows,count,width,height,samples,dst,stop);
}
extern "C" void blockingRoom(const float *args,const float *rows,int count,int width,int height,int samples,unsigned char *dst){
    resolveRoom(args,rows,count,width,height,samples,dst);
}

extern "C" void *blockingMakeScene(const float *args,const float *rows,int count,int width,int height){
    RoomPass *room=new RoomPass(args,rows,count);
    room->prepare(args,width,height,1);
    return room;
}
extern "C" const void *blockingSceneBuffer(const void *scene,int slot,int *byteCount){
    auto &room=*static_cast<const RoomPass*>(scene);
    auto data=[&](const auto &array)->const void*{
        *byteCount=int(array.size()*sizeof(array[0]));
        return array.data();
    };
    switch(slot){
        case 0:*byteCount=sizeof(room.frame);return &room.frame;
        case 1:return data(room.w.nodes);
        case 2:return data(room.w.items);
        case 3:return data(room.w.triangles);
        case 4:return data(room.windows);
        case 5:return data(room.practicals);
        case 6:return data(room.keys);
        default:*byteCount=0;return nullptr;
    }
}
extern "C" void blockingFreeScene(void *scene){delete static_cast<RoomPass*>(scene);}
