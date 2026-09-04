#import <Foundation/Foundation.h>

#import "../QuickReply/MFInProcessConversationRegistry.h"
#import "../QuickReply/MFQuickReplyDockProjectionPolicy.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyDockProjectionTests failed: %@", message);
        exit(1);
    }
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
            [NSSet setWithObject:@"native-e"]
        )
    );
    MFAssert([projected isEqualToArray:@[
        @"native-d", @"native-a", @"native-b", @"native-c"
    ]], @"legacy frequent preference must not reorder the platform-native sequence after the pin");

    projected = MFTransportHandles(
        MFQuickReplyProjectTransportDockItems(
            items,
            nil,
            [NSSet setWithObject:@"native-e"]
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
        zeroAndTieItems, nil, [NSSet set]));
    MFAssert([projected isEqualToArray:@[
        @"native-z", @"native-y", @"native-x", @"native-w"
    ]], @"activation counts must never change the platform-native order");
}

static NSData *MFStablePseudonym(uint8_t byte) {
    NSMutableData *data = [NSMutableData dataWithLength:32];
    memset(data.mutableBytes, byte, data.length);
    return data;
}

static NSDictionary<NSString *, id> *MFLiveItem(
    NSString *handle,
    NSData *pseudonym,
    uint32_t ordinal
) {
    return @{
        @"opaqueHandle": handle,
        @"stableSessionPseudonym": pseudonym,
        @"ordinal": @(ordinal)
    };
}

static void MFTestPseudonymousLiveProjection(void) {
    NSData *sessionA = MFStablePseudonym(0x11);
    NSData *sessionB = MFStablePseudonym(0x22);
    NSData *sessionC = MFStablePseudonym(0x33);
    NSData *sessionD = MFStablePseudonym(0x44);
    NSArray *items = @[
        MFLiveItem(@"native-c", sessionC, 2),
        MFLiveItem(@"native-a", sessionA, 0),
        MFLiveItem(@"native-d", sessionD, 3),
        MFLiveItem(@"native-b", sessionB, 1),
        MFLiveItem(@"duplicate-pseudonym", sessionA, 4)
    ];
    NSArray *projected = MFQuickReplyProjectPseudonymousLiveDockItems(
        items, sessionD, [NSSet setWithObject:sessionB]);
    MFAssert([[MFTransportHandles(projected) componentsJoinedByString:@","]
        isEqualToString:@"native-d,native-a,native-c"],
        @"live projection must apply blacklist, one pin, dedup and native order");

    projected = MFQuickReplyProjectPseudonymousLiveDockItems(
        items, nil, [NSSet setWithObject:sessionB]);
    MFAssert([[MFTransportHandles(projected) componentsJoinedByString:@","]
        isEqualToString:@"native-a,native-c,native-d"],
        @"unpin must restore filtered native order");

    projected = MFQuickReplyProjectPseudonymousLiveDockItems(
        items, MFStablePseudonym(0x99), [NSSet set]);
    MFAssert([[MFTransportHandles(projected) componentsJoinedByString:@","]
        isEqualToString:@"native-a,native-b,native-c,native-d"],
        @"a missing pin must not create a stale item");
}

int main(void) {
    @autoreleasepool {
        MFAssert(MFQuickReplyDockVisibleSlotCount == 5,
                 @"Dock visible slot count must remain five");
        MFAssert(MFQuickReplyDockMaximumPinnedSlotCount == 1,
                 @"projection must allow one optional pin");
        MFTestProductionTransportProjection();
        MFTestPseudonymousLiveProjection();
        NSLog(@"MFQuickReplyDockProjectionTests passed");
    }
    return 0;
}
