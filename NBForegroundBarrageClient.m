#import "NBForegroundBarrageClient.h"

#import <UIKit/UIKit.h>

#import "NBBridgeTransport.h"
#import "NBBarrageController.h"
#import "NBNotificationEvent.h"

static NSString *NBBridgeString(NSDictionary<NSString *, id> *dictionary,
                                NSString *key) {
    id value = dictionary[key];
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static BOOL NBHasActiveForegroundWindowScene(void) {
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

@implementation NBForegroundBarrageClient

+ (void)start {
    [NBBridgeTransport startClientWithEligibilityHandler:^BOOL{
        return NBHasActiveForegroundWindowScene();
    } eventHandler:^(NSDictionary<NSString *,id> *eventDictionary) {
        if (!NBHasActiveForegroundWindowScene()) {
            return;
        }

        NSString *eventIdentifier = NBBridgeString(eventDictionary, @"eventIdentifier");
        NSString *sectionIdentifier = NBBridgeString(eventDictionary, @"sectionIdentifier");
        NSString *appDisplayName = NBBridgeString(eventDictionary, @"appDisplayName");
        if (eventIdentifier.length == 0 || sectionIdentifier.length == 0) {
            return;
        }

        NSDate *date = [eventDictionary[@"date"] isKindOfClass:NSDate.class]
            ? eventDictionary[@"date"]
            : [NSDate date];
        NBNotificationEvent *event = [[NBNotificationEvent alloc]
            initWithEventIdentifier:eventIdentifier
            sectionIdentifier:sectionIdentifier
            appDisplayName:appDisplayName
            title:NBBridgeString(eventDictionary, @"title")
            message:NBBridgeString(eventDictionary, @"message")
            date:date];
        [[NBBarrageController sharedController] enqueueNotificationEvent:event];
    }];
}

@end
