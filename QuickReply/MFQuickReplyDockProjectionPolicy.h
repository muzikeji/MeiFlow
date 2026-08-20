#import <Foundation/Foundation.h>

#import "MFInProcessConversationRegistry.h"

NS_ASSUME_NONNULL_BEGIN

FOUNDATION_EXPORT NSUInteger const MFQuickReplyDockVisibleSlotCount;
FOUNDATION_EXPORT NSUInteger const MFQuickReplyDockMaximumPinnedSlotCount;
FOUNDATION_EXPORT NSUInteger const MFQuickReplyDockFrequentSlotCount;

// Message activity is deliberately independent from the candidate Registry.
// A platform adapter may provide this value only after its own source has
// verified that activityAt is a conversation-level message signal.
@interface MFQuickReplyMessageActivitySignal : NSObject <NSCopying>

@property (nonatomic, copy, readonly) MFQuickReplySessionKey *key;
@property (nonatomic, copy, readonly) NSDate *activityAt;
@property (nonatomic, assign, readonly) MFQuickReplyEvidenceState
    evidenceState;

- (instancetype)init NS_UNAVAILABLE;
- (nullable instancetype)initWithKey:(MFQuickReplySessionKey *)key
                          activityAt:(NSDate *)activityAt
                       evidenceState:(MFQuickReplyEvidenceState)evidenceState
    NS_DESIGNATED_INITIALIZER;

@end

FOUNDATION_EXPORT BOOL MFQuickReplyRecordIsEligibleForDockProjection(
    MFQuickReplySessionRecord * _Nullable record
);

// Returns one globally deduplicated, linear list capped by the Registry's
// candidate maximum. There is no page state and selection is intentionally not
// an input:
//   no pin:  two highest activation counts, then message activity/fallback;
//   pin:     pinned key at index 0, then two highest activation counts, then
//            message activity/fallback.
// Equal activation counts, equal activity dates, and missing activity signals
// use firstObservedSequence followed by the value key as a deterministic
// stable order. Only Verified message-activity signals affect ordering.
// Passing a different pinnedKey replaces the old pin; because prior pin state
// is not an input, the old key immediately returns to normal ranking.
FOUNDATION_EXPORT NSArray<MFQuickReplySessionKey *> *
MFQuickReplyProjectLinearDockKeys(
    NSArray<MFQuickReplySessionRecord *> *records,
    NSArray<MFQuickReplyMessageActivitySignal *> *messageActivitySignals,
    MFQuickReplySessionKey * _Nullable pinnedKey
);

// Production SpringBoard value projection. Input order is the current complete
// native inventory order. The policy filters blacklisted handles first, emits
// one optional pin, then up to two positive highest activation counts, then
// appends the remaining native order with global handle deduplication. Equal
// positive counts use the current native input order. Selection and unread
// state are payload-only and never affect ordering.
FOUNDATION_EXPORT NSArray<NSDictionary<NSString *, id> *> *
MFQuickReplyProjectTransportDockItems(
    NSArray<NSDictionary<NSString *, id> *> *items,
    NSString * _Nullable pinnedOpaqueHandle,
    NSSet<NSString *> *blacklistedOpaqueHandles,
    BOOL frequentSessionsEnabled
);

NS_ASSUME_NONNULL_END
