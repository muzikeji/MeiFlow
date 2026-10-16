#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const
    MFPlatformQuickReplySnapshotDidChangeNotification;
/// Main-thread notification on first successful connection or server session change.
FOUNDATION_EXPORT NSNotificationName const
    MFPlatformQuickReplyClientConnectionDidChangeNotification;
FOUNDATION_EXPORT NSString * const
    MFPlatformQuickReplySnapshotUserInfoKey;
FOUNDATION_EXPORT NSString * const
    MFPlatformQuickReplyBundleIdentifierUserInfoKey;

typedef void (^MFPlatformQuickReplyClientAcknowledgement)(
    BOOL success,
    NSString *reasonCode
);
typedef void (^MFPlatformQuickReplyClientCommandHandler)(
    NSString *opaqueHandle,
    MFPlatformQuickReplyClientAcknowledgement acknowledgement
);
typedef void (^MFPlatformQuickReplyUnreadCompletion)(BOOL accepted);
typedef void (^MFPlatformQuickReplySelectionCompletion)(
    BOOL accepted,
    NSString *reasonCode
);
typedef void (^MFPlatformQuickReplyLiveDisplayCompletion)(
    BOOL accepted,
    NSArray<NSDictionary<NSString *, NSString *> *> *mappings,
    NSString *reasonCode
);
typedef void (^MFPlatformQuickReplyActivationCompletion)(
    NSString *requestIdentifier,
    BOOL acknowledged,
    BOOL success,
    NSString *reasonCode
);
typedef void (^MFPlatformQuickReplyClientNotificationIdentityCompletion)(
    NSString * _Nullable clientRecordID,
    NSString *reasonCode
);
typedef void (^MFPlatformQuickReplyClientNotificationIdentityHandler)(
    NSData *challengeKey,
    NSArray<NSData *> *candidateTokens,
    MFPlatformQuickReplyClientNotificationIdentityCompletion completion
);

// Current per-platform transport for WeChat, QQ, and Douyin. Each platform has
// a dedicated Mach endpoint, server state, generation, nonce, pending command,
// and callback-bound SpringBoard handler. All three publish Store-free
// live-display-v2 snapshots held only in SpringBoard memory (Douyin since 425;
// the plaintext record protocol and its Store are gone since 429). No native
// App object crosses this boundary.
@interface MFPlatformQuickReplyTransport : NSObject

+ (void)startSpringBoardServerState;
/// Registers the connection consumer and its App foreground validation trigger.
+ (void)observeClientConnectionChangesForObserver:(id)observer
    selector:(SEL)selector foregroundNotificationName:(NSNotificationName)name;
/// Event-driven, coalesced hello validation; accepts App foreground notifications.
+ (void)revalidateClientConnection:(nullable NSNotification *)notification;

+ (BOOL)startClientWithProcessGeneration:(NSString *)processGeneration
                           commandHandler:
    (MFPlatformQuickReplyClientCommandHandler)commandHandler;

/// Installs the App-local resolver used by notification lookup (all three).
/// The handler compares one-time tokens with current native identities and
/// returns a current-generation clientRecordID; raw identities never cross IPC.
+ (BOOL)setClientNotificationIdentityHandler:
    (MFPlatformQuickReplyClientNotificationIdentityHandler)handler;

// Current-generation unread deltas against the live-v2 snapshot (QQ /
// Douyin). Every entry contains exactly a current opaqueHandle UUID and a
// hasUnread CFBoolean; SpringBoard validates the whole nonempty batch and
// republishes the snapshot once. Nothing is persisted.
+ (BOOL)publishClientUnreadStateChanges:
    (NSArray<NSDictionary<NSString *, id> *> *)changes
                              completion:
    (MFPlatformQuickReplyUnreadCompletion)completion;

// Current-generation, Store-free display channel. Every item contains exactly
// clientRecordID, stableSessionPseudonym, ordinal, avatarData, nickname,
// selected, hasUnread and activationAvailable. Empty items are an
// authoritative clear. nickname is current-generation only and never enters
// the persistent preference Store.
+ (BOOL)publishLiveDisplayItems:
    (NSArray<NSDictionary<NSString *, id> *> *)items
                 pseudonymKeyID:(NSString *)pseudonymKeyID
                         revision:(uint64_t)revision
                       completion:
    (nullable MFPlatformQuickReplyLiveDisplayCompletion)completion;

// Unavailable publishes rebindComplete=NO with empty items. It hides the
// exported inventory without retiring the last complete internal mappings.
+ (BOOL)publishLiveDisplayItems:
    (NSArray<NSDictionary<NSString *, id> *> *)items
                 pseudonymKeyID:(NSString *)pseudonymKeyID
                         revision:(uint64_t)revision
               inventoryAvailable:(BOOL)inventoryAvailable
                       completion:
    (nullable MFPlatformQuickReplyLiveDisplayCompletion)completion;

// Store-free live-v2 current-surface selection delta (currently WeChat). A
// clientRecordID selects one item; nil clears selection on a visible non-chat
// surface. The operation never retransmits avatar/nickname data and does not
// change inventory order.
+ (BOOL)publishLiveSelectionForClientRecordID:
        (nullable NSString *)clientRecordID
                              processGeneration:(NSString *)processGeneration
                                     completion:
    (MFPlatformQuickReplySelectionCompletion)completion;

+ (nullable NSDictionary<NSString *, id> *)
    latestSpringBoardSnapshotForBundleIdentifier:
        (NSString *)bundleIdentifier;

/// SpringBoard main thread. YES once a client of this App has completed hello
/// in this SpringBoard session (its process generation is known); NO for an
/// App that has not connected, where a notification lookup could never be
/// answered.
+ (BOOL)hasLiveClientGenerationForBundleIdentifier:(NSString *)bundleIdentifier;

/// SpringBoard main-thread cancellation by exact request ID. Read-only
/// lookups can be cancelled after fetch; activation only before it is handed
/// to the App. A dispatched activation retains busy ownership through ACK/TTL.
+ (BOOL)cancelPendingRequestForBundleIdentifier:(NSString *)bundleIdentifier
                            requestIdentifier:(NSString *)requestIdentifier;

+ (nullable NSString *)enqueueActivationForBundleIdentifier:
    (NSString *)bundleIdentifier
                                           opaqueHandle:
    (NSString *)opaqueHandle
                                             timeToLive:
    (NSTimeInterval)timeToLive
                                              completion:
    (MFPlatformQuickReplyActivationCompletion)completion;

/// Registers bounded, in-memory-only notification identity material before a
/// SmallWindow launch. Challenges are single-use and survive only their TTL.
+ (nullable NSString *)
    registerNotificationIdentityChallengeForBundleIdentifier:
        (NSString *)bundleIdentifier
                                            challengeKey:(NSData *)challengeKey
                                         candidateTokens:
        (NSArray<NSData *> *)candidateTokens
                                              timeToLive:
        (NSTimeInterval)timeToLive;

+ (BOOL)notificationIdentityChallengeExists:
        (NSString *)challengeIdentifier
                                  bundleIdentifier:
        (NSString *)bundleIdentifier;
/// Releases an unused prepared challenge; consumed commands are unaffected.
+ (BOOL)discardNotificationIdentityChallenge:(nullable NSString *)challengeIdentifier
    bundleIdentifier:(NSString *)bundleIdentifier;
/// Whether the existing challenge still has the minimum lookup lifetime.
/// This does not require a ready inventory or claim the pending command slot.
+ (BOOL)notificationIdentityChallengeCanBeEnqueued:(NSString *)challengeIdentifier
                                bundleIdentifier:(NSString *)bundleIdentifier;


/// After the floating Surface is settled and a current live-v2 snapshot is
/// complete, resolves the single-use challenge and then reuses normal native
/// activation/ACK with the newly rebound current-generation opaque handle.
+ (nullable NSString *)enqueueNotificationActivationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                             challengeIdentifier:
        (NSString *)challengeIdentifier
                                                       timeToLive:
        (NSTimeInterval)timeToLive
                                                        completion:
        (MFPlatformQuickReplyActivationCompletion)completion;

/// Resolves a live QQ/WeChat notification against the current App generation
/// and applies its unread bit to the same live-v2 snapshot. It never writes a
/// legacy Store.
+ (nullable NSString *)enqueueNotificationUnreadForBundleIdentifier:
        (NSString *)bundleIdentifier
                                         challengeIdentifier:
        (NSString *)challengeIdentifier
                                                    hasUnread:(BOOL)hasUnread
                                                   timeToLive:
        (NSTimeInterval)timeToLive
                                                    completion:
        (MFPlatformQuickReplyActivationCompletion)completion;

// Whether the current live-v2 snapshot of this App contains the handle.
+ (BOOL)recordExistsForOpaqueHandle:(NSString *)opaqueHandle
                   bundleIdentifier:(NSString *)bundleIdentifier;

@end

NS_ASSUME_NONNULL_END
