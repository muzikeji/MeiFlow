#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Exact-build, metadata-only QQ/Douyin conversation ABI probe. It observes
// public UIKit page/list state and reads Objective-C runtime method metadata;
// it never invokes an App-private selector or reads conversation values.
@interface MFPlatformConversationABIDiagnosticProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
