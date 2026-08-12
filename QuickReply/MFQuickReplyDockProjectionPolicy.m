#import "MFQuickReplyDockProjectionPolicy.h"

NSUInteger const MFQuickReplyDockVisibleSlotCount = 5;
NSUInteger const MFQuickReplyDockMaximumPinnedSlotCount = 1;
NSUInteger const MFQuickReplyDockFrequentSlotCount = 2;

@interface MFQuickReplyMessageActivitySignal ()
@property (nonatomic, copy, readwrite) MFQuickReplySessionKey *key;
@property (nonatomic, copy, readwrite) NSDate *activityAt;
@property (nonatomic, assign, readwrite) MFQuickReplyEvidenceState
    evidenceState;
@end

@implementation MFQuickReplyMessageActivitySignal

- (nullable instancetype)initWithKey:(MFQuickReplySessionKey *)key
                          activityAt:(NSDate *)activityAt
                       evidenceState:(MFQuickReplyEvidenceState)evidenceState {
    if (key == nil || activityAt == nil) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _key = [key copy];
        _activityAt = [activityAt copy];
        _evidenceState = evidenceState;
    }
    return self;
}

- (id)copyWithZone:(NSZone *)zone {
    (void)zone;
    return self;
}

@end

BOOL MFQuickReplyRecordIsEligibleForDockProjection(
    MFQuickReplySessionRecord *record
) {
    return record != nil &&
        record.dockEligibilityEvidenceState ==
            MFQuickReplyEvidenceStateVerified &&
        record.dockEligibility == MFQuickReplyDockEligibilityEligible;
}

static NSComparisonResult MFQuickReplyCompareKeys(
    MFQuickReplySessionKey *left,
    MFQuickReplySessionKey *right
) {
    NSComparisonResult result = [left.platformIdentifier
        compare:right.platformIdentifier];
    if (result != NSOrderedSame) {
        return result;
    }
    result = [left.adapterIdentifier compare:right.adapterIdentifier];
    if (result != NSOrderedSame) {
        return result;
    }
    result = [left.processGenerationIdentifier
        compare:right.processGenerationIdentifier];
    if (result != NSOrderedSame) {
        return result;
    }
    return [left.opaqueSessionToken compare:right.opaqueSessionToken];
}

static NSComparisonResult MFQuickReplyCompareStableRecords(
    MFQuickReplySessionRecord *left,
    MFQuickReplySessionRecord *right
) {
    if (left.firstObservedSequence < right.firstObservedSequence) {
        return NSOrderedAscending;
    }
    if (left.firstObservedSequence > right.firstObservedSequence) {
        return NSOrderedDescending;
    }
    return MFQuickReplyCompareKeys(left.key, right.key);
}

static NSArray<MFQuickReplySessionRecord *> *
MFQuickReplyEligibleRecordsInStableOrder(
    NSArray<MFQuickReplySessionRecord *> *records
) {
    NSMutableArray<MFQuickReplySessionRecord *> *candidates =
        [NSMutableArray arrayWithCapacity:records.count];
    for (MFQuickReplySessionRecord *record in records) {
        if (MFQuickReplyRecordIsEligibleForDockProjection(record) &&
            record.key != nil) {
            [candidates addObject:record];
        }
    }
    NSArray<MFQuickReplySessionRecord *> *sorted =
        [candidates sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplySessionRecord *left,
            MFQuickReplySessionRecord *right
        ) {
            return MFQuickReplyCompareStableRecords(left, right);
        }];
    NSMutableArray<MFQuickReplySessionRecord *> *eligible =
        [NSMutableArray arrayWithCapacity:MIN(
            sorted.count,
            MFQuickReplyMaximumRecordCount
        )];
    NSMutableSet<MFQuickReplySessionKey *> *seen = [NSMutableSet set];
    for (MFQuickReplySessionRecord *record in sorted) {
        if ([seen containsObject:record.key]) {
            continue;
        }
        [seen addObject:record.key];
        [eligible addObject:record];
        if (eligible.count == MFQuickReplyMaximumRecordCount) {
            break;
        }
    }
    return [eligible copy];
}

static NSDictionary<MFQuickReplySessionKey *, NSDate *> *
MFQuickReplyLatestVerifiedActivityByKey(
    NSArray<MFQuickReplyMessageActivitySignal *> *signals
) {
    NSMutableDictionary<MFQuickReplySessionKey *, NSDate *> *activityByKey =
        [NSMutableDictionary dictionary];
    for (MFQuickReplyMessageActivitySignal *signal in signals) {
        if (signal.evidenceState != MFQuickReplyEvidenceStateVerified ||
            signal.key == nil || signal.activityAt == nil) {
            continue;
        }
        NSDate *current = activityByKey[signal.key];
        if (current == nil || [signal.activityAt compare:current] ==
                NSOrderedDescending) {
            activityByKey[signal.key] = signal.activityAt;
        }
    }
    return [activityByKey copy];
}

static void MFQuickReplyAppendRecordIfNeeded(
    MFQuickReplySessionRecord *record,
    NSMutableArray<MFQuickReplySessionKey *> *keys,
    NSMutableSet<MFQuickReplySessionKey *> *seen
) {
    if (record == nil || record.key == nil ||
        [seen containsObject:record.key] ||
        keys.count >= MFQuickReplyMaximumRecordCount) {
        return;
    }
    [seen addObject:record.key];
    [keys addObject:record.key];
}

NSArray<MFQuickReplySessionKey *> *MFQuickReplyProjectLinearDockKeys(
    NSArray<MFQuickReplySessionRecord *> *records,
    NSArray<MFQuickReplyMessageActivitySignal *> *messageActivitySignals,
    MFQuickReplySessionKey *pinnedKey
) {
    NSArray<MFQuickReplySessionRecord *> *eligible =
        MFQuickReplyEligibleRecordsInStableOrder(records);
    NSDictionary<MFQuickReplySessionKey *, NSDate *> *activityByKey =
        MFQuickReplyLatestVerifiedActivityByKey(messageActivitySignals);
    NSMutableDictionary<MFQuickReplySessionKey *, MFQuickReplySessionRecord *>
        *recordByKey = [NSMutableDictionary dictionaryWithCapacity:
            eligible.count];
    for (MFQuickReplySessionRecord *record in eligible) {
        recordByKey[record.key] = record;
    }

    NSMutableArray<MFQuickReplySessionKey *> *keys =
        [NSMutableArray arrayWithCapacity:eligible.count];
    NSMutableSet<MFQuickReplySessionKey *> *seen = [NSMutableSet set];
    MFQuickReplySessionRecord *pinnedRecord = pinnedKey == nil ? nil :
        recordByKey[pinnedKey];
    MFQuickReplyAppendRecordIfNeeded(pinnedRecord, keys, seen);

    NSArray<MFQuickReplySessionRecord *> *frequent =
        [eligible sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplySessionRecord *left,
            MFQuickReplySessionRecord *right
        ) {
            if (left.activationCount > right.activationCount) {
                return NSOrderedAscending;
            }
            if (left.activationCount < right.activationCount) {
                return NSOrderedDescending;
            }
            return MFQuickReplyCompareStableRecords(left, right);
        }];
    NSUInteger frequentCount = 0;
    for (MFQuickReplySessionRecord *record in frequent) {
        if ([seen containsObject:record.key]) {
            continue;
        }
        MFQuickReplyAppendRecordIfNeeded(record, keys, seen);
        frequentCount += 1;
        if (frequentCount == MFQuickReplyDockFrequentSlotCount) {
            break;
        }
    }

    NSArray<MFQuickReplySessionRecord *> *remaining =
        [eligible sortedArrayUsingComparator:^NSComparisonResult(
            MFQuickReplySessionRecord *left,
            MFQuickReplySessionRecord *right
        ) {
            NSDate *leftActivity = activityByKey[left.key];
            NSDate *rightActivity = activityByKey[right.key];
            if (leftActivity != nil && rightActivity != nil) {
                NSComparisonResult activityResult =
                    [rightActivity compare:leftActivity];
                if (activityResult != NSOrderedSame) {
                    return activityResult;
                }
            } else if (leftActivity != nil) {
                return NSOrderedAscending;
            } else if (rightActivity != nil) {
                return NSOrderedDescending;
            }
            return MFQuickReplyCompareStableRecords(left, right);
        }];
    for (MFQuickReplySessionRecord *record in remaining) {
        MFQuickReplyAppendRecordIfNeeded(record, keys, seen);
    }
    return [keys copy];
}
