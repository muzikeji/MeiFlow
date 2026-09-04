#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQAvatarAsyncProviderPassiveProbe : NSObject

+ (instancetype)sharedProbe;
- (void)installIfPossible;

@end

#if defined(MF_QQ_AVATAR_ASYNC_PASSIVE_TESTING)
FOUNDATION_EXPORT NSDictionary<NSString *, id> *
MFQQAvatarAsyncProviderBlockMetadata(id _Nullable block);
#endif

NS_ASSUME_NONNULL_END
