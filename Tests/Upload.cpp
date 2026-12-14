// Check the scene upload contract on machines that have no Metal device.
// This consumes the exact seven input buffers, but runs the kernel on the CPU.
#include <algorithm>
#include <cmath>
#include <cassert>
#include "Upload.h"
using namespace std;
#include "../Sources/Kernel.hpp"

template<typename T> static const T* getBuffer(const void *scene,int slot,int count=-1){
    int bytes=0;
    const void *data=blockingSceneBuffer(scene,slot,&bytes);
    assert(bytes%sizeof(T)==0 && (count<0 || bytes==count*sizeof(T)));
    return static_cast<const T*>(data);
}
extern "C" void testUpload(const void *scene,int *owners,unsigned char *rgba){
    const ViewData frame=*getBuffer<ViewData>(scene,0,1);
    Tree tree={getBuffer<Node>(scene,1),getBuffer<Shape>(scene,2),getBuffer<Triangle>(scene,3)};
    Lighting lights={tree,getBuffer<WindowLight>(scene,4,frame.lights.windowCount),
                     getBuffer<Practical>(scene,5,frame.lights.practicalCount),
                     getBuffer<Softbox>(scene,6,frame.lights.keyCount),frame.lights,frame.samples};
    for(int y=0;y<frame.height;y++)for(int x=0;x<frame.width;x++){
        int i=y*frame.width+x;
        V rgb=roomPixel(frame,lights,x,y,owners[i]);
        for(int j=0;j<3;j++)rgba[i*4+j]=static_cast<unsigned char>(clamp(rgb[j],0.f,1.f)*255.f);
        rgba[i*4+3]=owners[i]==-2 ? 0:255;
    }
    blockingOutline(frame.selected,frame.width,frame.height,owners,rgba);
}
