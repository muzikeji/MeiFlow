#include "../QuickReply/MFQQCallerStreamingRange.h"

#include <assert.h>
#include <stdint.h>
#include <stdio.h>

static void test_unsorted_nearest_alias_and_next(void) {
    MFQQCallerStreamingRange range;
    MFQQCallerStreamingRangeInit(&range, 150);

    assert(MFQQCallerStreamingRangeConsider(&range, 300) ==
        MFQQCallerStreamingRangeUpdateNextChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 100) ==
        MFQQCallerStreamingRangeUpdateNearestChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 100) ==
        MFQQCallerStreamingRangeUpdateNearestAlias);
    assert(MFQQCallerStreamingRangeConsider(&range, 125) ==
        MFQQCallerStreamingRangeUpdateNearestChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 200) ==
        MFQQCallerStreamingRangeUpdateNextChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 124) ==
        MFQQCallerStreamingRangeUpdateNone);
    assert(MFQQCallerStreamingRangeConsider(&range, 125) ==
        MFQQCallerStreamingRangeUpdateNearestAlias);

    assert(range.targetAddress == 150);
    assert(range.candidateFound);
    assert(range.rangeBounded);
    assert(range.nearestMethodStart == 125);
    assert(range.nextMethodStart == 200);
    assert(range.nearestAliasCount == 2);
    assert(range.distanceFromMethodStart == 25);
}

static void test_exact_target_and_tighter_next(void) {
    MFQQCallerStreamingRange range;
    MFQQCallerStreamingRangeInit(&range, 200);

    assert(MFQQCallerStreamingRangeConsider(&range, 100) ==
        MFQQCallerStreamingRangeUpdateNearestChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 400) ==
        MFQQCallerStreamingRangeUpdateNextChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 200) ==
        MFQQCallerStreamingRangeUpdateNearestChanged);
    assert(MFQQCallerStreamingRangeConsider(&range, 250) ==
        MFQQCallerStreamingRangeUpdateNextChanged);

    assert(range.candidateFound);
    assert(range.rangeBounded);
    assert(range.nearestMethodStart == 200);
    assert(range.nextMethodStart == 250);
    assert(range.nearestAliasCount == 1);
    assert(range.distanceFromMethodStart == 0);
}

static void test_unbounded_and_invalid_inputs_fail_closed(void) {
    MFQQCallerStreamingRange range;
    MFQQCallerStreamingRangeInit(&range, 350);
    assert(MFQQCallerStreamingRangeConsider(&range, 350) ==
        MFQQCallerStreamingRangeUpdateNearestChanged);
    assert(range.candidateFound);
    assert(!range.rangeBounded);
    assert(range.nextMethodStart == 0);

    assert(MFQQCallerStreamingRangeConsider(&range, 0) ==
        MFQQCallerStreamingRangeUpdateNone);
    assert(MFQQCallerStreamingRangeConsider(NULL, 100) ==
        MFQQCallerStreamingRangeUpdateNone);

    MFQQCallerStreamingRange empty;
    MFQQCallerStreamingRangeInit(&empty, 0);
    assert(!empty.candidateFound);
    assert(!empty.rangeBounded);
    assert(MFQQCallerStreamingRangeConsider(&empty, 100) ==
        MFQQCallerStreamingRangeUpdateNone);
}

int main(void) {
    test_unsorted_nearest_alias_and_next();
    test_exact_target_and_tighter_next();
    test_unbounded_and_invalid_inputs_fail_closed();
    puts("MFQQCallerStreamingRange tests passed");
    return 0;
}
