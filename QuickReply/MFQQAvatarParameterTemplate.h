#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface MFQQAvatarParameterTemplateTracker : NSObject

@property (nonatomic, assign, readonly, getter=isReady) BOOL ready;

- (NSDictionary<NSString *, NSNumber *> *)
    observeParameter:(nullable id)parameter
             identity:(NSString *)identity
                 peer:(NSString *)peer;

- (nullable NSDictionary *)copyTemplateIfReady;
- (nullable NSString *)copyCanonicalJSONIfReady;

@end

NS_ASSUME_NONNULL_END
