#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Exact-build, one-shot, read-only runtime proof for the B-006 rebind path.
// It invokes only the already-proven service/session getters, inspects only
// returned object classes, and never reads identity, avatar or message fields.
@interface MFWeChatSessionInventoryProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
