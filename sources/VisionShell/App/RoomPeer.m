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
#import "RoomMedia.h"
#import "RoomEncoder.h"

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

@interface RoomPeer (Uplink)
- (BOOL)usesUplink;
- (int)frameRate;
- (void)limitVideoTo:(int)bps;
@end

static os_unfair_lock gate = OS_UNFAIR_LOCK_INIT;
static NSArray<RoomPeer *> *streaming;
void RoomUsePeer(RoomPeer *peer) { RoomUsePeers(peer ? @[peer] : nil); }
void RoomUsePeers(NSArray<RoomPeer *> *peers) {
    // Independent congestion controllers otherwise compete for the same
    // uplink. Reserve headroom for audio and input without reducing FPS.
    if (!peers.count) { roomOpus = nil; opusUnavailable = NO; opusRetry = 0; opusFailures = 0; }
    int remote = 0;
    for (RoomPeer *peer in peers) if (peer.usesUplink) remote++;
    const int rate = MIN(30, peers.firstObject.frameRate);
    const int share = remote > 1 ? 120000 * rate / remote : 0;
    for (RoomPeer *peer in peers) [peer limitVideoTo:peer.usesUplink ? share : 0];
    os_unfair_lock_lock(&gate);
    streaming = [peers copy];
    os_unfair_lock_unlock(&gate);
}

@interface RoomPeer () <LKRTCDataChannelDelegate>
@property(atomic,strong) PhoneLayout *layout;
@end
@implementation RoomPeer {
    LKRTCPeerConnection *_pc;
    LKRTCDataChannel *_data;
    LKRTCDataChannel *_bootstrap, *_chat;
    CFTimeInterval _nextChat;
    NSData *_page;
    uint16_t _audioSequence;
    _Atomic uint8_t _audioMode; // 0 PCM, 1 Opus, 2 muted.
    _Atomic int _rxFPS, _rxStalls, _rxHeight;
    _Atomic unsigned _rxSample;
    unsigned _lastPlaySample;
    CFTimeInterval _lastSample;
    BOOL _sampling;
    int _badSamples, _goodSamples, _step;
    unsigned long _lastCapture, _lastPoolDrops, _lastStale, _lastLock, _lastEncodes, _lastReuses;
    double _minimumRTT;
    double _lastFrames, _lastEncodeTime, _lastBytes;
    NSArray<NSString *> *_metrics;
    LKRTCVideoSource *_source;
    LKRTCRtpSender *_sender;
    int _videoLimit;
    BOOL _configured;
    LKRTCVideoCapturer *_capturer;
    CVMetalTextureCacheRef _cache;
    CVPixelBufferPoolRef _pool;
    CFTimeInterval _nextFrame, _nextLayout, _nextName;

    int _poolHeight;
    _Atomic int _height, _fps;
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
            initWithEncoderFactory:[RoomVideoFactory new]
            decoderFactory:[LKRTCVideoDecoderFactoryH264 new]];
    });
    return factory;
}
- (instancetype)init { return [self initWithControllerPage:nil]; }
- (instancetype)initWithControllerPage:(NSData *)page {
    if (!(self = [super init])) return nil;
    _layout = [PhoneLayout new];
    _video = dispatch_queue_create("NX2Vision.video", dispatch_queue_attr_make_with_qos_class(
        DISPATCH_QUEUE_SERIAL, QOS_CLASS_USER_INITIATED, 0));
    LKRTCPeerConnectionFactory *factory = RoomPeer.factory;
    LKRTCConfiguration *config = [LKRTCConfiguration new];
    _page = page;
    config.iceServers = page ? @[[[LKRTCIceServer alloc] initWithURLStrings:
        @[@"stun:stun.cloudflare.com:3478", @"stun:stun.l.google.com:19302"]]] : @[];
    config.sdpSemantics = LKRTCSdpSemanticsUnifiedPlan;
    config.tcpCandidatePolicy = LKRTCTcpCandidatePolicyDisabled;
    LKRTCMediaConstraints *rules = [[LKRTCMediaConstraints alloc] initWithMandatoryConstraints:nil optionalConstraints:nil];
    _pc = [factory peerConnectionWithConfiguration:config constraints:rules delegate:nil];
    _source = [factory videoSourceForScreenCast:YES];
    _capturer = [[LKRTCVideoCapturer alloc] initWithDelegate:_source];
    _sender = [_pc addTrack:[factory videoTrackWithSource:_source trackId:@"game"] streamIds:@[@"game"]];
    LKRTCDataChannelConfiguration *dc = [LKRTCDataChannelConfiguration new];
    dc.isNegotiated = YES; dc.channelId = 0; dc.isOrdered = NO; dc.maxRetransmits = 0;
    _data = [_pc dataChannelForLabel:@"P2" configuration:dc];
    _data.delegate = self;
    LKRTCDataChannelConfiguration *chat = [LKRTCDataChannelConfiguration new];
    chat.isNegotiated = YES;
    chat.channelId = 4;
    chat.isOrdered = YES;
    _chat = [_pc dataChannelForLabel:@"chat" configuration:chat];
    _chat.delegate = self;
    if (page) {
        LKRTCDataChannelConfiguration *reliable = [LKRTCDataChannelConfiguration new];
        reliable.isNegotiated = YES;
        reliable.channelId = 2;
        _bootstrap = [_pc dataChannelForLabel:@"bootstrap" configuration:reliable];
        _bootstrap.delegate = self;
    }
    return self;
}
- (void)dealloc {
    if (_pool) CVPixelBufferPoolRelease(_pool);
    if (_cache) CFRelease(_cache);
}
static int streamWidth(int height) {
    return height == 360 ? 640 : height == 480 ? 854 : height == 540 ? 960 : 1280;
}
- (int)height {
    int height = _height;
    return height ?: (self.layout.quality ? 720 : 540);
}
- (int)frameRate { return _fps ?: 30; }
- (void)configureHeight:(int)height fps:(int)fps {
    if (fps != 15 && fps != 24 && fps != 30 && fps != 60) return;
    if (height != 480 && height != 540 && height != 720) return;
    if (_height == height && _fps == fps) return;
    _fps = fps;
    _height = height;
    _step = _badSamples = _goodSamples = 0;
    [self applyFormat];
}
- (void)applyFormat {
    int h = self.height;
    for (int i = 0; i < _step; i++) h = h == 720 ? 540 : h == 540 ? 480 : 360;
    [_source adaptOutputFormatToWidth:streamWidth(h) height:h fps:self.frameRate];
}
- (void)adaptToCongestion:(BOOL)congested healthy:(BOOL)healthy {
    _badSamples = congested ? _badSamples+1 : 0;
    _goodSamples = healthy ? _goodSamples+1 : 0;
    int maxStep = self.height == 720 ? 3 : self.height == 540 ? 2 : 1;
    if (_badSamples >= 2 && _step < maxStep) {
        _step++; _badSamples = 0; [self applyFormat];
    } else if (_goodSamples >= 12 && _step > 0) {
        _step--; _goodSamples = 0; [self applyFormat];
    }
}
- (BOOL)usesUplink {
    return _bootstrap != nil && self.pathReport < 65536;
}
- (void)limitVideoTo:(int)bps {
    if (_configured && bps == _videoLimit) return;
    if (!self.connected) return;
    LKRTCRtpParameters *parameters = _sender.parameters;
    if (!parameters.encodings.count) return;
    NSNumber *limit = bps ? @(bps) : nil;
    for (LKRTCRtpEncodingParameters *encoding in parameters.encodings)
        encoding.maxBitrateBps = limit;
    parameters.degradationPreference = @(LKRTCDegradationPreferenceMaintainFramerateAndResolution);
    _sender.parameters = parameters;
    _configured = YES;
    _videoLimit = bps;
}
- (NSArray<NSString *> *)streamMetrics { return _metrics ?: @[]; }
- (void)sampleStream {
    if (_sampling || !self.connected) return;
    _sampling = YES;
    __weak RoomPeer *weak = self;
    [_pc statisticsWithCompletionHandler:^(LKRTCStatisticsReport *report) {
        dispatch_async(dispatch_get_main_queue(), ^{ [weak consumeReport:report]; });
    }];
}
- (void)consumeReport:(LKRTCStatisticsReport *)report {
    _sampling = NO;
    if (!self.connected) return;
    NSDictionary *out = nil;
    double rtt = 0, loss = 0;
    for (LKRTCStatistics *stat in report.statistics.allValues) {
        NSDictionary *v = stat.values;
        if ([stat.type isEqual:@"outbound-rtp"] && v[@"framesEncoded"]) out = v;
        if ([stat.type isEqual:@"remote-inbound-rtp"]) {
            rtt = [v[@"roundTripTime"] doubleValue];
            loss = [v[@"fractionLost"] doubleValue];
        }
        if (!rtt && [stat.type isEqual:@"candidate-pair"] && [v[@"nominated"] boolValue])
            rtt = [v[@"currentRoundTripTime"] doubleValue];
    }
    if (!out) return;
    double now = CACurrentMediaTime(), dt = now - _lastSample;
    double frames = [out[@"framesEncoded"] doubleValue], elapsed = [out[@"totalEncodeTime"] doubleValue];
    double bytes = [out[@"bytesSent"] doubleValue], delta = frames - _lastFrames;
    unsigned long captures = captureCount, pool = poolDrops, stale = staleDrops, lock = lockDrops;
    unsigned long encodes = videoEncodes, reuse = videoReuses;
    if (dt > .4 && dt < 4 && delta >= 0 && bytes >= _lastBytes) {
        NSString *sound = self.audioMode == 2 ? @"—" : self.audioMode == 1 && !opusUnavailable ? @"Opus" : @"PCM";
        _metrics = @[
            [NSString stringWithFormat:@"%.0f fps · ↓%lu", (captures - _lastCapture)/dt,
                (pool-_lastPoolDrops)+(stale-_lastStale)+(lock-_lastLock)],
            [NSString stringWithFormat:@"%.0f fps · %.1f ms · %lu/%lu",delta/dt,
                delta > 0 ? 1000*(elapsed-_lastEncodeTime)/delta : 0,encodes-_lastEncodes,reuse-_lastReuses],
            [NSString stringWithFormat:@"%.0f kbps · %.0f ms · %.1f%% · %@",(bytes-_lastBytes)*.008/dt,rtt*1000,loss*100,sound],
            [NSString stringWithFormat:@"%dp · %d fps · ⏸ %d",_rxHeight,_rxFPS,_rxStalls]
        ];
        // Resolve sustained congestion per peer. Preserve the room's chosen ceiling.
        if (rtt > 0 && (!_minimumRTT || rtt < _minimumRTT)) _minimumRTT = rtt;
        BOOL queueing = rtt > _minimumRTT + .12 && rtt > _minimumRTT * 1.5;
        // A slow decoder can miss frames even on a path with zero packet loss.
        // Never use the same playback report twice or downscale a stalled host.
        unsigned sample = _rxSample;
        BOOL playbackLimited = sample != _lastPlaySample && _rxHeight > 0 &&
            _rxStalls >= 2 && delta/dt >= self.frameRate*.8 && _rxFPS < delta/dt*.8;
        _lastPlaySample = sample;
        BOOL congested = playbackLimited || loss > .04 || (queueing && loss > .01) ||
            ([out[@"qualityLimitationReason"] isEqual:@"bandwidth"] && (queueing || delta/dt < self.frameRate * .8));
        BOOL healthy = loss < .01 && delta > 0 && !congested;
        [self adaptToCongestion:congested healthy:healthy];
    }
    _lastSample = now; _lastFrames = frames; _lastEncodeTime = elapsed; _lastBytes = bytes;
    _lastCapture = captures; _lastPoolDrops = pool; _lastStale = stale; _lastLock = lock;
    _lastEncodes = encodes; _lastReuses = reuse;
}
- (void)reloadGameLayout { self.layout = [PhoneLayout new]; }
- (void)updateHostLayout:(int)layout {
    self.layout.hostLayout = layout;
}
- (void)sendChat:(NSData *)message {
    if (_chat.readyState == LKRTCDataChannelStateOpen && _chat.bufferedAmount < 8192)
        [_chat sendData:[[LKRTCDataBuffer alloc] initWithData:message isBinary:NO]];
}
- (void)sendControl:(NSData *)message {
    if (self.connected && _data.bufferedAmount < 3840)
        [_data sendData:[[LKRTCDataBuffer alloc] initWithData:message isBinary:NO]];
}
- (BOOL)connected { return _data.readyState == LKRTCDataChannelStateOpen; }
- (BOOL)failed {
    return !_pc || !_data || (!_bootstrap && _pc.connectionState == LKRTCPeerConnectionStateFailed) ||
        _data.readyState == LKRTCDataChannelStateClosed;
}
- (void)close {
    self.onInput = nil;
    self.onChat = nil;
    _chat.delegate = nil;
    [_chat close];
    _bootstrap.delegate = nil;
    [_bootstrap close];
    _data.delegate = nil;
    [_data close];
    [_pc close];
}
- (void)dataChannelDidChangeState:(LKRTCDataChannel *)channel {
    if (channel != _bootstrap || channel.readyState != LKRTCDataChannelStateOpen) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_page && [channel sendData:[[LKRTCDataBuffer alloc] initWithData:self->_page isBinary:YES]])
            self->_page = nil;
    });
}
- (void)dataChannel:(LKRTCDataChannel *)channel didReceiveMessageWithBuffer:(LKRTCDataBuffer *)b {
    if (channel == _chat) {
        CFTimeInterval time = CACurrentMediaTime();
        if (b.isBinary || !b.data.length || b.data.length > 640 || time < _nextChat) return;
        _nextChat = time + 0.25;
        void (^receive)(NSData *) = self.onChat;
        if (receive) receive(b.data);
        return;
    }
    if (channel == _bootstrap) {
        if (b.isBinary && b.data.length == 3) {
            const uint8_t *bytes = b.data.bytes;
            int report = (bytes[0] == 1 ? 65536 : 0) | (bytes[1] << 8) | bytes[2];
            dispatch_async(dispatch_get_main_queue(), ^{ self->_pathReport = report; });
        }
        return;
    }
    if (!b.isBinary) {
        CFTimeInterval now = CACurrentMediaTime();
        if (now < _nextLayout || b.data.length > 160) return;
        _nextLayout = now + 0.10;
        NSData *reply = [self.layout reply:b.data];
        // Avoid re-entering the WebRTC signalling thread from its receive callback.
        if (reply) dispatch_async(dispatch_get_main_queue(), ^{
            if (self.connected && channel.bufferedAmount < 3840)
                [channel sendData:[[LKRTCDataBuffer alloc] initWithData:reply isBinary:NO]];
        });
        return;
    }
    if (b.data.length == 5) {
        const uint8_t *p = b.data.bytes;
        if (p[0] == 0xA6 && p[1] <= 2) {
            _audioMode = p[1];
            _rxFPS = p[2]; _rxStalls = p[3]; _rxHeight = p[4] * 4;
            _rxSample++;
        }
        return;
    }
    if (b.data.length == 68) {
        // A display name is independent of frame-rate controller snapshots.
        CFTimeInterval now = CACurrentMediaTime();
        if (now < _nextName) return;
        _nextName = now + 0.25;
    } else if (b.data.length != 12 && b.data.length != 56) return;
    void (^input)(NSData *) = self.onInput;
    if (input) input(b.data);
}
- (int)audioMode { return _audioMode; }
- (void)sendAudio:(NSData *)packet {
    RoomSendAudio(@[self], packet);
}
- (void)sendBlock:(NSData *)packet opus:(BOOL)opus {
    if (!self.connected) return;
    uint16_t sequence = _audioSequence++;
    if (_data.bufferedAmount >= 1920) return;
    uint8_t header[4] = {0xA6, opus, sequence & 255, sequence >> 8};
    NSMutableData *block = [NSMutableData dataWithBytes:header length:sizeof header];
    [block appendData:packet];
    [_data sendData:[[LKRTCDataBuffer alloc] initWithData:block isBinary:YES]];
}

// Gather candidates into one answer for both LAN and PeerServer signalling.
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
// Produce an inactive answer without opening ICE, a media source or a game seat.
// PeerServer expects a WebRTC answer even for a rejected call.
+ (void)declineOffer:(NSString *)sdp reply:(void (^)(NSString *))reply {
    LKRTCConfiguration *config = [LKRTCConfiguration new];
    config.iceServers = @[];
    config.sdpSemantics = LKRTCSdpSemanticsUnifiedPlan;
    LKRTCMediaConstraints *rules = [[LKRTCMediaConstraints alloc] initWithMandatoryConstraints:nil optionalConstraints:nil];
    LKRTCPeerConnection *connection = [RoomPeer.factory peerConnectionWithConfiguration:config constraints:rules delegate:nil];
    if (!connection) { reply(nil); return; }
    // Bound the lifetime even if WebRTC never calls its completion handler.
    __block LKRTCPeerConnection *owner = connection;
    void (^finish)(NSString *) = ^(NSString *sdpAnswer) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!owner) return;
            [owner close];
            owner = nil;
            reply(sdpAnswer);
        });
    };
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC), dispatch_get_main_queue(), ^{
        finish(nil);
    });
    __weak LKRTCPeerConnection *weak = connection;
    LKRTCSessionDescription *offer = [[LKRTCSessionDescription alloc] initWithType:LKRTCSdpTypeOffer sdp:sdp];
    [connection setRemoteDescription:offer completionHandler:^(NSError *error) {
        if (error) { finish(nil); return; }
        [weak answerForConstraints:rules completionHandler:^(LKRTCSessionDescription *answer, NSError *failure) {
            finish(failure ? nil : answer.sdp);
        }];
    }];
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
    if (now + 0.001 < _nextFrame) return nil;
    int height = 0;
    for (RoomPeer *p in viewers) {
        int requested = p.height;
        height = MAX(height, requested);
    }
    const double period = 1. / self.frameRate;
    _nextFrame = MAX(now + period * 0.5, _nextFrame + period);
    int width = streamWidth(height);
    if (_pool && _poolHeight != height) {
        CVPixelBufferPoolRelease(_pool);
        _pool = NULL;
    }
    _poolHeight = height;
    if (!_cache && CVMetalTextureCacheCreate(NULL, NULL, device, NULL, &_cache)) return nil;
    NSDictionary *desc = @{(id)kCVPixelBufferWidthKey:@(width), (id)kCVPixelBufferHeightKey:@(height),
        (id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
        (id)kCVPixelBufferMetalCompatibilityKey:@YES, (id)kCVPixelBufferIOSurfacePropertiesKey:@{}};
    if (!_pool && CVPixelBufferPoolCreate(NULL, NULL, (__bridge CFDictionaryRef)desc, &_pool)) return nil;
    CVPixelBufferRef pixels = NULL;
    NSDictionary *limit = @{(id)kCVPixelBufferPoolAllocationThresholdKey:@5};
    if (CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(NULL, _pool, (__bridge CFDictionaryRef)limit, &pixels)) { poolDrops++; return nil; }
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
            if (!latest) staleDrops++;
            if (latest) {
                NSNumber *identifier = @(++captureCount);
                CVBufferSetAttachment(pixels,CFSTR("NX2Capture"),(__bridge CFTypeRef)identifier,kCVAttachmentMode_ShouldNotPropagate);
                // Capture once at the largest requested size. Give each encoder
                // its own target dimensions without another game render pass.
                for (RoomPeer *p in viewers) {
                    if (!p.connected) continue;
                    int target = p.height;
                    if (target > height) continue;
                    LKRTCCVPixelBuffer *buffer = [[LKRTCCVPixelBuffer alloc]
                        initWithPixelBuffer:pixels adaptedWidth:streamWidth(target) adaptedHeight:target
                        cropWidth:width cropHeight:height cropX:0 cropY:0];
                    LKRTCVideoFrame *frame = [[LKRTCVideoFrame alloc] initWithBuffer:buffer
                        rotation:LKRTCVideoRotation_0 timeStampNs:(int64_t)(now*1e9)];
                    [p->_source capturer:p->_capturer didCaptureVideoFrame:frame];
                }
            }
            CVPixelBufferRelease(pixels);
        });
    };
    return texture;
}
@end

void RoomSendAudio(NSArray<RoomPeer *> *peers, NSData *packet) {
    if (packet.length != 960) return;
    NSData *compressed = nil;
    BOOL attempted = NO;
    if (opusUnavailable && opusFailures < 3 && CACurrentMediaTime() >= opusRetry) opusUnavailable = NO;
    for (RoomPeer *p in peers) {
        int mode = p.audioMode;
        if (mode == 2 || !p.connected) continue;
        if (mode == 1 && !attempted && !opusUnavailable) {
            attempted = YES;
            if (!roomOpus) roomOpus = [RoomOpus new];
            compressed = [roomOpus encode:packet];
            if (!compressed) {
                roomOpus = nil;
                opusUnavailable = YES;
                opusRetry = CACurrentMediaTime() + 5 * ++opusFailures;
            }
        }
        BOOL opus = mode == 1 && compressed;
        [p sendBlock:opus ? compressed : packet opus:opus];
    }
}

id<MTLTexture> RoomNextFrame(id<MTLDevice> device, RoomDone __strong *done) {
    if (!os_unfair_lock_trylock(&gate)) { lockDrops++; return nil; }
    NSArray<RoomPeer *> *viewers = streaming;
    os_unfair_lock_unlock(&gate);
    return [viewers.firstObject next:device viewers:viewers finish:done];
}
