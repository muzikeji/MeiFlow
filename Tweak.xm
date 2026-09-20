#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "Runtime/MFRuntimeSupport.h"
#import "Runtime/MFFactoryReset.h"
#import "Barrage/MFAppRegistry.h"
#import "Barrage/MFBarrageEventBridge.h"
#import "Runtime/MFKeyboardClientRuntime.h"
#import "Barrage/MFForegroundBarrageClient.h"
#import "Barrage/MFNotificationEvent.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"
#import "QuickReply/MFQuickReplyPlatform.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"
#import "QuickReply/MFQQNotificationServiceIdentityProbe.h"
#import "QuickReply/MFWeChatNotificationServiceIdentityProbe.h"
#import "QuickReply/MFPlatformQuickReplyRuntime.h"
#import "QuickReply/MFWeChatQuickReplyProbe.h"
#import "SmallWindow/Presentation/MFKeyboardCarrierController.h"
#import "SmallWindow/Service/MFSmallWindowService.h"
#import "SmallWindow/Service/MFSmallWindowEnvironment.h"
#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFAppClientPolicy.h"
#import "Runtime/MFCameraAccessState.h"
#import "Runtime/MFExternalApplicationDiagnostics.h"
#import "Runtime/MFAppLifecycleDiagnostics.h"
#import "Runtime/MFSystemPresentationDiagnostics.h"
#import "Barrage/MFAppSceneStatePublisher.h"
#import "SmallWindow/Interaction/MFNotificationSmallWindowController.h"
#import "SmallWindow/Interaction/MFNormalAppLaunchObserver.h"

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

static NSString *MFStableBulletinFallbackIdentifier(NSString *sectionID,
                                                     NSDate *date) {
    NSTimeInterval seconds = date != nil ? date.timeIntervalSince1970 :
        NSDate.date.timeIntervalSince1970;
    return [NSString stringWithFormat:@"%@-%0.0f", sectionID ?: @"",
                                      floor(seconds * 1000.0)];
}

static BOOL MFShouldStartForegroundClient(NSString *bundleIdentifier) {
    return MFShouldStartApplicationSceneClient(bundleIdentifier,
        NSBundle.mainBundle.bundlePath.pathExtension,NSClassFromString(@"UIApplication") != Nil) &&
        ![bundleIdentifier hasPrefix:@"com.apple."];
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
        eventIdentifier = MFStableBulletinFallbackIdentifier(
            sectionID, publicationDate);
    }

    MFNotificationEvent *event = [[MFNotificationEvent alloc]
        initWithEventIdentifier:eventIdentifier
        sectionIdentifier:sectionID
        appDisplayName:MFDisplayNameForSectionIdentifier(sectionID)
        title:bulletin.title
        message:bulletin.message
        date:publicationDate];
    NSDictionary<NSString *, id> *configuration = MFBarrageConfigurationSnapshot();
    [MFBarrageEventBridge publishEvent:@{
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
    return [MFKeyboardClientRuntime
        keyboardScreenReferenceSizeUsingOriginal:%orig];
}

%end

%hook UIWindowScene

- (CGRect)_referenceBounds {
    CGRect original = %orig;
    [MFKeyboardClientRuntime observeReferenceBoundsForScene:self
                                                  original:original];
    return original;
}

%end

%hook _UIRemoteKeyboards

- (CGFloat)intersectionHeightForWindowScene:(UIWindowScene *)windowScene
                    isLocalMinimumHeightOut:(BOOL *)isLocalMinimumHeightOut
                     ignoreHorizontalOffset:(BOOL)ignoreHorizontalOffset {
    return [MFKeyboardClientRuntime
        intersectionHeightForRemoteKeyboards:self
                                  windowScene:windowScene
                                     original:%orig];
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

#include "Runtime/MFSettingsIconHooks.inc"

%group MFSettingsIconHooks
%hook PSTableCell

- (instancetype)initWithStyle:(UITableViewCellStyle)style reuseIdentifier:(NSString *)reuseIdentifier specifier:(PSSpecifier *)specifier {
    PSTableCell *cell = %orig;
    MFObserveSettingsIcon(cell);
    return cell;
}

- (void)refreshCellContentsWithSpecifier:(PSSpecifier *)specifier {
    %orig;
    MFObserveSettingsIcon(self);
}

- (UIImage *)getLazyIcon {
    UIImage *image = MFSettingsImageForCell(self);
    return image ?: %orig;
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
        MFPrepareFactoryResetForProcess(bundleIdentifier ?: @"");
        if (![bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
            NSString *processName =
                NSProcessInfo.processInfo.processName ?: @"";
            NSString *bundlePathExtension =
                NSBundle.mainBundle.bundlePath.pathExtension.lowercaseString ?:
                @"";
            if (MFQQNotificationServiceProcessIdentityMatches(
                    bundleIdentifier ?: @"",
                    processName,
                    bundlePathExtension)) {
                [[MFQQNotificationServiceIdentityProbe sharedProbe]
                    installIfPossible];
                return;
            }
            if (MFWeChatNotificationServiceProcessIdentityMatches(
                    bundleIdentifier ?: @"",
                    processName,
                    bundlePathExtension)) {
                [[MFWeChatNotificationServiceIdentityProbe sharedProbe]
                    installIfPossible];
                return;
            }
            if ([bundleIdentifier isEqualToString:@"com.apple.Preferences"]) {
                %init(MFSettingsIconHooks);
                return;
            }
            if (MFShouldStartApplicationSceneClient(bundleIdentifier,bundlePathExtension,
                    NSClassFromString(@"UIApplication") != Nil)) {
                [MFAppSceneStatePublisher start];
                [MFAppLifecycleDiagnostics start];
                [MFKeyboardClientRuntime
                    startForBundleIdentifier:bundleIdentifier];
                %init(MFUIKitKeyboardExternalizationHooks);
            }
            if (MFShouldStartForegroundClient(bundleIdentifier)) {
                [MFForegroundBarrageClient start];
            }
            switch (MFQuickReplyPlatformFromBundleIdentifier(
                        bundleIdentifier)) {
                case MFQuickReplyPlatformWeChat:
                    [[MFWeChatQuickReplyProbe sharedProbe] start];
                    break;
                case MFQuickReplyPlatformQQ:
                case MFQuickReplyPlatformDouyin:
                    [[MFPlatformQuickReplyRuntime sharedRuntime] start];
                    break;
                case MFQuickReplyPlatformUnknown:
                    break;
            }
            return;
        }

        [MFCameraAccessState registerSpringBoardProvider];
        [MFCameraAccessState publishEntries:@[] enabled:NO];
        [MFExternalApplicationDiagnostics installHooksIfNeeded];
        MFLoadedAt = [NSDate date];
        MFTargetSectionIDs = MFMonitoredSectionIdentifiers();
        [MFBarrageEventBridge startSpringBoardServer];
        [MFBarrageEventBridge setFullscreenEligibilityProvider:^BOOL(NSString *bundle) {
            return [[MFSmallWindowService sharedService] allowsFullscreenBarrageForBundleIdentifier:bundle];
        }];
        for (NSNotificationName name in @[MFSystemMainTransitionPrepareDidObserveNotification,
                MFSystemAppSwitcherActiveStateDidChangeNotification, MFSceneStateDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *note) { [MFBarrageEventBridge refreshFullscreenEligibility]; }];
        }
        [MFPlatformQuickReplyTransport startSpringBoardServerState];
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
            [MFExternalApplicationDiagnostics setNativeRouter:[[MFNativeApplicationRouter alloc]
                initWithHost:[MFSmallWindowService sharedService]]];
            [MFExternalApplicationDiagnostics installHooksIfNeeded];
            [MFSystemPresentationDiagnostics writeSnapshot];
        });

        NSLog(@"[MeiFlow] loaded in %@; monitoring %@",
              NSProcessInfo.processInfo.processName,
              MFTargetSectionIDs);
    }
}
