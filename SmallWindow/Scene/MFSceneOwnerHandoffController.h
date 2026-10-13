#import <Foundation/Foundation.h>
#if defined(MF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API)
#import <objc/runtime.h>
#endif

@class UIView;

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSceneOwnerHandoffObservationBlock)(
    NSDictionary<NSString *, id> *observation
);

// The UIKit prioritized-presenter setter hook itself remains read-only. Hook
// installation discovers runtime classes instead of naming a concrete private
// implementation and requires only the exact setter ABI (`v24@0:8@16`). The
// active getter is diagnostic metadata because the device runtime does not
// guarantee that it exists.
//
// The callback is delivered on the main thread after UIKit's original setter
// has returned. A per-receiver shadow sequence can issue a one-use capability
// only after a main-thread seed and only when the exact previous presenter
// changes to a different non-null presenter whose Scene equals both the new
// presenter Scene and receiver Scene. The first event, repeated assignments,
// off-main setters, nil values, unsafe reentrancy, Scene mismatch, and hook IMP
// drift remain diagnostic-only and invalidate continuity. Getter-success fields
// stay false even for a capability candidate; setter shadow evidence is never
// relabelled as a getter read-back.
// `newPresenterObject` is the unchanged setter argument. `sceneObject` and
// `ownerSceneObject` are returned only by strictly typed `scene` getters;
// `ownerObject` is the exact receiver. Missing values are NSNull. Diagnostic
// history deliberately omits every raw object so observation cannot extend
// UIKit object lifetimes.
//
// The 162 boundary consumes the same exact main-transition Prepare evidence.
// An App-open target may become stale when the native Surface context rotates
// during warm resume. Therefore the early target is selection evidence only:
// Prepare enumerates the current exact Scene layers, selects either the one
// early-target match or the sole eligible current layer, creates a fresh target
// from that layer's current `contextID`, and requires the fresh target to match
// exactly that layer before creating the only active presenter. Fresh
// presenters keep the canonical `meiflow-pre-release-layer-` evidence prefix
// with an additional `prepare` component, so owner-setter evidence traverses
// the real presentationView while remaining distinct from the early presenter.
// The verified
// iOS 17.1.1 owner transaction is
// a fresh owner seed (`nil -> retainedPresenter`, `assign-presenter`), not a
// replacement on the source owner. That assignment is accepted only when the
// unchanged setter argument, owner/new-presenter Scene, exact Context Host,
// hook integrity, main-thread delivery, generation, and distinct source/target
// owner identities all agree. Before the activate call returns, the same exact
// Scene/identifier receives one tokenized TaskBridge protection lease. This
// tests only whether the already-installed Workspace/deactivation hooks can
// keep Scene execution live across source-owner release; it does not issue an
// FBUpdateSceneTransaction or acquire a separate process assertion. Target
// owner/Host/protection loss by +0.25s or failure to observe the exact source
// owner release by +3s performs immediate cleanup. Cleanup always ends the
// protection token before deactivate+invalidate. A successful overlap is
// sampled through +10s and the fresh prepare-time objects receive a new 30s
// bounded lifetime. It
// never modifies presentation context, Scene geometry, transforms,
// orientation, or business shells.
@class MFSceneSurfaceHandoff;

@interface MFSceneOwnerHandoffController : NSObject

@property (nonatomic, copy, nullable)
    MFSceneOwnerHandoffObservationBlock observerBlock;

+ (instancetype)sharedController;
- (void)installHook;
// Drop only the observer metadata for the exact claimed handoff whose leases
// have already closed. No second native teardown is issued.
- (void)forgetClosedHandoff:(MFSceneSurfaceHandoff *)handoff;
// Rebuild bounded preparation from the current main-thread setter shadow and
// fresh native view/layer evidence. Does not synthesize a setter or getter readback.
- (BOOL)refreshSourceForExactScene:(id)scene;
- (id)nativeSourceViewForExactScene:(id)scene;
// Read-only, from the existing setter shadow: the presentation view of the one
// SpringBoard application presenter currently showing `bundleIdentifier`. A
// visual reference for the Full -> floating takeover, never a handoff identity.
- (nullable UIView *)systemPresentationViewForBundleIdentifier:(NSString *)bundleIdentifier
                                                         scene:(id _Nullable * _Nullable)sceneOut;
// Read the existing setter shadow only. No preparation, activation or new map.
- (nullable id)currentNativePresenterForExactScene:(id)scene
                              excludingPresenter:(nullable id)sourcePresenter;
- (BOOL)activatePreparedHandoffForExactScene:(id)scene;
// YES only when the most recent source preparation for this exact Scene was
// rejected because its App layers could not be verified. A pending consumer
// cannot be satisfied by that source and should fail without the 3 s wait.
- (BOOL)sourceRejectedForExactScene:(id)scene;
- (BOOL)consumeAuthoritativeShadowObservation:
    (NSDictionary<NSString *, id> *)observation;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

#if defined(MF_SCENE_OWNER_HANDOFF_CONTROLLER_ENABLE_TEST_API)
FOUNDATION_EXPORT BOOL MFSceneOwnerHandoffSetterContractForTesting(
    Method _Nullable method
);
FOUNDATION_EXPORT BOOL MFSceneOwnerHandoffActiveGetterContractForTesting(
    Method _Nullable method
);
FOUNDATION_EXPORT NSArray *MFSceneOwnerHandoffLayerHostCandidatesForTesting(
    id _Nullable rootView,
    NSUInteger * _Nullable excludedKeyboardHosts
);
#endif

NS_ASSUME_NONNULL_END
