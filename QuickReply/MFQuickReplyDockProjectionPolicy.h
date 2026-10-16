#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSUInteger const MFQuickReplyDockMaximumPinnedSlotCount;

// Live-v2 projection (WeChat, QQ, Douyin). Input is ordered by the App's own
// ordinal. Items whose stable pseudonym is blacklisted are removed, one
// optional pin moves to index zero, and every other item keeps its native
// relative order; activity, selection and unread state never participate.
// Stable pseudonyms join persistent preferences to the current snapshot while
// opaque handles remain current-generation only.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyProjectPseudonymousLiveDockItems(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSData * _Nullable pinnedStableSessionPseudonym,
    NSSet<NSData *> *blacklistedStableSessionPseudonyms
);

NS_ASSUME_NONNULL_END
