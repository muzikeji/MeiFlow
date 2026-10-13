#import "MFOpenTimeline.h"
#import <QuartzCore/QuartzCore.h>

enum { MFOpenTimelineCapacity = 48 };

static BOOL MFOpenTimelineActive;
static NSString *MFOpenTimelineLabel;
static CFTimeInterval MFOpenTimelineStartedAt;
static NSString *MFOpenTimelineNames[MFOpenTimelineCapacity];
static CFTimeInterval MFOpenTimelineTimes[MFOpenTimelineCapacity];
static NSUInteger MFOpenTimelineCount;

void MFOpenTimelineBegin(NSString *label) {
    if (!NSThread.isMainThread) return;
    if (MFOpenTimelineActive) MFOpenTimelineFlush(@"superseded");
    MFOpenTimelineActive = YES;
    MFOpenTimelineLabel = [label copy] ?: @"";
    MFOpenTimelineStartedAt = CACurrentMediaTime();
    MFOpenTimelineCount = 0;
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
