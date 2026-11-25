#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Internal low-level transport. Production feature code must use the narrow
// MFBarrageEventBridge, MFSceneStateBridge, or MFKeyboardStateBridge instead
// of importing this header.
// Keeping the port implementation shared does not grant every caller access
// to every message family.

typedef void (^MFInterprocessEventHandler)(NSDictionary<NSString *, id> *eventDictionary);
typedef BOOL (^MFInterprocessClientEligibilityHandler)(void);

/// Posted only inside SpringBoard when the accepted foreground bundle,
/// activity, orientation, or bounds change. Freshness-only heartbeats update
/// the stored sample without waking Launcher observers. Active samples also
/// carry the exact UIKit Scene identity and public interface orientation used
/// by native small-window surface readiness.
FOUNDATION_EXPORT NSNotificationName const
    MFInterprocessForegroundStateDidChangeNotification;
FOUNDATION_EXPORT NSNotificationName const MFInterprocessContentLayoutDidChangeNotification;
/// Posted in SpringBoard when it commits an authoritative Lightweight-scene
/// keyboard state, and inside an injected UIKit App after that App fetches the
/// same newer state.
FOUNDATION_EXPORT NSNotificationName const
    MFInterprocessKeyboardExternalizationStateDidChangeNotification;
/// Posted only inside SpringBoard after the exact active UIKit Scene reports
/// a keyboard frame matching the current externalization generation.
FOUNDATION_EXPORT NSNotificationName const
    MFInterprocessKeyboardFrameDidChangeNotification;
/// Posted only inside the exact active UIKit App after SpringBoard requests
/// keyboard dismissal for an explicit small-window movement gesture.
FOUNDATION_EXPORT NSNotificationName const
    MFInterprocessKeyboardDismissalRequestedNotification;

/// Validates and normalizes one foreground-window sample at the SpringBoard
/// trust boundary.  The returned dictionary contains only the ten transport
/// fields consumed by launcher/native-surface readiness. `nil` means the candidate is stale,
/// malformed, older than the accepted sample, or is an inactive sample for a
/// different foreground bundle.
FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFInterprocessAcceptedForegroundStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> * _Nullable previousState,
    NSDate *receivedAt
);

/// Compares only the foreground state consumed by Launcher. Capture/receive
/// timestamps deliberately do not make a freshness heartbeat a UI change.
FOUNDATION_EXPORT BOOL MFInterprocessForegroundStateSemanticallyEqual(
    NSDictionary<NSString *, id> * _Nullable first,
    NSDictionary<NSString *, id> * _Nullable second
);

/// Validates the SpringBoard-owned keyboard externalization state. Active
/// state requires one exact bundle/scene identity and a strictly newer
/// generation; inactive state carries no scene identity.
FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> * _Nullable previousState,
    NSDate *receivedAt
);

/// Accepts an App-reported keyboard frame only when it matches the currently
/// active SpringBoard keyboard state exactly.
FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFInterprocessAcceptedKeyboardFrameCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *keyboardState,
    NSDate *receivedAt
);

/// Frozen dismissal intent matched against the current keyboard owner.
FOUNDATION_EXPORT NSDictionary<NSString *, id> * _Nullable
MFInterprocessAcceptedKeyboardDismissalCandidate(
    NSDictionary<NSString *, id> * _Nullable candidate,
    NSDictionary<NSString *, id> * _Nullable keyboardState,
    NSString *clientBundleIdentifier, NSDate *receivedAt
);

@interface MFInterprocessBridgeCore : NSObject

+ (BOOL)startServer;
+ (void)setCameraAccessStateProvider:(NSDictionary *(^)(void))provider;
+ (nullable NSDictionary *)copyCameraAccessStateForClient;
+ (void)publishDiagnosticPulse:(NSDictionary *)pulse;
+ (void)setBarrageEligibilityProvider:(BOOL (^)(NSString *bundleIdentifier))provider;
/// SpringBoard, main thread: whether the frontmost App may render barrage at
/// all right now. NO drops a published event before it is buffered; without a
/// provider every event is buffered as before.
+ (void)setBarrageAudienceProvider:(BOOL (^ _Nullable)(void))provider;
+ (void)refreshBarrageEligibility;
+ (BOOL)clientMayRenderBarrage;
+ (void)invalidateClientBarrageRendering;
+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary;
/// SpringBoard: the handler for a tapped barrage, called on the main thread
/// with {eventIdentifier, sectionIdentifier, bundleIdentifier, sentAt} once the
/// sending bundle passed the barrage eligibility check.
+ (void)setBarrageOpenRequestHandler:(void (^ _Nullable)(NSDictionary<NSString *, id> *request))handler;
/// Foreground App: asks SpringBoard to open the conversation behind a tapped
/// barrage. Fire-and-forget off the main thread; never carries content.
+ (void)requestBarrageOpenWithEventIdentifier:(NSString *)eventIdentifier
                            sectionIdentifier:(NSString *)sectionIdentifier;
+ (void)startClientWithEligibilityHandler:(MFInterprocessClientEligibilityHandler)eligibilityHandler
                             eventHandler:(MFInterprocessEventHandler)eventHandler;

/// Foreground-App client -> SpringBoard.  This is deliberately a tiny
/// property-list state sample, not a new UIKit/window owner.
/// Registers the App's current-state sampler for an explicit receiver refresh request.
+ (void)startForegroundStateRefreshClientWithHandler:(void (^)(void))handler;
+ (void)publishForegroundStateDictionary:
    (NSDictionary<NSString *, id> *)stateDictionary;
/// App-side transport receipt/pending status only, never native Scene readiness.
+ (BOOL)hasForegroundStateDeliveryForGeneration:(uint64_t)generation;

/// SpringBoard-side last accepted sample.  Callers must validate `active`,
/// `capturedAt`, and staleness before routing UI.
+ (nullable NSDictionary<NSString *, id> *)latestForegroundStateDictionary;
+ (nullable NSDictionary *)contentLayoutStateForBundle:(NSString *)bundle scene:(NSString *)scene pid:(NSInteger)pid;

/// SpringBoard -> UIKit Apps. This property-list contract contains only
/// bundle/scene identity and lifecycle state; it never carries notification
/// content or a notification action.
+ (void)publishKeyboardExternalizationStateDictionary:
    (NSDictionary<NSString *, id> *)stateDictionary;
/// Requests the latest keyboard owner with a coalesced, bounded retry cycle.
+ (void)refreshKeyboardExternalizationStateForClient;
+ (void)startKeyboardExternalizationClientForBundleIdentifier:
    (NSString *)bundleIdentifier;
+ (void)publishKeyboardFrameDictionary:
    (NSDictionary<NSString *, id> *)frameDictionary;
+ (void)requestKeyboardDismissalForActiveTarget;
/// SpringBoard: asks the App behind a fullscreen -> Mini shrink to collapse its
/// keyboard before the hand-over. Unlike the active-target request it needs no
/// externalization session: the command carries `scope` = fullscreen-shrink and
/// the exact bundle; an empty scene means every window scene of that App.
+ (void)requestKeyboardDismissalForBundleIdentifier:(NSString *)bundleIdentifier
                                    sceneIdentifier:(nullable NSString *)sceneIdentifier
                                             reason:(NSString *)reason;
+ (nullable NSDictionary<NSString *, id> *)
    latestKeyboardExternalizationStateDictionary;

@end

NS_ASSUME_NONNULL_END
