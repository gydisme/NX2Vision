// Private to RoomPeer.m. One 20 ms game block is encoded once for the room.
// No input device, microphone or AVAudioSession is opened by the converter.
#import <AudioToolbox/AudioToolbox.h>
#import <stdatomic.h>

typedef struct { const int16_t *samples; UInt32 available; } RoomPCM;
static OSStatus RoomFeed(AudioConverterRef converter, UInt32 *count, AudioBufferList *in,
                         AudioStreamPacketDescription **descriptions, void *context) {
    RoomPCM *pcm = context;
    *count = MIN(*count, pcm->available);
    in->mNumberBuffers = 1;
    in->mBuffers[0] = (AudioBuffer){1, *count * 2, (void *)pcm->samples};
    pcm->samples += *count;
    pcm->available -= *count;
    return noErr;
}

@interface RoomOpus : NSObject
- (NSData *)encode:(NSData *)pcm;
@end

@implementation RoomOpus {
    AudioConverterRef _converter;
}
- (instancetype)init {
    if (!(self = [super init])) return nil;
    AudioStreamBasicDescription pcm = {24000, kAudioFormatLinearPCM,
        kLinearPCMFormatFlagIsSignedInteger | kLinearPCMFormatFlagIsPacked, 2, 1, 2, 1, 16, 0};
    AudioStreamBasicDescription opus = {24000, kAudioFormatOpus, 0, 0, 480, 0, 1, 0, 0};
    if (AudioConverterNew(&pcm, &opus, &_converter)) return nil;
    UInt32 rate = 48000;
    if (AudioConverterSetProperty(_converter, kAudioConverterEncodeBitRate, sizeof rate, &rate)) return nil;
    return self;
}
- (void)dealloc { if (_converter) AudioConverterDispose(_converter); }
- (NSData *)encode:(NSData *)pcm {
    if (pcm.length != 960) return nil;
    uint8_t bytes[1275];
    AudioBufferList output = {1, {{1, sizeof bytes, bytes}}};
    AudioStreamPacketDescription packet = {0};
    RoomPCM in = {pcm.bytes, 480};
    UInt32 count = 1;
    if (AudioConverterFillComplexBuffer(_converter, RoomFeed, &in, &count, &output, &packet) ||
        !count || in.available || !packet.mDataByteSize || packet.mDataByteSize >= 960) return nil;
    return [NSData dataWithBytes:bytes length:packet.mDataByteSize];
}
@end

// All mutations run on the game owner's main queue.
static RoomOpus *roomOpus;
static BOOL opusUnavailable;
static int opusFailures;
static CFTimeInterval opusRetry;
static _Atomic unsigned long captureCount, poolDrops, staleDrops, lockDrops;
static _Atomic unsigned long videoEncodes, videoReuses;
