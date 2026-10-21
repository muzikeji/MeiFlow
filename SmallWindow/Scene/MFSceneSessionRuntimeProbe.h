#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

// Read-only runtime/ABI evidence used by the iOS 17 Scene provider. These
// functions never retain native objects, mutate UIKit/Workspace state, or
// issue Scene transactions. Resource ownership remains in the provider and
// hosted-session classes.
FOUNDATION_EXPORT Method MFSceneSessionRuntimeMethod(
    id _Nullable target,
    NSString *selectorName
);
FOUNDATION_EXPORT NSString *MFSceneSessionRuntimeMethodTypes(
    Class _Nullable candidate,
    BOOL classMethod,
    NSString *selectorName
);
FOUNDATION_EXPORT BOOL MFSceneSessionRuntimeHasExactMethod(
    Class _Nullable candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSString *types
);
FOUNDATION_EXPORT BOOL MFSceneSessionRuntimeHasAnyMethod(
    Class _Nullable candidate,
    BOOL classMethod,
    NSString *selectorName,
    NSArray<NSString *> *types
);
FOUNDATION_EXPORT id _Nullable MFSceneSessionRuntimeObjectGetter(
    id _Nullable target,
    NSString *selectorName
);
FOUNDATION_EXPORT id _Nullable MFSceneSessionRuntimeExactObjectGetter(
    id _Nullable target,
    NSString *selectorName,
    NSString *types
);
FOUNDATION_EXPORT id _Nullable MFSceneSessionRuntimeExactClassObjectGetter(
    Class _Nullable candidate,
    NSString *selectorName,
    NSString *types
);
FOUNDATION_EXPORT NSString *MFSceneSessionRuntimeObjectToken(
    id _Nullable object
);
// 1.0.2-003: the legacy-scene flag by generation. 21B91's FBScene answers
// _isLegacy (and isLegacy); 20A380's answers only isLegacy. The iOS 17 flag
// decides when it exists; with neither the reader answers NO and names the
// contract "unavailable" instead of guessing.
FOUNDATION_EXPORT BOOL MFSceneSessionSceneIsLegacy(
    id _Nullable scene,
    NSString * _Nullable * _Nullable contractOut
);
FOUNDATION_EXPORT NSString *MFSceneSessionRuntimeClassName(
    id _Nullable object
);

NS_ASSUME_NONNULL_END
