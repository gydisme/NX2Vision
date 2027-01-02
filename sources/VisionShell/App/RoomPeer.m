#import "RoomPeer.h"
#import "PhoneLayout.h"
#import <LiveKitWebRTC/LiveKitWebRTC.h>
#import <CoreVideo/CoreVideo.h>
#import <QuartzCore/QuartzCore.h>
#import <os/lock.h>
#import <net/if.h>
#import <sys/ioctl.h>
#import <sys/sockio.h>
#import <unistd.h>

// A Wi-Fi infrastructure interface is distinct from AirDrop's peer-to-peer link.
int RoomInterfaceType(const char *name) {
    struct ifreq req = {0};
    if (strlcpy(req.ifr_name, name, sizeof(req.ifr_name)) >= sizeof(req.ifr_name)) return -1;
    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return -1;
    int result = ioctl(fd, SIOCGIFFUNCTIONALTYPE, &req);
    close(fd);
    return result == 0 ? (int)req.ifr_ifru.ifru_functional_type : -1;
}

static os_unfair_lock gate = OS_UNFAIR_LOCK_INIT;
static NSArray<RoomPeer *> *streaming;
void RoomUsePeer(RoomPeer *peer) { RoomUsePeers(peer ? @[peer] : nil); }
void RoomUsePeers(NSArray<RoomPeer *> *peers) {
    os_unfair_lock_lock(&gate);
    streaming = [peers copy];
    os_unfair_lock_unlock(&gate);
}

@interface RoomPeer () <LKRTCDataChannelDelegate>
@end
@implementation RoomPeer {
    LKRTCPeerConnection *_pc;
    LKRTCDataChannel *_data;
    LKRTCVideoSource *_source;
    LKRTCVideoCapturer *_capturer;
    CVMetalTextureCacheRef _cache;
    CVPixelBufferPoolRef _pool;
    CFTimeInterval _nextFrame, _nextLayout;
    PhoneLayout *_layout;
    BOOL _poolQuality;
    _Atomic int _preset;
    os_unfair_lock _frameGate;
    CFTimeInterval _latestReady;
    dispatch_queue_t _video;
}
+ (LKRTCPeerConnectionFactory *)factory {
    static LKRTCPeerConnectionFactory *factory;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        LKRTCInitializeSSL();
        factory = [[LKRTCPeerConnectionFactory alloc]
            initWithEncoderFactory:[LKRTCVideoEncoderFactoryH264 new]
            decoderFactory:[LKRTCVideoDecoderFactoryH264 new]];
    });
    return factory;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _layout = [PhoneLayout new];
    _video = dispatch_queue_create("NX2Vision.video", dispatch_queue_attr_make_with_qos_class(
        DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    LKRTCPeerConnectionFactory *factory = RoomPeer.factory;
    LKRTCConfiguration *config = [LKRTCConfiguration new];
    config.iceServers = @[];
    config.sdpSemantics = LKRTCSdpSemanticsUnifiedPlan;
    config.tcpCandidatePolicy = LKRTCTcpCandidatePolicyDisabled;
    LKRTCMediaConstraints *rules = [[LKRTCMediaConstraints alloc] initWithMandatoryConstraints:nil optionalConstraints:nil];
    _pc = [factory peerConnectionWithConfiguration:config constraints:rules delegate:nil];
    _source = [factory videoSourceForScreenCast:YES];
    _capturer = [[LKRTCVideoCapturer alloc] initWithDelegate:_source];
    [_pc addTrack:[factory videoTrackWithSource:_source trackId:@"game"] streamIds:@[@"game"]];
    LKRTCDataChannelConfiguration *dc = [LKRTCDataChannelConfiguration new];
    dc.isNegotiated = YES; dc.channelId = 0; dc.isOrdered = NO; dc.maxRetransmits = 0;
    _data = [_pc dataChannelForLabel:@"P2" configuration:dc];
    _data.delegate = self;
    return self;
}
- (void)dealloc {
    if (_pool) CVPixelBufferPoolRelease(_pool);
    if (_cache) CFRelease(_cache);
}
- (BOOL)quality { int preset = _preset; return preset ? preset == 2 : _layout.quality; }
- (void)configureQuality:(BOOL)quality {
    _preset = quality ? 2 : 1;
    [_source adaptOutputFormatToWidth:quality ? 1280 : 960 height:quality ? 720 : 540 fps:quality ? 30 : 60];
}
- (void)updateHostLayout:(int)layout {
    _layout.hostLayout = layout;
}
- (void)sendControl:(NSData *)message {
    if (self.connected && _data.bufferedAmount < 3840)
        [_data sendData:[[LKRTCDataBuffer alloc] initWithData:message isBinary:NO]];
}
- (BOOL)connected { return _data.readyState == LKRTCDataChannelStateOpen; }
- (BOOL)failed {
    return !_pc || !_data || _pc.connectionState == LKRTCPeerConnectionStateFailed ||
        _data.readyState == LKRTCDataChannelStateClosed;
}
- (void)close {
    self.onInput = nil;
    _data.delegate = nil;
    [_data close];
    [_pc close];
}
- (void)dataChannelDidChangeState:(LKRTCDataChannel *)channel {}
- (void)dataChannel:(LKRTCDataChannel *)channel didReceiveMessageWithBuffer:(LKRTCDataBuffer *)b {
    if (!b.isBinary) {
        CFTimeInterval now = CACurrentMediaTime();
        if (now < _nextLayout || b.data.length > 160) return;
        _nextLayout = now + 0.10;
        NSData *reply = [_layout reply:b.data];
        // Avoid re-entering the WebRTC signalling thread from its receive callback.
        if (reply) dispatch_async(dispatch_get_main_queue(), ^{
            if (self.connected && channel.bufferedAmount < 3840)
                [channel sendData:[[LKRTCDataBuffer alloc] initWithData:reply isBinary:NO]];
        });
        return;
    }
    if (b.data.length != 12 && b.data.length != 56) return;
    void (^input)(NSData *) = self.onInput;
    if (input) input(b.data);
}
- (void)sendAudio:(NSData *)packet {
    if (self.connected && _data.bufferedAmount < 3840)
        [_data sendData:[[LKRTCDataBuffer alloc] initWithData:packet isBinary:YES]];
}
// One HTTP exchange, without STUN, TURN or a separate signalling service.
- (void)collect:(int)remaining reply:(void (^)(NSString *))reply {
    if (self.failed) { reply(nil); return; }
    if (!remaining || _pc.iceGatheringState == LKRTCIceGatheringStateComplete) {
        reply(_pc.localDescription.sdp);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30000000), dispatch_get_main_queue(), ^{
        [self collect:remaining-1 reply:reply];
    });
}
- (void)answer:(NSString *)sdp reply:(void (^)(NSString *))reply {
    if (self.failed) { reply(nil); return; }
    LKRTCSessionDescription *offer = [[LKRTCSessionDescription alloc] initWithType:LKRTCSdpTypeOffer sdp:sdp];
    LKRTCMediaConstraints *rules = [[LKRTCMediaConstraints alloc] initWithMandatoryConstraints:nil optionalConstraints:nil];
    __weak RoomPeer *weak = self;
    [_pc setRemoteDescription:offer completionHandler:^(NSError *error) {
        RoomPeer *peer = weak;
        if (!peer || error) { reply(nil); return; }
        [peer->_pc answerForConstraints:rules completionHandler:^(LKRTCSessionDescription *answer, NSError *error) {
            RoomPeer *current = weak;
            if (!current || !answer || error) { reply(nil); return; }
            [current->_pc setLocalDescription:answer completionHandler:^(NSError *error) {
                if (error) { reply(nil); return; }
                dispatch_async(dispatch_get_main_queue(), ^{ [weak collect:75 reply:reply]; });
            }];
        }];
    }];
}
// Only the host's presentation thread requests textures. Pool exhaustion drops
// a stream frame rather than blocking game presentation on a slow encoder.
- (id<MTLTexture>)next:(id<MTLDevice>)device viewers:(NSArray<RoomPeer *> *)viewers finish:(RoomDone __strong *)finish {
    CFTimeInterval now = CACurrentMediaTime();
    if (now < _nextFrame) return nil;
    BOOL quality = NO, fast = NO;
    for (RoomPeer *p in viewers) { if (p.quality) quality = YES; else fast = YES; }
    double period = 1. / (fast ? 60 : 30);
    _nextFrame = MAX(now + period * 0.5, _nextFrame + period);
    int width = quality ? 1280 : 960, height = quality ? 720 : 540;
    if (_pool && _poolQuality != quality) {
        CVPixelBufferPoolRelease(_pool);
        _pool = NULL;
    }
    _poolQuality = quality;
    if (!_cache && CVMetalTextureCacheCreate(NULL, NULL, device, NULL, &_cache)) return nil;
    NSDictionary *desc = @{(id)kCVPixelBufferWidthKey:@(width), (id)kCVPixelBufferHeightKey:@(height),
        (id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferMetalCompatibilityKey:@YES, (id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
    if (!_pool && CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)desc, &_pool)) return nil;
    CVPixelBufferRef pixels = NULL;
    NSDictionary *limit = @{(id)kCVPixelBufferPoolAllocationThresholdKey:@5};
    if (CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL, _pool, (__bridge CFDictionaryRef)limit, &pixels)) return nil;
    CVMetalTextureRef image = NULL;
    NSDictionary *opts = @{(id)kCVMetalTextureUsage:@(MTLTextureUsageRenderTarget | MTLTextureUsageShaderRead)};
    if (CVMetalTextureCacheCreateTextureFromImage(NULL, _cache, pixels, (__bridge CFDictionaryRef)opts,
        MTLPixelFormatBGRA8Unorm, width, height, 0, &image)) { CVPixelBufferRelease(pixels); return nil; }
    id<MTLTexture> texture = CVMetalTextureGetTexture(image);
    if (!texture) { CFRelease(image); CVPixelBufferRelease(pixels); return nil; }
    *finish = ^(BOOL ok) {
        CFRelease(image);
        if (!ok) { CVPixelBufferRelease(pixels); return; }
        // Discard superseded completions before feeding WebRTC after a stall.
        os_unfair_lock_lock(&self->_frameGate);
        self->_latestReady = MAX(self->_latestReady, now);
        os_unfair_lock_unlock(&self->_frameGate);
        dispatch_async(self->_video, ^{
            os_unfair_lock_lock(&self->_frameGate);
            BOOL latest = now == self->_latestReady;
            os_unfair_lock_unlock(&self->_frameGate);
            if (latest) {
                LKRTCCVPixelBuffer *buffer = [[LKRTCCVPixelBuffer alloc] initWithPixelBuffer:pixels];
                LKRTCVideoFrame *frame = [[LKRTCVideoFrame alloc] initWithBuffer:buffer
                    rotation:LKRTCVideoRotation_0 timeStampNs:(int64_t)(now*1e9)];
                for (RoomPeer *p in viewers) {
                    if (p.connected) [p->_source capturer:p->_capturer didCaptureVideoFrame:frame];
                }
            }
            CVPixelBufferRelease(pixels);
        });
    };
    return texture;
}
@end

id<MTLTexture> RoomNextFrame(id<MTLDevice> device, RoomDone __strong *done) {
    if (!os_unfair_lock_trylock(&gate)) return nil;
    NSArray<RoomPeer *> *viewers = streaming;
    os_unfair_lock_unlock(&gate);
    return [viewers.firstObject next:device viewers:viewers finish:done];
}
