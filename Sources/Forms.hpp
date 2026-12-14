// Intersection helpers for the studio models. Work in the primitive's local
// frame so the same silhouette is used for picking, lighting and rendering.
struct Ring { float y,r,z; };
struct Section {PROFILE const Ring* points;int count;};
PROFILE const Ring head[]={{-1,0,.30f},{-.962f,.29f,.31f},{-.914f,.44f,.29f},{-.86f,.55f,.26f},{-.77f,.677f,.213f},{-.67f,.78f,.16f},{-.57f,.864f,.112f},{-.46f,.93f,.063f},{-.21f,.99f,.006f},{.08f,1},{.32f,.975f},{.55f,.9f},{.77f,.72f},{.93f,.43f},{1,0}};
PROFILE const Ring jumper[]={{-1,0},{-.999f,.744f},{-.96f,.777f},{-.8f,.78f},{-.72f,.853f},{-.46f,.845f},{-.13f,.823f},{.24f,.854f},{.49f,.947f},{.605f,.97f},{.72f,.895f},{.84f,.676f},{.96f,.364f},{.999f,.32f},{1,0}};
PROFILE const Ring sleeve[]={{-1,0},{-.999f,.63f},{-.95f,.67f},{-.78f,.68f},{-.72f,.84f},{-.61f,.88f},{-.22f,.84f},{.05f,.9f},{.55f,.99f},{.71f,1},{.79f,.965f},{.85f,.905f},{.91f,.777f},{.95f,.60f},{.978f,.379f},{1,0}};
PROFILE const Ring trouser[]={{-1,0},{-.999f,.63f},{-.88f,.635f},{-.836f,.69f},{-.50f,.74f},{-.12f,.8f},{.45f,.963f},{.77f,1},{.92f,.9f},{1,0}};
PROFILE const Ring pot[]={{-1,0},{-.999f,.77f},{-.94f,.82f},{.67f,.95f},{.7f,.995f},{.96f,1},{.999f,.97f},{1,0}};
PROFILE const Ring leg[]={{-1,0},{-.999f,.63f},{.96f,1},{1,0}};
PROFILE const Ring neck[]={{-1,0},{-.99f,.98f},{-.62f,.92f},{-.3f,.82f},{.23f,.86f},{.999f,1},{1,0}};
static Section section(int form){
    switch(form) {
        case 10:return {head,int(sizeof(head)/sizeof(Ring))};
        case 11:return {jumper,int(sizeof(jumper)/sizeof(Ring))};
        case 12:return {sleeve,int(sizeof(sleeve)/sizeof(Ring))};
        case 13:return {trouser,int(sizeof(trouser)/sizeof(Ring))};
        case 14:return {pot,int(sizeof(pot)/sizeof(Ring))};
        case 15:return {leg,int(sizeof(leg)/sizeof(Ring))};
        default:return {neck,int(sizeof(neck)/sizeof(Ring))};
    }
}
// Intersect a stack of conical sections, then smoothly interpolate the two
// meridian tangents. Off-axis centers let the chin project forward.
static V ringSlope(PROFILE const Ring *rings,V radial,int i){
    Ring l=rings[i-1],h=rings[i];
    return unit(radial*(h.y-l.y)-V{0,h.r-l.r+(h.z-l.z)*radial.z,0});
}
static bool lathe(int type,V q,V dir,V r,LOCAL float &t,LOCAL V &normal){
    auto part=section(type);
    V a=q/r,b=dir/r;
    float shift=max(0.f,-dot(a,b)/dot(b,b));
    a+=b*shift;
    float best=t-shift;
    int index=-1;
    for(int i=1;i<part.count;i++){
        Ring m=part.points[i-1],n=part.points[i];
        float h=n.y-m.y;
        float dr=(n.r-m.r)/h,dz=(n.z-m.z)/h;
        float z0=a.z-m.z-(a.y-m.y)*dz,z1=b.z-b.y*dz;
        float r0=m.r+(a.y-m.y)*dr,r1=b.y*dr;
        float A=b.x*b.x+z1*z1-r1*r1,B=a.x*b.x+z0*z1-r0*r1,C=a.x*a.x+z0*z0-r0*r0;
        float disc=B*B-A*C;
        if(disc<0)continue;
        float k=-B-copysignf(sqrtf(disc),B);
        for(int j=0;j<2;j++){
            float root=j==0?k/(A+1e-18f):C/(k+1e-18f);
            if(root>=best || root+shift<.0002f)continue;
            float u=(a.y+b.y*root-m.y)/h;
            if(u<-.0001f || u>1.0001f)continue;
            best=root;index=i;
        }
    }
    if(index<0)return false;
    t=best+shift;
    auto rings=part.points;
    Ring m=rings[index-1],n=rings[index];
    V p=a+b*best;
    float u=clamp((p.y-m.y)/(n.y-m.y),0.f,1.f);
    float z=p.z-m.z-(n.z-m.z)*u;
    V radial=unit(V{p.x,0,z});
    V core=ringSlope(rings,radial,index),bottom=core,top=core;
    if(index>1 && dot(core,ringSlope(rings,radial,index-1))>.28f)bottom=unit(core+ringSlope(rings,radial,index-1));
    if(index+1<part.count && dot(core,ringSlope(rings,radial,index+1))>.28f)top=unit(core+ringSlope(rings,radial,index+1));
    normal=unit((bottom*(1-u)+top*u)/r);
    return true;
}
// Analytic end caps and barrel. The reflector uses eight sloping panels.
static void clipFace(V a,V b,LOCAL float &lo,LOCAL float &hi,LOCAL V &n,V plane,float limit){
    float d=dot(plane,b),q=limit-dot(plane,a);
    if(fabsf(d)<1e-8f){if(q<0)hi=-1e8f;return;}
    float v=q/d;
    if(d<0){if(v>lo){lo=v;n=plane;}}else hi=min(hi,v);
}
static bool barrel(int form,V origin,V dir,V r,LOCAL float &t,LOCAL V &normal){
    bool horizontal=form!=2;
    if(horizontal){origin=origin.xzy;dir=dir.xzy;r=r.xzy;}
    V a=origin/r,b=dir/r;
    float shift=max(0.f,-dot(a,b)/dot(b,b));
    a+=b*shift;
    float lo=-1e7f,hi=1e7f;V n{};
    clipFace(a,b,lo,hi,n,V{0,1,0},1);clipFace(a,b,lo,hi,n,V{0,-1,0},1);
    if(form==4 || form==5){
        constexpr float k=.70710678f;
        const V faces[]={{1,0,0},{k,0,k},{0,0,1},{-k,0,k},{-1,0,0},{-k,0,-k},{0,0,-1},{k,0,-k}};
        float taper=form==4?.36f:0.f;
        for(int j=0;j<8;j++)clipFace(a,b,lo,hi,n,faces[j]-V{0,taper,0},1-taper);
    }else{
        float A=b.x*b.x+b.z*b.z,B=b.x*a.x+b.z*a.z,C=a.x*a.x+a.z*a.z-1;
        float D=B*B-A*C;
        if(D<0)return false;
        if(A>1e-15f){
            float u=(-B-sqrtf(D))/A;
            if(u>lo){lo=u;n=V{a.x+b.x*u,0,a.z+b.z*u};}
            hi=min(hi,(-B+sqrtf(D))/A);
        }else if(C>0)return false;
    }
    t=lo+shift;
    if(lo>hi || t<.0002f)return false;
    normal=unit(n/r);
    if(horizontal)normal=normal.xzy;
    return true;
}
// March only inside the tightly clipped corner region of a rounded box.
static bool bevel(V q,V dir,V r,float radius,float far,LOCAL float &t,LOCAL V &normal){
    float edge=min(radius,smallest(r)*.995f);
    V inner=r-edge;
    float invLen=1.f/sqrtf(dot(dir,dir));
    for(int i=0;i<18 && t<=far+.00001f;i++){
        V p=q+t*dir;
        V delta=p-low(inner,high(-inner,p));
        float l=sqrtf(dot(delta,delta));
        if(l-edge<.00015f){normal=delta/max(l,.00001f);return true;}
        t+=(l-edge)*invLen;
    }
    return false;
}

// Surface markings are anchored to the head, so they stay flush in profile.
// The nose, hairline and ears remain geometric for side-lighting studies.
static V portrait(V p,V skin){
    if(p.z<.42f)return skin;
    float x=fabsf(p.x),y=p.y;
    float blush=clamp(1.f-11*(x-.594f)*(x-.594f)-36*(y+.264f)*(y+.264f),0.f,1.f);
    V c=skin+blush*blush*V{.025f,-.067f,-.018f};
    float eye=(x-.384f)/.079f,high=(y-.025f)/.108f;
    if(eye*eye+high*high<1){
        float dx=(p.x-roundf(p.x/.384f)*.384f+.021f)/.021f;
        if(dx*dx+32.f*(high-.34f)*(high-.34f)<1)return V{1,.965f,.88f};
        return V{.108f,.076f,.092f}+max(0.f,-high)*V{.114f,.074f,.033f};
    }
    float arch=.252f-1.62f*(x-.374f)*(x-.374f)-.04f*(x-.37f);
    float edge=fabsf(x-.385f)/.157f;
    if(edge*edge+(y-arch)*(y-arch)*960.f<1)return V{.234f,.14f,.112f};
    float smile=-.385f+.99f*x*x;
    if(x<.175f && fabsf(y-smile)<.017f*(1-.68f*x/.175f))return V{.40f,.177f,.15f};
    return c;
}
