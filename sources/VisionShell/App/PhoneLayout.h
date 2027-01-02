#import <Foundation/Foundation.h>

// Owned by one room. Capture launch options once and observe saved in-game mode changes.
@interface PhoneLayout : NSObject
@property(atomic, readonly) BOOL quality;
// Zero uses the guest orientation's defaults. A host snapshot supplies its live mode and orientation.
@property(atomic) int hostLayout;
- (NSData *)reply:(NSData *)request;
@end
