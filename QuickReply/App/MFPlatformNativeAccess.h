#import <Foundation/Foundation.h>
#import <objc/runtime.h>

// Stateless internal calls with explicit receiver, owner, type and image
// contracts. These helpers retain the platform-specific admission policy.
typedef struct {
    Method method;
    IMP implementation;
    BOOL methodPresent;
    BOOL directOwnerMatches;
    BOOL typeMatches;
    BOOL argumentCountMatches;
    BOOL imageMatches;
    BOOL dynamicContractReady;
} MFObservedDynamicMethodEvidence;

FOUNDATION_EXPORT const void *MFObservedNormalizedIMP(IMP implementation);

FOUNDATION_EXPORT BOOL MFObservedIMPMatches(IMP left, IMP right);

FOUNDATION_EXPORT BOOL MFQQDisplayDispatchMatches(id receiver,
                                       SEL selector,
                                       IMP implementation);

FOUNDATION_EXPORT id MFQQDisplayInvokeObjectGetter(id receiver,
                                        Class expectedClass,
                                        SEL selector,
                                        IMP implementation);

FOUNDATION_EXPORT id MFQQDisplayInvokeClassObjectGetter(Class receiver,
                                             SEL selector,
                                             IMP implementation);

FOUNDATION_EXPORT BOOL MFQQDisplayInvokeInt64(id receiver,
                                   Class expectedClass,
                                   SEL selector,
                                   IMP implementation,
                                   int64_t *valueOut);

FOUNDATION_EXPORT BOOL MFQQDisplayInvokeInt32(id receiver,
                                   Class expectedClass,
                                   SEL selector,
                                   IMP implementation,
                                   int32_t *valueOut);

FOUNDATION_EXPORT id MFQQDisplayInvokeAvatarValue(Class serviceClass,
                                       SEL selector,
                                       IMP implementation,
                                       id identity,
                                       int64_t type,
                                       int64_t size,
                                       int64_t shape);

FOUNDATION_EXPORT Method MFObservedDirectMethod(Class cls, SEL selector);

FOUNDATION_EXPORT Class MFObservedMethodOwner(Class cls, SEL selector);

FOUNDATION_EXPORT BOOL MFObservedMethodContract(Class owner,
                                     SEL selector,
                                     const char *types,
                                     NSString *imageName,
                                     uint64_t offset,
                                     IMP *implementation);

FOUNDATION_EXPORT MFObservedDynamicMethodEvidence
MFObservedCollectDynamicMethodEvidence(Class owner,
                                       SEL selector,
                                       const char *expectedTypes,
                                       unsigned int expectedArgumentCount,
                                       NSString *expectedImage);

FOUNDATION_EXPORT id MFObservedInvokeObjectGetter(id receiver,
                                       Class owner,
                                       NSString *selectorName,
                                       NSString *image,
                                       uint64_t offset);

FOUNDATION_EXPORT id MFObservedInvokeBlockGetter(id receiver,
                                      Class owner,
                                      NSString *selectorName,
                                      NSString *image,
                                      uint64_t offset);

FOUNDATION_EXPORT id MFObservedInvokeClassObjectGetter(Class ownerClass,
                                            NSString *selectorName,
                                            NSString *image,
                                            uint64_t offset);

FOUNDATION_EXPORT BOOL MFObservedInvokeSignedIntegerGetter(id receiver,
                                                Class owner,
                                                NSString *selectorName,
                                                const char *types,
                                                NSString *image,
                                                uint64_t offset,
                                                int64_t *valueOut);

FOUNDATION_EXPORT BOOL MFObservedInvokeUnsignedIntegerGetter(id receiver,
                                                  Class owner,
                                                  NSString *selectorName,
                                                  NSString *image,
                                                  uint64_t offset,
                                                  uint64_t *valueOut);

FOUNDATION_EXPORT BOOL MFObservedInvokeUnsignedIntegerGetterWithTypes(
    id receiver,
    Class owner,
    NSString *selectorName,
    const char *types,
    NSString *image,
    uint64_t offset,
    uint64_t *valueOut
);

FOUNDATION_EXPORT BOOL MFObservedInvokeBoolGetter(id receiver,
                                       Class owner,
                                       NSString *selectorName,
                                       NSString *image,
                                       uint64_t offset,
                                       BOOL *valueOut);

FOUNDATION_EXPORT BOOL MFObservedClassMatchesExpectedBase(id object,
                                               Class expectedBase,
                                               NSUInteger maximumDepth,
                                               NSUInteger *depthOut);
