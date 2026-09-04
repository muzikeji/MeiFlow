#ifndef MFQQ_CALLER_STREAMING_RANGE_H
#define MFQQ_CALLER_STREAMING_RANGE_H

#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

typedef enum {
    MFQQCallerStreamingRangeUpdateNone = 0,
    MFQQCallerStreamingRangeUpdateNearestChanged,
    MFQQCallerStreamingRangeUpdateNearestAlias,
    MFQQCallerStreamingRangeUpdateNextChanged,
} MFQQCallerStreamingRangeUpdate;

typedef struct {
    uintptr_t targetAddress;
    uintptr_t nearestMethodStart;
    uintptr_t nextMethodStart;
    uintptr_t distanceFromMethodStart;
    size_t nearestAliasCount;
    bool candidateFound;
    bool rangeBounded;
} MFQQCallerStreamingRange;

void MFQQCallerStreamingRangeInit(MFQQCallerStreamingRange *range,
                                  uintptr_t targetAddress);

MFQQCallerStreamingRangeUpdate MFQQCallerStreamingRangeConsider(
    MFQQCallerStreamingRange *range,
    uintptr_t methodStart
);

#endif
