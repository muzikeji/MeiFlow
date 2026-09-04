#include "MFQQCallerStreamingRange.h"

#include <string.h>

void MFQQCallerStreamingRangeInit(MFQQCallerStreamingRange *range,
                                  uintptr_t targetAddress) {
    if (range == NULL) {
        return;
    }
    memset(range, 0, sizeof(*range));
    range->targetAddress = targetAddress;
}

MFQQCallerStreamingRangeUpdate MFQQCallerStreamingRangeConsider(
    MFQQCallerStreamingRange *range,
    uintptr_t methodStart
) {
    if (range == NULL || range->targetAddress == 0 || methodStart == 0) {
        return MFQQCallerStreamingRangeUpdateNone;
    }
    if (methodStart <= range->targetAddress) {
        if (!range->candidateFound ||
            methodStart > range->nearestMethodStart) {
            range->candidateFound = true;
            range->nearestMethodStart = methodStart;
            range->nearestAliasCount = 1;
            range->distanceFromMethodStart =
                range->targetAddress - methodStart;
            range->rangeBounded = range->nextMethodStart >
                range->targetAddress;
            return MFQQCallerStreamingRangeUpdateNearestChanged;
        }
        if (methodStart == range->nearestMethodStart) {
            range->nearestAliasCount += 1;
            return MFQQCallerStreamingRangeUpdateNearestAlias;
        }
        return MFQQCallerStreamingRangeUpdateNone;
    }
    if (range->nextMethodStart == 0 ||
        methodStart < range->nextMethodStart) {
        range->nextMethodStart = methodStart;
        range->rangeBounded = range->candidateFound;
        return MFQQCallerStreamingRangeUpdateNextChanged;
    }
    return MFQQCallerStreamingRangeUpdateNone;
}
