// Ask the shell for a bounded, encoder-backed surface on the presentation thread.
// Encode into the same command buffer as the local drawable, with independent UVs.
typedef void (^RoomDone)(BOOL);
typedef id<MTLTexture> (*RoomTarget)(id<MTLDevice>, RoomDone __strong *);
static _Atomic(RoomTarget) roomTarget;
__attribute__((used, visibility("default")))
void dm_vision_capture(RoomTarget next) { atomic_store(&roomTarget, next); }

static RoomDone room_encode(id<MTL4CommandBuffer> cb, id<MTLTexture> src, const int crop[4]) {
    RoomTarget next = atomic_load(&roomTarget);
    if (!next) return nil;
    RoomDone done = nil;
    id<MTLTexture> dst = next(g_dev, &done);
    if (!dst) return nil;
    id<MTLBuffer> uv = [g_dev newBufferWithLength:sizeof(float)*PRESENT_UNIFORMS options:MTLResourceStorageModeShared];
    id<MTLResidencySet> set = [g_dev newResidencySetWithDescriptor:[MTLResidencySetDescriptor new] error:nil];
    if (!set || !uv) { done(NO); return nil; }
    [set addAllocation:dst]; [set addAllocation:uv]; [set commit];
    [cb useResidencySet:set];
    int ok = present_encode_m4(cb, src, dst, crop, uv, NULL);
    return ^(BOOL success) { (void)set; (void)dst; (void)uv; done(success && ok); };
}
