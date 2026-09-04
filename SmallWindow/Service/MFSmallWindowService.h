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
/// Platform-isolated extension of the synchronous notification admission
/// boundary for WeChat/QQ/Douyin. `conversationIdentifier` is a short-lived
/// SpringBoard challenge UUID for QQ/WeChat live-v2 and a current opaque handle
/// for Douyin legacy transport; it is never a raw App identity. Nil preserves
/// generic per-App routing.
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
    (NSString *)bundleIdentifier
                         conversationIdentifier:
    (nullable NSString *)conversationIdentifier;
- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)closeActiveWindow;

@end

NS_ASSUME_NONNULL_END
