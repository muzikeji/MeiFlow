#import <Foundation/Foundation.h>
#import "Runtime/MFConstants.h"
#import <UIKit/UIKit.h>
#import <BulletinBoard/BBBulletin.h>
#import <BulletinBoard/BBServer.h>
#import <objc/message.h>
#import <objc/runtime.h>

#import "Runtime/MFRuntimeSupport.h"
#import "Runtime/MFFactoryReset.h"
#import "Barrage/MFBarrageEventBridge.h"
#import "Runtime/MFKeyboardClientRuntime.h"
#import "Barrage/MFForegroundBarrageClient.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"
#import "QuickReply/MFQuickReplyPlatform.h"
#import "QuickReply/MFQuickReplyRetiredData.h"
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
#import "Runtime/MFAppClientFlags.h"
#import "Runtime/MFVerboseLogging.h"
#import "Runtime/MFCameraAccessState.h"
#import "Runtime/MFExternalApplicationDiagnostics.h"
#import "Runtime/MFAppLifecycleDiagnostics.h"
#import "Runtime/MFSystemPresentationDiagnostics.h"
#import "Barrage/MFAppSceneStatePublisher.h"
#import "Barrage/MFBarrageSpringBoardPipeline.h"
#import "SmallWindow/Interaction/MFNotificationSmallWindowController.h"
#import "SmallWindow/Interaction/MFNotificationBannerDismissal.h"

static BOOL MFShouldStartForegroundClient(NSString *bundleIdentifier) {
    return MFShouldStartApplicationSceneClient(bundleIdentifier,
        NSBundle.mainBundle.bundlePath.pathExtension,NSClassFromString(@"UIApplication") != Nil) &&
        ![bundleIdentifier hasPrefix:@"com.apple."];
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
    [MFBarrageSpringBoardPipeline handlePublishedBulletin:bulletin server:self destinations:destinations];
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
    MFNotificationBannerLogTransition(self, (const void *)(intptr_t)stage,
                                      (long)trigger, consumed);
    if (!consumed) {
        %orig;
        return;
    }
    // Declining the quick-reply expansion leaves the banner resting on screen;
    // take it away so only the small window remains.
    if (completionBlock != nil) {
        completionBlock(NO);
    }
    [[MFNotificationSmallWindowController sharedController]
        dismissConsumedBannerForRequestPresenter:requestPresenter
                                     destination:self];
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
                MFAppClientFlags flags = 0;
                BOOL flagsPublished = MFAppClientFlagsRead(&flags);
                NSLog(@"[MeiFlow] app-client-flags event=read bundle=%@ published=%d flags=%u",
                      bundleIdentifier, flagsPublished, (unsigned)flags);
                [MFAppSceneStatePublisher start];
                // Development evidence (hooks, IPC pulses): only with verbose
                // diagnostics, read from the published flags (431).
                if (MFVerboseLoggingEnabled()) {
                    [MFAppLifecycleDiagnostics start];
                }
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

        // Before any App can launch against this SpringBoard (431).
        MFAppClientFlagsStartPublishing();
        [MFCameraAccessState registerSpringBoardProvider];
        [MFCameraAccessState publishEntries:@[] enabled:NO];
        [MFExternalApplicationDiagnostics installHooksIfNeeded];
        [MFBarrageSpringBoardPipeline start];
        [MFBarrageEventBridge startSpringBoardServer];
        [MFBarrageEventBridge setFullscreenEligibilityProvider:^BOOL(NSString *bundle) {
            return [[MFSmallWindowService sharedService] allowsFullscreenBarrageForBundleIdentifier:bundle];
        }];
        // A tapped barrage: the notification behind it opens its conversation in a
        // Lightweight window; the system notification action never runs.
        [MFBarrageSpringBoardPipeline setOpenHandler:^(id bulletin, NSString *sectionIdentifier, BOOL conversationGoal) {
            [[MFNotificationSmallWindowController sharedController] openBarrageBulletin:bulletin
                                                                      sectionIdentifier:sectionIdentifier
                                                                       conversationGoal:conversationGoal];
        }];
        for (NSNotificationName name in @[MFSystemMainTransitionPrepareDidObserveNotification,
                MFSystemAppSwitcherActiveStateDidChangeNotification, MFSceneStateDidChangeNotification]) {
            [NSNotificationCenter.defaultCenter addObserverForName:name object:nil queue:NSOperationQueue.mainQueue
                usingBlock:^(__unused NSNotification *note) { [MFBarrageEventBridge refreshFullscreenEligibility]; }];
        }
        // 429: delete the retired plaintext Store and per-handle Dock keys.
        MFQuickReplyRemoveRetiredSpringBoardData();
        [MFPlatformQuickReplyTransport startSpringBoardServerState];
        [[MFQuickSessionDockCoordinator sharedCoordinator] start];
        [[MFKeyboardCarrierController sharedController] start];
        %init(MFSpringBoardHooks);
        if (NSClassFromString(@"_UIKeyboardLayerHostView") != Nil) {
            %init(MFSpringBoardKeyboardCarrierHooks);
        }

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[MFSmallWindowService sharedService] start];
            [MFExternalApplicationDiagnostics setNativeRouter:[[MFNativeApplicationRouter alloc]
                initWithHost:[MFSmallWindowService sharedService]]];
            [MFExternalApplicationDiagnostics installHooksIfNeeded];
            if (MFVerboseLoggingEnabled()) {
                [MFSystemPresentationDiagnostics writeSnapshot];
            } else {
                [MFSystemPresentationDiagnostics removeSnapshot];
            }
        });

        NSLog(@"[MeiFlow] loaded in %@; monitoring %@",
              NSProcessInfo.processInfo.processName,
              MFBarrageSpringBoardPipeline.monitoredSectionIdentifiers);
    }
}
