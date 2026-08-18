#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Exact-build final diagnostics for QQ/Douyin. Douyin invokes two proven
/// identity getters; QQ invokes only getAIOChatContext plus peerUid/peerUin.
/// Values remain in memory and only relationship booleans/HMACs are logged.
@interface MFPlatformConversationGetterDiagnosticProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
