#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Main-thread timeline of one floating open, from the gesture's commit to the
// live hand-over (or its failure): named marks with the time since the
// commit, flushed as one log line. It attributes the main-thread time the
// commit-to-hand-over window spends in each step, which is the time the
// finger goes untracked. No content, no identity.
//
// A label starting with "landing:" is the window after the hand-over, while
// SpringBoard animates Home behind the landing card: it also watches the main
// thread (a stall of 25 ms or more becomes a "stall=<ms>" mark) and flushes
// itself after 3 s if nothing ends it.
FOUNDATION_EXPORT void MFOpenTimelineBegin(NSString *label);
FOUNDATION_EXPORT void MFOpenTimelineMark(NSString *name);
FOUNDATION_EXPORT void MFOpenTimelineFlush(NSString *reason);
FOUNDATION_EXPORT BOOL MFOpenTimelineIsActive(void);

NS_ASSUME_NONNULL_END
