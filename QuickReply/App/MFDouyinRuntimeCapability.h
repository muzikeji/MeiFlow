#import <Foundation/Foundation.h>
#import <objc/runtime.h>

NS_ASSUME_NONNULL_BEGIN

// Resolves one Douyin production capability from its live Objective-C ABI.
// The historical implementation offset is retained only in the returned
// diagnostic snapshot; it never participates in admission.
FOUNDATION_EXPORT BOOL MFDouyinRuntimeCapabilityResolve(
    Class owner,
    SEL selector,
    NSString *expectedTypes,
    NSString *expectedImageName,
    NSNumber *diagnosticExpectedOffset,
    IMP _Nullable * _Nullable admittedImplementationOut,
    NSDictionary<NSString *, id> * _Nullable * _Nullable decisionOut
);

NS_ASSUME_NONNULL_END
