#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFBridgeEventHandler)(NSDictionary<NSString *, id> *eventDictionary);
typedef BOOL (^MFBridgeClientEligibilityHandler)(void);

/// Posted only inside SpringBoard after the active foreground App reports a
/// new window-scene orientation sample through the existing libSandy bridge.
FOUNDATION_EXPORT NSNotificationName const
    MFBridgeForegroundStateDidChangeNotification;

/// Validates and normalizes one foreground-window sample at the SpringBoard
/// trust boundary.  The returned dictionary contains only the seven transport
/// fields consumed by the launcher.  `nil` means the candidate is stale,
/// malformed, older than the accepted sample, or is an inactive sample for a
/// different foreground bundle.
FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFBridgeAcceptedForegroundStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> * _Nullable previousState,
    NSDate *receivedAt
);

@interface MFBridgeTransport : NSObject

+ (BOOL)startServer;
+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary;
+ (void)startClientWithEligibilityHandler:(MFBridgeClientEligibilityHandler)eligibilityHandler
                             eventHandler:(MFBridgeEventHandler)eventHandler;

/// Foreground-App client -> SpringBoard.  This is deliberately a tiny
/// property-list state sample, not a new UIKit/window owner.
+ (void)publishForegroundStateDictionary:
    (NSDictionary<NSString *, id> *)stateDictionary;

/// SpringBoard-side last accepted sample.  Callers must validate `active`,
/// `capturedAt`, and staleness before routing UI.
+ (nullable NSDictionary<NSString *, id> *)latestForegroundStateDictionary;

@end

NS_ASSUME_NONNULL_END
