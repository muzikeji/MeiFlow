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

NS_ASSUME_NONNULL_END
