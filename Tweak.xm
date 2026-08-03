#import <Foundation/Foundation.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#import <objc/runtime.h>
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>

#import "NBAppRegistry.h"
#import "NBBridgeTransport.h"
#import "NBForegroundBarrageClient.h"
#import "NBBarrageController.h"
#import "NBNotificationEvent.h"

static NSSet<NSString *> *NBTargetSectionIDs;
static NSString *const NBDiagnosticLogPath = @"/var/mobile/Library/NotificationBridge.log";
static NSDate *NBLoadedAt;

static NSString *NBSingleLine(NSString *value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }

    return [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

static void NBAppendDiagnostic(NSString *message) {
    if (![message isKindOfClass:NSString.class]) {
        return;
    }

    NSString *line = [NSString stringWithFormat:@"%@ %@\n",
                      [NSDate date],
                      NBSingleLine(message)];
    NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
    if (data.length == 0) {
        return;
    }

    int descriptor = open(NBDiagnosticLogPath.fileSystemRepresentation,
                          O_WRONLY | O_CREAT | O_APPEND,
                          0644);
    if (descriptor < 0) {
        return;
    }

    const uint8_t *bytes = (const uint8_t *)data.bytes;
    NSUInteger remaining = data.length;
    while (remaining > 0) {
        ssize_t written = write(descriptor, bytes, remaining);
        if (written <= 0) {
            break;
        }
        bytes += written;
        remaining -= (NSUInteger)written;
    }
    close(descriptor);
}

static NSArray<NSString *> *NBBulletinServerMethodNames(Class serverClass) {
    if (serverClass == Nil) {
        return @[];
    }

    unsigned int methodCount = 0;
    Method *methods = class_copyMethodList(serverClass, &methodCount);
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (unsigned int index = 0; index < methodCount; index++) {
        NSString *name = NSStringFromSelector(method_getName(methods[index]));
        if ([name localizedCaseInsensitiveContainsString:@"bulletin"] ||
            [name localizedCaseInsensitiveContainsString:@"publish"]) {
            [names addObject:name];
        }
    }
    free(methods);
    return [names sortedArrayUsingSelector:@selector(compare:)];
}

static void NBLogBulletin(BBBulletin *bulletin, unsigned long long destinations) {
    NSString *sectionID = bulletin.sectionID;
    if (![NBTargetSectionIDs containsObject:sectionID]) {
        return;
    }

    NSLog(@"[NotificationBridge] section=%@ destinations=%llu bulletinID=%@ publicationDate=%@ title=%@ subtitle=%@ message=%@",
          sectionID,
          destinations,
          NBSingleLine(bulletin.bulletinID),
          bulletin.publicationDate ?: bulletin.date,
          NBSingleLine(bulletin.title),
          NBSingleLine(bulletin.subtitle),
          NBSingleLine(bulletin.message));

    NBAppendDiagnostic([NSString stringWithFormat:
        @"event=bulletin section=%@ destinations=%llu bulletinID=%@ publicationDate=%@ title=%@ subtitle=%@ message=%@",
        sectionID,
        destinations,
        NBSingleLine(bulletin.bulletinID),
        bulletin.publicationDate ?: bulletin.date,
        NBSingleLine(bulletin.title),
        NBSingleLine(bulletin.subtitle),
        NBSingleLine(bulletin.message)]);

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
            [NBForegroundBarrageClient start];
            return;
        }

        NBLoadedAt = [NSDate date];
        NBTargetSectionIDs = NBMonitoredSectionIdentifiers();
        [NBBridgeTransport startServer];
        %init(NBSpringBoardHooks);

        NSLog(@"[NotificationBridge] loaded in %@; monitoring %@",
              NSProcessInfo.processInfo.processName,
              NBTargetSectionIDs);

        Class serverClass = NSClassFromString(@"BBServer");
        BOOL hasPublishMethod = class_getInstanceMethod(
            serverClass,
            @selector(publishBulletin:destinations:)
        ) != NULL;
        NBAppendDiagnostic([NSString stringWithFormat:
            @"event=loaded process=%@ pid=%d BBServer=%@ publishBulletin:destinations:=%@ methods=%@ monitoring=%@",
            NSProcessInfo.processInfo.processName,
            getpid(),
            serverClass == Nil ? @"missing" : @"present",
            hasPublishMethod ? @"present" : @"missing",
            NBBulletinServerMethodNames(serverClass),
            NBTargetSectionIDs]);

    }
}
