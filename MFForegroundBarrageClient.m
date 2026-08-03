#import "MFForegroundBarrageClient.h"

#import <UIKit/UIKit.h>

#import "MFBridgeTransport.h"
#import "MFBarrageController.h"
#import "MFNotificationEvent.h"

static NSString *MFBridgeString(NSDictionary<NSString *, id> *dictionary,
                                NSString *key) {
    id value = dictionary[key];
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static BOOL MFHasActiveForegroundWindowScene(void) {
    UIApplication *application = UIApplication.sharedApplication;
    if (application.applicationState != UIApplicationStateActive) {
        return NO;
    }

    for (UIScene *scene in application.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            scene.activationState == UISceneActivationStateForegroundActive) {
            return YES;
        }
    }
    return NO;
}

@implementation MFForegroundBarrageClient

+ (void)start {
    [MFBridgeTransport startClientWithEligibilityHandler:^BOOL{
        return MFHasActiveForegroundWindowScene();
    } eventHandler:^(NSDictionary<NSString *,id> *eventDictionary) {
        if (!MFHasActiveForegroundWindowScene()) {
            return;
        }

        NSString *eventIdentifier = MFBridgeString(eventDictionary, @"eventIdentifier");
        NSString *sectionIdentifier = MFBridgeString(eventDictionary, @"sectionIdentifier");
        NSString *appDisplayName = MFBridgeString(eventDictionary, @"appDisplayName");
        if (eventIdentifier.length == 0 || sectionIdentifier.length == 0) {
            return;
        }

        NSDate *date = [eventDictionary[@"date"] isKindOfClass:NSDate.class]
            ? eventDictionary[@"date"]
            : [NSDate date];
        MFNotificationEvent *event = [[MFNotificationEvent alloc]
            initWithEventIdentifier:eventIdentifier
            sectionIdentifier:sectionIdentifier
            appDisplayName:appDisplayName
            title:MFBridgeString(eventDictionary, @"title")
            message:MFBridgeString(eventDictionary, @"message")
            date:date];
        NSDictionary<NSString *, id> *configuration =
            [eventDictionary[@"barrageConfiguration"] isKindOfClass:NSDictionary.class]
                ? eventDictionary[@"barrageConfiguration"]
                : nil;
        [[MFBarrageController sharedController] enqueueNotificationEvent:event
                                                             configuration:configuration];
    }];
}

@end
