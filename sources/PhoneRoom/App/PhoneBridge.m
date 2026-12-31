#import "PhoneBridge.h"
#import <dlfcn.h>

// Bind to the current game's own FH, never to another dlopen'ed game.
typedef int (*RemoteInput)(int,uint64_t,int32_t,int32_t,int32_t,int32_t);
static RemoteInput remote;
static void (*capture)(RoomTarget);
static int (*audioPacket)(int16_t *);

void PhoneRoomLoad(void *handle) {
    remote = (RemoteInput)dlsym(handle, "dm_vision_player");
    capture = (void (*)(RoomTarget))dlsym(handle, "dm_vision_capture");
    audioPacket = (int (*)(int16_t *))dlsym(handle, "dm_vision_pcm");
}
int GamePlayer2(int connected, uint64_t b, int32_t lx, int32_t ly, int32_t rx, int32_t ry) {
    return remote ? remote(connected,b,lx,ly,rx,ry) : 0;
}
void GameStream(RoomPeer *peer) {
    RoomUsePeer(peer);
    if (capture) capture(peer ? RoomNextFrame : NULL);
    if (!peer && audioPacket) audioPacket(NULL);
}
NSData *GameAudio(void) {
    int16_t samples[480];
    if (!audioPacket || audioPacket(samples) != 480) return nil;
    return [NSData dataWithBytes:samples length:sizeof samples];
}
void PhoneRoomUnload(void) {
    GameStream(nil);
    remote = NULL;
    capture = NULL;
    audioPacket = NULL;
}
BOOL PhoneRoomReady(void) { return remote && capture && audioPacket; }
