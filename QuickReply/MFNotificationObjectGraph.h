#pragma once
#import <Foundation/Foundation.h>

// The child selectors every walk of a notification object graph follows from
// a bulletin / request / presenter object (audit R29). Three walkers share
// them: MFNotificationSectionIdentifierFromObject (section lookup, exactly
// these seven), MFResolveNotificationIdentityEnvelope (adds context and
// userInfo) and the WeChat notification identity probe (adds notification,
// context, defaultAction and userInfo). The walks themselves differ in node
// and depth caps and in container handling and stay where they are.
static inline NSArray<NSString *> *MFNotificationObjectGraphChildSelectors(void) {
    return @[
        @"notificationRequest", @"request", @"bulletin",
        @"bulletinRequest", @"notificationContent", @"content",
        @"representedObject"
    ];
}
