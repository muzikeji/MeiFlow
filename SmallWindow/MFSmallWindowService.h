#import <Foundation/Foundation.h>

#import "MFSmallWindowRequest.h"
#import "MFSmallWindowSessionContext.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowService : NSObject

+ (instancetype)sharedService;
- (void)start;
- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source;
/// Synchronous SpringBoard admission boundary for notification gestures.
/// YES means the request was routed or safely queued and the caller may
/// consume the notification transition without executing its system action.
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
    (NSString *)bundleIdentifier;
/// WeChat-only extension of the synchronous notification admission boundary.
/// `conversationIdentifier` is a SpringBoard-owned opaque QuickReply handle,
/// never a raw internal username. Nil preserves generic per-App routing.
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
    (NSString *)bundleIdentifier
                         conversationIdentifier:
    (nullable NSString *)conversationIdentifier;
- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)closeActiveWindow;

@end

NS_ASSUME_NONNULL_END
