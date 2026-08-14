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

// The hook also retains a weak pointer-identity observation for that exact
// outer sequence. This does not expose or read contact fields; it lets the
// connector reject a settled transition when another contact was carried by
// the native route.
- (void)noteFullNavigationContact:(nullable id)contact
                          sequence:(uint64_t)sequence;
- (BOOL)isContact:(id)contact
    observedForFullNavigationSequence:(uint64_t)sequence;

@end

NS_ASSUME_NONNULL_END
