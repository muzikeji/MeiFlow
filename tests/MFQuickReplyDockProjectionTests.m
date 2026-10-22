#import <Foundation/Foundation.h>

#import "../QuickReply/SpringBoard/MFQuickReplyDockProjectionPolicy.h"

static void MFAssert(BOOL condition, NSString *message) {
    if (!condition) {
        NSLog(@"MFQuickReplyDockProjectionTests failed: %@", message);
        exit(1);
    }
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
        MFAssert(MFQuickReplyDockMaximumPinnedSlotCount == 1,
                 @"projection must allow one optional pin");
        MFTestPseudonymousLiveProjection();
        NSLog(@"MFQuickReplyDockProjectionTests passed");
    }
    return 0;
}
