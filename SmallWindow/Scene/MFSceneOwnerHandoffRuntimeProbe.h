#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

// Pure runtime evidence helpers. They return values only and never retain
// UIKit objects, install hooks, invoke setters, or mutate handoff state.
FOUNDATION_EXPORT char MFSceneOwnerHandoffRuntimeUnqualifiedType(
    const char * _Nullable type
);
FOUNDATION_EXPORT NSString *MFSceneOwnerHandoffRuntimeMethodTypes(
    Method _Nullable method
);
FOUNDATION_EXPORT Method _Nullable MFSceneOwnerHandoffRuntimeDirectInstanceMethod(
    Class _Nullable candidate,
    SEL _Nullable selector
);
FOUNDATION_EXPORT BOOL MFSceneOwnerHandoffRuntimeClassIsSubclassOfClass(
    Class _Nullable candidate,
    Class _Nullable ancestor
);
FOUNDATION_EXPORT NSString *MFSceneOwnerHandoffRuntimeClassRelationship(
    Class _Nullable candidate,
    Class _Nullable ownerClass
);
FOUNDATION_EXPORT NSString *MFSceneOwnerHandoffRuntimeImplementationSource(
    Method _Nullable directMethod,
    Method _Nullable effectiveMethod
);
FOUNDATION_EXPORT NSString *MFSceneOwnerHandoffRuntimeObjectToken(
    id _Nullable object
);
FOUNDATION_EXPORT NSString *MFSceneOwnerHandoffRuntimeClassToken(
    id _Nullable object
);
FOUNDATION_EXPORT NSString *MFSceneOwnerHandoffRuntimeClassNameToken(
    id _Nullable object
);

NS_ASSUME_NONNULL_END
