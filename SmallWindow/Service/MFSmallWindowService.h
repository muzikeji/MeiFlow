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
/// The same authority asked for whichever App is frontmost; NO on the Home
/// screen, in a portrait App or while the frontmost App is a small window.
- (BOOL)frontmostApplicationAllowsFullscreenBarrage;
- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source;
/// Synchronous SpringBoard admission boundary for notification gestures.
/// YES means the request was routed or safely queued and the caller may
/// consume the notification transition without executing its system action.
/// `conversationIdentifier` is a short-lived SpringBoard challenge UUID
/// (WeChat / QQ / Douyin alike, 425); it is never a raw App identity. Nil
/// keeps generic per-App routing.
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

@end

NS_ASSUME_NONNULL_END
