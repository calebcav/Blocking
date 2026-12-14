// Kernel.hpp is prepended by shader.sh for Metal runtime compilation.
static_assert(sizeof(Node)==48 && sizeof(Shape)==128 && sizeof(Triangle)==64,"Geometry buffer layout");
static_assert(sizeof(WindowLight)==80 && sizeof(Practical)==80 && sizeof(Softbox)==112 && sizeof(ViewData)==160,"Lighting buffer layout");

kernel void blockingPreview(
    constant ViewData &input [[buffer(0)]],
    device const Node *nodes [[buffer(1)]],
    device const Shape *shapes [[buffer(2)]],
    device const Triangle *faces [[buffer(3)]],
    device const WindowLight *windows [[buffer(4)]],
    device const Practical *practicals [[buffer(5)]],
    device const Softbox *keys [[buffer(6)]],
    device uchar4 *pixels [[buffer(7)]],
    device int *owners [[buffer(8)]],
    uint2 pos [[thread_position_in_grid]]) {
    if(pos.x>=uint(input.width) || pos.y>=uint(input.height))return;
    ViewData frame=input;
    Tree scene={nodes,shapes,faces};
    Lighting lights={scene,windows,practicals,keys,frame.lights,frame.samples};
    int owner=-2;
    V rgb=roomPixel(frame,lights,int(pos.x),int(pos.y),owner);
    uint index=pos.y*uint(input.width)+pos.x;
    pixels[index]=uchar4(uchar3(clamp(rgb,0.f,1.f)*255.f),uchar(owner==-2 ? 0:255));
    owners[index]=owner;
}
