#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSNotificationName const MFContentLayoutDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const MFAppDiagnosticPulseDidReceiveNotification;

FOUNDATION_EXPORT NSNotificationName const MFSceneStateDidChangeNotification;

FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFSceneStateAcceptedCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> * _Nullable previousState,
    NSDate *receivedAt
);
FOUNDATION_EXPORT BOOL MFSceneStateSemanticallyEqual(
    NSDictionary<NSString *, id> * _Nullable first,
    NSDictionary<NSString *, id> * _Nullable second
);

@interface MFSceneStateBridge : NSObject
/// The receiver requests a fresh sample; the callback runs coalesced on App main.
+ (void)startClientWithRefreshHandler:(void (^)(void))handler;
+ (void)publishDiagnosticPulse:(NSDictionary *)pulse;
+ (void)publishForegroundState:(NSDictionary<NSString *, id> *)state;
+ (nullable NSDictionary<NSString *, id> *)latestForegroundState;
+ (nullable NSDictionary *)contentLayoutStateForBundle:(NSString *)bundle scene:(NSString *)scene pid:(NSInteger)pid;
+ (BOOL)hasForegroundStateDeliveryForGeneration:(uint64_t)generation;
@end

NS_ASSUME_NONNULL_END
