#import <Foundation/Foundation.h>
#import <Metal/Metal.h>

NS_ASSUME_NONNULL_BEGIN
typedef void (^RoomDone)(BOOL);
typedef id<MTLTexture> _Nullable (*RoomTarget)(id<MTLDevice>, RoomDone _Nullable __strong * _Nonnull);

@interface RoomPeer : NSObject
- (instancetype)initWithControllerPage:(nullable NSData *)page;
@property(atomic, readonly) int pathReport;
@property(nonatomic, readonly) BOOL connected;
@property(nonatomic, readonly) BOOL failed;
@property(atomic, copy, nullable) void (^onInput)(NSData *);
@property(atomic, copy, nullable) void (^onChat)(NSData *);
- (void)sendChat:(NSData *)message;
+ (void)declineOffer:(NSString *)sdp reply:(void (^)(NSString * _Nullable))reply;
- (void)answer:(NSString *)sdp reply:(void (^)(NSString * _Nullable))reply;
- (void)sendControl:(NSData *)message;
- (void)configureHeight:(int)height fps:(int)fps;
- (void)reloadGameLayout;
- (void)updateHostLayout:(int)layout;
- (void)sendAudio:(NSData *)packet;
- (void)sampleStream;
@property(nonatomic, readonly) NSArray<NSString *> *streamMetrics;
- (void)close;
@end

void RoomSendAudio(NSArray<RoomPeer *> *peers, NSData *packet);
int RoomInterfaceType(const char *name);
void RoomUsePeers(NSArray<RoomPeer *> * _Nullable peers);
void RoomUsePeer(RoomPeer * _Nullable peer);
id<MTLTexture> _Nullable RoomNextFrame(id<MTLDevice> device, RoomDone _Nullable __strong * _Nonnull done);
NS_ASSUME_NONNULL_END
