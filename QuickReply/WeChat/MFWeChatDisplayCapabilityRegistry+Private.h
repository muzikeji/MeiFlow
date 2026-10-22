#import "MFWeChatDisplayCapabilityRegistry.h"

NS_ASSUME_NONNULL_BEGIN

#if defined(MF_WECHAT_DISPLAY_CAPABILITY_TESTING)
@interface MFWeChatDisplayCapabilityRegistry (Testing)
+ (instancetype)registryForTestingImplementations:
    (NSDictionary<NSNumber *, NSValue *> *)implementations;
@end
#endif

NS_ASSUME_NONNULL_END
