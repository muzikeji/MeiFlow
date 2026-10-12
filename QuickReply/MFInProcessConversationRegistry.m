#import "MFInProcessConversationRegistry.h"
#import "../Runtime/MFConstants.h"

NSErrorDomain const MFInProcessConversationRegistryErrorDomain =
    @"com.xcode.meiflow.quick-reply.in-process-registry";

NSString * const MFConversationPlatformWeChatIdentifier =
    MF_NS(MF_BUNDLE_ID_WECHAT);

NSUInteger const MFQuickReplyMaximumRecordCount =
    MFQuickReplySessionCountSafetyLimit;

static NSError *MFQuickReplyRegistryError(
    MFInProcessConversationRegistryErrorCode code,
    NSString *description
) {
    return [NSError errorWithDomain:MFInProcessConversationRegistryErrorDomain
                               code:code
                           userInfo:@{
        NSLocalizedDescriptionKey: description ?:
            @"Quick Reply registry failure."
    }];
}

// Lower classes are safer eviction candidates because they cannot currently
// enter the Dock projection. The registry remains conservative when evidence
// is incomplete: only a fully verified eligible record reaches the final
// class.
static NSUInteger MFQuickReplyEvictionClass(
    MFQuickReplySessionRecord *record
) {
    if (record.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateUnsupported ||
        record.conversationKindEvidenceState ==
            MFQuickReplyEvidenceStateUnsupported) {
        return 0;
    }
    if (record.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified) {
        if (record.dockEligibility == MFQuickReplyDockEligibilityIneligible) {
            return 2;
        }
        if (record.dockEligibility == MFQuickReplyDockEligibilityEligible) {
            return 3;
        }
        return 1;
    }
    // When Dock admission is not yet verified, all remaining incomplete
    // states are equivalent unknown candidates.
    return 1;
}

@interface MFQuickReplySessionKey ()
@property (nonatomic, copy, readwrite) NSString *platformIdentifier;
@property (nonatomic, copy, readwrite) NSString *adapterIdentifier;
@property (nonatomic, copy, readwrite) NSString *processGenerationIdentifier;
@property (nonatomic, copy, readwrite) NSString *opaqueSessionToken;
@end

@implementation MFQuickReplySessionKey

- (nullable instancetype)initWithPlatformIdentifier:
        (NSString *)platformIdentifier
                                          adapterIdentifier:
        (NSString *)adapterIdentifier
                         processGenerationIdentifier:
        (NSString *)processGenerationIdentifier
                                 opaqueSessionToken:
        (NSString *)opaqueSessionToken {
    if (platformIdentifier.length == 0 || adapterIdentifier.length == 0 ||
        processGenerationIdentifier.length == 0 ||
        opaqueSessionToken.length == 0) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _platformIdentifier = [platformIdentifier copy];
        _adapterIdentifier = [adapterIdentifier copy];
        _processGenerationIdentifier = [processGenerationIdentifier copy];
        _opaqueSessionToken = [opaqueSessionToken copy];
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

- (NSUInteger)hash {
    return self.platformIdentifier.hash ^ self.adapterIdentifier.hash ^
        self.processGenerationIdentifier.hash ^ self.opaqueSessionToken.hash;
}

- (BOOL)isEqual:(id)object {
    if (object == self) {
        return YES;
    }
    if (![object isKindOfClass:MFQuickReplySessionKey.class]) {
        return NO;
    }
    MFQuickReplySessionKey *other = object;
    return [self.platformIdentifier isEqualToString:other.platformIdentifier] &&
        [self.adapterIdentifier isEqualToString:other.adapterIdentifier] &&
        [self.processGenerationIdentifier
            isEqualToString:other.processGenerationIdentifier] &&
        [self.opaqueSessionToken isEqualToString:other.opaqueSessionToken];
}

@end

@interface MFQuickReplySessionObservation ()
@property (nonatomic, copy, readwrite) MFQuickReplySessionKey *key;
@property (nonatomic, copy, readwrite) NSDate *observedAt;
@property (nonatomic, assign, readwrite, getter=isActivated) BOOL activated;
@property (nonatomic, assign, readwrite) MFQuickReplySessionCapability
    capabilities;
@end

@implementation MFQuickReplySessionObservation

- (instancetype)initWithKey:(MFQuickReplySessionKey *)key
                  observedAt:(NSDate *)observedAt
                   activated:(BOOL)activated
                capabilities:(MFQuickReplySessionCapability)capabilities {
    self = [super init];
    if (self != nil) {
        _key = [key copy];
        _observedAt = [observedAt copy];
        _activated = activated;
        _capabilities = capabilities;
    }
    return self;
}

@end

@interface MFQuickReplySessionRecord ()
@property (nonatomic, copy, readwrite) MFQuickReplySessionKey *key;
@property (nonatomic, assign, readwrite) uint64_t firstObservedSequence;
@property (nonatomic, assign, readwrite) uint64_t lastObservedSequence;
@property (nonatomic, assign, readwrite) uint64_t lastActivatedSequence;
@property (nonatomic, assign, readwrite) uint64_t activationCount;
@property (nonatomic, assign, readwrite) uint64_t recordRevision;
@property (nonatomic, copy, readwrite) NSDate *firstObservedAt;
@property (nonatomic, copy, readwrite) NSDate *lastObservedAt;
@property (nonatomic, copy, readwrite, nullable) NSDate *lastActivatedAt;
@property (nonatomic, assign, readwrite) MFQuickReplySessionCapability
    capabilities;
@property (nonatomic, assign, readwrite) MFQuickReplyEvidenceState
    conversationKindEvidenceState;
@property (nonatomic, assign, readwrite) MFQuickReplyConversationKind
    conversationKind;
@property (nonatomic, assign, readwrite) MFQuickReplyEvidenceState
    dockEligibilityEvidenceState;
@property (nonatomic, assign, readwrite) MFQuickReplyDockEligibility
    dockEligibility;
@end

@implementation MFQuickReplySessionRecord

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    MFQuickReplySessionRecord *copy = [MFQuickReplySessionRecord new];
    copy.key = self.key;
    copy.firstObservedSequence = self.firstObservedSequence;
    copy.lastObservedSequence = self.lastObservedSequence;
    copy.lastActivatedSequence = self.lastActivatedSequence;
    copy.activationCount = self.activationCount;
    copy.recordRevision = self.recordRevision;
    copy.firstObservedAt = self.firstObservedAt;
    copy.lastObservedAt = self.lastObservedAt;
    copy.lastActivatedAt = self.lastActivatedAt;
    copy.capabilities = self.capabilities;
    copy.conversationKindEvidenceState =
        self.conversationKindEvidenceState;
    copy.conversationKind = self.conversationKind;
    copy.dockEligibilityEvidenceState =
        self.dockEligibilityEvidenceState;
    copy.dockEligibility = self.dockEligibility;
    return copy;
}

@end

@interface MFQuickReplyRegistrySnapshot ()
@property (nonatomic, assign, readwrite) uint64_t revision;
@property (nonatomic, copy, readwrite, nullable)
    MFQuickReplySessionKey *activeKey;
@property (nonatomic, copy, readwrite)
    NSArray<MFQuickReplySessionKey *> *recentKeys;
@property (nonatomic, copy, readwrite)
    NSArray<MFQuickReplySessionRecord *> *records;
@end

@implementation MFQuickReplyRegistrySnapshot
@end

@interface MFQuickReplyApplyResult ()
@property (nonatomic, strong, readwrite) MFQuickReplyRegistrySnapshot *snapshot;
@property (nonatomic, strong, readwrite) MFQuickReplySessionRecord *record;
@property (nonatomic, assign, readwrite, getter=wasCreated) BOOL created;
@end

@implementation MFQuickReplyApplyResult
@end

@interface MFInProcessConversationRegistry ()
@property (nonatomic, copy, readwrite) NSString *platformIdentifier;
@property (nonatomic, copy, readwrite) NSString *adapterIdentifier;
@property (nonatomic, copy, readwrite) NSString *processGenerationIdentifier;
@property (nonatomic, assign, readwrite) NSUInteger maximumRecordCount;
@property (nonatomic, strong)
    NSMutableDictionary<MFQuickReplySessionKey *, MFQuickReplySessionRecord *>
        *recordsByKey;
@property (nonatomic, copy, nullable) MFQuickReplySessionKey *activeKeyStorage;
@property (nonatomic, assign) uint64_t revisionStorage;
@property (nonatomic, assign) uint64_t observationSequence;
@end

@implementation MFInProcessConversationRegistry

- (nullable instancetype)initWithPlatformIdentifier:
        (NSString *)platformIdentifier
                                          adapterIdentifier:
        (NSString *)adapterIdentifier
                         processGenerationIdentifier:
        (NSString *)processGenerationIdentifier
                                      maximumRecordCount:
        (NSUInteger)maximumRecordCount {
    if (platformIdentifier.length == 0 || adapterIdentifier.length == 0 ||
        processGenerationIdentifier.length == 0) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _platformIdentifier = [platformIdentifier copy];
        _adapterIdentifier = [adapterIdentifier copy];
        _processGenerationIdentifier = [processGenerationIdentifier copy];
        _maximumRecordCount = MIN(
            MFQuickReplyMaximumRecordCount,
            MAX((NSUInteger)1, maximumRecordCount)
        );
        _recordsByKey = [NSMutableDictionary dictionary];
    }
    return self;
}

- (BOOL)isMainThreadOrSetError:(NSError * _Nullable * _Nullable)error {
    if (NSThread.isMainThread) {
        return YES;
    }
    if (error != NULL) {
        *error = MFQuickReplyRegistryError(
            MFInProcessConversationRegistryErrorWrongExecutionContext,
            @"Quick Reply registry methods require the main thread."
        );
    }
    return NO;
}

- (BOOL)keyBelongsToRegistry:(MFQuickReplySessionKey *)key {
    return key != nil &&
        [key.platformIdentifier isEqualToString:self.platformIdentifier] &&
        [key.adapterIdentifier isEqualToString:self.adapterIdentifier] &&
        [key.processGenerationIdentifier
            isEqualToString:self.processGenerationIdentifier];
}

- (NSArray<MFQuickReplySessionRecord *> *)recordsInStableOrder {
    NSArray<MFQuickReplySessionRecord *> *values = self.recordsByKey.allValues;
    return [values sortedArrayUsingComparator:^NSComparisonResult(
        MFQuickReplySessionRecord *left,
        MFQuickReplySessionRecord *right
    ) {
        if (left.firstObservedSequence < right.firstObservedSequence) {
            return NSOrderedAscending;
        }
        if (left.firstObservedSequence > right.firstObservedSequence) {
            return NSOrderedDescending;
        }
        return NSOrderedSame;
    }];
}

- (MFQuickReplyRegistrySnapshot *)snapshotWithoutThreadCheck {
    NSArray<MFQuickReplySessionRecord *> *stable = [self recordsInStableOrder];
    NSMutableArray<MFQuickReplySessionRecord *> *recordCopies =
        [NSMutableArray arrayWithCapacity:stable.count];
    for (MFQuickReplySessionRecord *record in stable) {
        [recordCopies addObject:[record copy]];
    }
    NSArray<MFQuickReplySessionRecord *> *recent =
        [stable sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplySessionRecord *left,
            MFQuickReplySessionRecord *right
        ) {
            if (left.lastObservedSequence > right.lastObservedSequence) {
                return NSOrderedAscending;
            }
            if (left.lastObservedSequence < right.lastObservedSequence) {
                return NSOrderedDescending;
            }
            return NSOrderedSame;
        }];
    NSMutableArray<MFQuickReplySessionKey *> *recentKeys =
        [NSMutableArray arrayWithCapacity:recent.count];
    for (MFQuickReplySessionRecord *record in recent) {
        [recentKeys addObject:record.key];
    }

    MFQuickReplyRegistrySnapshot *snapshot =
        [MFQuickReplyRegistrySnapshot new];
    snapshot.revision = self.revisionStorage;
    snapshot.activeKey = self.activeKeyStorage;
    snapshot.recentKeys = [recentKeys copy];
    snapshot.records = [recordCopies copy];
    return snapshot;
}

- (MFQuickReplyRegistrySnapshot *)snapshot {
    if (!NSThread.isMainThread) {
        MFQuickReplyRegistrySnapshot *empty =
            [MFQuickReplyRegistrySnapshot new];
        empty.revision = 0;
        empty.recentKeys = @[];
        empty.records = @[];
        return empty;
    }
    return [self snapshotWithoutThreadCheck];
}

- (nullable MFQuickReplySessionKey *)
    evictLeastRecentlyObservedSessionKeyProtectingKeys:
    (nullable NSSet<MFQuickReplySessionKey *> *)protectedKeys {
    if (!NSThread.isMainThread || self.recordsByKey.count == 0) {
        return nil;
    }

    // The registry's active key is an invariant, not a caller convention.
    // Merge it into the caller's protection set so a projection cannot
    // accidentally evict the currently observed native conversation.
    NSMutableSet<MFQuickReplySessionKey *> *protected =
        [NSMutableSet setWithSet:protectedKeys ?: [NSSet set]];
    if (self.activeKeyStorage != nil) {
        [protected addObject:self.activeKeyStorage];
    }

    MFQuickReplySessionRecord *candidate = nil;
    for (MFQuickReplySessionRecord *record in self.recordsByKey.allValues) {
        if ([protected containsObject:record.key]) {
            continue;
        }
        NSUInteger recordClass = MFQuickReplyEvictionClass(record);
        NSUInteger candidateClass = candidate == nil ? NSUIntegerMax :
            MFQuickReplyEvictionClass(candidate);
        BOOL recordPrecedesCandidate = candidate == nil ||
            recordClass < candidateClass ||
            (recordClass == candidateClass &&
             record.activationCount < candidate.activationCount) ||
            (recordClass == candidateClass &&
             record.activationCount == candidate.activationCount &&
             record.lastObservedSequence < candidate.lastObservedSequence) ||
            (recordClass == candidateClass &&
             record.activationCount == candidate.activationCount &&
             record.lastObservedSequence == candidate.lastObservedSequence &&
             record.firstObservedSequence < candidate.firstObservedSequence) ||
            (recordClass == candidateClass &&
             record.activationCount == candidate.activationCount &&
             record.lastObservedSequence == candidate.lastObservedSequence &&
             record.firstObservedSequence == candidate.firstObservedSequence &&
             [record.key.opaqueSessionToken compare:
                  candidate.key.opaqueSessionToken] == NSOrderedAscending);
        if (recordPrecedesCandidate) {
            candidate = record;
        }
    }
    if (candidate == nil) {
        return nil;
    }

    [self.recordsByKey removeObjectForKey:candidate.key];
    self.revisionStorage += 1;
    return candidate.key;
}

- (nullable MFQuickReplyApplyResult *)applyObservation:
        (MFQuickReplySessionObservation *)observation
                                                        error:
        (NSError * _Nullable * _Nullable)error {
    if (![self isMainThreadOrSetError:error]) {
        return nil;
    }
    if (observation == nil || observation.observedAt == nil ||
        ![self keyBelongsToRegistry:observation.key]) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorInvalidArgument,
                @"Observation key does not belong to this process registry."
            );
        }
        return nil;
    }

    MFQuickReplySessionRecord *record = self.recordsByKey[observation.key];
    BOOL created = record == nil;
    if (created && self.recordsByKey.count >= self.maximumRecordCount) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorCapacity,
                @"Candidate pool is full; projection policy must evict explicitly."
            );
        }
        return nil;
    }

    self.observationSequence += 1;
    self.revisionStorage += 1;
    if (record == nil) {
        record = [MFQuickReplySessionRecord new];
        record.key = observation.key;
        record.firstObservedSequence = self.observationSequence;
        record.firstObservedAt = observation.observedAt;
    }
    record.lastObservedSequence = self.observationSequence;
    record.lastObservedAt = observation.observedAt;
    record.capabilities |= observation.capabilities;
    if (observation.isActivated) {
        record.lastActivatedSequence = self.observationSequence;
        record.lastActivatedAt = observation.observedAt;
        record.activationCount += 1;
        self.activeKeyStorage = observation.key;
    }
    record.recordRevision = self.revisionStorage;
    self.recordsByKey[observation.key] = record;

    MFQuickReplyApplyResult *result = [MFQuickReplyApplyResult new];
    result.record = [record copy];
    result.created = created;
    result.snapshot = [self snapshotWithoutThreadCheck];
    return result;
}

- (nullable MFQuickReplyApplyResult *)restoreSessionWithKey:
        (MFQuickReplySessionKey *)key
    firstObservedSequence:(uint64_t)firstObservedSequence
     lastObservedSequence:(uint64_t)lastObservedSequence
          activationCount:(uint64_t)activationCount
          capabilities:(MFQuickReplySessionCapability)capabilities
                    error:(NSError * _Nullable * _Nullable)error {
    if (![self isMainThreadOrSetError:error]) {
        return nil;
    }
    if (![self keyBelongsToRegistry:key] || firstObservedSequence == 0 ||
        lastObservedSequence < firstObservedSequence) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorInvalidArgument,
                @"Persisted session value state is invalid."
            );
        }
        return nil;
    }
    MFQuickReplySessionRecord *record = self.recordsByKey[key];
    BOOL created = record == nil;
    if (created && self.recordsByKey.count >= self.maximumRecordCount) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorCapacity,
                @"Candidate pool is full; projection policy must evict explicitly."
            );
        }
        return nil;
    }
    self.revisionStorage += 1;
    if (record == nil) {
        record = [MFQuickReplySessionRecord new];
        record.key = key;
        record.firstObservedAt = [NSDate date];
    }
    record.firstObservedSequence = firstObservedSequence;
    record.lastObservedSequence = lastObservedSequence;
    record.activationCount = activationCount;
    record.lastActivatedSequence = 0;
    record.lastActivatedAt = nil;
    record.lastObservedAt = [NSDate date];
    // Persistence restores ordering/activation values only. Current-process
    // native observation is the sole evidence that may be carried into the
    // registry before the adapter reruns private capability probes.
    record.capabilities = capabilities &
        (MFQuickReplySessionCapabilityObserved |
         MFQuickReplySessionCapabilityEnumerated);
    record.conversationKindEvidenceState = MFQuickReplyEvidenceStateUnknown;
    record.conversationKind = MFQuickReplyConversationKindUnknown;
    record.dockEligibilityEvidenceState = MFQuickReplyEvidenceStateUnknown;
    record.dockEligibility = MFQuickReplyDockEligibilityUnknown;
    record.recordRevision = self.revisionStorage;
    self.recordsByKey[key] = record;
    self.observationSequence = MAX(self.observationSequence,
                                   lastObservedSequence);

    MFQuickReplyApplyResult *result = [MFQuickReplyApplyResult new];
    result.record = [record copy];
    result.created = created;
    result.snapshot = [self snapshotWithoutThreadCheck];
    return result;
}

- (BOOL)validateExpectedRevision:(uint64_t)expectedRevision
                           error:(NSError * _Nullable * _Nullable)error {
    if (expectedRevision == self.revisionStorage) {
        return YES;
    }
    if (error != NULL) {
        *error = MFQuickReplyRegistryError(
            MFInProcessConversationRegistryErrorRevisionConflict,
            @"Registry revision changed before commit."
        );
    }
    return NO;
}

- (BOOL)commitActiveKey:(nullable MFQuickReplySessionKey *)activeKey
       expectedRevision:(uint64_t)expectedRevision
                  error:(NSError * _Nullable * _Nullable)error {
    if (![self isMainThreadOrSetError:error] ||
        ![self validateExpectedRevision:expectedRevision error:error]) {
        return NO;
    }
    if (activeKey != nil &&
        (![self keyBelongsToRegistry:activeKey] ||
         self.recordsByKey[activeKey] == nil)) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorUnknownSession,
                @"Active key is not present in this registry."
            );
        }
        return NO;
    }
    if ((self.activeKeyStorage == nil && activeKey == nil) ||
        [self.activeKeyStorage isEqual:activeKey]) {
        return YES;
    }
    self.activeKeyStorage = activeKey;
    self.revisionStorage += 1;
    return YES;
}

- (BOOL)commitConversationKind:(MFQuickReplyConversationKind)conversationKind
                 evidenceState:(MFQuickReplyEvidenceState)evidenceState
                 forSessionKey:(MFQuickReplySessionKey *)key
              expectedRevision:(uint64_t)expectedRevision
                         error:(NSError * _Nullable * _Nullable)error {
    if (![self isMainThreadOrSetError:error] ||
        ![self validateExpectedRevision:expectedRevision error:error]) {
        return NO;
    }
    MFQuickReplySessionRecord *record = self.recordsByKey[key];
    if (![self keyBelongsToRegistry:key] || record == nil) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorUnknownSession,
                @"Conversation-kind evidence requires a known session key."
            );
        }
        return NO;
    }
    BOOL verifiedValueValid = evidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        (conversationKind == MFQuickReplyConversationKindNonGroup ||
         conversationKind == MFQuickReplyConversationKindGroup);
    BOOL unsupportedValueValid = evidenceState ==
            MFQuickReplyEvidenceStateUnsupported &&
        conversationKind == MFQuickReplyConversationKindUnknown;
    if (!verifiedValueValid && !unsupportedValueValid) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorInvalidArgument,
                @"Conversation-kind state and value are inconsistent."
            );
        }
        return NO;
    }
    if (record.conversationKindEvidenceState !=
            MFQuickReplyEvidenceStateUnknown) {
        if (record.conversationKindEvidenceState == evidenceState &&
            record.conversationKind == conversationKind) {
            return YES;
        }
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorEvidenceConflict,
                @"Conversation-kind evidence cannot change within one process generation."
            );
        }
        return NO;
    }

    self.revisionStorage += 1;
    record.conversationKindEvidenceState = evidenceState;
    record.conversationKind = conversationKind;
    if (evidenceState == MFQuickReplyEvidenceStateVerified) {
        record.capabilities |=
            MFQuickReplySessionCapabilityConversationKind;
    }
    record.recordRevision = self.revisionStorage;
    return YES;
}

- (BOOL)commitDockEligibility:(MFQuickReplyDockEligibility)dockEligibility
                 evidenceState:(MFQuickReplyEvidenceState)evidenceState
                 forSessionKey:(MFQuickReplySessionKey *)key
              expectedRevision:(uint64_t)expectedRevision
                         error:(NSError * _Nullable * _Nullable)error {
    if (![self isMainThreadOrSetError:error] ||
        ![self validateExpectedRevision:expectedRevision error:error]) {
        return NO;
    }
    MFQuickReplySessionRecord *record = self.recordsByKey[key];
    if (![self keyBelongsToRegistry:key] || record == nil) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorUnknownSession,
                @"Dock-eligibility evidence requires a known session key."
            );
        }
        return NO;
    }
    BOOL verifiedValueValid = evidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        (dockEligibility == MFQuickReplyDockEligibilityEligible ||
         dockEligibility == MFQuickReplyDockEligibilityIneligible);
    BOOL unsupportedValueValid = evidenceState ==
            MFQuickReplyEvidenceStateUnsupported &&
        dockEligibility == MFQuickReplyDockEligibilityUnknown;
    if (!verifiedValueValid && !unsupportedValueValid) {
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorInvalidArgument,
                @"Dock-eligibility state and value are inconsistent."
            );
        }
        return NO;
    }
    if (record.dockEligibilityEvidenceState !=
            MFQuickReplyEvidenceStateUnknown) {
        if (record.dockEligibilityEvidenceState == evidenceState &&
            record.dockEligibility == dockEligibility) {
            return YES;
        }
        if (error != NULL) {
            *error = MFQuickReplyRegistryError(
                MFInProcessConversationRegistryErrorEvidenceConflict,
                @"Dock eligibility cannot change within one process generation."
            );
        }
        return NO;
    }

    self.revisionStorage += 1;
    record.dockEligibilityEvidenceState = evidenceState;
    record.dockEligibility = dockEligibility;
    if (evidenceState == MFQuickReplyEvidenceStateVerified) {
        record.capabilities |=
            MFQuickReplySessionCapabilityDockEligibility;
    }
    record.recordRevision = self.revisionStorage;
    return YES;
}

- (BOOL)invalidateSessionKey:(MFQuickReplySessionKey *)key {
    if (!NSThread.isMainThread || ![self keyBelongsToRegistry:key] ||
        self.recordsByKey[key] == nil) {
        return NO;
    }
    [self.recordsByKey removeObjectForKey:key];
    if ([self.activeKeyStorage isEqual:key]) {
        self.activeKeyStorage = nil;
    }
    self.revisionStorage += 1;
    return YES;
}

- (void)invalidateAllSessions {
    if (!NSThread.isMainThread || self.recordsByKey.count == 0) {
        return;
    }
    [self.recordsByKey removeAllObjects];
    self.activeKeyStorage = nil;
    self.revisionStorage += 1;
}

@end
