#import <Foundation/Foundation.h>
#if defined(MF_SCENE_PRESENTER_OWNER_OBSERVER_ENABLE_TEST_API)
#import <objc/runtime.h>
#endif

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFScenePresenterOwnerObservationBlock)(
    NSDictionary<NSString *, id> *observation
);

// Read-only observation of UIKit's prioritized Scene presenter setter. Hook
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
@interface MFScenePresenterOwnerObserver : NSObject

@property (nonatomic, copy, nullable)
    MFScenePresenterOwnerObservationBlock observerBlock;

+ (instancetype)sharedObserver;
- (void)installHook;
- (BOOL)consumeAuthoritativeShadowObservation:
    (NSDictionary<NSString *, id> *)observation;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

#if defined(MF_SCENE_PRESENTER_OWNER_OBSERVER_ENABLE_TEST_API)
FOUNDATION_EXPORT BOOL MFScenePresenterOwnerSetterContractForTesting(
    Method _Nullable method
);
FOUNDATION_EXPORT BOOL MFScenePresenterOwnerActiveGetterContractForTesting(
    Method _Nullable method
);
#endif

NS_ASSUME_NONNULL_END
