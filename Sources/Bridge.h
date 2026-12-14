#pragma once
#ifdef __cplusplus
extern "C" {
#endif
int blockingPick(const float *args,const float *rows,int count);
void blockingRoom(const float *args,const float *rows,int count,int width,int height,int samples,unsigned char *dst);
// The still pass checks this shared stop flag between rows. Only the caller
// releases it, after the renderer has returned.
typedef struct BlockingStop BlockingStop;
BlockingStop *blockingCreateStop(void);
void blockingCancel(BlockingStop *stop);
void blockingReleaseStop(BlockingStop *stop);
float blockingProgress(const BlockingStop *stop);
int blockingCancelled(const BlockingStop *stop);
void blockingCinema(const float *args,const float *rows,int count,const float *materials,int width,int height,int samples,float focus,float radius,float *dst,const BlockingStop *stop);
// Camera passes write scene-linear RGB. The room preview stays display-referred.
void blockingMeasure(const float *args,const float *rows,int count,float x,float y,float z,int subject,float *result);
// The optional mirror mask follows the same floor, walls, ceiling, items order as cinema materials.
void blockingCapture(const float *args,const float *rows,int count,const unsigned char *mirrors,int width,int height,int samples,float *dst,const BlockingStop *stop);
void blockingDevelop(const float *rgb,int width,int height,int scale,float red,float green,float blue,unsigned char *dst,const BlockingStop *stop);
// Camera includes the height / width ratio at index 6. Sensor coordinates run from 0 to 1 with the origin at the upper left.
float blockingFocusDepth(const float *camera,const float *rows,int count,float u,float v);
void blockingLens(const float *args,const float *rows,int count,const unsigned char *mirrors,int width,int height,int samples,float focus,float radius,float *dst,const BlockingStop *stop);
void blockingRoomStill(const float *args,const float *rows,int count,int width,int height,int samples,unsigned char *dst,const BlockingStop *stop);
void blockingOutline(int selected,int width,int height,const int *owners,unsigned char *pixels);
// Buffers belong to the scene until blockingFreeScene. Metal copies them at upload.
void *blockingMakeScene(const float *args,const float *rows,int count,int width,int height);
const void *blockingSceneBuffer(const void *scene,int slot,int *byteCount);
void blockingFreeScene(void *scene);
#ifdef __cplusplus
}
#endif
