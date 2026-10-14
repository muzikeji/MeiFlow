#import "MFOpenTimeline.h"
#import <QuartzCore/QuartzCore.h>

enum { MFOpenTimelineCapacity = 48 };

static BOOL MFOpenTimelineActive;
static NSString *MFOpenTimelineLabel;
static CFTimeInterval MFOpenTimelineStartedAt;
static NSString *MFOpenTimelineNames[MFOpenTimelineCapacity];
static CFTimeInterval MFOpenTimelineTimes[MFOpenTimelineCapacity];
static NSUInteger MFOpenTimelineCount;
static dispatch_source_t MFOpenTimelineWatch;
static CFTimeInterval MFOpenTimelineWatchLastTick;
static NSUInteger MFOpenTimelineGeneration;

static CFTimeInterval const MFOpenTimelineStallThreshold = 0.025;
static CFTimeInterval const MFOpenTimelineLandingDeadline = 3.0;

static void MFOpenTimelineStopWatch(void) {
    if (MFOpenTimelineWatch != NULL) {
        dispatch_source_cancel(MFOpenTimelineWatch);
        MFOpenTimelineWatch = NULL;
    }
}

// A main-queue timer at 8 ms: whenever the main thread is busy the tick is
// late by the length of the stall.
static void MFOpenTimelineStartWatch(void) {
    MFOpenTimelineStopWatch();
    dispatch_source_t watch = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
    if (watch == NULL) return;
    NSUInteger generation = MFOpenTimelineGeneration;
    MFOpenTimelineWatchLastTick = CACurrentMediaTime();
    dispatch_source_set_timer(watch, dispatch_time(DISPATCH_TIME_NOW, 8 * NSEC_PER_MSEC), 8 * NSEC_PER_MSEC, 2 * NSEC_PER_MSEC);
    dispatch_source_set_event_handler(watch, ^{
        if (!MFOpenTimelineActive || MFOpenTimelineGeneration != generation) return;
        CFTimeInterval now = CACurrentMediaTime();
        CFTimeInterval gap = now - MFOpenTimelineWatchLastTick;
        MFOpenTimelineWatchLastTick = now;
        if (gap >= MFOpenTimelineStallThreshold) {
            MFOpenTimelineMark([NSString stringWithFormat:@"stall=%.0fms", gap * 1000.0]);
        }
        if (now - MFOpenTimelineStartedAt >= MFOpenTimelineLandingDeadline) MFOpenTimelineFlush(@"deadline");
    });
    MFOpenTimelineWatch = watch;
    dispatch_resume(watch);
}

void MFOpenTimelineBegin(NSString *label) {
    if (!NSThread.isMainThread) return;
    if (MFOpenTimelineActive) MFOpenTimelineFlush(@"superseded");
    MFOpenTimelineActive = YES;
    MFOpenTimelineGeneration += 1;
    MFOpenTimelineLabel = [label copy] ?: @"";
    MFOpenTimelineStartedAt = CACurrentMediaTime();
    MFOpenTimelineCount = 0;
    if ([MFOpenTimelineLabel hasPrefix:@"landing:"]) MFOpenTimelineStartWatch();
}

void MFOpenTimelineMark(NSString *name) {
    if (!NSThread.isMainThread || !MFOpenTimelineActive || MFOpenTimelineCount >= MFOpenTimelineCapacity) return;
    MFOpenTimelineNames[MFOpenTimelineCount] = [name copy] ?: @"";
    MFOpenTimelineTimes[MFOpenTimelineCount] = CACurrentMediaTime();
    MFOpenTimelineCount += 1;
}

BOOL MFOpenTimelineIsActive(void) {
    return MFOpenTimelineActive;
}

void MFOpenTimelineFlush(NSString *reason) {
    if (!NSThread.isMainThread || !MFOpenTimelineActive) return;
    MFOpenTimelineActive = NO;
    MFOpenTimelineStopWatch();
    CFTimeInterval end = CACurrentMediaTime();
    NSMutableString *marks = [NSMutableString string];
    NSMutableArray<NSString *> *gaps = [NSMutableArray array];
    CFTimeInterval previous = MFOpenTimelineStartedAt;
    NSString *previousName = @"commit";
    for (NSUInteger i = 0; i < MFOpenTimelineCount; i++) {
        [marks appendFormat:@"%@%@+%.0f", i == 0 ? @"" : @" ", MFOpenTimelineNames[i],
         (MFOpenTimelineTimes[i] - MFOpenTimelineStartedAt) * 1000.0];
        CFTimeInterval gap = MFOpenTimelineTimes[i] - previous;
        if (gap >= 0.004) [gaps addObject:[NSString stringWithFormat:@"%@>%@=%.0f", previousName, MFOpenTimelineNames[i], gap * 1000.0]];
        previous = MFOpenTimelineTimes[i];
        previousName = MFOpenTimelineNames[i];
    }
    NSLog(@"[MeiFlow] open-timeline label=%@ reason=%@ totalMs=%.0f marks=[%@] gapsMs=[%@]",
          MFOpenTimelineLabel ?: @"", reason ?: @"", (end - MFOpenTimelineStartedAt) * 1000.0, marks,
          [gaps componentsJoinedByString:@" "]);
    for (NSUInteger i = 0; i < MFOpenTimelineCount; i++) MFOpenTimelineNames[i] = nil;
    MFOpenTimelineCount = 0;
}
