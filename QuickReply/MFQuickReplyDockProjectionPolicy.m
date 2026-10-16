#import "MFQuickReplyDockProjectionPolicy.h"

NSUInteger const MFQuickReplyDockMaximumPinnedSlotCount = 1;

// The single pinned item (if it survived filtering) moves to index zero;
// every other accepted item keeps its native relative order. The caller has
// already removed blacklisted and duplicate items, so identity comparison is
// sufficient here.
static NSArray<NSDictionary<NSString *, id> *> *MFQuickReplyPromotePinnedItem(
    NSArray<NSDictionary<NSString *, id> *> *accepted,
    NSDictionary<NSString *, id> *pinnedItem
) {
    if (pinnedItem == nil) {
        return [accepted copy];
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *result =
        [NSMutableArray arrayWithCapacity:accepted.count];
    [result addObject:pinnedItem];
    for (NSDictionary<NSString *, id> *item in accepted) {
        if (item != pinnedItem) {
            [result addObject:item];
        }
    }
    return [result copy];
}

NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyProjectPseudonymousLiveDockItems(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSData *pinnedStableSessionPseudonym,
    NSSet<NSData *> *blacklistedStableSessionPseudonyms
) {
    NSArray *input = [items isKindOfClass:NSArray.class] ? items : @[];
    NSSet<NSData *> *blacklist =
        [blacklistedStableSessionPseudonyms isKindOfClass:NSSet.class] ?
            blacklistedStableSessionPseudonyms : [NSSet set];
    NSArray<NSDictionary<NSString *, id> *> *ordered = [input
        sortedArrayUsingComparator:^NSComparisonResult(id leftValue,
                                                       id rightValue) {
        NSDictionary *left = [leftValue isKindOfClass:NSDictionary.class] ?
            leftValue : @{};
        NSDictionary *right = [rightValue isKindOfClass:NSDictionary.class] ?
            rightValue : @{};
        return [left[@"ordinal"] compare:right[@"ordinal"]];
    }];
    NSMutableArray<NSDictionary<NSString *, id> *> *accepted =
        [NSMutableArray arrayWithCapacity:ordered.count];
    NSMutableSet<NSString *> *handles = [NSMutableSet set];
    NSMutableSet<NSData *> *pseudonyms = [NSMutableSet set];
    NSDictionary<NSString *, id> *pinnedItem = nil;
    for (id value in ordered) {
        NSDictionary<NSString *, id> *item =
            [value isKindOfClass:NSDictionary.class] ? value : nil;
        NSString *handle = [item[@"opaqueHandle"]
            isKindOfClass:NSString.class] ? item[@"opaqueHandle"] : @"";
        NSData *pseudonym = [item[@"stableSessionPseudonym"]
            isKindOfClass:NSData.class] ?
                item[@"stableSessionPseudonym"] : nil;
        if (handle.length == 0 || handle.length > 128 ||
            pseudonym.length != 32 || [handles containsObject:handle] ||
            [pseudonyms containsObject:pseudonym]) {
            continue;
        }
        [handles addObject:handle];
        [pseudonyms addObject:pseudonym];
        if ([blacklist containsObject:pseudonym]) {
            continue;
        }
        [accepted addObject:item];
        if ([pseudonym isEqualToData:pinnedStableSessionPseudonym]) {
            pinnedItem = item;
        }
    }
    return MFQuickReplyPromotePinnedItem(accepted, pinnedItem);
}
