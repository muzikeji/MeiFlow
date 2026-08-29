#import <Foundation/Foundation.h>

#import "MFQuickReplyLimits.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSErrorDomain const
    MFInProcessConversationRegistryErrorDomain;

FOUNDATION_EXPORT NSString * const MFConversationPlatformWeChatIdentifier;

// Candidate-pool bound only. Dock page and home-role rules belong to the
// separate projection policy.
FOUNDATION_EXPORT NSUInteger const MFQuickReplyMaximumRecordCount;

typedef NS_ENUM(NSInteger, MFInProcessConversationRegistryErrorCode) {
    MFInProcessConversationRegistryErrorInvalidArgument = 1,
    MFInProcessConversationRegistryErrorWrongExecutionContext,
    MFInProcessConversationRegistryErrorRevisionConflict,
    MFInProcessConversationRegistryErrorUnknownSession,
    MFInProcessConversationRegistryErrorEvidenceConflict,
    MFInProcessConversationRegistryErrorCapacity
};

typedef NS_ENUM(NSUInteger, MFQuickReplyEvidenceState) {
    MFQuickReplyEvidenceStateUnknown = 0,
    MFQuickReplyEvidenceStateVerified,
    MFQuickReplyEvidenceStateUnsupported
};

typedef NS_ENUM(NSUInteger, MFQuickReplyConversationKind) {
    MFQuickReplyConversationKindUnknown = 0,
    // A verified NO from WeChat's isChatroom. This is deliberately not named
    // "direct contact" because public/service accounts may also be non-group.
    MFQuickReplyConversationKindNonGroup,
    MFQuickReplyConversationKindGroup
};

// Platform-neutral presentation admission. A candidate may remain in the
// bounded in-process registry while this value is Unknown or Unsupported, but
// only Verified + Eligible may enter a Dock projection.
typedef NS_ENUM(NSUInteger, MFQuickReplyDockEligibility) {
    MFQuickReplyDockEligibilityUnknown = 0,
    MFQuickReplyDockEligibilityEligible,
    MFQuickReplyDockEligibilityIneligible
};

typedef NS_OPTIONS(NSUInteger, MFQuickReplySessionCapability) {
    MFQuickReplySessionCapabilityNone = 0,
    // Proven by observing the host App's native conversation navigation.
    MFQuickReplySessionCapabilityObserved = 1 << 0,
    MFQuickReplySessionCapabilityConversationKind = 1 << 1,
    MFQuickReplySessionCapabilityDockEligibility = 1 << 2,
    // Proven by the exact capability-gated session inventory. This is a
    // current-generation CContact anchor, not navigation evidence.
    MFQuickReplySessionCapabilityEnumerated = 1 << 3
};

// Value-only identity. The opaque token is valid only inside one adapter
// process generation. It is not a username/contact/session identifier and
// must never be persisted or logged.
@interface MFQuickReplySessionKey : NSObject <NSCopying>

@property (nonatomic, copy, readonly) NSString *platformIdentifier;
@property (nonatomic, copy, readonly) NSString *adapterIdentifier;
@property (nonatomic, copy, readonly) NSString *processGenerationIdentifier;
@property (nonatomic, copy, readonly) NSString *opaqueSessionToken;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlatformIdentifier:
    (NSString *)platformIdentifier
                                      adapterIdentifier:
    (NSString *)adapterIdentifier
                     processGenerationIdentifier:
    (NSString *)processGenerationIdentifier
                             opaqueSessionToken:
    (NSString *)opaqueSessionToken NS_DESIGNATED_INITIALIZER;

@end

@interface MFQuickReplySessionObservation : NSObject

@property (nonatomic, copy, readonly) MFQuickReplySessionKey *key;
@property (nonatomic, copy, readonly) NSDate *observedAt;
@property (nonatomic, assign, readonly, getter=isActivated) BOOL activated;
@property (nonatomic, assign, readonly) MFQuickReplySessionCapability
    capabilities;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithKey:(MFQuickReplySessionKey *)key
                  observedAt:(NSDate *)observedAt
                   activated:(BOOL)activated
                capabilities:(MFQuickReplySessionCapability)capabilities
    NS_DESIGNATED_INITIALIZER;

@end

@interface MFQuickReplySessionRecord : NSObject <NSCopying>

@property (nonatomic, copy, readonly) MFQuickReplySessionKey *key;
@property (nonatomic, assign, readonly) uint64_t firstObservedSequence;
@property (nonatomic, assign, readonly) uint64_t lastObservedSequence;
@property (nonatomic, assign, readonly) uint64_t lastActivatedSequence;
// A verified native-open count only. The Dock may use it as the user-defined
// frequent score after the platform adapter proves its open-observation
// coverage. It is process-local until stable identity/persistence is verified.
@property (nonatomic, assign, readonly) uint64_t activationCount;
@property (nonatomic, assign, readonly) uint64_t recordRevision;
@property (nonatomic, copy, readonly) NSDate *firstObservedAt;
@property (nonatomic, copy, readonly) NSDate *lastObservedAt;
@property (nonatomic, copy, readonly, nullable) NSDate *lastActivatedAt;
@property (nonatomic, assign, readonly) MFQuickReplySessionCapability
    capabilities;
@property (nonatomic, assign, readonly) MFQuickReplyEvidenceState
    conversationKindEvidenceState;
@property (nonatomic, assign, readonly) MFQuickReplyConversationKind
    conversationKind;
@property (nonatomic, assign, readonly) MFQuickReplyEvidenceState
    dockEligibilityEvidenceState;
@property (nonatomic, assign, readonly) MFQuickReplyDockEligibility
    dockEligibility;

@end

@interface MFQuickReplyRegistrySnapshot : NSObject

@property (nonatomic, assign, readonly) uint64_t revision;
@property (nonatomic, copy, readonly, nullable)
    MFQuickReplySessionKey *activeKey;
// Native-observation recency only. It is neither a latest-message order nor a
// Dock presentation order and must never be used as either implicitly.
@property (nonatomic, copy, readonly)
    NSArray<MFQuickReplySessionKey *> *recentKeys;
@property (nonatomic, copy, readonly)
    NSArray<MFQuickReplySessionRecord *> *records;

@end

@interface MFQuickReplyApplyResult : NSObject

@property (nonatomic, strong, readonly) MFQuickReplyRegistrySnapshot *snapshot;
@property (nonatomic, strong, readonly) MFQuickReplySessionRecord *record;
@property (nonatomic, assign, readonly, getter=wasCreated) BOOL created;
@end

// Foundation-only, app-process registry. All methods are main-thread-only and
// expose immutable value snapshots. Native contacts, navigation controllers,
// Scene/window/UI state, private fields, IPC, and persistence belong elsewhere.
@interface MFInProcessConversationRegistry : NSObject

@property (nonatomic, copy, readonly) NSString *platformIdentifier;
@property (nonatomic, copy, readonly) NSString *adapterIdentifier;
@property (nonatomic, copy, readonly) NSString *processGenerationIdentifier;
@property (nonatomic, assign, readonly) NSUInteger maximumRecordCount;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithPlatformIdentifier:
    (NSString *)platformIdentifier
                                      adapterIdentifier:
    (NSString *)adapterIdentifier
                     processGenerationIdentifier:
    (NSString *)processGenerationIdentifier
                                  maximumRecordCount:
    (NSUInteger)maximumRecordCount NS_DESIGNATED_INITIALIZER;

- (nullable MFQuickReplyApplyResult *)applyObservation:
    (MFQuickReplySessionObservation *)observation
                                                    error:
    (NSError * _Nullable * _Nullable)error;

// Rehydrates value-only statistics after a new host process generation starts.
// This method never accepts a native anchor, never selects an active session,
// and never upgrades persisted values to platform evidence. The adapter must
// rerun the current generation's kind/eligibility probes before projection.
- (nullable MFQuickReplyApplyResult *)restoreSessionWithKey:
    (MFQuickReplySessionKey *)key
    firstObservedSequence:(uint64_t)firstObservedSequence
     lastObservedSequence:(uint64_t)lastObservedSequence
          activationCount:(uint64_t)activationCount
             capabilities:(MFQuickReplySessionCapability)capabilities
                    error:(NSError * _Nullable * _Nullable)error;
- (MFQuickReplyRegistrySnapshot *)snapshot;

// Explicit bounded-pool policy for an adapter that can account for native
// anchors. The registry always protects its own active key and additionally
// protects the caller-supplied keys. Eviction prefers Unsupported evidence,
// then Unknown evidence, then verified ineligible records, and finally
// verified eligible records. Activation count, observation recency, admission
// order, and the opaque value key are deterministic tie-breakers.
// The returned key is no longer present in the registry; the adapter must
// release every platform-local map/cache entry for it before reusing it.
- (nullable MFQuickReplySessionKey *)
    evictLeastRecentlyObservedSessionKeyProtectingKeys:
    (nullable NSSet<MFQuickReplySessionKey *> *)protectedKeys;

- (BOOL)commitActiveKey:(nullable MFQuickReplySessionKey *)activeKey
       expectedRevision:(uint64_t)expectedRevision
                  error:(NSError * _Nullable * _Nullable)error;

- (BOOL)commitConversationKind:(MFQuickReplyConversationKind)conversationKind
                 evidenceState:(MFQuickReplyEvidenceState)evidenceState
                 forSessionKey:(MFQuickReplySessionKey *)key
              expectedRevision:(uint64_t)expectedRevision
                         error:(NSError * _Nullable * _Nullable)error;

- (BOOL)commitDockEligibility:(MFQuickReplyDockEligibility)dockEligibility
                 evidenceState:(MFQuickReplyEvidenceState)evidenceState
                 forSessionKey:(MFQuickReplySessionKey *)key
              expectedRevision:(uint64_t)expectedRevision
                         error:(NSError * _Nullable * _Nullable)error;

- (BOOL)invalidateSessionKey:(MFQuickReplySessionKey *)key;
- (void)invalidateAllSessions;

@end

NS_ASSUME_NONNULL_END
