#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

// Main-thread timeline of one floating open, from the gesture's commit to the
// live hand-over (or its failure): named marks with the time since the
// commit, flushed as one log line. It attributes the main-thread time the
// commit-to-hand-over window spends in each step, which is the time the
// finger goes untracked. No content, no identity.
FOUNDATION_EXPORT void MFOpenTimelineBegin(NSString *label);
FOUNDATION_EXPORT void MFOpenTimelineMark(NSString *name);
FOUNDATION_EXPORT void MFOpenTimelineFlush(NSString *reason);
FOUNDATION_EXPORT BOOL MFOpenTimelineIsActive(void);

NS_ASSUME_NONNULL_END
