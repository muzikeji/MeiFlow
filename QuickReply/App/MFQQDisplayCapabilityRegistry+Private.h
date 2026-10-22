#import "MFQQDisplayCapabilityRegistry.h"

NS_ASSUME_NONNULL_BEGIN

typedef id _Nullable (*MFQQDisplayObjectGetterIMP)(id, SEL);
typedef id _Nullable (*MFQQDisplayClassObjectGetterIMP)(Class, SEL);
typedef int32_t (*MFQQDisplayInt32GetterIMP)(id, SEL);
typedef int64_t (*MFQQDisplayInt64GetterIMP)(id, SEL);
typedef uint64_t (*MFQQDisplayAddListenerIMP)(id, SEL, id);
typedef id _Nullable (*MFQQDisplayAvatarValueIMP)(
    Class, SEL, id, int64_t, int64_t, int64_t);
typedef void (*MFQQDisplayAvatarBindIMP)(id, SEL, id, int32_t);
typedef void (*MFQQDisplayAvatarLoadObserverIMP)(
    id, SEL, id, int64_t, int64_t, int64_t, int64_t, id);

#if defined(MF_QQ_DISPLAY_CAPABILITY_TESTING)
@interface MFQQDisplayCapabilityRegistry (Testing)
+ (instancetype)registryForTestingImplementations:
    (NSDictionary<NSNumber *, NSValue *> *)implementations;
@end
#endif

NS_ASSUME_NONNULL_END
