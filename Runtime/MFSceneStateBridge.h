#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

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
+ (void)publishForegroundState:(NSDictionary<NSString *, id> *)state;
+ (nullable NSDictionary<NSString *, id> *)latestForegroundState;
@end

NS_ASSUME_NONNULL_END
