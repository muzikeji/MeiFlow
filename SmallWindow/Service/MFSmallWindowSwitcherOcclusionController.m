#import "MFSmallWindowSwitcherOcclusionController.h"
#import "MFSmallWindowOverlayState.h"
#import "MFSmallWindowInterfaceOrientation.h"
#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFCameraAccessState.h"
#import "Barrage/MFBarrageEventBridge.h"
#import "Runtime/MFKeyboardStateBridge.h"
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"
#import "QuickReply/SpringBoard/MFQuickSessionDockCoordinator.h"
#import "QuickReply/Shared/MFQuickReplyLimits.h"
#import <UIKit/UIKit.h>
#import "MFSmallWindowShellPresenter.h"
#import "MFKeyboardCarrierController.h"
#import "MFIOS17SceneSessionProvider.h"
#import "MFSceneSurfaceHandoffSessionProvider.h"
#import "MFSmallWindowInteractiveShrink.h"
#import "MFFullscreenShrinkGestureRecognizer.h"
#import "MFFullscreenShrinkTakeover.h"
#import "MFHomeGestureContinuation.h"
#import "MFExistingSceneSessionProvider.h"
#import "MFSceneSurfaceHandoffSession.h"
#import "MFSceneSurfaceColdCandidate.h"
#import "MFSceneSurfaceHandoffRegistry.h"
#import "MFSceneOwnerHandoffController.h"
#import "MFSceneOrientationAuthorityProbe.h"
#import "MFPassThroughWindow.h"
#import "MFSmallWindowCoordinator.h"
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeSurfaceReadiness.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowServiceSupport.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "MFWorkspaceHandoffTransaction.h"
#import "MFWorkspaceRouteObserver.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowComposition.h"
#import "MFSmallWindowWorker.h"
#import "MFSmallWindowWorkerExecution.h"
#import "MFLandscapeHorizontalResetRequest.h"
#import "MFSmallWindowService+Private.h"
#import "MFSmallWindowServiceInternal.h"

@interface MFSmallWindowSwitcherOcclusionController ()
@property (nonatomic, weak, readwrite) MFSmallWindowService *service;
@property (nonatomic, strong, readwrite) MFSmallWindowRouter *routingComponent;
@end

@implementation MFSmallWindowSwitcherOcclusionController

- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router {
    self = [super init];
    if (self != nil) {
        _service = service;
        _routingComponent = router;
    }
    return self;
}

- (void)reconcileSwitcherVisualOcclusionForReason:(NSString *)reason
                                          occluded:(BOOL)occluded
                                             level:(CGFloat)level {
    NSAssert([NSThread isMainThread],
             @"Switcher visual occlusion must run on the main thread.");
    // The controller is the root's own; the slice's worker check is moot here.
    BOOL authorityResolved = NO;
    NSDictionary<NSString *, id> *authorityDetails = nil;
    BOOL authorityActive = MFSystemAppSwitcherIsActive(
        &authorityResolved, &authorityDetails);
    [[MFKeyboardCarrierController sharedController]
        setSystemSwitcherVisuallyOccluded:occluded
                                    reason:reason ?: @""];
    [self.routingComponent.launcherController setSystemSwitcherVisuallyOccluded:occluded
                                                        reason:reason ?: @""];
    NSUInteger presenterCount = 0;
    NSUInteger appliedCount = 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *presenters =
        [NSMutableArray array];
    for (MFSmallWindowService *worker in
            [self.routingComponent.bundleSessionsSnapshot copy]) {
        MFSmallWindowShellPresenter *presenter = worker.context.presenter;
        if (presenter == nil) {
            continue;
        }
        presenterCount += 1;
        NSDictionary<NSString *, id> *before =
            [presenter diagnosticSnapshot];
        [presenter setSystemSwitcherVisuallyOccluded:occluded
                                              reason:reason ?: @"unspecified"];
        NSDictionary<NSString *, id> *after =
            [presenter diagnosticSnapshot];
        BOOL applied =
            [after[@"systemSwitcherVisuallyOccluded"] boolValue] ==
                occluded &&
            [after[@"systemSwitcherOcclusionApplied"] boolValue] ==
                occluded;
        if (applied) {
            appliedCount += 1;
        }
        if (presenters.count < 2) {
            [presenters addObject:@{
                @"bundleIdentifier": worker.context.bundleIdentifier ?: @"",
                @"presenterToken": MFSmallWindowObjectToken(presenter),
                @"presentationMode":
                    before[@"presentationMode"] ?: @"",
                @"beforeOverlayAlpha": before[@"overlayAlpha"] ?: @(-1),
                @"afterOverlayAlpha": after[@"overlayAlpha"] ?: @(-1),
                @"beforeOverlayInteraction":
                    before[@"overlayInteractionEnabled"] ?: @NO,
                @"afterOverlayInteraction":
                    after[@"overlayInteractionEnabled"] ?: @NO,
                @"shellFrameBefore": before[@"shellFrame"] ?: @"",
                @"shellFrameAfter": after[@"shellFrame"] ?: @"",
                @"miniTargetIdentityBefore":
                    before[@"miniSystemTargetIdentity"] ?: @"",
                @"miniTargetIdentityAfter":
                    after[@"miniSystemTargetIdentity"] ?: @"",
                @"miniTargetGenerationBefore":
                    before[@"miniSystemTargetGeneration"] ?: @0,
                @"miniTargetGenerationAfter":
                    after[@"miniSystemTargetGeneration"] ?: @0,
                @"applied": @(applied),
                @"inputContractSatisfied":
                    after[@"inputContractSatisfied"] ?: @NO
            }];
        }
    }
    NSLog(@"[MeiFlow] small-window switcher-visual-occlusion reason=%@ "
          "occluded=%d "
          "switcherWindow=%@ switcherWindowLevel=%.3f "
          "presenters=%lu applied=%lu details=%@",
          reason ?: @"",
          occluded,
          MFSmallWindowObjectToken(self.visibleWindow),
          level,
          (unsigned long)presenterCount,
          (unsigned long)appliedCount,
          @{
              @"presenters": [presenters copy],
              @"startupPlaceholderCount": @0,
              @"authorityResolved": @(authorityResolved),
              @"authorityActive": @(authorityActive),
              @"authority": authorityDetails ?: @{}
          });
    [self.service reconcileCameraAccessScope];
    [self.service schedulePendingFloatingIntentDrain];
}

- (void)handleSystemAppSwitcherStateDidChangeNotification:
    (NSNotification *)notification {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleSystemAppSwitcherStateDidChangeNotification:
                notification];
        });
        return;
    }
    BOOL resolved = NO;
    NSDictionary<NSString *, id> *details = nil;
    BOOL semanticActive = MFSystemAppSwitcherIsActive(&resolved, &details);
    (void)semanticActive;
    BOOL exactApplicationKeyVisualEvidence =
        self.visibleWindow != nil &&
        !self.visibleWindow.hidden &&
        self.visibleWindow.alpha > 0.01 &&
        self.visibleWindow.isKeyWindow;
    // Window identity/key state is necessary but not sufficient: the same
    // retained SBMainSwitcherWindow becomes key during ordinary App launches.
    // Only a classified AppSwitcher destination may arm the visual gate.
    BOOL occluded = MFSmallWindowSwitcherVisualOcclusionAllowed(
        resolved, semanticActive, exactApplicationKeyVisualEvidence);
    self.visualOcclusionActive = occluded;
    CGFloat level = self.visibleWindow == nil ? -1.0 :
        self.visibleWindow.windowLevel;
    NSString *route = [details[@"route"] isKindOfClass:NSString.class] ?
        details[@"route"] : @"unknown";
    [self reconcileSwitcherVisualOcclusionForReason:
              [NSString stringWithFormat:
                  @"switcher-authority-%@", route]
                                             occluded:occluded
                                                level:level];
}

- (void)handleSwitcherWindowVisibilityNotification:
    (NSNotification *)notification {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleSwitcherWindowVisibilityNotification:notification];
        });
        return;
    }
    UIWindow *window = [notification.object isKindOfClass:UIWindow.class] ?
        notification.object : nil;
    if ([notification.name isEqualToString:
            UIWindowDidBecomeHiddenNotification]) {
        Class coverSheetClass = NSClassFromString(@"SBCoverSheetWindow");
        if (window != nil && coverSheetClass != Nil &&
            [window isKindOfClass:coverSheetClass]) {
            MFSystemOverlayObserveCoverSheetHidden();
        }
    }
    // CoverSheet/Control Center and keyboard windows also deliver these
    // public visibility/key notifications. Recheck deferred actions later.
    [self.service schedulePendingFloatingIntentDrain];
    if (!MFSmallWindowIsMainSwitcherWindow(window)) {
        return;
    }
    // The transition observer remains the semantic authority used by gesture
    // policy. Exact application-key state is a separate, narrower visual-only
    // signal: it suppresses MeiFlow's overlay without publishing transition
    // state or changing Environment gesture classification.
    [[MFSceneTaskLifecycleBridge sharedBridge]
        ensureSwitcherDescriptionHookForTrigger:
            @"switcher-window-notification"];
    BOOL becameVisible = [notification.name isEqualToString:
        UIWindowDidBecomeVisibleNotification];
    BOOL becameKey = [notification.name isEqualToString:
        UIWindowDidBecomeKeyNotification];
    if (becameVisible || becameKey) {
        [[MFSceneTaskLifecycleBridge sharedBridge]
            refreshProtectedSessionSnapshotsForTrigger:
                (becameVisible ? @"switcher-window-became-visible" :
                                 @"switcher-window-became-key")];
        self.visibleWindow = window;
        BOOL resolved = NO;
        NSDictionary<NSString *, id> *details = nil;
        BOOL semanticActive = MFSystemAppSwitcherIsActive(
            &resolved, &details);
        (void)semanticActive;
        BOOL exactApplicationKeyVisualEvidence =
            window.isKeyWindow && !window.hidden && window.alpha > 0.01;
        BOOL occluded = MFSmallWindowSwitcherVisualOcclusionAllowed(
            resolved, semanticActive, exactApplicationKeyVisualEvidence);
        self.visualOcclusionActive = occluded;
        NSString *visualReason = occluded ?
            @"switcher-window-semantic-app-switcher-and-application-key" :
            (exactApplicationKeyVisualEvidence ?
                @"switcher-window-key-non-switcher-transition-ignored" :
                @"switcher-window-visible-without-application-key");
        [self reconcileSwitcherVisualOcclusionForReason:visualReason
                                                 occluded:occluded
                                                     level:window.windowLevel];
        return;
    }
    BOOL resignedKey = [notification.name isEqualToString:
        UIWindowDidResignKeyNotification];
    if (resignedKey && self.visibleWindow == window) {
        self.visualOcclusionActive = NO;
        [self reconcileSwitcherVisualOcclusionForReason:
                  @"switcher-window-resigned-application-key-visual-evidence"
                                                 occluded:NO
                                                     level:window.windowLevel];
        return;
    }
    if (![notification.name isEqualToString:
            UIWindowDidBecomeHiddenNotification] ||
        (self.visibleWindow != nil &&
         self.visibleWindow != window)) {
        return;
    }
    CGFloat priorLevel = window.windowLevel;
    self.visibleWindow = nil;
    MFSystemAppSwitcherObserveSwitcherWindowHidden();
    BOOL resolved = NO;
    BOOL active = MFSystemAppSwitcherIsActive(&resolved, NULL);
    BOOL occluded = resolved && active;
    self.visualOcclusionActive = occluded;
    [self reconcileSwitcherVisualOcclusionForReason:
              @"switcher-window-hidden-negative-evidence"
                                             occluded:occluded
                                                 level:priorLevel];
}

@end
