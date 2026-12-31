#import <UIKit/UIKit.h>
#import <GameController/GameController.h>
NS_ASSUME_NONNULL_BEGIN
UIViewController * _Nullable StartGame(NSURL *framework, NSDictionary<NSString *,NSString *> *environment,
    NSArray<NSString *> *arguments, void (^onExit)(void), NSError **error);
void GameFocus(int event);
int GamePhysical(int active);
int GameSound(int manual);
NS_ASSUME_NONNULL_END
#import "RoomPeer.h"
NS_ASSUME_NONNULL_BEGIN
BOOL GameHasController(GCController * _Nullable removing);
int GamePlayer2(int connected, uint64_t buttons, int32_t lx, int32_t ly, int32_t rx, int32_t ry);
void GameStream(RoomPeer * _Nullable peer);
NSData * _Nullable GameAudio(void);
NS_ASSUME_NONNULL_END
