#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const
    MFKeyboardExternalizationStateDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const MFKeyboardFrameDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const MFKeyboardDismissalRequestedNotification;


/// A dismissal notification carries its original request/owner tuple in userInfo.
FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFKeyboardDismissalAcceptedCandidate(
    NSDictionary<NSString *, id> * _Nullable candidate,
    NSDictionary<NSString *, id> * _Nullable keyboardState,
    NSString *clientBundleIdentifier, NSDate *receivedAt
);

@interface MFKeyboardStateBridge : NSObject
+ (void)publishExternalizationState:(NSDictionary<NSString *, id> *)state;
+ (void)startClientForBundleIdentifier:(NSString *)bundleIdentifier;
+ (void)refreshClientState;
+ (void)publishFrame:(NSDictionary<NSString *, id> *)frame;
+ (void)requestDismissalForActiveTarget;
/// Fullscreen -> Mini: collapse the App's keyboard before the hand-over.
+ (void)requestDismissalForBundleIdentifier:(NSString *)bundleIdentifier
                            sceneIdentifier:(nullable NSString *)sceneIdentifier
                                     reason:(NSString *)reason;
+ (nullable NSDictionary<NSString *, id> *)latestExternalizationState;
@end

NS_ASSUME_NONNULL_END
