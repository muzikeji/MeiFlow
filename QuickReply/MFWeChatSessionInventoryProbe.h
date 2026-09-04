#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Process-identity-gated, one-shot, read-only runtime proof for the B-006
// rebind path. Every private invocation remains capability-gated by its fixed
// receiver/type/owner/image/offset contract.
// It invokes only the already-proven service/session getters, inspects only
// returned object classes, and never reads identity, avatar or message fields.
@interface MFWeChatSessionInventoryProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;
- (void)requestRefreshForReason:(NSString *)reason;

@end

NS_ASSUME_NONNULL_END
