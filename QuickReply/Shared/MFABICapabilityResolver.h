#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSUInteger, MFABICapabilityImagePolicy) {
    MFABICapabilityImagePolicyExact = 0,
    MFABICapabilityImagePolicyWeChatMiYou = 1,
};

FOUNDATION_EXPORT BOOL MFABICapabilityImageNameMatchesPolicy(
    NSString *actualImageName,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy policy
);

FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFABICapabilityResolve(
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerClassName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy imagePolicy,
    NSNumber * _Nullable diagnosticExpectedOffset,
    IMP _Nullable * _Nullable admittedImplementationOut
);

// One capability a platform's display registry resolves (436, audit R21):
// the arguments of MFABICapabilityResolve plus the registry key.
FOUNDATION_EXPORT NSDictionary<NSString *, id> *MFABICapabilityDescriptor(
    NSUInteger key,
    NSString *className,
    NSString *selectorName,
    BOOL classMethod,
    NSString *expectedOwnerClassName,
    NSString *expectedTypes,
    NSUInteger expectedArgumentCount,
    NSString *expectedImageName,
    MFABICapabilityImagePolicy imagePolicy,
    NSUInteger diagnosticOffset
);

// Resolves every descriptor into `decisions` (every key) and
// `implementations` (admitted keys). `fallback`, when given, runs for a key
// its descriptor did not admit and may admit another implementation.
FOUNDATION_EXPORT void MFABICapabilityResolveDescriptors(
    NSArray<NSDictionary<NSString *, id> *> *descriptors,
    NSDictionary<NSString *, id> * _Nullable (^ _Nullable fallback)(
        NSNumber *key, IMP _Nullable * _Nonnull implementationOut),
    NSMutableDictionary<NSNumber *, NSDictionary<NSString *, id> *> *decisions,
    NSMutableDictionary<NSNumber *, NSValue *> *implementations
);

NS_ASSUME_NONNULL_END
