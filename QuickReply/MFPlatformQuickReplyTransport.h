#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSNotificationName const
    MFPlatformQuickReplySnapshotDidChangeNotification;
FOUNDATION_EXPORT NSString * const
    MFPlatformQuickReplySnapshotUserInfoKey;
FOUNDATION_EXPORT NSString * const
    MFPlatformQuickReplyBundleIdentifierUserInfoKey;

FOUNDATION_EXPORT BOOL MFPlatformQuickReplyNotificationThreadMatchesIdentity(
    NSString *threadIdentifier,
    NSString *storedIdentity,
    NSString *bundleIdentifier
);
FOUNDATION_EXPORT BOOL
MFPlatformQuickReplyNotificationCandidateMatchesStoredIdentity(
    NSString *candidate,
    NSString *storedIdentity,
    NSString *bundleIdentifier
);

typedef void (^MFPlatformQuickReplyClientAcknowledgement)(
    BOOL success,
    NSString *reasonCode
);
typedef void (^MFPlatformQuickReplyClientCommandHandler)(
    NSString *opaqueHandle,
    MFPlatformQuickReplyClientAcknowledgement acknowledgement
);
typedef void (^MFPlatformQuickReplyPublishCompletion)(
    NSArray<NSDictionary<NSString *, id> *> *mappings
);
typedef void (^MFPlatformQuickReplyUnreadCompletion)(BOOL accepted);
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

// QQ/Douyin-only companion channel. It intentionally shares neither the
// WeChat client state nor the WeChat Store file. Dedicated QQ/Douyin Mach
// endpoints dispatch through a private callback-bound SpringBoard handler.
@interface MFPlatformQuickReplyTransport : NSObject

+ (void)startSpringBoardServerState;

+ (BOOL)startClientWithProcessGeneration:(NSString *)processGeneration
                           commandHandler:
    (MFPlatformQuickReplyClientCommandHandler)commandHandler;

// A record contains exactly clientRecordID, identity, nickname, avatarData,
// activationCount, selected, hasUnread and avatarIsPlaceholder. Identity is
// private to the exact platform channel and never appears in SpringBoard
// snapshots or logs. Mapping responses include a value-free avatarCacheReal
// boolean so the client can avoid reloading only an App-native-verified image.
+ (BOOL)publishClientRecords:
    (NSArray<NSDictionary<NSString *, id> *> *)records
                    completion:
    (MFPlatformQuickReplyPublishCompletion)completion;

// Current-generation QQ/Douyin client. Every entry contains exactly a stable
// opaqueHandle UUID and hasUnread CFBoolean. SpringBoard validates the whole
// nonempty batch before one Store write and one snapshot publication.
+ (BOOL)publishClientUnreadStateChanges:
    (NSArray<NSDictionary<NSString *, id> *> *)changes
                              completion:
    (MFPlatformQuickReplyUnreadCompletion)completion;

// Current-generation, Store-free display channel. Every item contains exactly
// clientRecordID, ordinal, avatarData, selected, hasUnread and
// activationAvailable. Empty items are an authoritative clear.
+ (BOOL)publishLiveDisplayItems:
    (NSArray<NSDictionary<NSString *, id> *> *)items
                         revision:(uint64_t)revision
                       completion:
    (nullable MFPlatformQuickReplyLiveDisplayCompletion)completion;

+ (nullable NSDictionary<NSString *, id> *)
    latestSpringBoardSnapshotForBundleIdentifier:
        (NSString *)bundleIdentifier;

+ (nullable NSString *)enqueueActivationForBundleIdentifier:
    (NSString *)bundleIdentifier
                                           opaqueHandle:
    (NSString *)opaqueHandle
                                             timeToLive:
    (NSTimeInterval)timeToLive
                                              completion:
    (MFPlatformQuickReplyActivationCompletion)completion;

// Notification identity admission. Accepts only a unique record-level match;
// exact zero/multiple matches fail closed and return nil.
+ (nullable NSString *)opaqueHandleForNotificationThreadIdentifier:
    (NSString *)threadIdentifier
                                                   bundleIdentifier:
    (NSString *)bundleIdentifier;

// QQ notification request/context candidate lookup, matching only exact
// peerUid/peerUin components from this platform's protected Store. Multiple
// records or a cross-platform candidate fail closed.
+ (nullable NSString *)opaqueHandleForNotificationIdentityCandidate:
    (NSString *)candidate
                                                   bundleIdentifier:
    (NSString *)bundleIdentifier;

+ (BOOL)recordExistsForOpaqueHandle:(NSString *)opaqueHandle
                   bundleIdentifier:(NSString *)bundleIdentifier;

// SpringBoard notification producer. The opaque handle must already belong to
// the exact platform Store; no notification identity or payload is retained.
+ (BOOL)setSpringBoardUnreadState:(BOOL)hasUnread
                  forOpaqueHandle:(NSString *)opaqueHandle
                 bundleIdentifier:(NSString *)bundleIdentifier;

@end

NS_ASSUME_NONNULL_END
