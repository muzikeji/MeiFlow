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
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"
#import "QuickReply/Shared/MFQuickReplyDockDemand.h"
#import "QuickReply/SpringBoard/MFQuickReplyRetiredData.h"
#import "QuickReply/Extension/MFQQNotificationServiceIdentity.h"
#import "QuickReply/Shared/MFWeChatNotificationServiceIdentity.h"
#import "QuickReply/App/MFPlatformQuickReplyRuntime.h"
#import "QuickReply/WeChat/MFWeChatQuickReplyEntry.h"
#import "SmallWindow/Presentation/MFKeyboardCarrierController.h"
#import "SmallWindow/Service/MFSmallWindowService.h"
#import "SmallWindow/System/MFSmallWindowEnvironment.h"
#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFAppClientPolicy.h"
#import "Runtime/MFAppClientFlags.h"
#import "Runtime/MFVerboseLogging.h"
#import "Runtime/MFCameraAccessState.h"
#import "Runtime/MFExternalApplicationRouter.h"
#import "Runtime/MFRuntimeServer.h"
#import "Runtime/MFAppLifecycleDiagnostics.h"
#import "Runtime/MFSystemPresentationDiagnostics.h"
#import "Runtime/MFAppSceneStatePublisher.h"
#import "Barrage/MFBarrageSpringBoardPipeline.h"
#import "Notification/MFNotificationSmallWindowController.h"
#import "Notification/MFNotificationBannerDismissal.h"

static BOOL MFShouldStartForegroundClient(NSString *bundleIdentifier) {
    return MFShouldStartApplicationSceneClientForBundle(bundleIdentifier,
        NSBundle.mainBundle.bundlePath.pathExtension,NSClassFromString(@"UIApplication") != Nil,
        NSBundle.mainBundle.bundlePath,NSBundle.mainBundle.infoDictionary) &&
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

// Both banner hook generations share one policy (1.0.2): log the stage; not
// consumed -> the hook forwards to the system; consumed -> decline the
// quick-reply expansion, which would leave the banner resting on screen, then
// take it away so only the small window remains. The only dismissal site.
static BOOL MFNotificationBannerConsumeTransition(id destination, id requestPresenter, NSInteger stage,
                                                  NSInteger trigger, void (^completionBlock)(BOOL)) {
    BOOL consumed = [[MFNotificationSmallWindowController sharedController]
        handleBannerTransitionForRequestPresenter:requestPresenter
                                            stage:stage
                                          trigger:trigger];
    MFNotificationBannerLogTransition(destination, (const void *)(intptr_t)stage,
                                      (long)trigger, consumed);
    if (!consumed) return NO;
    if (completionBlock != nil) {
        completionBlock(NO);
    }
    [[MFNotificationSmallWindowController sharedController]
        dismissConsumedBannerForRequestPresenter:requestPresenter
                                     destination:destination];
    return YES;
}

%hook SBNotificationBannerDestination

// iOS 17 (21B91): the pull-down decision reaches the destination as the
// request presenter's stage transition.
- (void)notificationRequestPresenter:(id)requestPresenter
              shouldTransitionToStage:(NSInteger)stage
                            forTrigger:(NSInteger)trigger
                       completionBlock:(void (^)(BOOL))completionBlock {
    if (!MFNotificationBannerConsumeTransition(self, requestPresenter, stage, trigger, completionBlock)) {
        %orig;
    }
}

// 1.0.2 (iOS 16, compat/20A380): the same decision reaches the destination as
// the long-look transition of the notification view controller
// (v40@0:8@16q24@?32); the view controller carries the notification request
// the controller reads. On iOS 17 this selector does not exist and the hook
// installs nothing.
- (void)notificationViewController:(id)viewController
    shouldFinishLongLookTransitionForTrigger:(NSInteger)trigger
                         withCompletionBlock:(void (^)(BOOL))completionBlock {
    if (!MFNotificationBannerConsumeTransition(self, viewController, 0, trigger, completionBlock)) {
        %orig;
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

// 1.0.2: iOS 16 has no trait registration, so the cell's own trait callback
// carries the appearance change there. MFRefreshSettingsIcon only touches the
// MeiFlow entry, so an extra delivery on iOS 17 is harmless.
- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    %orig;
    MFRefreshSettingsIcon(self);
}

%end
%end

// B9 (432): the three UIKit keyboard hooks serve keyboard externalization
// only. They install at launch when SpringBoard's published flags turn it on
// (or when nothing is published yet: pre-432 behavior), otherwise as soon as
// the flags notification turns it on, so an App already running can host an
// externalized keyboard at once. Switching it off leaves installed hooks
// inert: SpringBoard no longer publishes an active externalization.
static BOOL MFKeyboardExternalizationHooksInstalled;

static void MFInstallKeyboardExternalizationHooks(NSString *reason) {
    if (MFKeyboardExternalizationHooksInstalled) {
        return;
    }
    MFKeyboardExternalizationHooksInstalled = YES;
    %init(MFUIKitKeyboardExternalizationHooks);
    NSLog(@"[MeiFlow] app-client-flags event=keyboard-hooks-installed bundle=%@ reason=%@",
          NSBundle.mainBundle.bundleIdentifier ?: @"", reason);
}

static void MFAppClientFlagsDidChange(__unused CFNotificationCenterRef center, __unused void *observer,
                                      __unused CFNotificationName name, __unused const void *object,
                                      __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFAppClientFlags flags = 0;
        if (MFAppClientFlagsRead(&flags) &&
                (flags & MFAppClientFlagKeyboardExternalization) != 0) {
            MFInstallKeyboardExternalizationHooks(@"flags-changed");
        }
    });
}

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
                [[MFQQNotificationServiceIdentity sharedProbe]
                    installIfPossible];
                return;
            }
            if (MFWeChatNotificationServiceProcessIdentityMatches(
                    bundleIdentifier ?: @"",
                    processName,
                    bundlePathExtension)) {
                [[MFWeChatNotificationServiceIdentity sharedProbe]
                    installIfPossible];
                return;
            }
            if ([bundleIdentifier isEqualToString:@"com.apple.Preferences"]) {
                %init(MFSettingsIconHooks);
                return;
            }
            if (MFShouldStartApplicationSceneClientForBundle(bundleIdentifier,bundlePathExtension,
                    NSClassFromString(@"UIApplication") != Nil,
                    NSBundle.mainBundle.bundlePath,NSBundle.mainBundle.infoDictionary)) {
                MFAppClientFlags flags = 0;
                BOOL flagsPublished = MFAppClientFlagsRead(&flags);
                [MFAppSceneStatePublisher start];
                // Development evidence (hooks, IPC pulses): only with verbose
                // diagnostics, read from the published flags (431).
                if (MFVerboseLoggingEnabled()) {
                    [MFAppLifecycleDiagnostics start];
                }
                // Always: it also collapses the keyboard before a fullscreen
                // -> Mini shrink, which needs no externalization.
                [MFKeyboardClientRuntime
                    startForBundleIdentifier:bundleIdentifier];
                BOOL keyboardHooks = MFAppClientFlagsPermit(flagsPublished, flags,
                    MFAppClientFlagKeyboardExternalization);
                if (keyboardHooks) {
                    MFInstallKeyboardExternalizationHooks(@"launch");
                } else {
                    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                                                    MFAppClientFlagsDidChange,
                                                    CFSTR(MF_NOTIFY_APP_CLIENT_FLAGS), NULL,
                                                    CFNotificationSuspensionBehaviorCoalesce);
                }
                // A barrage client started later could miss the foreground
                // state it renders against: switching barrage back on applies
                // to Apps opened afterwards (432).
                BOOL barrageClient = MFShouldStartForegroundClient(bundleIdentifier) &&
                    MFAppClientFlagsPermit(flagsPublished, flags, MFAppClientFlagBarrage);
                if (barrageClient) {
                    [MFForegroundBarrageClient start];
                }
                NSLog(@"[MeiFlow] app-client-flags event=read bundle=%@ published=%d flags=%u keyboardHooks=%d barrageClient=%d",
                      bundleIdentifier, flagsPublished, (unsigned)flags, keyboardHooks, barrageClient);
            }
            switch (MFQuickReplyPlatformFromBundleIdentifier(
                        bundleIdentifier)) {
                case MFQuickReplyPlatformWeChat:
                    [[MFWeChatQuickReplyEntry sharedProbe] start];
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
        [MFExternalApplicationRouter installHooksIfNeeded];
        [MFBarrageSpringBoardPipeline start];
        [MFRuntimeServer start];
        [MFBarrageEventBridge setFullscreenEligibilityProvider:^BOOL(NSString *bundle) {
            return [[MFSmallWindowService sharedService] allowsFullscreenBarrageForBundleIdentifier:bundle];
        }];
        // B41: no eligible frontmost App, nothing to buffer or wake.
        [MFBarrageEventBridge setAudienceProvider:^BOOL {
            return [[MFSmallWindowService sharedService] frontmostApplicationAllowsFullscreenBarrage];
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
        // B39: no Dock is hosted yet; the three Apps publish on demand.
        MFQuickReplyDockDemandResetAll();
        [[MFKeyboardCarrierController sharedController] start];
        %init(MFSpringBoardHooks);
        if (NSClassFromString(@"_UIKeyboardLayerHostView") != Nil) {
            %init(MFSpringBoardKeyboardCarrierHooks);
        }

        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(2.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[MFSmallWindowService sharedService] start];
            [MFExternalApplicationRouter setNativeRouter:[[MFNativeApplicationRouter alloc]
                initWithHost:[MFSmallWindowService sharedService]]];
            [MFExternalApplicationRouter installHooksIfNeeded];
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
