#import <Foundation/Foundation.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>

#import "NBAppRegistry.h"
#import "NBBridgeTransport.h"
#import "NBForegroundBarrageClient.h"
#import "NBNotificationEvent.h"

static NSSet<NSString *> *NBTargetSectionIDs;
static NSDate *NBLoadedAt;

static NSString *NBSingleLine(NSString *value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }

    return [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

static BOOL NBShouldStartForegroundClient(NSString *bundleIdentifier) {
    if (bundleIdentifier.length == 0 ||
        [bundleIdentifier hasPrefix:@"com.apple."] ||
        [NSBundle.mainBundle.bundlePath.pathExtension isEqualToString:@"appex"]) {
        return NO;
    }
    return NSClassFromString(@"UIApplication") != Nil;
}

static void NBLogBulletin(BBBulletin *bulletin, unsigned long long destinations) {
    NSString *sectionID = bulletin.sectionID;
    if (![NBTargetSectionIDs containsObject:sectionID]) {
        return;
    }

    NSLog(@"[NotificationBridge] event=bulletin section=%@ destinations=%llu bulletinID=%@ publicationDate=%@",
          sectionID,
          destinations,
          NBSingleLine(bulletin.bulletinID),
          bulletin.publicationDate ?: bulletin.date);

    if (destinations == 2) {
        NSLog(@"[NotificationBridge] barrage event=skip bulletinID=%@ reason=notification-center-only destinations=%llu",
              NBSingleLine(bulletin.bulletinID),
              destinations);
        return;
    }

    NSDate *publicationDate = bulletin.publicationDate ?: bulletin.date;
    if (publicationDate != nil && [publicationDate compare:NBLoadedAt] == NSOrderedAscending) {
        NSLog(@"[NotificationBridge] barrage event=skip bulletinID=%@ reason=published-before-load publicationDate=%@ loadedAt=%@",
              NBSingleLine(bulletin.bulletinID),
              publicationDate,
              NBLoadedAt);
        return;
    }

    NSString *eventIdentifier = bulletin.bulletinID;
    if (eventIdentifier.length == 0) {
        eventIdentifier = [NSString stringWithFormat:@"%@-%@",
                                                     sectionID,
                                                     publicationDate ?: [NSDate date]];
    }

    NBNotificationEvent *event = [[NBNotificationEvent alloc]
        initWithEventIdentifier:eventIdentifier
        sectionIdentifier:sectionID
        appDisplayName:NBDisplayNameForSectionIdentifier(sectionID)
        title:bulletin.title
        message:bulletin.message
        date:publicationDate];
    [NBBridgeTransport publishEventDictionary:@{
        @"eventIdentifier": event.eventIdentifier,
        @"sectionIdentifier": event.sectionIdentifier,
        @"appDisplayName": event.appDisplayName,
        @"title": event.title,
        @"message": event.message,
        @"date": event.date
    }];
}

%group NBSpringBoardHooks

%hook BBServer

- (void)publishBulletin:(BBBulletin *)bulletin destinations:(unsigned long long)destinations {
    %orig;
    NBLogBulletin(bulletin, destinations);
}

%end

%end

%ctor {
    @autoreleasepool {
        NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            if (NBShouldStartForegroundClient(bundleIdentifier)) {
                [NBForegroundBarrageClient start];
            }
            return;
        }

        NBLoadedAt = [NSDate date];
        NBTargetSectionIDs = NBMonitoredSectionIdentifiers();
        [NBBridgeTransport startServer];
        %init(NBSpringBoardHooks);

        NSLog(@"[NotificationBridge] loaded in %@; monitoring %@",
              NSProcessInfo.processInfo.processName,
              NBTargetSectionIDs);
    }
}
