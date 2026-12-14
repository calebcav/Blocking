// CPU camera pass. Trace low-frequency diffuse illumination separately from
// lens rays so the cost of two diffuse bounces stays bounded at UHD.
struct CinemaPass : Pass {
    struct Finish {float reflectance,roughness,metal,bounce;};
    struct Probe {
        V pos,normal,indirect;
        float ambient;
        int owner;
    };
    const float *finishes;
    vector<Probe> probes;
    vector<V> filtered;
    int step,columns,lines,paths,rays;
    float pupil,inverseFocus;
    bool cancelled() const {return stop && stop->cancelled();}
    static unsigned mixBits(unsigned x){
        x^=x>>16;x*=0x7feb352du;x^=x>>15;x*=0x846ca68bu;return x^(x>>16);
    }
    static float uniform(unsigned x){return (mixBits(x)>>8)*(1.f/16777216.f);}
    static V tangent(V n){
        return unit(cross(n,fabsf(n.y)>.9f ? V{1,0,0}:V{0,1,0}));
    }
    V direction(float x,float y) const {
        return axis+right*((x-width*.5f)*scale)+up*((height*.5f-y)*scale);
    }
    Finish finish(const Hit &h) const {
        // Only the glass is silvered. The frame and stand use their finish.
        if(h.texture==7)return {.96f,0,0,0};
        int index=surfaceIndex(h);
        const float *m=finishes+4*index;
        return {m[0],m[1],m[2],m[3]};
    }
    // Cosine-weighted hemisphere. The cosine and Lambertian normalization
    // cancel the sampling density, leaving only diffuse reflectance per hit.
    static V diffuseRay(V n,float u,float v){
        V t=tangent(n);
        float phi=6.2831853f*v;
        return t*(sqrtf(u)*cosf(phi))+cross(n,t)*(sqrtf(u)*sinf(phi))+n*sqrtf(1-u);
    }
    Probe gather(V p,const Hit &hit,unsigned seed) const {
        Lighting indirect=lighting();
        indirect.samples=1;
        indirect.setup.fill=0; // Artistic fill is applied at the receiver once.
        V sum=V(0.f);
        float blocked=0;
        const float phase=uniform(seed);
        for(int k=0;k<paths;k++){
            V origin=p,throughput=V(1.f);
            V d=diffuseRay(hit.n,(k+.5f)/paths,phase+k*.61803399f);
            for(int depth=0;depth<2;depth++){
                Hit next{500};
                if(!indirect.w.trace<false>(0,Ray(origin,d),next))break;
                if(depth==0)blocked+=max(0.f,1.f-next.t/1.75f);
                Finish surface=finish(next);
                if(surface.bounce<=0)break;
                origin+=d*next.t+next.n*.002f;
                // Sample real sources at each hit. Emission is already
                // accounted for by direct lighting at the previous hit.
                next.glow=0;
                next.color=low(next.color,V(.94f));
                throughput*=surface.bounce*(1-surface.reflectance)*expf(-indirect.setup.fog*next.t);
                V contribution=throughput*indirect.radiance(origin,next,k,depth);
                // Limit isolated hot samples near a calibrated diffuser.
                sum+=contribution*min(1.f,12.f/max(.001f,biggest(contribution)));
                if(depth==1)break;
                throughput*=next.color*next.color;
                if(biggest(throughput)<.005f)break;
                d=diffuseRay(next.n,uniform(seed+unsigned(2*k+1)),uniform(seed+unsigned(2*k+2)));
            }
        }
        return {p,hit.n,sum/float(paths),1-.82f*blocked/paths,hit.owner};
    }
    void sampleRow(int y){
        if(cancelled())return;
        for(int x=0;x<columns;x++){
            if((x&15)==0 && cancelled())return;
            V dir=direction((x+.5f)*step,(y+.5f)*step);
            Hit h{500};
            if(w.tree().trace<false>(0,Ray(camera,dir),h))
                probes[y*columns+x]=gather(camera+dir*h.t+h.n*.002f,h,mixBits(unsigned(y*columns+x)));
        }
        if(stop)stop->advance(step);
    }
    // Reject samples across object boundaries, corners and depth edges.
    float weight(const Probe &q,int owner,V p,V n,float tolerance) const {
        if(owner!=q.owner)return 0;
        float alignment=dot(q.normal,n);
        if(alignment<.75f)return 0;
        float a=max(0.f,1.f-fabsf(dot(q.pos-p,n))/tolerance);
        return a*alignment*alignment*alignment*alignment;
    }
    template<bool wide> void filterRow(int y){
        // A second, wider pass smooths slowly varying wall illumination.
        // Never modify the data being read by another filter task.
        constexpr int stride=wide ? 2:1;
        if(cancelled())return;
        for(int x=0;x<columns;x++){
            int i=y*columns+x;
            const Probe &q=probes[i];
            if(dot(q.normal,q.normal)<.5f)continue;
            float tolerance=.04f+scale*step*dot(q.pos-camera,axis)*1.8f;
            float total=0;
            V sum=V(0.f);
            for(int b=y-3*stride;b<=y+3*stride;b+=stride){
                if(b<0 || b>=lines)continue;
                for(int a=x-3*stride;a<=x+3*stride;a+=stride){
                    if(a<0 || a>=columns)continue;
                    const Probe &v=probes[b*columns+a];
                    float w=weight(v,q.owner,q.pos,q.normal,tolerance);
                    float r2=float((a-x)*(a-x)+(b-y)*(b-y));
                    w/=1+.33f*r2/(stride*stride);
                    total+=w;
                    sum+=(wide ? filtered[b*columns+a]:v.indirect)*w;
                }
            }
            V result=sum/max(.001f,total);
            if(wide)probes[i].indirect=result;
            else filtered[i]=result;
        }
    }
    V lookup(int x,int y,V p,const Hit &hit,float &ambient) const {
        float u=(x+.5f)/step-.5f,v=(y+.5f)/step-.5f;
        int a=int(floorf(u)),b=int(floorf(v));
        float tolerance=.06f+scale*step*dot(p-camera,axis)*2.f;
        V indirect=V(0.f);
        float total=0,ao=0;
        for(int j=b;j<=b+1;j++)for(int i=a;i<=a+1;i++){
            int k=clamp(j,0,lines-1)*columns+clamp(i,0,columns-1);
            float w=weight(probes[k],hit.owner,p,hit.n,tolerance)*(1-fabsf(i-u))*(1-fabsf(j-v));
            total+=w;
            indirect+=probes[k].indirect*w;
            ao+=probes[k].ambient*w;
        }
        if(total<.0001f){ambient=1;return V(0.f);}
        ambient=ao/total;
        return indirect/total;
    }
    static V fresnel(const Finish &m,const Hit &h,V view){
        float a=1-clamp(dot(view,h.n),0.f,1.f);
        V normal=m.reflectance*(1-m.metal+m.metal*h.color*h.color);
        return normal+(1-normal)*(a*a*a*a*a);
    }
    V reflection(V p,V reflected,unsigned seed,int index,float roughness) const {
        Lighting lights=lighting();
        lights.samples=2;
        V sum=V(0.f),throughput=V(1.f);
        for(int depth=0;depth<2;depth++){
            if(roughness>0){
                float phi=uniform(seed)*6.2831853f+index*2.399963f;
                float r=roughness*roughness*sqrtf((index+.5f)/rays);
                V t=tangent(reflected);
                reflected=unit(reflected+r*(t*cosf(phi)+cross(reflected,t)*sinf(phi)));
            }
            Hit h{500};
            if(!reflectedHit(Ray(p,reflected),h))break;
            V q=p+reflected*h.t+h.n*.002f;
            V light=h.texture==7 ? V(0.f):lights.radiance(q,h,int(seed&65535u),index);
            if(lights.setup.fog>0)light=lights.atmosphere(light,p,q,index,int(seed&65535u));
            Finish m=finish(h);
            if(m.reflectance<.8f || h.glow>0 || depth==1){sum+=throughput*light;break;}
            V f=fresnel(m,h,-reflected);
            sum+=throughput*light*(1-f);
            throughput*=f;
            reflected=reflected-2*dot(reflected,h.n)*h.n;
            roughness=m.roughness;
            p=q;
        }
        return sum;
    }
    V shade(V eye,V dir,const Hit &hit,int x,int y,int index,unsigned seed) const {
        V p=eye+dir*hit.t+hit.n*.002f;
        Lighting lights=lighting();
        float ambient;
        V indirect=lookup(x,y,p,hit,ambient);
        lights.setup.fill*=ambient;
        int sx=x+23*index,sy=y+47*index;
        float u=(index+uniform(seed+2))/rays;
        float v=fmodf(index*.618034f+uniform(seed+3),1.f);
        V result=hit.texture==7 ? V(0.f):lights.radiance(p,hit,sx,sy,u,v)+indirect*hit.color*hit.color;
        Finish m=finish(hit);
        if(m.reflectance>0 && hit.glow<=0){
            V view=-unit(dir);
            V normal=hit.n;
            V outgoing=2*dot(view,normal)*normal-view;
            V f=fresnel(m,hit,view);
            V reflected=reflection(p,outgoing,seed,index,m.roughness);
            // A directional sun has no visible mesh for the reflected ray
            // to hit. Give it a roughness-dependent highlight with shadows.
            if(lights.setup.sun.y>0 && dot(normal,lights.setup.sun)>0){
                float alpha=max(.0025f,m.roughness*m.roughness);
                float q=max(0.f,dot(outgoing,lights.setup.sun));
                float lobe=alpha/(alpha+1-q);
                if(lobe>.02f)reflected+=lights.sunlight(p,normal)*lobe*lobe;
            }
            result=result*(1-f)+reflected*f;
        }
        if(lights.setup.fog>0)result=lights.atmosphere(result,eye,p,sx,sy);
        return result;
    }
    void finalRow(int y) const {
        if(cancelled())return;
        for(int x=0;x<width;x++){
            if((x&31)==0 && cancelled())return;
            V result=V(0.f);
            unsigned seed=mixBits(unsigned(y*width+x));
            float phase=uniform(seed+1)*6.2831853f;
            for(int k=0;k<rays;k++){
                float a=phase+k*2.399963f,r=pupil*sqrtf((k+.5f)/rays);
                V offset=r*(right*cosf(a)+up*sinf(a));
                // Stratify both sensor axes and rotate the pupil independently.
                float u=(k+.5f)/rays,v=((k*(rays/2+1))%rays+.5f)/rays;
                V dir=direction(x+u,y+v)-offset*inverseFocus;
                V eye=camera+offset;
                Hit h{500};
                if(w.tree().trace<false>(0,Ray(eye,dir),h))result+=shade(eye,dir,h,x,y,k,seed);
                else result+=V(.0053f);
            }
            record(x,y,result/float(rays));
        }
        if(stop)stop->advance(2);
    }
    void run(int quality){
        // All tasks own disjoint output rows. Each dispatch is a barrier
        // before the next one reads neighboring probes.
        bool exporting=quality>=20;
        step=max(2,(max(width,height)+1023)/1024);
        columns=(width+step-1)/step;lines=(height+step-1)/step;
        paths=exporting ? 24:quality>=10 ? 12:8;
        rays=pupil>0 ? (exporting ? 16:8):(exporting ? 8:4);
        samples=exporting ? 6:4;
        if(stop)stop->begin(lines*step+height*2);
        probes.resize(columns*lines);
        filtered.resize(columns*lines);
        auto queue=dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0);
        dispatch_apply_f(lines,queue,this,[](void *arg,size_t y){static_cast<CinemaPass*>(arg)->sampleRow(int(y));});
        if(cancelled())return;
        dispatch_apply_f(lines,queue,this,[](void *arg,size_t y){static_cast<CinemaPass*>(arg)->filterRow<false>(int(y));});
        if(cancelled())return;
        dispatch_apply_f(lines,queue,this,[](void *arg,size_t y){static_cast<CinemaPass*>(arg)->filterRow<true>(int(y));});
        if(cancelled())return;
        dispatch_apply_f(height,queue,this,[](void *arg,size_t y){static_cast<CinemaPass*>(arg)->finalRow(int(y));});
    }
};

extern "C" void blockingCinema(const float *args,const float *rows,int count,const float *materials,int width,int height,int samples,float focus,float radius,float *dst,const BlockingStop *stop){
    if(stop && stop->cancelled())return;
    CinemaPass pass;
    pass.stop=stop;
    pass.w.load(rows,count,&pass.rig);
    pass.cameraBasis(args,width);
    pass.configure(args,false,true);
    pass.width=width;pass.height=height;pass.rgb=dst;
    pass.pupil=radius;pass.inverseFocus=1.f/focus;
    pass.finishes=materials;
    pass.run(samples);
}
