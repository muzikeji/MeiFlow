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
    [MFBarrageEventBridge
        startForegroundClientWithEligibilityHandler:^BOOL{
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
    [MFAppSceneStatePublisher start];

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    id willResignActiveToken =
        [center addObserverForName:UIApplicationWillResignActiveNotification
                            object:nil
                             queue:NSOperationQueue.mainQueue
                        usingBlock:^(__unused NSNotification *notification) {
        [[MFBarrageController sharedController] cancelAndClear];
    }];
    [MFForegroundBarrageObserverTokens addObject:willResignActiveToken];
}

@end
