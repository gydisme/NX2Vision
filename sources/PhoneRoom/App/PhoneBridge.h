#import <Foundation/Foundation.h>
#import "RoomPeer.h"
NS_ASSUME_NONNULL_BEGIN
BOOL PhoneRoomReady(void);
void PhoneRoomLoad(void *handle);
void PhoneRoomUnload(void);
int GamePlayer2(int connected, uint64_t buttons, int32_t lx, int32_t ly, int32_t rx, int32_t ry);
void GameStream(RoomPeer * _Nullable peer);
NSData * _Nullable GameAudio(void);
NS_ASSUME_NONNULL_END
