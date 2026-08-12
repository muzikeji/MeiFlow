#import <Foundation/Foundation.h>

#import "../QuickReply/MFInProcessConversationRegistry.h"
#import "../QuickReply/MFQuickReplyDockProjectionPolicy.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFInProcessConversationRegistryTests failed: %@", message);
        exit(1);
    }
}

static MFQuickReplySessionKey *MFKey(
    NSString *platform,
    NSString *adapter,
    NSString *generation,
    NSString *token
) {
    return [[MFQuickReplySessionKey alloc]
        initWithPlatformIdentifier:platform
                  adapterIdentifier:adapter
         processGenerationIdentifier:generation
                 opaqueSessionToken:token];
}

static MFInProcessConversationRegistry *MFRegistry(NSUInteger maximum) {
    return [[MFInProcessConversationRegistry alloc]
        initWithPlatformIdentifier:MFConversationPlatformWeChatIdentifier
                  adapterIdentifier:@"wechat-test-adapter"
         processGenerationIdentifier:@"generation-a"
              maximumRecordCount:maximum];
}

static MFQuickReplyApplyResult *MFApply(
    MFInProcessConversationRegistry *registry,
    MFQuickReplySessionKey *key,
    NSTimeInterval timestamp,
    BOOL activated,
    MFQuickReplySessionCapability capabilities,
    NSError **error
) {
    MFQuickReplySessionObservation *observation =
        [[MFQuickReplySessionObservation alloc]
            initWithKey:key
              observedAt:[NSDate dateWithTimeIntervalSince1970:timestamp]
               activated:activated
            capabilities:capabilities];
    return [registry applyObservation:observation error:error];
}

static void MFTestPlatformAndKeyContracts(void) {
    MFAssert([MFConversationPlatformWeChatIdentifier
        isEqualToString:@"com.tencent.xin"], @"WeChat platform identifier");
    MFAssert([MFConversationPlatformQQIdentifier
        isEqualToString:@"com.tencent.mqq"], @"QQ platform identifier");
    MFAssert([MFConversationPlatformDouyinIdentifier
        isEqualToString:@"com.ss.iphone.ugc.Aweme"],
        @"Douyin platform identifier");
    MFAssert(MFQuickReplyMaximumRecordCount == 32,
        @"candidate pool must be 32");
    MFAssert(MFQuickReplyDockVisibleSlotCount == 5,
        @"linear Dock must expose five visible slots");
    MFAssert(MFQuickReplyDockMaximumPinnedSlotCount == 1 &&
        MFQuickReplyDockFrequentSlotCount == 2,
        @"linear projection must allow one pin and two frequent entries");

    MFQuickReplySessionKey *left = MFKey(
        MFConversationPlatformWeChatIdentifier,
        @"wechat-test-adapter", @"generation-a", @"opaque-a");
    MFQuickReplySessionKey *same = MFKey(
        MFConversationPlatformWeChatIdentifier,
        @"wechat-test-adapter", @"generation-a", @"opaque-a");
    MFQuickReplySessionKey *otherGeneration = MFKey(
        MFConversationPlatformWeChatIdentifier,
        @"wechat-test-adapter", @"generation-b", @"opaque-a");
    MFQuickReplySessionKey *otherPlatform = MFKey(
        MFConversationPlatformQQIdentifier,
        @"qq-test-adapter", @"generation-a", @"opaque-a");
    MFAssert([left isEqual:same] && left.hash == same.hash,
        @"equal value keys must compare equal");
    MFAssert(![left isEqual:otherGeneration],
        @"process generations must not share identity");
    MFAssert(![left isEqual:otherPlatform],
        @"platforms must not share identity");
    MFAssert([left copy] == left, @"immutable key copy may return self");
}

static void MFTestABAKeepsAdmissionOrder(void) {
    MFInProcessConversationRegistry *registry = MFRegistry(32);
    MFQuickReplySessionKey *a = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"a");
    MFQuickReplySessionKey *b = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"b");

    MFQuickReplyApplyResult *a1 = MFApply(
        registry, a, 1, YES, MFQuickReplySessionCapabilityObserved, NULL);
    MFQuickReplyApplyResult *b1 = MFApply(
        registry, b, 2, YES, MFQuickReplySessionCapabilityObserved, NULL);
    MFQuickReplyApplyResult *a2 = MFApply(
        registry, a, 3, YES,
        MFQuickReplySessionCapabilityObserved, NULL);

    MFAssert(a1.wasCreated && b1.wasCreated && !a2.wasCreated,
        @"A/B/A must create only two records");
    MFAssert(a1.record.activationCount == 1,
        @"old immutable result must not mutate");
    MFAssert(a2.record.activationCount == 2,
        @"repeat activation must increment count");
    MFAssert((a2.record.capabilities &
        MFQuickReplySessionCapabilityObserved) != 0,
        @"capabilities must accumulate");

    MFQuickReplyRegistrySnapshot *snapshot = registry.snapshot;
    MFAssert(snapshot.records.count == 2, @"two records after A/B/A");
    MFAssert([snapshot.records[0].key isEqual:a] &&
        [snapshot.records[1].key isEqual:b],
        @"repeat activation must not reorder admission order");
    MFAssert([snapshot.recentKeys[0] isEqual:a] &&
        [snapshot.recentKeys[1] isEqual:b],
        @"recency must be a separate candidate order");
    MFAssert([snapshot.activeKey isEqual:a],
        @"latest verified activation must be active");
}

static MFQuickReplySessionRecord *MFRecord(
    MFQuickReplyRegistrySnapshot *snapshot,
    MFQuickReplySessionKey *key
) {
    for (MFQuickReplySessionRecord *record in snapshot.records) {
        if ([record.key isEqual:key]) {
            return record;
        }
    }
    return nil;
}

static BOOL MFRecordCanEnterDock(MFQuickReplySessionRecord *record) {
    return MFQuickReplyRecordIsEligibleForDockProjection(record);
}

static void MFTestConversationKindEvidence(void) {
    MFInProcessConversationRegistry *registry = MFRegistry(4);
    MFQuickReplySessionKey *group = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"group");
    MFQuickReplySessionKey *unsupported = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"unsupported");
    MFApply(registry, group, 1, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    uint64_t revision = registry.snapshot.revision;
    NSError *error = nil;
    MFAssert([registry
        commitConversationKind:MFQuickReplyConversationKindGroup
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:group
        expectedRevision:revision
        error:&error], @"verified group evidence must commit");
    MFQuickReplySessionRecord *groupRecord = MFRecord(
        registry.snapshot,
        group
    );
    MFAssert(groupRecord.conversationKindEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        groupRecord.conversationKind == MFQuickReplyConversationKindGroup,
        @"group evidence must remain an explicit value state");
    MFAssert((groupRecord.capabilities &
        MFQuickReplySessionCapabilityConversationKind) != 0,
        @"only verified kind evidence enables the kind capability");

    uint64_t verifiedRevision = registry.snapshot.revision;
    MFAssert([registry
        commitConversationKind:MFQuickReplyConversationKindGroup
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:group
        expectedRevision:verifiedRevision
        error:&error], @"same evidence must be idempotent");
    MFAssert(registry.snapshot.revision == verifiedRevision,
        @"idempotent evidence must not change revision");
    error = nil;
    MFAssert(![registry
        commitConversationKind:MFQuickReplyConversationKindNonGroup
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:group
        expectedRevision:verifiedRevision
        error:&error] &&
        error.code == MFInProcessConversationRegistryErrorEvidenceConflict,
        @"kind must not flip within one process generation");

    MFApply(registry, unsupported, 2, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    revision = registry.snapshot.revision;
    MFAssert([registry
        commitConversationKind:MFQuickReplyConversationKindUnknown
        evidenceState:MFQuickReplyEvidenceStateUnsupported
        forSessionKey:unsupported
        expectedRevision:revision
        error:&error], @"a rejected runtime contract must be remembered");
    MFQuickReplySessionRecord *unsupportedRecord = MFRecord(
        registry.snapshot,
        unsupported
    );
    MFAssert(unsupportedRecord.conversationKindEvidenceState ==
            MFQuickReplyEvidenceStateUnsupported &&
        unsupportedRecord.conversationKind ==
            MFQuickReplyConversationKindUnknown &&
        (unsupportedRecord.capabilities &
            MFQuickReplySessionCapabilityConversationKind) == 0,
        @"unsupported evidence must not invent a kind capability");
}

static void MFTestDockEligibilityEvidence(void) {
    MFInProcessConversationRegistry *registry = MFRegistry(4);
    MFQuickReplySessionKey *eligible = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"eligible");
    MFQuickReplySessionKey *ineligible = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"ineligible");
    MFQuickReplySessionKey *unsupported = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"unsupported-eligibility");
    MFApply(registry, eligible, 1, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    MFApply(registry, ineligible, 2, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    MFApply(registry, unsupported, 3, YES,
        MFQuickReplySessionCapabilityObserved, NULL);

    MFQuickReplySessionRecord *initialRecord = MFRecord(
        registry.snapshot,
        eligible
    );
    MFAssert(initialRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateUnknown &&
        initialRecord.dockEligibility ==
            MFQuickReplyDockEligibilityUnknown &&
        !MFRecordCanEnterDock(initialRecord),
        @"unknown Dock eligibility must fail closed");

    NSError *error = nil;
    uint64_t revision = registry.snapshot.revision;
    MFAssert(![registry
        commitDockEligibility:MFQuickReplyDockEligibilityUnknown
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:eligible
        expectedRevision:revision
        error:&error] &&
        error.code == MFInProcessConversationRegistryErrorInvalidArgument,
        @"verified evidence must carry an eligible or ineligible value");
    error = nil;
    MFAssert(![registry
        commitDockEligibility:MFQuickReplyDockEligibilityEligible
        evidenceState:MFQuickReplyEvidenceStateUnsupported
        forSessionKey:eligible
        expectedRevision:revision
        error:&error] &&
        error.code == MFInProcessConversationRegistryErrorInvalidArgument,
        @"unsupported evidence must not invent an eligibility value");

    error = nil;
    MFAssert([registry
        commitDockEligibility:MFQuickReplyDockEligibilityEligible
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:eligible
        expectedRevision:revision
        error:&error], @"verified eligible evidence must commit");
    MFQuickReplySessionRecord *eligibleRecord = MFRecord(
        registry.snapshot,
        eligible
    );
    MFAssert(MFRecordCanEnterDock(eligibleRecord) &&
        (eligibleRecord.capabilities &
            MFQuickReplySessionCapabilityDockEligibility) != 0,
        @"only verified eligible evidence may enter Dock projection");

    uint64_t eligibleRevision = registry.snapshot.revision;
    MFAssert([registry
        commitDockEligibility:MFQuickReplyDockEligibilityEligible
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:eligible
        expectedRevision:eligibleRevision
        error:&error], @"identical eligibility evidence must be idempotent");
    MFAssert(registry.snapshot.revision == eligibleRevision,
        @"idempotent eligibility evidence must not change revision");
    error = nil;
    MFAssert(![registry
        commitDockEligibility:MFQuickReplyDockEligibilityIneligible
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:eligible
        expectedRevision:eligibleRevision
        error:&error] &&
        error.code == MFInProcessConversationRegistryErrorEvidenceConflict,
        @"verified Dock eligibility must not flip in one process generation");

    revision = registry.snapshot.revision;
    MFAssert([registry
        commitDockEligibility:MFQuickReplyDockEligibilityIneligible
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:ineligible
        expectedRevision:revision
        error:&error], @"verified ineligible evidence must commit");
    MFQuickReplySessionRecord *ineligibleRecord = MFRecord(
        registry.snapshot,
        ineligible
    );
    MFAssert(ineligibleRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        ineligibleRecord.dockEligibility ==
            MFQuickReplyDockEligibilityIneligible &&
        !MFRecordCanEnterDock(ineligibleRecord),
        @"verified ineligible candidates must remain outside the Dock");

    revision = registry.snapshot.revision;
    MFAssert([registry
        commitDockEligibility:MFQuickReplyDockEligibilityUnknown
        evidenceState:MFQuickReplyEvidenceStateUnsupported
        forSessionKey:unsupported
        expectedRevision:revision
        error:&error], @"unsupported eligibility evidence must commit");
    MFQuickReplySessionRecord *unsupportedRecord = MFRecord(
        registry.snapshot,
        unsupported
    );
    MFAssert(unsupportedRecord.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateUnsupported &&
        unsupportedRecord.dockEligibility ==
            MFQuickReplyDockEligibilityUnknown &&
        (unsupportedRecord.capabilities &
            MFQuickReplySessionCapabilityDockEligibility) == 0 &&
        !MFRecordCanEnterDock(unsupportedRecord),
        @"unsupported Dock eligibility must fail closed without a capability");
    uint64_t unsupportedRevision = registry.snapshot.revision;
    error = nil;
    MFAssert(![registry
        commitDockEligibility:MFQuickReplyDockEligibilityEligible
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:unsupported
        expectedRevision:unsupportedRevision
        error:&error] &&
        error.code == MFInProcessConversationRegistryErrorEvidenceConflict,
        @"unsupported eligibility must not be reclassified in one generation");
}

static void MFTestCapacityUsesDeterministicProtectedEviction(void) {
    MFInProcessConversationRegistry *registry = MFRegistry(2);
    MFQuickReplySessionKey *a = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"a");
    MFQuickReplySessionKey *b = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"b");
    MFQuickReplySessionKey *c = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"c");
    MFApply(registry, a, 1, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    MFApply(registry, b, 2, YES,
        MFQuickReplySessionCapabilityObserved, NULL);

    MFQuickReplySessionKey *evicted =
        [registry evictLeastRecentlyObservedSessionKeyProtectingKeys:
            [NSSet setWithObject:b]];
    MFAssert(evicted == a,
        @"least recently observed unprotected record must be evicted");
    MFAssert(registry.snapshot.records.count == 1 &&
        [registry.snapshot.activeKey isEqual:b],
        @"eviction must retain the active protected record");
    MFQuickReplyApplyResult *accepted = MFApply(
        registry, c, 4, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    MFAssert(accepted.wasCreated && registry.snapshot.records.count == 2,
        @"new record may enter after explicit invalidation");
    MFAssert([registry.snapshot.records[0].key isEqual:b] &&
        [registry.snapshot.records[1].key isEqual:c],
        @"surviving candidate order must stay stable");

    MFQuickReplySessionKey *d = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"d");
    MFAssert([registry
        evictLeastRecentlyObservedSessionKeyProtectingKeys:
            [NSSet setWithObjects:b, c, nil]] == nil,
        @"when every record is protected, eviction must fail closed");
    NSError *capacityError = nil;
    MFAssert(MFApply(registry, d, 5, NO,
        MFQuickReplySessionCapabilityObserved, &capacityError) == nil &&
        capacityError.code == MFInProcessConversationRegistryErrorCapacity,
        @"admission must fail closed when every full-pool record is protected");
}

static void MFTestRevisionAndGenerationGates(void) {
    MFInProcessConversationRegistry *registry = MFRegistry(3);
    MFQuickReplySessionKey *a = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        registry.processGenerationIdentifier, @"a");
    MFQuickReplySessionKey *foreign = MFKey(
        registry.platformIdentifier, registry.adapterIdentifier,
        @"generation-foreign", @"a");
    MFApply(registry, a, 1, YES,
        MFQuickReplySessionCapabilityObserved, NULL);

    uint64_t revision = registry.snapshot.revision;
    NSError *error = nil;
    MFAssert([registry commitActiveKey:nil
                      expectedRevision:revision
                                 error:&error],
        @"matching revision may clear active state");
    MFAssert(registry.snapshot.activeKey == nil,
        @"active state must clear without changing candidate order");
    MFAssert(![registry commitActiveKey:a
                       expectedRevision:revision
                                  error:&error] &&
        error.code == MFInProcessConversationRegistryErrorRevisionConflict,
        @"stale CAS must fail");

    error = nil;
    MFQuickReplyApplyResult *foreignResult = MFApply(
        registry, foreign, 2, YES,
        MFQuickReplySessionCapabilityObserved, &error);
    MFAssert(foreignResult == nil &&
        error.code == MFInProcessConversationRegistryErrorInvalidArgument,
        @"foreign process generation must fail closed");
}

static void MFTestBoundsAndInvalidation(void) {
    MFInProcessConversationRegistry *minimum = MFRegistry(0);
    MFInProcessConversationRegistry *maximum = MFRegistry(1000);
    MFAssert(minimum.maximumRecordCount == 1,
        @"record minimum clamps to one");
    MFAssert(maximum.maximumRecordCount == 32,
        @"record maximum clamps to 32");

    MFQuickReplySessionKey *key = MFKey(
        maximum.platformIdentifier, maximum.adapterIdentifier,
        maximum.processGenerationIdentifier, @"a");
    MFApply(maximum, key, 1, YES,
        MFQuickReplySessionCapabilityObserved, NULL);
    [maximum invalidateAllSessions];
    MFAssert(maximum.snapshot.records.count == 0 &&
        maximum.snapshot.activeKey == nil,
        @"generation invalidation clears value state");
}

int main(void) {
    @autoreleasepool {
        MFTestPlatformAndKeyContracts();
        MFTestABAKeepsAdmissionOrder();
        MFTestConversationKindEvidence();
        MFTestDockEligibilityEvidence();
        MFTestCapacityUsesDeterministicProtectedEviction();
        MFTestRevisionAndGenerationGates();
        MFTestBoundsAndInvalidation();
        NSLog(@"MFInProcessConversationRegistryTests passed");
    }
    return 0;
}
