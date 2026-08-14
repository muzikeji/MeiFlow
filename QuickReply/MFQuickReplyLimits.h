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
