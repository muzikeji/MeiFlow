#import <Foundation/Foundation.h>
#import "../Shared/MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

// Exact WeChat process probe. It inventories runtime capability contracts,
// starts the producer only after readiness, then installs one exact lifecycle
// observer which forwards the original callback before updating live selection.
@interface MFWeChatQuickReplyEntry : NSObject <MFQuickReplyPlatformAdapter>

+ (instancetype)sharedProbe;
@property (nonatomic, assign, readonly) MFQuickReplyPlatform platform;

@end

NS_ASSUME_NONNULL_END
