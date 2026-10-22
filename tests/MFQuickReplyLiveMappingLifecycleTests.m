#import <Foundation/Foundation.h>
#import "../QuickReply/Shared/MFQuickReplyLiveDisplayState.h"
#import "../QuickReply/WeChat/MFWeChatLiveDisplayItemBuilder.h"

@interface MFQuickReplyLiveDisplayClientRegistry (CurrentInventoryContract)
- (BOOL)replaceCurrentNativeSessionKeys:(NSArray *)nativeSessionKeys;
@end

@interface MFQuickReplyLiveDisplayState (AvailabilityContract)
- (nullable MFQuickReplyLiveDisplayPublishResult *)applyRevision:(uint64_t)revision
    items:(NSArray *)items pseudonymKeyID:(NSString *)keyID
    inventoryAvailable:(BOOL)inventoryAvailable error:(NSError **)error;
@end

@interface MFWeChatLiveDisplayItemBuilder (AssetProjectionContract)
- (nullable NSArray *)buildItemsFromValues:(NSArray *)values
    currentNativeSessionKeys:(NSArray<NSString *> *)nativeSessionKeys;
@end

static NSUInteger failures;
static void Require(BOOL condition, NSString *message) {
    if (!condition) { failures += 1; NSLog(@"FAIL: %@", message); }
}
static NSDictionary *Value(NSString *username) {
    return @{@"internalUsername": username, @"nickname": @"A",
        @"avatarData": [@"avatar" dataUsingEncoding:NSUTF8StringEncoding],
        @"ordinal": @0, @"selected": @NO, @"hasUnread": @NO,
        @"activationAvailable": @YES};
}
static NSDictionary *Item(NSString *recordID) {
    return @{@"clientRecordID": recordID,
        @"stableSessionPseudonym": [NSMutableData dataWithLength:32],
        @"nickname": @"A",
        @"avatarData": [@"avatar" dataUsingEncoding:NSUTF8StringEncoding],
        @"ordinal": @0, @"selected": @NO, @"hasUnread": @NO,
        @"activationAvailable": @YES};
}
static MFWeChatLiveDisplayItemBuilder *Builder(void) {
    return [[MFWeChatLiveDisplayItemBuilder alloc]
        initWithProcessGeneration:NSUUID.UUID.UUIDString
        key:[NSMutableData dataWithLength:32] keyID:NSUUID.UUID.UUIDString];
}
static void ServerLifetime(void) {
    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    [state resetForProcessGeneration:NSUUID.UUID.UUIDString];
    NSString *keyID = NSUUID.UUID.UUIDString;
    for (NSUInteger index = 0; index < 4100; index += 1) {
        @autoreleasepool {
            NSString *recordID = NSUUID.UUID.UUIDString;
            NSError *error = nil;
            MFQuickReplyLiveDisplayPublishResult *result = [state
                applyRevision:index + 1 items:@[Item(recordID)]
                pseudonymKeyID:keyID error:&error];
            if (result == nil) {
                Require(NO, [NSString stringWithFormat:
                    @"server single-item replacement %lu rejected: %@",
                    (unsigned long)(index + 1), error.localizedDescription]);
                break;
            }
        }
    }
    Require([[state valueForKey:@"handlesByRecordID"] count] == 1,
        @"server catalog must retain only current records");

    NSString *recordID = NSUUID.UUID.UUIDString;
    uint64_t revision = state.latestRevision + 1;
    MFQuickReplyLiveDisplayPublishResult *first = [state
        applyRevision:revision items:@[Item(recordID)] pseudonymKeyID:keyID error:NULL];
    NSString *oldHandle = first.mappings.firstObject[@"opaqueHandle"];
    [state applyRevision:++revision items:@[] pseudonymKeyID:keyID error:NULL];
    Require([state currentOpaqueHandleForClientRecordID:recordID] == nil &&
        ![state applySelectedClientRecordID:recordID didChange:NULL error:NULL],
        @"removed record must reject lookup and late selection");
    MFQuickReplyLiveDisplayPublishResult *reappeared = [state
        applyRevision:++revision items:@[Item(recordID)] pseudonymKeyID:keyID error:NULL];
    Require(reappeared != nil && oldHandle != nil &&
        ![oldHandle isEqual:reappeared.mappings.firstObject[@"opaqueHandle"]],
        @"reappearing record must not resurrect an old opaque handle");
    MFQuickReplyLiveDisplayPublishResult *replay = [state
        applyRevision:revision items:@[Item(recordID)] pseudonymKeyID:keyID error:NULL];
    Require(replay.idempotent && !replay.didChange &&
        [replay.mappings isEqual:reappeared.mappings],
        @"same revision replay must preserve current mapping");
    NSDictionary *snapshot = state.latestSnapshot;
    Require([state applyRevision:revision + 1 items:@[@{}]
        pseudonymKeyID:keyID error:NULL] == nil &&
        [state.latestSnapshot isEqual:snapshot],
        @"malformed full publication must retain accepted state");
}
static void BuilderLifetime(void) {
    MFWeChatLiveDisplayItemBuilder *builder = Builder();
    for (NSUInteger index = 0; index < 4100; index += 1) {
        @autoreleasepool {
            NSString *username = [NSString stringWithFormat:@"wxid_%lu", (unsigned long)index];
            NSArray *items = [builder buildItemsFromValues:@[Value(username)]];
            if (items.count != 1) {
                Require(NO, [NSString stringWithFormat:
                    @"builder single-item replacement %lu lost its record",
                    (unsigned long)(index + 1)]);
                break;
            }
        }
    }
    Require([[builder valueForKey:@"registry"] recordCount] == 1,
        @"builder registry must stay bounded to current inventory");

    builder = Builder();
    NSString *first = [builder buildItemsFromValues:@[Value(@"wxid_a")]][0][@"clientRecordID"];
    NSArray *invalid = [builder buildItemsFromValues:@[@{}]];
    Require(invalid == nil && [[builder existingClientRecordIDForInternalUsername:
        @"wxid_a"] isEqual:first], @"malformed input must not authorize clearing");
    Require([builder buildItemsFromValues:@[]].count == 0 &&
        [builder existingClientRecordIDForInternalUsername:@"wxid_a"] == nil,
        @"authoritative complete empty must retire old native-key mapping");
    NSString *next = [builder buildItemsFromValues:@[Value(@"wxid_a")]][0][@"clientRecordID"];
    Require(![next isEqual:first], @"reappearing native key must receive a new client record ID");
}
static void ClientReplacement(void) {
    MFQuickReplyLiveDisplayClientRegistry *registry =
        [[MFQuickReplyLiveDisplayClientRegistry alloc]
            initWithProcessGeneration:NSUUID.UUID.UUIDString];
    if (![registry respondsToSelector:@selector(replaceCurrentNativeSessionKeys:)]) {
        Require(NO, @"client registry needs atomic current-inventory replacement");
        return;
    }
    Require([registry replaceCurrentNativeSessionKeys:@[@"A", @"B"]], @"complete batch accepted");
    NSString *a = [registry clientRecordIDForNativeSessionKey:@"A" createIfMissing:NO];
    NSString *b = [registry clientRecordIDForNativeSessionKey:@"B" createIfMissing:NO];
    Require(![registry replaceCurrentNativeSessionKeys:@[@"A", @"A"]] && registry.recordCount == 2,
        @"duplicate malformed batch must not prune unenumerated records");
    Require([registry replaceCurrentNativeSessionKeys:@[@"B", @"C"]] && registry.recordCount == 2 &&
        [registry clientRecordIDForNativeSessionKey:@"A" createIfMissing:NO] == nil &&
        [[registry clientRecordIDForNativeSessionKey:@"B" createIfMissing:NO] isEqual:b],
        @"atomic batch keeps retained identity and retires removed native keys");
    Require([registry replaceCurrentNativeSessionKeys:@[@"A"]] &&
        ![[registry clientRecordIDForNativeSessionKey:@"A" createIfMissing:NO] isEqual:a],
        @"client replacement must not reuse retired identity");
}
static void BuilderAssetProjection(void) {
    MFWeChatLiveDisplayItemBuilder *builder = Builder();
    if (![builder respondsToSelector:@selector(buildItemsFromValues:currentNativeSessionKeys:)]) {
        Require(NO, @"builder must separate authoritative native membership from ready assets");
        return;
    }
    NSDictionary *a = Value(@"wxid_a");
    NSMutableDictionary *b = [Value(@"wxid_b") mutableCopy];
    b[@"ordinal"] = @1;
    NSArray *first = [builder buildItemsFromValues:@[a,b]
        currentNativeSessionKeys:@[@"wxid_a",@"wxid_b"]];
    NSString *recordA = first[0][@"clientRecordID"];
    NSString *recordB = first[1][@"clientRecordID"];
    NSArray *partial = [builder buildItemsFromValues:@[a]
        currentNativeSessionKeys:@[@"wxid_a",@"wxid_b"]];
    Require(partial.count == 1 && [partial[0][@"clientRecordID"] isEqual:recordA] &&
        [[builder existingClientRecordIDForInternalUsername:@"wxid_b"] isEqual:recordB],
        @"one unavailable avatar must not erase other ready items or native membership");
    NSArray *restored = [builder buildItemsFromValues:@[a,b]
        currentNativeSessionKeys:@[@"wxid_a",@"wxid_b"]];
    Require([restored[1][@"clientRecordID"] isEqual:recordB],
        @"asset recovery must retain a still-current native record ID");
    Require([builder buildItemsFromValues:@[a] currentNativeSessionKeys:@[@"wxid_b"]] == nil &&
        [[builder existingClientRecordIDForInternalUsername:@"wxid_a"] isEqual:recordA],
        @"a display row outside authoritative membership is malformed, not a partial clear");
}
static void Availability(void) {
    MFQuickReplyLiveDisplayState *state = [MFQuickReplyLiveDisplayState new];
    [state resetForProcessGeneration:NSUUID.UUID.UUIDString];
    if (![state respondsToSelector:@selector(applyRevision:items:pseudonymKeyID:inventoryAvailable:error:)]) {
        Require(NO, @"state needs distinct inventory availability contract");
        return;
    }
    NSString *keyID = NSUUID.UUID.UUIDString;
    NSString *recordID = NSUUID.UUID.UUIDString;
    MFQuickReplyLiveDisplayPublishResult *first = [state applyRevision:1
        items:@[Item(recordID)] pseudonymKeyID:keyID error:NULL];
    NSString *handle = first.mappings[0][@"opaqueHandle"];
    MFQuickReplyLiveDisplayPublishResult *unavailable = [state applyRevision:2
        items:@[] pseudonymKeyID:keyID inventoryAvailable:NO error:NULL];
    Require(unavailable != nil && ![unavailable.snapshot[@"rebindComplete"] boolValue] &&
        [unavailable.snapshot[@"items"] count] == 0 && unavailable.mappings.count == 0,
        @"unavailable must export no interactive inventory");
    Require([[state valueForKey:@"handlesByRecordID"] count] == 1 &&
        [state currentOpaqueHandleForClientRecordID:recordID] == nil &&
        ![state applySelectedClientRecordID:recordID didChange:NULL error:NULL],
        @"unavailable preserves internal identity but rejects activation and late selection");
    Require([state applyRevision:2 items:@[] pseudonymKeyID:keyID
        inventoryAvailable:NO error:NULL].idempotent,
        @"unavailable same-revision replay is idempotent");
    Require([state applyRevision:2 items:@[] pseudonymKeyID:keyID error:NULL] == nil &&
        [state applyRevision:1 items:@[Item(recordID)] pseudonymKeyID:keyID error:NULL] == nil,
        @"late available completion/replay cannot replace newer unavailable state");
    Require([state applyRevision:3 items:@[Item(recordID)] pseudonymKeyID:keyID
        inventoryAvailable:NO error:NULL] == nil,
        @"unavailable requests cannot smuggle a partial item list");
    MFQuickReplyLiveDisplayPublishResult *restored = [state applyRevision:3
        items:@[Item(recordID)] pseudonymKeyID:keyID error:NULL];
    Require([restored.mappings[0][@"opaqueHandle"] isEqual:handle] &&
        [restored.snapshot[@"rebindComplete"] boolValue],
        @"higher complete inventory restores retained current mapping");
}
int main(void) {
    @autoreleasepool { ServerLifetime(); BuilderLifetime(); ClientReplacement(); Availability(); BuilderAssetProjection(); }
    if (failures) { printf("Live mapping lifecycle failures: %lu\n", (unsigned long)failures); return 1; }
    puts("Live mapping lifecycle tests passed (4100 server and builder replacements)");
    return 0;
}
