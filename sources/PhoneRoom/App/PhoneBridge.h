#import <Foundation/Foundation.h>
#import "RoomPeer.h"
NS_ASSUME_NONNULL_BEGIN
BOOL PhoneRoomReady(void);
void PhoneRoomLoad(void *handle);
void PhoneRoomUnload(void);
int GameSeat(int connected, uint64_t buttons, int32_t lx, int32_t ly, int32_t rx, int32_t ry);
NSString * _Nullable GameSource(int slot, uint64_t * _Nonnull buttons);
void GameStream(NSArray<RoomPeer *> * _Nullable peers);
NSData * _Nullable GameAudio(void);
NS_ASSUME_NONNULL_END
