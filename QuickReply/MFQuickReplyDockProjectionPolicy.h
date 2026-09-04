#import <Foundation/Foundation.h>

#import "MFInProcessConversationRegistry.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSUInteger const MFQuickReplyDockVisibleSlotCount;
FOUNDATION_EXPORT NSUInteger const MFQuickReplyDockMaximumPinnedSlotCount;

FOUNDATION_EXPORT BOOL MFQuickReplyRecordIsEligibleForDockProjection(
    MFQuickReplySessionRecord * _Nullable record
);

// Input order is the platform's current native conversation order. Blacklisted
// handles are removed, one optional pin is promoted to index zero, and every
// remaining item keeps its native relative order. Activity, selection and
// unread state never participate in ordering.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyProjectTransportDockItems(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSString * _Nullable pinnedOpaqueHandle,
    NSSet<NSString *> *blacklistedOpaqueHandles
);

// QQ/WeChat live-v2 projection. Stable pseudonyms join persistent preferences
// to the current snapshot while opaque handles remain current-generation only.
// Ordering follows the same one-pin-plus-native-order contract.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyProjectPseudonymousLiveDockItems(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSData * _Nullable pinnedStableSessionPseudonym,
    NSSet<NSData *> *blacklistedStableSessionPseudonyms
);

NS_ASSUME_NONNULL_END
