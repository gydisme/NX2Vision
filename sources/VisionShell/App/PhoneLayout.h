#import <Foundation/Foundation.h>

// Owned by one room. Capture launch options once and observe saved in-game mode changes.
@interface PhoneLayout : NSObject
@property(atomic, readonly) BOOL quality;
- (NSData *)reply:(NSData *)request;
@end
