// Private implementation included by RoomPeer.m. Every WebRTC sender retains its
// own RTP timestamps, pacing, loss feedback and lifetime. Only the H.264 payload
// for a matching Metal capture and compatible encoder settings may be reused.
#import <LiveKitWebRTC/RTCVideoEncoderH264.h>

static dispatch_queue_t RoomCodecQueue(void) {
    static dispatch_queue_t q;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        q = dispatch_queue_create("NX2Vision.h264", dispatch_queue_attr_make_with_qos_class(
            DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    });
    return q;
}

@class RoomEncoder;
@interface RoomFrameJob : NSObject
@property uint64_t capture;
@property uint32_t stamp;
@property BOOL key;
@property(nonatomic, strong) NSMapTable<RoomEncoder *, NSNumber *> *subscribers;
@property(nonatomic, strong) LKRTCEncodedImage *result;
@property(nonatomic, strong) id<LKRTCCodecSpecificInfo> info;
@end
@implementation RoomFrameJob
@end

@interface RoomEncoding : NSObject
@property(nonatomic, strong) LKRTCVideoEncoderH264 *native;
@property(nonatomic, strong) LKRTCVideoCodecInfo *codec;
@property(nonatomic, strong) LKRTCVideoEncoderSettings *settings;
@property(nonatomic, strong) NSMutableArray<RoomFrameJob *> *jobs;
@property(nonatomic, strong) NSHashTable<RoomEncoder *> *members;
@property uint32_t bitrate, fps;
@property BOOL forceKey;
@property CFTimeInterval lastKey;
@end

@interface RoomEncoder : NSObject <LKRTCVideoEncoder>
@property(nonatomic, strong) LKRTCVideoCodecInfo *codec;
@property(nonatomic, strong) LKRTCVideoEncoderSettings *settings;
@property(nonatomic, copy) RTCVideoEncoderCallback callback;
@property(nonatomic, strong) RoomEncoding *group;
@property uint32_t rate, fps;
@property int cores;
@property uint64_t previous;
@property BOOL ready;
@property CFTimeInterval separateUntil;
@end

static NSHashTable<RoomEncoding *> *roomGroups;
static void RoomDeliver(RoomFrameJob *job, RoomEncoder *peer) {
    NSNumber *time = [job.subscribers objectForKey:peer];
    if (!time || !peer.callback || !job.result) return;
    [job.subscribers removeObjectForKey:peer];
    LKRTCEncodedImage *src = job.result;
    if (!peer.ready && src.frameType != LKRTCFrameTypeVideoFrameKey) return;
    // Do not mutate the native frame: other subscribers may use a different
    // timestamp even though the source image is the same.
    LKRTCEncodedImage *dst = [LKRTCEncodedImage new];
    dst.buffer = src.buffer;
    dst.timeStamp = time.unsignedIntValue;
    dst.encodedWidth = src.encodedWidth;
    dst.encodedHeight = src.encodedHeight;
    dst.captureTimeMs = src.captureTimeMs;
    dst.ntpTimeMs = src.ntpTimeMs;
    dst.flags = src.flags;
    dst.encodeStartMs = src.encodeStartMs;
    dst.encodeFinishMs = src.encodeFinishMs;
    dst.frameType = src.frameType;
    dst.rotation = src.rotation;
    dst.qp = src.qp;
    dst.contentType = src.contentType;
    peer.ready = peer.callback(dst,job.info);
    if (!peer.ready) {
        peer.separateUntil = CACurrentMediaTime() + 2;
        if (peer.group.members.count == 1) peer.group.forceKey = YES;
    }
}

@implementation RoomEncoding
- (instancetype)initWithPeer:(RoomEncoder *)peer {
    if (!(self = [super init])) return nil;
    _members = [NSHashTable weakObjectsHashTable];
    _jobs = [NSMutableArray array];
    _settings = peer.settings;
    _codec = peer.codec;
    _native = [[LKRTCVideoEncoderH264 alloc] initWithCodecInfo:_codec];
    if (!_native) return nil;
    __weak RoomEncoding *weak = self;
    [_native setCallback:^BOOL(LKRTCEncodedImage *image, id<LKRTCCodecSpecificInfo> info) {
        dispatch_async(RoomCodecQueue(), ^{
            RoomEncoding *owner = weak;
            if (!owner) return;
            for (RoomFrameJob *job in owner.jobs) {
                if (job.stamp != image.timeStamp || job.result) continue;
                job.result = image;
                job.info = info;
                for (RoomEncoder *member in job.subscribers.keyEnumerator.allObjects)
                    if (member.group == owner) RoomDeliver(job,member);
                break;
            }
        });
        return YES;
    }];
    if ([_native startEncodeWithSettings:_settings numberOfCores:peer.cores] != 0) return nil;
    _forceKey = YES;
    return self;
}
- (void)dealloc { [_native releaseEncoder]; }
- (BOOL)accepts:(RoomEncoder *)peer {
    if (_settings.width != peer.settings.width || _settings.height != peer.settings.height ||
        _settings.mode != peer.settings.mode || _settings.maxFramerate != peer.settings.maxFramerate ||
        ![_codec isEqualToCodecInfo:peer.codec]) return NO;
    // Join conservatively and tolerate small path differences once grouped.
    BOOL staying = peer.group == self;
    if (!staying && peer.separateUntil > CACurrentMediaTime()) return NO;
    for (RoomEncoder *p in _members) {
        if (!staying && p.separateUntil > CACurrentMediaTime()) return NO;
        if (p == peer) continue;
        if (p.fps && peer.fps && abs((int)p.fps-(int)peer.fps)>3) return NO;
        if (p.rate && peer.rate && MIN(p.rate,peer.rate)*(staying ? 1.6 : 1.25) < MAX(p.rate,peer.rate)) return NO;
    }
    return YES;
}
- (void)updateRate {
    uint32_t b = UINT32_MAX, f = UINT32_MAX;
    for (RoomEncoder *p in _members) {
        if (p.rate) b = MIN(b,p.rate);
        if (p.fps) f = MIN(f,p.fps);
    }
    if (b == UINT32_MAX || f == UINT32_MAX || (_bitrate == b && _fps == f)) return;
    _bitrate = b; _fps = f;
    [_native setBitrate:b framerate:f];
}
@end

@implementation RoomEncoder
- (void)setCallback:(RTCVideoEncoderCallback)block {
    dispatch_sync(RoomCodecQueue(), ^{ self->_callback = [block copy]; });
}
- (void)detach {
    [_group.members removeObject:self];
    for (RoomFrameJob *job in _group.jobs) [job.subscribers removeObjectForKey:self];
    _group = nil;
    _previous = 0; _ready = NO;
}
- (NSInteger)releaseEncoder {
    dispatch_sync(RoomCodecQueue(), ^{ [self detach]; self->_callback = nil; self.settings = nil; });
    return 0;
}
- (NSInteger)startEncodeWithSettings:(LKRTCVideoEncoderSettings *)settings numberOfCores:(int)cores {
    dispatch_sync(RoomCodecQueue(), ^{
        [self detach];
        self.settings = settings; self.cores = cores;
        self.rate = settings.startBitrate; self.fps = settings.maxFramerate;
    });
    return 0;
}
- (int)setBitrate:(uint32_t)bitrate framerate:(uint32_t)fps {
    dispatch_sync(RoomCodecQueue(), ^{ self.rate = bitrate; self.fps = fps; });
    return 0;
}
- (NSInteger)encode:(LKRTCVideoFrame *)frame codecSpecificInfo:(id<LKRTCCodecSpecificInfo>)info
         frameTypes:(NSArray<NSNumber *> *)types {
    uint64_t capture = 0;
    if ([frame.buffer isKindOfClass:LKRTCCVPixelBuffer.class]) {
        CVPixelBufferRef pixels = ((LKRTCCVPixelBuffer *)frame.buffer).pixelBuffer;
        capture = [CFBridgingRelease(CVBufferCopyAttachment(pixels,CFSTR("NX2Capture"),NULL)) unsignedLongLongValue];
    }
    __block NSInteger status = 0;
    dispatch_sync(RoomCodecQueue(), ^{
        status = [self submit:frame capture:capture info:info types:types];
    });
    return status;
}
- (NSInteger)submit:(LKRTCVideoFrame *)frame capture:(uint64_t)capture
               info:(id<LKRTCCodecSpecificInfo>)info types:(NSArray<NSNumber *> *)types {
    if (!_settings || !_callback) return -1;
    BOOL key = [types containsObject:@(LKRTCFrameTypeVideoFrameKey)];
    if (!roomGroups) roomGroups = [NSHashTable weakObjectsHashTable];
    CFTimeInterval now = CACurrentMediaTime();
    if (_group && (![_group accepts:self] || (_group.members.count > 1 && now < _separateUntil))) {
        _separateUntil = now + 2;
        [self detach];
    }
    if (capture && (!_group || _group.members.count == 1)) {
        for (RoomEncoding *g in roomGroups) {
            if (g != _group && g.jobs.lastObject.capture == capture && [g accepts:self]) {
                [self detach]; _group = g; break;
            }
        }
    }
    if (!_group) {
        _group = [[RoomEncoding alloc] initWithPeer:self];
        if (!_group) return -1;
        if (capture) [roomGroups addObject:_group];
    }
    [_group.members addObject:self];
    // A delayed encoder thread can still consume a cached frame if its
    // predecessor matches. Never send a delta across a gap in the chain.
    NSArray<RoomFrameJob *> *jobs = _group.jobs;
    NSUInteger index = jobs.count;
    if (capture) while (index && jobs[index-1].capture >= capture) index--;
    RoomFrameJob *cached = index < jobs.count ? jobs[index] : nil;
    uint64_t expected = index ? jobs[index-1].capture : 0;
    BOOL gap = capture && _previous && expected != _previous;
    if (capture && capture == _previous) return 0;
    if (gap || (cached && cached.capture != capture) ||
        (key && _previous && !cached.key && now - _group.lastKey < 0.5)) {
        // Keep a struggling subscriber's refresh requests local to it.
        if (_group.members.count > 1) {
            [self detach];
            _separateUntil = now + 2;
            return [self submit:frame capture:capture info:info types:types];
        }
        key = YES;
    }
    _previous = capture;
    if (cached) {
        if (cached.capture != capture || ((key || !_ready) && !cached.key)) {
            _ready = NO;
            _group.forceKey = YES;
            return 0;
        }
        [cached.subscribers setObject:@((uint32_t)frame.timeStamp) forKey:self];
        videoReuses++;
        if (cached.result) RoomDeliver(cached,self);
        return 0;
    }
    [_group updateRate];
    RoomFrameJob *job = [RoomFrameJob new];
    job.capture = capture;
    job.stamp = (uint32_t)frame.timeStamp;
    job.subscribers = [NSMapTable weakToStrongObjectsMapTable];
    [job.subscribers setObject:@(job.stamp) forKey:self];
    job.key = key || _group.forceKey || !_ready;
    _group.forceKey = NO;
    [_group.jobs addObject:job];
    if (_group.jobs.count > 6) {
        if (!_group.jobs.firstObject.result) {
            job.key = YES;
            for (RoomEncoder *p in _group.members) p.ready = NO;
        }
        [_group.jobs removeObjectAtIndex:0];
    }
    if (job.key) _group.lastKey = now;
    videoEncodes++;
    NSInteger status = [_group.native encode:frame codecSpecificInfo:info
        frameTypes:job.key ? @[@(LKRTCFrameTypeVideoFrameKey)] : types];
    if (status) _group.forceKey = YES;
    return status;
}
- (NSString *)implementationName { return @"NX2Vision-H264"; }
- (LKRTCVideoEncoderQpThresholds *)scalingSettings { return nil; }
- (NSInteger)resolutionAlignment { return 2; }
- (BOOL)applyAlignmentToAllSimulcastLayers { return NO; }
- (BOOL)supportsNativeHandle { return YES; }
@end

@interface RoomVideoFactory : LKRTCVideoEncoderFactoryH264
@end
@implementation RoomVideoFactory
- (id<LKRTCVideoEncoder>)createEncoder:(LKRTCVideoCodecInfo *)info {
    if (getenv("NX2_INDEPENDENT_VIDEO")) return [super createEncoder:info];
    RoomEncoder *encoder = [RoomEncoder new];
    encoder.codec = info;
    return encoder;
}
@end
