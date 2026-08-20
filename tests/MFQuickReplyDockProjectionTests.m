#import <Foundation/Foundation.h>

#import "../QuickReply/MFInProcessConversationRegistry.h"
#import "../QuickReply/MFQuickReplyDockProjectionPolicy.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyDockProjectionTests failed: %@", message);
        exit(1);
    }
}

static MFInProcessConversationRegistry *MFRegistry(void) {
    return [[MFInProcessConversationRegistry alloc]
        initWithPlatformIdentifier:MFConversationPlatformWeChatIdentifier
                  adapterIdentifier:@"projection-test-adapter"
         processGenerationIdentifier:@"projection-test-generation"
              maximumRecordCount:MFQuickReplyMaximumRecordCount];
}

static MFQuickReplySessionKey *MFKey(NSString *token) {
    return [[MFQuickReplySessionKey alloc]
        initWithPlatformIdentifier:MFConversationPlatformWeChatIdentifier
                  adapterIdentifier:@"projection-test-adapter"
         processGenerationIdentifier:@"projection-test-generation"
                 opaqueSessionToken:token];
}

static void MFObserve(
    MFInProcessConversationRegistry *registry,
    MFQuickReplySessionKey *key,
    NSUInteger activationCount,
    NSTimeInterval timestamp
) {
    NSUInteger observationCount = MAX((NSUInteger)1, activationCount);
    for (NSUInteger index = 0; index < observationCount; index += 1) {
        MFQuickReplySessionObservation *observation =
            [[MFQuickReplySessionObservation alloc]
                initWithKey:key
                  observedAt:[NSDate dateWithTimeIntervalSince1970:
                      timestamp + (NSTimeInterval)index]
                   activated:index < activationCount
                capabilities:MFQuickReplySessionCapabilityObserved];
        NSError *error = nil;
        MFAssert([registry applyObservation:observation error:&error] != nil,
                 [NSString stringWithFormat:@"observation failed: %@", error]);
    }
}

static void MFCommitEligibility(
    MFInProcessConversationRegistry *registry,
    MFQuickReplySessionKey *key,
    MFQuickReplyDockEligibility eligibility
) {
    NSError *error = nil;
    MFAssert([registry
        commitDockEligibility:eligibility
        evidenceState:MFQuickReplyEvidenceStateVerified
        forSessionKey:key
        expectedRevision:registry.snapshot.revision
        error:&error],
        [NSString stringWithFormat:@"eligibility failed: %@", error]);
}

static MFQuickReplyMessageActivitySignal *MFSignal(
    MFQuickReplySessionKey *key,
    NSTimeInterval timestamp,
    MFQuickReplyEvidenceState evidenceState
) {
    return [[MFQuickReplyMessageActivitySignal alloc]
        initWithKey:key
          activityAt:[NSDate dateWithTimeIntervalSince1970:timestamp]
       evidenceState:evidenceState];
}

static NSArray<NSString *> *MFTokens(
    NSArray<MFQuickReplySessionKey *> *keys
) {
    NSMutableArray<NSString *> *tokens =
        [NSMutableArray arrayWithCapacity:keys.count];
    for (MFQuickReplySessionKey *key in keys) {
        [tokens addObject:key.opaqueSessionToken];
    }
    return [tokens copy];
}

static void MFAssertTokens(
    NSArray<MFQuickReplySessionKey *> *keys,
    NSArray<NSString *> *expected,
    NSString *message
) {
    MFAssert([MFTokens(keys) isEqualToArray:expected],
             [NSString stringWithFormat:@"%@; actual=%@ expected=%@",
                 message, MFTokens(keys), expected]);
}

static NSDictionary<NSString *, MFQuickReplySessionKey *> *
MFBuildPrimaryFixture(MFInProcessConversationRegistry *registry) {
    NSArray<NSString *> *tokens = @[@"a", @"b", @"c", @"d", @"e", @"f"];
    NSArray<NSNumber *> *counts = @[@5, @4, @3, @2, @1, @0];
    NSMutableDictionary<NSString *, MFQuickReplySessionKey *> *keys =
        [NSMutableDictionary dictionaryWithCapacity:tokens.count];
    for (NSUInteger index = 0; index < tokens.count; index += 1) {
        MFQuickReplySessionKey *key = MFKey(tokens[index]);
        keys[tokens[index]] = key;
        MFObserve(registry, key, counts[index].unsignedIntegerValue,
                  100.0 * (NSTimeInterval)(index + 1));
        MFCommitEligibility(registry, key,
                            MFQuickReplyDockEligibilityEligible);
    }
    return [keys copy];
}

static void MFTestPinReplacementDeduplicationAndSelectedIsolation(void) {
    MFInProcessConversationRegistry *registry = MFRegistry();
    NSDictionary<NSString *, MFQuickReplySessionKey *> *keys =
        MFBuildPrimaryFixture(registry);
    NSArray<MFQuickReplyMessageActivitySignal *> *signals = @[
        MFSignal(keys[@"c"], 3000, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"d"], 4000, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"e"], 5000, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"f"], 6000, MFQuickReplyEvidenceStateVerified)
    ];

    NSArray<MFQuickReplySessionRecord *> *records = registry.snapshot.records;
    NSArray<NSString *> *unPinned = @[@"a", @"b", @"f", @"e", @"d", @"c"];
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(records, signals, nil),
                   unPinned,
                   @"no-pin order must be two frequent then chronological");
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(
                       records, signals, keys[@"d"]),
                   @[@"d", @"a", @"b", @"f", @"e", @"c"],
                   @"a configured pin must occupy only slot zero");
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(
                       records, signals, keys[@"e"]),
                   @[@"e", @"a", @"b", @"f", @"d", @"c"],
                   @"a replacement pin must return the old pin to normal rank");
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(records, signals, nil),
                   unPinned,
                   @"removing the replacement pin must restore normal rank");

    NSMutableArray<MFQuickReplySessionRecord *> *shuffled =
        [[[records reverseObjectEnumerator] allObjects] mutableCopy];
    [shuffled addObject:records.firstObject];
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(shuffled, signals, nil),
                   unPinned,
                   @"input order and duplicate records must not alter projection");

    NSError *error = nil;
    MFAssert([registry commitActiveKey:keys[@"c"]
                      expectedRevision:registry.snapshot.revision
                                 error:&error],
             @"selected fixture must commit");
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(
                       registry.snapshot.records, signals, nil),
                   unPinned,
                   @"selected state must never become a projection sort key");
}

static void MFTestDeterministicTieBreak(void) {
    MFInProcessConversationRegistry *registry = MFRegistry();
    NSMutableDictionary<NSString *, MFQuickReplySessionKey *> *keys =
        [NSMutableDictionary dictionary];
    for (NSString *token in @[@"t1", @"t2", @"t3", @"t4", @"t5"]) {
        MFQuickReplySessionKey *key = MFKey(token);
        keys[token] = key;
        MFObserve(registry, key, 1, 100);
        MFCommitEligibility(registry, key,
                            MFQuickReplyDockEligibilityEligible);
    }
    NSArray<MFQuickReplySessionRecord *> *reversed =
        [registry.snapshot.records.reverseObjectEnumerator allObjects];
    NSArray<MFQuickReplyMessageActivitySignal *> *signals = @[
        MFSignal(keys[@"t4"], 500, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"t3"], 500, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"t5"], 900, MFQuickReplyEvidenceStateUnknown)
    ];
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(reversed, signals, nil),
                   @[@"t1", @"t2", @"t3", @"t4", @"t5"],
                   @"equal counts/activity must use stable first-observed order");
}

static void MFTestUnknownMessageActivityFallsBackWithoutGuessing(void) {
    MFInProcessConversationRegistry *registry = MFRegistry();
    NSMutableDictionary<NSString *, MFQuickReplySessionKey *> *keys =
        [NSMutableDictionary dictionary];
    NSDictionary<NSString *, NSNumber *> *counts = @{
        @"a": @5, @"b": @4, @"c": @0,
        @"d": @0, @"e": @0, @"f": @0
    };
    for (NSString *token in @[@"a", @"b", @"c", @"d", @"e", @"f"]) {
        MFQuickReplySessionKey *key = MFKey(token);
        keys[token] = key;
        MFObserve(registry, key, counts[token].unsignedIntegerValue, 100);
        MFCommitEligibility(registry, key,
                            MFQuickReplyDockEligibilityEligible);
    }
    NSArray<MFQuickReplyMessageActivitySignal *> *signals = @[
        MFSignal(keys[@"f"], 100, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"f"], 600, MFQuickReplyEvidenceStateVerified),
        MFSignal(keys[@"e"], 900, MFQuickReplyEvidenceStateUnknown),
        MFSignal(keys[@"d"], 1000, MFQuickReplyEvidenceStateUnsupported)
    ];
    MFAssertTokens(MFQuickReplyProjectLinearDockKeys(
                       registry.snapshot.records, signals, nil),
                   @[@"a", @"b", @"f", @"c", @"d", @"e"],
                   @"only latest Verified message activity may outrank fallback");
}

static NSDictionary<NSString *, id> *MFTransportItem(
    NSString *handle,
    uint64_t activationCount,
    uint64_t firstObservedSequence
) {
    return @{
        @"opaqueHandle": handle,
        @"activationCount": @(activationCount),
        @"firstObservedSequence": @(firstObservedSequence)
    };
}

static NSArray<NSString *> *MFTransportHandles(
    NSArray<NSDictionary<NSString *, id> *> *items
) {
    NSMutableArray<NSString *> *handles =
        [NSMutableArray arrayWithCapacity:items.count];
    for (NSDictionary<NSString *, id> *item in items) {
        [handles addObject:item[@"opaqueHandle"]];
    }
    return [handles copy];
}

static void MFTestProductionTransportProjection(void) {
    NSArray<NSDictionary<NSString *, id> *> *items = @[
        MFTransportItem(@"native-a", 1, 1),
        MFTransportItem(@"native-b", 8, 2),
        MFTransportItem(@"native-c", 6, 3),
        MFTransportItem(@"native-d", 4, 4),
        MFTransportItem(@"native-e", 2, 5),
        MFTransportItem(@"native-b", 99, 6)
    ];
    NSArray<NSString *> *projected = MFTransportHandles(
        MFQuickReplyProjectTransportDockItems(
            items,
            @"native-d",
            [NSSet setWithObject:@"native-e"],
            YES
        )
    );
    MFAssert([projected isEqualToArray:@[
        @"native-d", @"native-b", @"native-c", @"native-a"
    ]], @"production projection must apply blacklist, pin, frequent, native order and deduplication once");

    projected = MFTransportHandles(
        MFQuickReplyProjectTransportDockItems(
            items,
            nil,
            [NSSet setWithObject:@"native-e"],
            NO
        )
    );
    MFAssert([projected isEqualToArray:@[
        @"native-a", @"native-b", @"native-c", @"native-d"
    ]], @"disabling frequent ranking must preserve filtered native order");

    NSArray<NSDictionary<NSString *, id> *> *zeroAndTieItems = @[
        MFTransportItem(@"native-z", 0, 99),
        MFTransportItem(@"native-y", 3, 80),
        MFTransportItem(@"native-x", 3, 1),
        MFTransportItem(@"native-w", 0, 2)
    ];
    projected = MFTransportHandles(MFQuickReplyProjectTransportDockItems(
        zeroAndTieItems, nil, [NSSet set], YES));
    MFAssert([projected isEqualToArray:@[
        @"native-y", @"native-x", @"native-z", @"native-w"
    ]], @"frequent promotion must exclude zero counts and break equal counts by current native order");
}

int main(void) {
    @autoreleasepool {
        MFAssert(MFQuickReplyDockVisibleSlotCount == 5,
                 @"Dock visible slot count must remain five");
        MFAssert(MFQuickReplyDockMaximumPinnedSlotCount == 1 &&
                     MFQuickReplyDockFrequentSlotCount == 2,
                 @"projection must reserve one optional pin and two frequent roles");
        MFTestPinReplacementDeduplicationAndSelectedIsolation();
        MFTestDeterministicTieBreak();
        MFTestUnknownMessageActivityFallsBackWithoutGuessing();
        MFTestProductionTransportProjection();
        NSLog(@"MFQuickReplyDockProjectionTests passed");
    }
    return 0;
}
