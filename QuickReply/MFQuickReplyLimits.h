#import <Foundation/Foundation.h>

// Keep the value contract in a Foundation-only header so the persistent
// value store can be tested and linked without pulling in the IPC transport.
#define MFQuickReplyAvatarByteLimit (32U * 1024U)

// This is a corruption/ABI safety ceiling, not a Dock product limit. The
// exact WeChat session manager is enumerated to its reported count and every
// visible eligible conversation is retained. Aggregate byte bounds remain
// independent so an invalid source cannot allocate unbounded IPC/store data.
#define MFQuickReplySessionCountSafetyLimit 4096U
#define MFQuickReplyAggregateAvatarByteLimit (16U * 1024U * 1024U)

// Deadlines of the one "navigate the App to a conversation" command (audit
// B36). The App settles a route within MFQuickReplyActivationSettleSeconds
// (the WeChat source route timeout and the QQ / Douyin observed activation
// deadline are the same value). SpringBoard then waits for the ACK: a Dock
// avatar tap allows settle + 1 s, a notification / barrage entry allows the
// App's ready wait (<= 1.5 s) + settle + 1.5 s. Two deadlines for one command
// is the B36 finding; unifying them at 6 s lengthens the Dock wait and is a
// device-validated change (DEVELOPMENT P5), so the values stay as they are.
#define MFQuickReplyActivationSettleSeconds 3.0
#define MFQuickReplyDockActivationTimeToLive 4.0
#define MFQuickReplyNotificationActivationTimeToLive 6.0
