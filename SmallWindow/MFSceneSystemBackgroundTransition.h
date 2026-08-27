#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

typedef void (^MFSceneSystemBackgroundTransitionCompletion)(
    NSDictionary<NSString *, id> *details,
    NSError * _Nullable error
);

// Commits one exact App Scene to the system background lifecycle. The
// transaction owns no Shell, Presenter or Router state; callers release their
// presentation owner first, then pass the immutable Scene/handle/process
// identity here for one bounded system readback.
FOUNDATION_EXPORT void MFSceneSystemBackgroundTransitionPerform(
    id scene,
    id sceneHandle,
    id expectedClientProcess,
    NSTimeInterval timeout,
    MFSceneSystemBackgroundTransitionCompletion completion
);

NS_ASSUME_NONNULL_END
