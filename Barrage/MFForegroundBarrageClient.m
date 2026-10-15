#import "MFForegroundBarrageClient.h"

#import <UIKit/UIKit.h>

#import "MFAppSceneStatePublisher.h"
#import "MFBarrageEventBridge.h"
#import "MFBarrageController.h"
#import "MFNotificationEvent.h"

static NSString *MFBridgeString(NSDictionary<NSString *, id> *dictionary,
                                NSString *key) {
    id value = dictionary[key];
    return [value isKindOfClass:NSString.class] ? value : @"";
}

static BOOL MFForegroundBarrageClientStarted;
static NSMutableArray<id> *MFForegroundBarrageObserverTokens;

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
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    @synchronized (self) {
        if (MFForegroundBarrageClientStarted) {
            return;
        }
        MFForegroundBarrageClientStarted = YES;
        MFForegroundBarrageObserverTokens = [NSMutableArray array];
    }
    [MFBarrageController sharedController].renderEligibilityHandler = ^BOOL {
        return MFHasActiveForegroundWindowScene() && [MFBarrageEventBridge clientMayRender];
    };
    [MFBarrageController sharedController].tapHandler = ^(MFNotificationEvent *event) {
        [MFBarrageEventBridge requestOpenForEventIdentifier:event.eventIdentifier
                                          sectionIdentifier:event.sectionIdentifier];
    };
    id eligibilityToken = [NSNotificationCenter.defaultCenter
        addObserverForName:MFBarrageRenderEligibilityDidChangeNotification object:nil queue:NSOperationQueue.mainQueue
        usingBlock:^(__unused NSNotification *note) {
            if (![MFBarrageEventBridge clientMayRender]) [[MFBarrageController sharedController] cancelAndClear];
        }];
    [MFForegroundBarrageObserverTokens addObject:eligibilityToken];
    [MFBarrageEventBridge
        startForegroundClientWithEligibilityHandler:^BOOL{
        return MFHasActiveForegroundWindowScene();
    } eventHandler:^(NSDictionary<NSString *,id> *eventDictionary) {
        if (!MFHasActiveForegroundWindowScene() || ![MFBarrageEventBridge clientMayRender]) {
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
        NSString *displayLine = MFBridgeString(eventDictionary, @"displayLine");
        MFNotificationEvent *event = displayLine.length > 0
            ? [[MFNotificationEvent alloc] initWithEventIdentifier:eventIdentifier
                                                 sectionIdentifier:sectionIdentifier
                                                    appDisplayName:appDisplayName
                                                       displayLine:displayLine
                                                       privateLine:MFBridgeString(eventDictionary, @"privateLine")
                                                              date:date]
            : [[MFNotificationEvent alloc] initWithEventIdentifier:eventIdentifier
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
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id willResignActiveToken =
        [center addObserverForName:UIApplicationWillResignActiveNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *notification) {
        [MFBarrageEventBridge invalidateClientRendering];
    }];
    [MFForegroundBarrageObserverTokens addObject:willResignActiveToken];
}

@end
