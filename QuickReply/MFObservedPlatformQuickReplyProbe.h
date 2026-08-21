#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Exact QQ 9.3.35.609 / Douyin 39.9.0.399017 production adapter. It owns
// only current-process native anchors; SpringBoard owns stable values.
@interface MFObservedPlatformQuickReplyProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

// Candidate 106 observer-only bridge. Native QQ routes pass only the local
// App-process identity-shaped object; the adapter resolves it in memory and
// logs a value-free settled comparison. It never publishes or navigates.
- (void)observeNativeGlobalTransferRouteKind:(NSString *)routeKind
                               identityValue:(nullable id)identityValue
                                  originType:(uint64_t)originType;

@end

NS_ASSUME_NONNULL_END
