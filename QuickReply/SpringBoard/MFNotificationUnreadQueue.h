#import <Foundation/Foundation.h>
NS_ASSUME_NONNULL_BEGIN
// Prepared notification material retains its original transport expiration.
// Keep two of the eight prepared slots available for foreground notification work.
@interface MFNotificationUnreadQueue : NSObject
@property(nonatomic,readonly) NSUInteger count;
- (instancetype)initWithSubmit:(BOOL (^)(NSString *,NSString *,dispatch_block_t))submit
                         usable:(BOOL (^)(NSString *,NSString *))usable
                        discard:(void (^)(NSString *,NSString *))discard;
- (BOOL)enqueueBundle:(NSString *)bundle challenge:(NSString *)challenge;
- (void)drain;
@end
NS_ASSUME_NONNULL_END
