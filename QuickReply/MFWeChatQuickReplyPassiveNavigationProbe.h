#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Stage-B observes WeChat's own user-initiated conversation navigation.
// It never initiates navigation and never reads a contact/message field.
@interface MFWeChatQuickReplyPassiveNavigationProbe : NSObject

+ (instancetype)sharedProbe;
- (void)start;

// D1 rechecks this immediately before its one permitted private invocation.
// It is not a general activation capability API.
- (BOOL)isD1FullNavigationHookCurrentlyAdmitted;

// Monotonic process-local sequence for the exact full-Push hook. The
// production existing-surface connector uses it only to prove that its short
// native entry synchronously reached exactly one admitted full navigation.
- (uint64_t)latestFullNavigationSequence;

@end

NS_ASSUME_NONNULL_END
