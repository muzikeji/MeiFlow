#import <Foundation/Foundation.h>
#import "MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

// Stage-A, observation-only probe for the exact WeChat process. It inventories
// runtime capability contracts and observes public UIKit hierarchy changes; it
// never invokes a WeChat-private selector or changes navigation state.
@interface MFWeChatQuickReplyProbe : NSObject <MFQuickReplyPlatformAdapter>

+ (instancetype)sharedProbe;
@property (nonatomic, assign, readonly) MFQuickReplyPlatform platform;

@end

NS_ASSUME_NONNULL_END
