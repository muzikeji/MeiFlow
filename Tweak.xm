#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "Barrage/MFAppRegistry.h"
#import "Barrage/MFBridgeTransport.h"
#import "Barrage/MFForegroundBarrageClient.h"
#import "Barrage/MFNotificationEvent.h"
#import "QuickReply/MFQuickReplyTransport.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"
#import "QuickReply/MFWeChatQuickReplyProbe.h"
#import "SmallWindow/MFSmallWindowService.h"
#import "SmallWindow/MFNotificationSmallWindowController.h"
#import "SmallWindow/MFNormalAppLaunchObserver.h"

static NSSet<NSString *> *MFTargetSectionIDs;
static NSDate *MFLoadedAt;
static CFStringRef const MFPreferencesDomain = CFSTR("com.xcode.meiflow");

static NSDictionary<NSString *, id> *MFBarrageConfigurationSnapshot(void) {
    CFPreferencesAppSynchronize(MFPreferencesDomain);
    NSArray<NSString *> *keys = @[
        @"BarrageLaneCount",
        @"BarrageSpeedMode",
        @"BarrageColorMode",
        @"BarrageHeightPercent",
        @"BarrageMaximumCharacters",
        @"BarrageMaximumWidthRatio",
        @"BarrageDisplayFormat"
    ];
    NSMutableDictionary<NSString *, id> *configuration = [NSMutableDictionary dictionary];
    for (NSString *key in keys) {
        CFPropertyListRef value = CFPreferencesCopyAppValue(
            (__bridge CFStringRef)key,
            MFPreferencesDomain
        );
        if (value == NULL) {
            continue;
        }
        id bridgedValue = CFBridgingRelease(value);
        if ([bridgedValue isKindOfClass:NSString.class] ||
            [bridgedValue isKindOfClass:NSNumber.class]) {
            configuration[key] = bridgedValue;
        }
    }
    return [configuration copy];
}

static NSString *MFSingleLine(NSString *value) {
    if (![value isKindOfClass:NSString.class]) {
        return @"";
    }

    return [[value stringByReplacingOccurrencesOfString:@"\r" withString:@" "]
        stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
}

static BOOL MFShouldStartForegroundClient(NSString *bundleIdentifier) {
    if (bundleIdentifier.length == 0 ||
        [bundleIdentifier hasPrefix:@"com.apple."] ||
        [NSBundle.mainBundle.bundlePath.pathExtension isEqualToString:@"appex"]) {
        return NO;
    }
    return NSClassFromString(@"UIApplication") != Nil;
}

static id MFNotificationObjectGetter(id object, NSString *selectorName) {
    if (object == nil || selectorName.length == 0) {
        return nil;
    }
    SEL selector = NSSelectorFromString(selectorName);
    Method method = class_getInstanceMethod([object class], selector);
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    if (types == NULL || types[0] != '@' ||
        method_getNumberOfArguments(method) != 2) {
        return nil;
    }
    id (*sendObject)(id, SEL) = (id (*)(id, SEL))(void *)objc_msgSend;
    return sendObject(object, selector);
}

static void MFAttachNotificationSmallWindowController(id controller) {
    id request = MFNotificationObjectGetter(controller, @"notificationRequest");
    NSString *sectionIdentifier = MFNotificationObjectGetter(
        request,
        @"sectionIdentifier"
    );
    UIView *lookView = MFNotificationObjectGetter(controller,
                                                  @"_lookViewIfLoaded");
    UIView *notificationView = MFNotificationObjectGetter(controller, @"view");
    if (![notificationView isKindOfClass:UIView.class]) {
        notificationView = lookView;
    }
    if (![sectionIdentifier isKindOfClass:NSString.class]) {
        sectionIdentifier = nil;
    }
    if ([notificationView isKindOfClass:UIView.class]) {
        [[MFNotificationSmallWindowController sharedController]
            attachToNotificationView:notificationView
                            lookView:[lookView isKindOfClass:UIView.class]
                                ? lookView : nil
                   sectionIdentifier:sectionIdentifier];
    }
}

static void MFLogBulletin(BBBulletin *bulletin, unsigned long long destinations) {
    NSString *sectionID = bulletin.sectionID;
    if (![MFTargetSectionIDs containsObject:sectionID]) {
        return;
    }

    NSLog(@"[MeiFlow] event=bulletin section=%@ destinations=%llu bulletinID=%@ publicationDate=%@",
          sectionID,
          destinations,
          MFSingleLine(bulletin.bulletinID),
          bulletin.publicationDate ?: bulletin.date);

    if (destinations == 2) {
        NSLog(@"[MeiFlow] barrage event=skip bulletinID=%@ reason=notification-center-only destinations=%llu",
              MFSingleLine(bulletin.bulletinID),
              destinations);
        return;
    }

    NSDate *publicationDate = bulletin.publicationDate ?: bulletin.date;
    if (publicationDate != nil && [publicationDate compare:MFLoadedAt] == NSOrderedAscending) {
        NSLog(@"[MeiFlow] barrage event=skip bulletinID=%@ reason=published-before-load publicationDate=%@ loadedAt=%@",
              MFSingleLine(bulletin.bulletinID),
              publicationDate,
              MFLoadedAt);
        return;
    }

    NSString *eventIdentifier = bulletin.bulletinID;
    if (eventIdentifier.length == 0) {
        eventIdentifier = [NSString stringWithFormat:@"%@-%@",
                                                     sectionID,
                                                     publicationDate ?: [NSDate date]];
    }

    MFNotificationEvent *event = [[MFNotificationEvent alloc]
        initWithEventIdentifier:eventIdentifier
        sectionIdentifier:sectionID
        appDisplayName:MFDisplayNameForSectionIdentifier(sectionID)
        title:bulletin.title
        message:bulletin.message
        date:publicationDate];
    NSDictionary<NSString *, id> *configuration = MFBarrageConfigurationSnapshot();
    [MFBridgeTransport publishEventDictionary:@{
        @"eventIdentifier": event.eventIdentifier,
        @"sectionIdentifier": event.sectionIdentifier,
        @"appDisplayName": event.appDisplayName,
        @"title": event.title,
        @"message": event.message,
        @"date": event.date,
        @"barrageConfiguration": configuration
    }];
}

%group MFSpringBoardHooks

%hook BBServer

- (void)publishBulletin:(BBBulletin *)bulletin destinations:(unsigned long long)destinations {
    %orig;
    MFLogBulletin(bulletin, destinations);
}

%end

%hook NCNotificationViewController

- (void)viewDidLayoutSubviews {
    %orig;
    MFAttachNotificationSmallWindowController(self);
}

%end

%end

%ctor {
    @autoreleasepool {
        NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            if (MFShouldStartForegroundClient(bundleIdentifier)) {
                [MFForegroundBarrageClient start];
            }
            if ([bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
                [[MFWeChatQuickReplyProbe sharedProbe] start];
            }
            return;
        }

        MFLoadedAt = [NSDate date];
        MFTargetSectionIDs = MFMonitoredSectionIdentifiers();
        [MFBridgeTransport startServer];
        [MFQuickReplyTransport startSpringBoardServer];
        [[MFQuickSessionDockCoordinator sharedCoordinator] start];
        %init(MFSpringBoardHooks);
        [[MFNormalAppLaunchObserver sharedObserver] start];

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[MFSmallWindowService sharedService] start];
        });

        NSLog(@"[MeiFlow] loaded in %@; monitoring %@",
              NSProcessInfo.processInfo.processName,
              MFTargetSectionIDs);
    }
}
