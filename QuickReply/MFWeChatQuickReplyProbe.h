#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Stage-A, observation-only probe for the exact installed WeChat build.
// It inventories runtime contracts and observes public UIKit hierarchy changes;
// it never invokes a WeChat-private selector or changes navigation state.
@interface MFWeChatQuickReplyProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
