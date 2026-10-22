#import <Foundation/Foundation.h>
#import "../Shared/MFQuickReplyPlatform.h"

NS_ASSUME_NONNULL_BEGIN

@class UIViewController;

// Passive, metadata-only QQ/Douyin conversation ABI observer. The platform
// runtime owns UIKit lifecycle forwarding; this class never installs a hook.
@interface MFPlatformConversationABIDiagnosticProbe : NSObject

+ (instancetype)sharedProbe;
- (void)startPassiveForPlatform:(MFQuickReplyPlatform)platform;
- (void)observeViewControllerDidAppear:(UIViewController *)controller;

@end

NS_ASSUME_NONNULL_END
