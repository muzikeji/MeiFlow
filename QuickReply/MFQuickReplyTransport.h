#import <Foundation/Foundation.h>

#import "MFQuickReplyLimits.h"

NS_ASSUME_NONNULL_BEGIN

/// Posted on SpringBoard's main thread after a strictly validated WeChat
/// snapshot is accepted, and when a new client generation clears the previous
/// snapshot. `userInfo[MFQuickReplySnapshotUserInfoKey]` is an immutable
/// dictionary containing `processGeneration`, `revision`, `rebindComplete`,
/// optional `persistedInventoryComplete`, and `items`.
FOUNDATION_EXPORT NSNotificationName const
    MFQuickReplySnapshotDidChangeNotification;
FOUNDATION_EXPORT NSString * const MFQuickReplySnapshotUserInfoKey;

FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonCompleted;
FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonRejected;
FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonNotReady;
FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonNativeFailed;
FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonSettleFailed;
FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonTimedOut;
FOUNDATION_EXPORT NSString * const MFQuickReplyActivationReasonSuperseded;

// Effective production limit for one avatar across provider, adapter,
// transport validation, and Dock decoding. Keep all layers aligned.
FOUNDATION_EXPORT NSUInteger const MFQuickReplyMaximumAvatarBytes;

/// The client must call this block exactly once after the native conversation
/// switch settles. A successful acknowledgement is the only transport event
/// that may be treated as a successful selection by SpringBoard.
typedef void (^MFQuickReplyClientActivationAcknowledgement)(
    BOOL success,
    NSString * _Nullable reasonCode
);

typedef void (^MFQuickReplyClientActivationCommandHandler)(
    NSString *opaqueSessionHandle,
    MFQuickReplyClientActivationAcknowledgement acknowledgement
);

/// Accepted requests complete exactly once on SpringBoard's main thread.
/// `acknowledged` distinguishes a client ACK (including a negative ACK) from
/// timeout or process-generation replacement.
typedef void (^MFQuickReplyServerActivationCompletion)(
    NSString *requestIdentifier,
    BOOL acknowledged,
    BOOL success,
    NSString *reasonCode
);

typedef void (^MFQuickReplyClientRebindCompletion)(
    NSArray<NSDictionary<NSString *, id> *> *mappings
);

typedef void (^MFQuickReplyClientUnreadUpdateCompletion)(BOOL accepted);

/// Retired legacy WeChat Store/rebind transport. It is kept for historical
/// source fixtures and compatibility investigation, but it is not in the
/// current MeiFlow Makefile and no production startup caller invokes it. The
/// current WeChat live-display producer and Dock use
/// MFPlatformQuickReplyTransport instead. New WeChat snapshot, unread, or
/// activation code must not fall back to this channel. It deliberately does
/// not share the Barrage port, buffers, schema, or libSandy profile.
@interface MFQuickReplyTransport : NSObject

/// SpringBoard only. Starts `com.xcode.meiflow.quickreply.ipc` on the main
/// run loop. Returns NO outside SpringBoard or if the local port cannot start.
+ (BOOL)startSpringBoardServer;

/// Legacy client API for exact WeChat (`com.tencent.xin`, process `WeChat`),
/// excluding extensions. No current production startup caller invokes it. If
/// retained for compatibility investigation, the generation must be a fresh
/// UUID for the lifetime of the legacy in-process conversation registry.
+ (BOOL)startWeChatClientWithProcessGeneration:
    (NSString *)processGeneration
                              commandHandler:
    (MFQuickReplyClientActivationCommandHandler)commandHandler;

/// WeChat client only. Each item must contain exactly these keys:
/// `opaqueHandle` NSString, `avatarData` NSData, `activationCount` NSNumber,
/// `firstObservedSequence` NSNumber, and `selected` CFBoolean. The enclosing
/// snapshot also requires `rebindComplete` CFBoolean. The item count follows
/// the complete structurally visible primary-list set; per-avatar,
/// aggregate-byte and corrupt-count safety ceilings remain enforced. Names,
/// usernames, message content, URLs, and arbitrary metadata are not part of
/// the snapshot.
+ (BOOL)publishClientSnapshotItems:
    (NSArray<NSDictionary<NSString *, id> *> *)items
                              revision:(uint64_t)revision
                       rebindComplete:(BOOL)rebindComplete;

/// Exact WeChat client only. Registers the complete current-generation
/// structurally visible primary-list value set through the authenticated nonce
/// envelope. Input keys are
/// exactly
/// `clientRecordID`, `internalUsername`, `nickname`, `avatarData`,
/// `activationCount`, `hasUnread`, and `unreadStateKnown`. The completion is
/// delivered on the main thread with
/// value mappings containing `clientRecordID`, stable `opaqueHandle`,
/// `activationCount`, and `firstObservedSequence`. Empty inventories are
/// rejected fail-closed so a bad private-ABI filter cannot erase the last
/// complete SpringBoard inventory. Every accepted request requires an exact
/// one-to-one mapping. Source identity values are never logged.
+ (BOOL)rebindClientRecords:
    (NSArray<NSDictionary<NSString *, id> *> *)records
                 completion:(MFQuickReplyClientRebindCompletion)completion;

/// Exact WeChat client only. Publishes a nonempty current-generation delta
/// containing only opaqueHandle UUID and hasUnread CFBoolean. Submission is
/// asynchronous; completion returns on the main thread after SpringBoard
/// atomically accepts or rejects the complete batch.
+ (BOOL)publishClientUnreadStateChanges:
    (NSArray<NSDictionary<NSString *, id> *> *)changes
    completion:(MFQuickReplyClientUnreadUpdateCompletion)completion;

/// SpringBoard only. Returns nil unless a client generation has completed the
/// nonce handshake, the handle exists in its latest accepted snapshot, and no
/// other activation is pending. TTL is clamped by rejection, not silently
/// changed. A nonnil return means queued, not successful.
+ (nullable NSString *)enqueueActivationForOpaqueSessionHandle:
    (NSString *)opaqueSessionHandle
                                                       timeToLive:
    (NSTimeInterval)timeToLive
                                                        completion:
    (MFQuickReplyServerActivationCompletion)completion;

/// SpringBoard only. Applies a notification-derived unread transition to an
/// already registered opaque handle and republishes the current value snapshot.
/// No notification payload or source identity is retained by this boundary.
+ (BOOL)setSpringBoardUnreadState:(BOOL)hasUnread
           forOpaqueSessionHandle:(NSString *)opaqueSessionHandle;

/// SpringBoard-side immutable value snapshot, or nil before a client hello.
+ (nullable NSDictionary<NSString *, id> *)
    latestSpringBoardSnapshotDictionary;

@end

NS_ASSUME_NONNULL_END
