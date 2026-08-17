#import <Foundation/Foundation.h>

#import "MFConversationPlatformAdapter.h"

NS_ASSUME_NONNULL_BEGIN

@interface MFWeChatConversationAdapter : NSObject
    <MFConversationPlatformAdapter>

+ (instancetype)sharedAdapter;

// D1 consumes only the already-committed value snapshot. This method never
// invokes a platform-private getter and never upgrades unknown evidence.
- (BOOL)isVerifiedDockEligibleNativeConversationObject:
    (id)conversationObject;

// Exact full-Push hook entry. Manager/contact/navigation remain adapter-local
// weak anchors; deferSnapshotPublication is YES only for a Dock-initiated
// switch whose visible selection must wait for a settled ACK.
- (void)observeNativeConversationObject:(id)conversationObject
                  navigationContextObject:(id)navigationContextObject
                           managerObject:(nullable id)managerObject
                deferSnapshotPublication:(BOOL)deferSnapshotPublication
                                  atDate:(NSDate *)date;

// Value-only app-process snapshot. It contains no display name, username,
// URL, message, or native pointer. Avatar bytes are bounded and handles are
// valid only for this process generation. The wire field `rebindComplete`
// becomes true only after this generation has a complete activation context:
// either one exact native observation, or a complete inventory mapping plus
// the unique settled list navigation and exact manager proxy.
- (NSDictionary<NSString *, id> *)quickReplyTransportSnapshot;
- (void)setQuickReplySnapshotUpdateHandler:
    (nullable void (^)(NSDictionary<NSString *, id> *snapshot))handler;

// Exact inventory handoff. Each candidate contains only an exact current-
// generation CContact plus its internal username. The adapter reruns
// kind/brand/avatar/nickname contracts, obtains SpringBoard's stable handle,
// and retains the native contact only as a weak generation-local anchor.
- (void)rebindEnumeratedConversationCandidates:
    (NSArray<NSDictionary<NSString *, id> *> *)candidates;

// B-006-B inventory handoff. The navigation and manager proxy are accepted
// only as weak generation-local anchors and are revalidated after every
// record has mapped. A missing or ambiguous context still permits value-only
// visuals, but leaves Dock interaction disabled.
- (void)rebindEnumeratedConversationCandidates:
            (NSArray<NSDictionary<NSString *, id> *> *)candidates
                     navigationController:(nullable id)navigationController
                              managerProxy:(nullable id)managerProxy;

// Candidate 32 diagnostic-only extension. Session lookup is deliberately
// separated from the logic manager used for Push. Lookup results are not
// installed as anchors and cannot affect navigation or ACK acceptance.
- (void)rebindEnumeratedConversationCandidates:
            (NSArray<NSDictionary<NSString *, id> *> *)candidates
                     navigationController:(nullable id)navigationController
                              managerProxy:(nullable id)managerProxy
             contactResolutionManagerProxy:
                (nullable id)contactResolutionManagerProxy;

// Existing-surface activation for a handle from this exact generation. The
// completion becomes YES only after the native navigation settles without a
// Scene/window/nav replacement or stack growth.
- (void)activateOpaqueSessionHandle:(NSString *)opaqueSessionHandle
                         completion:(void (^)(BOOL accepted,
                                              NSString *reason))completion;

// Exact WeChat unread-event hooks call this after the original implementation.
// Hook arguments are not consumed; the adapter debounces and re-reads only the
// already verified session-manager unread getter.
- (void)noteForegroundUnreadStateMayHaveChanged;

@end


NS_ASSUME_NONNULL_END
