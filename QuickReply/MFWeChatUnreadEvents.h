#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatUnreadEvents : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
