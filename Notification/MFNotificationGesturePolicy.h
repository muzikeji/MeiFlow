#ifndef MF_NOTIFICATION_GESTURE_POLICY_H
#define MF_NOTIFICATION_GESTURE_POLICY_H
#include <stdbool.h>
// iOS 17.1.1 / 21B91 system trigger string table at 0x1e1ad2908:
// 1 long press, 2 force touch, 3 view button, 4 single tap, 5 raise,
// 6 pull down, 7 automatic. SB's expansion handler does not classify by stage.
static inline bool MFNotificationTriggerIsPullDown(long trigger) { return trigger == 6; }
#endif
