#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "MFRuntimeSupport.h"
#import "Barrage/MFAppRegistry.h"
#import "Barrage/MFBridgeTransport.h"
#import "Barrage/MFForegroundBarrageClient.h"
#import "Barrage/MFNotificationEvent.h"
#import "QuickReply/MFQuickReplyTransport.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"
#import "QuickReply/MFPlatformConversationGetterDiagnosticProbe.h"
#import "QuickReply/MFWeChatQuickReplyProbe.h"
#import "SmallWindow/MFKeyboardCarrierController.h"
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

static CGRect MFKeyboardPhysicalReferenceBounds;
static BOOL MFKeyboardPhysicalReferenceBoundsAvailable;
static id MFKeyboardFrameChangeObserver;
static id MFKeyboardDidChangeFrameObserver;
static id MFKeyboardDidShowObserver;
static id MFKeyboardHideObserver;
static id MFKeyboardDismissObserver;
static NSUInteger MFKeyboardScreenReferenceLogCount;
static NSUInteger MFKeyboardSceneReferenceLogCount;
static NSUInteger MFKeyboardIntersectionLogCount;

static id MFKeyboardObjectGetter(id object, NSString *selectorName) {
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
    @try {
        return sendObject(object, selector);
    } @catch (__unused NSException *exception) {
        return nil;
    }
}

static BOOL MFKeyboardExternalizationActiveForCurrentProcess(void) {
    NSDictionary<NSString *, id> *state = [MFBridgeTransport
        latestKeyboardExternalizationStateDictionary];
    return [state[@"active"] boolValue] &&
        [state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier];
}

static BOOL MFKeyboardExternalizationTargetsAnotherContext(
    UIWindowScene *windowScene
) {
    NSDictionary<NSString *, id> *state = [MFBridgeTransport
        latestKeyboardExternalizationStateDictionary];
    NSString *targetBundleIdentifier =
        [state[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? state[@"bundleIdentifier"] : @"";
    NSString *targetSceneIdentifier =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? state[@"sceneIdentifier"] : @"";
    if (![state[@"active"] boolValue] ||
        targetBundleIdentifier.length == 0 ||
        targetSceneIdentifier.length == 0) {
        return NO;
    }
    if (![targetBundleIdentifier isEqualToString:
            NSBundle.mainBundle.bundleIdentifier]) {
        return YES;
    }
    if (windowScene == nil) {
        return NO;
    }
    id workspaceScene = MFKeyboardObjectGetter(windowScene, @"_scene");
    id currentIdentifier = MFKeyboardObjectGetter(workspaceScene,
                                                   @"identifier");
    return [currentIdentifier isKindOfClass:NSString.class] &&
        [currentIdentifier length] > 0 &&
        ![currentIdentifier isEqualToString:targetSceneIdentifier];
}

static BOOL MFKeyboardExternalizationMatchesWindowScene(UIWindowScene *scene) {
    NSDictionary<NSString *, id> *state = [MFBridgeTransport
        latestKeyboardExternalizationStateDictionary];
    NSString *targetSceneIdentifier =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? state[@"sceneIdentifier"] : @"";
    if (![state[@"active"] boolValue] || targetSceneIdentifier.length == 0 ||
        ![state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier] || scene == nil) {
        return NO;
    }
    id workspaceScene = MFKeyboardObjectGetter(scene, @"_scene");
    id currentIdentifier = MFKeyboardObjectGetter(workspaceScene,
                                                   @"identifier");
    return [currentIdentifier isKindOfClass:NSString.class] &&
        [currentIdentifier isEqualToString:targetSceneIdentifier];
}

static void MFKeyboardRoundInputHostViews(UIView *rootView) {
    if (![rootView isKindOfClass:UIView.class]) {
        return;
    }
    NSMutableArray<UIView *> *queue = [NSMutableArray arrayWithObject:rootView];
    for (NSUInteger index = 0; index < queue.count && index < 96; index += 1) {
        UIView *view = queue[index];
        if ([view isKindOfClass:NSClassFromString(@"UIInputSetHostView")]) {
            view.layer.cornerRadius = 28.0;
            view.layer.masksToBounds = YES;
        }
        if (queue.count < 96) {
            [queue addObjectsFromArray:view.subviews ?: @[]];
        }
    }
}

static void MFPublishKeyboardFrameNotification(NSNotification *notification) {
    NSDictionary<NSString *, id> *state = [MFBridgeTransport
        latestKeyboardExternalizationStateDictionary];
    if (![state[@"active"] boolValue] ||
        ![state[@"bundleIdentifier"] isEqualToString:
            NSBundle.mainBundle.bundleIdentifier]) {
        return;
    }
    UIWindowScene *matchedScene = nil;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if ([scene isKindOfClass:UIWindowScene.class] &&
            MFKeyboardExternalizationMatchesWindowScene((UIWindowScene *)scene)) {
            matchedScene = (UIWindowScene *)scene;
            break;
        }
    }
    NSValue *frameValue = notification.userInfo[UIKeyboardFrameEndUserInfoKey];
    if (matchedScene == nil ||
        ![frameValue isKindOfClass:NSValue.class]) {
        return;
    }
    CGRect frame = frameValue.CGRectValue;
    BOOL visible = ![notification.name isEqualToString:
        UIKeyboardWillHideNotification] &&
        !CGRectIsEmpty(frame) &&
        CGRectGetMinY(frame) < CGRectGetMaxY(matchedScene.screen.bounds) - 1.0;
    [MFBridgeTransport publishKeyboardFrameDictionary:@{
        @"bundleIdentifier": state[@"bundleIdentifier"] ?: @"",
        @"sceneIdentifier": state[@"sceneIdentifier"] ?: @"",
        @"serverIdentifier": state[@"serverIdentifier"] ?: @"",
        @"visible": @(visible),
        @"x": @(frame.origin.x),
        @"y": @(frame.origin.y),
        @"width": @(frame.size.width),
        @"height": @(frame.size.height),
        @"duration": notification.userInfo[
            UIKeyboardAnimationDurationUserInfoKey] ?: @0,
        @"curve": notification.userInfo[
            UIKeyboardAnimationCurveUserInfoKey] ?: @0,
        @"generation": state[@"generation"] ?: @0,
        @"capturedAt": [NSDate date]
    }];
}

static void MFHandleKeyboardDismissalRequest(void) {
    NSDictionary<NSString *, id> *state = [MFBridgeTransport
        latestKeyboardExternalizationStateDictionary];
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier ?: @"";
    NSString *targetSceneIdentifier =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            state[@"sceneIdentifier"] : @"";
    if (![state[@"active"] boolValue] || bundleIdentifier.length == 0 ||
        targetSceneIdentifier.length == 0 ||
        ![state[@"bundleIdentifier"] isEqualToString:bundleIdentifier]) {
        return;
    }
    NSUInteger endedWindowCount = 0;
    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:UIWindowScene.class] ||
            !MFKeyboardExternalizationMatchesWindowScene(
                (UIWindowScene *)scene)) {
            continue;
        }
        for (UIWindow *window in ((UIWindowScene *)scene).windows) {
            if ([window endEditing:YES]) {
                endedWindowCount += 1;
            }
        }
    }
    NSLog(@"[MeiFlow] keyboard-hook route=dismiss-for-small-window-move bundle=%@ scene=%@ generation=%@ endedWindows=%lu exactTarget=1",
          bundleIdentifier,
          targetSceneIdentifier,
          state[@"generation"] ?: @0,
          (unsigned long)endedWindowCount);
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

%group MFUIKitKeyboardExternalizationHooks

%hook UITextEffectsWindow

- (CGSize)keyboardScreenReferenceSize {
    BOOL active = MFKeyboardExternalizationActiveForCurrentProcess();
    if (active && MFKeyboardPhysicalReferenceBoundsAvailable) {
        CGSize physicalSize = MFKeyboardPhysicalReferenceBounds.size;
        if (MFKeyboardScreenReferenceLogCount < 12) {
            MFKeyboardScreenReferenceLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-hook route=screen-reference-physical callOriginal=0 active=1 physicalAvailable=1 size=%@ sample=%lu",
                  NSStringFromCGSize(physicalSize),
                  (unsigned long)MFKeyboardScreenReferenceLogCount);
        }
        return physicalSize;
    }
    CGSize original = %orig;
    if (MFKeyboardScreenReferenceLogCount < 12) {
        MFKeyboardScreenReferenceLogCount += 1;
        NSLog(@"[MeiFlow] keyboard-hook route=screen-reference-original callOriginal=1 active=%d physicalAvailable=%d size=%@ sample=%lu",
              active,
              MFKeyboardPhysicalReferenceBoundsAvailable,
              NSStringFromCGSize(original),
              (unsigned long)MFKeyboardScreenReferenceLogCount);
    }
    return original;
}

%end

%hook UIWindowScene

- (CGRect)_referenceBounds {
    CGRect original = %orig;
    UIScreen *screen = self.screen ?: UIScreen.mainScreen;
    CGFloat nativeScale = screen.nativeScale;
    CGRect nativeBounds = screen.nativeBounds;
    if (nativeScale > 0.0 && !CGRectIsEmpty(nativeBounds)) {
        MFKeyboardPhysicalReferenceBounds = CGRectMake(
            nativeBounds.origin.x / nativeScale,
            nativeBounds.origin.y / nativeScale,
            nativeBounds.size.width / nativeScale,
            nativeBounds.size.height / nativeScale
        );
        MFKeyboardPhysicalReferenceBoundsAvailable = YES;
    }
    if (MFKeyboardSceneReferenceLogCount < 12) {
        MFKeyboardSceneReferenceLogCount += 1;
        NSLog(@"[MeiFlow] keyboard-hook route=scene-reference original=%@ nativeBounds=%@ nativeScale=%.3f physicalAvailable=%d physical=%@ sample=%lu",
              NSStringFromCGRect(original),
              NSStringFromCGRect(nativeBounds),
              nativeScale,
              MFKeyboardPhysicalReferenceBoundsAvailable,
              NSStringFromCGRect(MFKeyboardPhysicalReferenceBounds),
              (unsigned long)MFKeyboardSceneReferenceLogCount);
    }
    return original;
}

%end

%hook _UIRemoteKeyboards

- (CGFloat)intersectionHeightForWindowScene:(UIWindowScene *)windowScene
                    isLocalMinimumHeightOut:(BOOL *)isLocalMinimumHeightOut
                     ignoreHorizontalOffset:(BOOL)ignoreHorizontalOffset {
    CGFloat original = %orig;
    BOOL sceneMatched = MFKeyboardExternalizationMatchesWindowScene(windowScene);
    if (!sceneMatched) {
        if (MFKeyboardExternalizationTargetsAnotherContext(windowScene)) {
            if (MFKeyboardIntersectionLogCount < 12) {
                MFKeyboardIntersectionLogCount += 1;
                NSLog(@"[MeiFlow] keyboard-hook route=intersection-non-target-suppressed sceneMatched=0 original=%.3f result=0 sample=%lu",
                      original,
                      (unsigned long)MFKeyboardIntersectionLogCount);
            }
            return 0.0;
        }
        if (MFKeyboardIntersectionLogCount < 12) {
            MFKeyboardIntersectionLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-hook route=intersection-original sceneMatched=0 original=%.3f sample=%lu",
                  original,
                  (unsigned long)MFKeyboardIntersectionLogCount);
        }
        return original;
    }

    UIWindow *keyboardWindow = MFKeyboardObjectGetter(self, @"keyboardWindow");
    if ([keyboardWindow isKindOfClass:UIWindow.class]) {
        MFKeyboardRoundInputHostViews(keyboardWindow);
    }
    if (UIInterfaceOrientationIsLandscape(windowScene.interfaceOrientation)) {
        if (MFKeyboardIntersectionLogCount < 12) {
            MFKeyboardIntersectionLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-hook route=intersection-landscape sceneMatched=1 original=%.3f result=0 sample=%lu",
                  original,
                  (unsigned long)MFKeyboardIntersectionLogCount);
        }
        return 0.0;
    }
    UIWindow *keyWindow = MFKeyboardObjectGetter(windowScene, @"keyWindow");
    if (!MFKeyboardPhysicalReferenceBoundsAvailable ||
        ![keyWindow isKindOfClass:UIWindow.class]) {
        if (MFKeyboardIntersectionLogCount < 12) {
            MFKeyboardIntersectionLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-hook route=intersection-original sceneMatched=1 physicalAvailable=%d keyWindow=%d original=%.3f sample=%lu",
                  MFKeyboardPhysicalReferenceBoundsAvailable,
                  [keyWindow isKindOfClass:UIWindow.class],
                  original,
                  (unsigned long)MFKeyboardIntersectionLogCount);
        }
        return original;
    }
    CGFloat externalHeight = original +
        CGRectGetHeight(MFKeyboardPhysicalReferenceBounds) -
        CGRectGetHeight(keyWindow.frame);
    CGFloat result = MAX(0.0, externalHeight);
    if (MFKeyboardIntersectionLogCount < 12) {
        MFKeyboardIntersectionLogCount += 1;
        NSLog(@"[MeiFlow] keyboard-hook route=intersection-portrait sceneMatched=1 original=%.3f keyWindow=%@ physical=%@ result=%.3f sample=%lu",
              original,
              NSStringFromCGRect(keyWindow.frame),
              NSStringFromCGRect(MFKeyboardPhysicalReferenceBounds),
              result,
              (unsigned long)MFKeyboardIntersectionLogCount);
    }
    return result;
}

%end

%end

%group MFSpringBoardHooks

%hook BBServer

- (void)publishBulletin:(BBBulletin *)bulletin destinations:(unsigned long long)destinations {
    %orig;
    [[MFNotificationSmallWindowController sharedController]
        observePublishedBulletin:bulletin
        sectionIdentifier:bulletin.sectionID];
    MFLogBulletin(bulletin, destinations);
}

%end

%hook SBNotificationBannerDestination

- (void)notificationRequestPresenter:(id)requestPresenter
              shouldTransitionToStage:(NSInteger)stage
                            forTrigger:(NSInteger)trigger
                       completionBlock:(void (^)(BOOL))completionBlock {
    BOOL consumed = [[MFNotificationSmallWindowController sharedController]
        handleBannerTransitionForRequestPresenter:requestPresenter
                                            stage:stage
                                          trigger:trigger];
    if (!consumed) {
        %orig;
        return;
    }
    if (completionBlock != nil) {
        completionBlock(NO);
    }
}

%end

%end

%group MFSpringBoardKeyboardCarrierHooks

%hook _UIKeyboardLayerHostView

- (void)layoutSubviews {
    %orig;
    [[MFKeyboardCarrierController sharedController]
        registerKeyboardLayerHostViewCandidate:(UIView *)self];
}

- (void)didMoveToWindow {
    %orig;
    [[MFKeyboardCarrierController sharedController]
        registerKeyboardLayerHostViewCandidate:(UIView *)self];
}

%end

%end

%ctor {
    @autoreleasepool {
        if (!MFMeiFlowCurrentOperatingSystemIsSupported()) {
            NSOperatingSystemVersion version =
                NSProcessInfo.processInfo.operatingSystemVersion;
            NSLog(@"[MeiFlow] runtime-support event=process-skipped process=%@ bundle=%@ actual=%ld.%ld.%ld required=%@ failClosed=1",
                  NSProcessInfo.processInfo.processName,
                  NSBundle.mainBundle.bundleIdentifier ?: @"",
                  (long)version.majorVersion,
                  (long)version.minorVersion,
                  (long)version.patchVersion,
                  MFMeiFlowSupportedOperatingSystemVersion);
            return;
        }
        NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
        if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            if (MFShouldStartForegroundClient(bundleIdentifier)) {
                [MFForegroundBarrageClient start];
                [MFBridgeTransport
                    startKeyboardExternalizationClientForBundleIdentifier:
                        bundleIdentifier];
                %init(MFUIKitKeyboardExternalizationHooks);
                MFKeyboardFrameChangeObserver =
                    [NSNotificationCenter.defaultCenter
                        addObserverForName:UIKeyboardWillChangeFrameNotification
                                    object:nil
                                     queue:NSOperationQueue.mainQueue
                                usingBlock:^(NSNotification *notification) {
                    MFPublishKeyboardFrameNotification(notification);
                }];
                MFKeyboardDidChangeFrameObserver =
                    [NSNotificationCenter.defaultCenter
                        addObserverForName:UIKeyboardDidChangeFrameNotification
                                    object:nil
                                     queue:NSOperationQueue.mainQueue
                                usingBlock:^(NSNotification *notification) {
                    MFPublishKeyboardFrameNotification(notification);
                }];
                MFKeyboardDidShowObserver =
                    [NSNotificationCenter.defaultCenter
                        addObserverForName:UIKeyboardDidShowNotification
                                    object:nil
                                     queue:NSOperationQueue.mainQueue
                                usingBlock:^(NSNotification *notification) {
                    MFPublishKeyboardFrameNotification(notification);
                }];
                MFKeyboardHideObserver =
                    [NSNotificationCenter.defaultCenter
                        addObserverForName:UIKeyboardWillHideNotification
                                    object:nil
                                     queue:NSOperationQueue.mainQueue
                                usingBlock:^(NSNotification *notification) {
                    MFPublishKeyboardFrameNotification(notification);
                }];
                MFKeyboardDismissObserver =
                    [NSNotificationCenter.defaultCenter
                        addObserverForName:
                            MFBridgeKeyboardDismissalRequestedNotification
                                    object:MFBridgeTransport.class
                                     queue:NSOperationQueue.mainQueue
                                usingBlock:^(__unused NSNotification *note) {
                    MFHandleKeyboardDismissalRequest();
                }];
            }
            if ([bundleIdentifier isEqualToString:@"com.tencent.xin"]) {
                [[MFWeChatQuickReplyProbe sharedProbe] start];
            }
            if ([bundleIdentifier isEqualToString:@"com.tencent.mqq"] ||
                [bundleIdentifier isEqualToString:
                    @"com.ss.iphone.ugc.Aweme"]) {
                [[MFPlatformConversationGetterDiagnosticProbe sharedProbe]
                    start];
            }
            return;
        }

        MFLoadedAt = [NSDate date];
        MFTargetSectionIDs = MFMonitoredSectionIdentifiers();
        [MFBridgeTransport startServer];
        [MFQuickReplyTransport startSpringBoardServer];
        [[MFQuickSessionDockCoordinator sharedCoordinator] start];
        [[MFKeyboardCarrierController sharedController] start];
        %init(MFSpringBoardHooks);
        if (NSClassFromString(@"_UIKeyboardLayerHostView") != Nil) {
            %init(MFSpringBoardKeyboardCarrierHooks);
        }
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
