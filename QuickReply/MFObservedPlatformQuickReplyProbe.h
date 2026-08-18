#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Exact QQ 9.3.35.609 / Douyin 39.9.0.399017 production adapter. It owns
// only current-process native anchors; SpringBoard owns stable values.
@interface MFObservedPlatformQuickReplyProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

NS_ASSUME_NONNULL_END
