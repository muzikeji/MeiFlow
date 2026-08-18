#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Exact-build second-stage diagnostics for QQ/Douyin. Douyin invokes only
/// two device-proven read-only conversation ID getters; QQ emits only method
/// and property metadata for the visible AIO controller hierarchy.
@interface MFPlatformConversationGetterDiagnosticProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
