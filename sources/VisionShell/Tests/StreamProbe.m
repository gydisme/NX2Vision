// Test-only entry points. Keep the injection API out of the app binary.
#import "StreamProbe.h"
#import "../App/RoomPeer.m"
unsigned long RoomReuseCount(void) { return videoReuses; }
void RoomSimulatePath(RoomPeer *peer, BOOL bad, int count) {
    for (int i=0; i<count; i++) [peer adaptToCongestion:bad healthy:!bad];
}
