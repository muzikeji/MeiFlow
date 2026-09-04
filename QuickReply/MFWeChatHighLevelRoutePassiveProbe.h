#import <Foundation/Foundation.h>

#include <stdint.h>

NS_ASSUME_NONNULL_BEGIN

// 235 observes WeChat-owned high-level conversation routes. It never invokes
// a route on behalf of Dock and never mutates the navigation stack.
@interface MFWeChatHighLevelRoutePassiveProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

@end

FOUNDATION_EXPORT BOOL MFWeChatShortRouteObservationReady(void);
FOUNDATION_EXPORT uint64_t MFWeChatLatestFullRouteSequence(void);
FOUNDATION_EXPORT BOOL MFWeChatFullRouteObservationMatches(
    uint64_t sequenceBeforeInvocation,
    id targetContact,
    id navigationController);

NS_ASSUME_NONNULL_END
