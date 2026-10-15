#import <Foundation/Foundation.h>

#import "MFSmallWindowRequest.h"
#import "MFSmallWindowRequestOutcome.h"
#import "MFSmallWindowSessionContext.h"
#import "Runtime/MFNativeApplicationRouter.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowService : NSObject <MFNativeApplicationHosting>

+ (instancetype)sharedService;
- (void)start;
/// SpringBoard authority for Barrage; content aspect never grants fullscreen ownership.
- (BOOL)allowsFullscreenBarrageForBundleIdentifier:(NSString *)bundleIdentifier;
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
/// Preserves the user's goal even when no usable conversation challenge can
/// be resolved. The handler receives immutable admission/commit/terminal
/// snapshots asynchronously on main; YES still means admission only.
- (BOOL)openNotificationBundleIdentifierIfAdmissible:
    (NSString *)bundleIdentifier
                         conversationIdentifier:
    (nullable NSString *)conversationIdentifier
                                           goal:(MFSmallWindowRequestGoal)goal
                                 outcomeHandler:
    (void (^ _Nullable)(NSDictionary<NSString *, id> *snapshot))outcomeHandler;
/// A barrage tap's admission: the notification boundary above, recorded with
/// the barrage source. YES means admission only.
- (BOOL)openBarrageBundleIdentifierIfAdmissible:
    (NSString *)bundleIdentifier
                    conversationIdentifier:
    (nullable NSString *)conversationIdentifier
                                      goal:(MFSmallWindowRequestGoal)goal
                            outcomeHandler:
    (void (^ _Nullable)(NSDictionary<NSString *, id> *snapshot))outcomeHandler;
- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)closeActiveWindow;

@end

NS_ASSUME_NONNULL_END
