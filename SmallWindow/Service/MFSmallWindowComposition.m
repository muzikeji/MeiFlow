#import "MFSmallWindowComposition.h"
#import "MFSmallWindowService+Composition.h"
#import "MFSmallWindowService+NotificationOpening.h"
#import "Notification/MFNotificationSmallWindowController.h"
#import "MFSmallWindowRouter.h"
#import "MFFullscreenShrinkTransition.h"
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "MFWorkspaceRouteObserver.h"
#import "MFSceneOwnerHandoffController.h"
#import "MFSceneOrientationAuthorityProbe.h"
#import "MFFullscreenShrinkGestureRecognizer.h"
#import "MFSmallWindowServiceSupport.h"
#import "../../Runtime/MFSceneStateBridge.h"
#import "../../Runtime/MFVerboseLogging.h"
#import "../../Runtime/MFSystemLockState.h"
#import "../../Runtime/MFPreferences.h"

@implementation MFSmallWindowComposition

+ (void)installForService:(MFSmallWindowService *)service {
    NSNotificationCenter *notificationCenter =
        NSNotificationCenter.defaultCenter;
    [notificationCenter addObserver:service
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeVisibleNotification
                             object:nil];
    [notificationCenter addObserver:service
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeKeyNotification
                             object:nil];
    [notificationCenter addObserver:service
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidResignKeyNotification
                             object:nil];
    [notificationCenter addObserver:service
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeHiddenNotification
                             object:nil];
    [notificationCenter addObserver:service
                           selector:@selector(
                               handleSystemAppSwitcherStateDidChangeNotification:)
                               name:
                    MFSystemAppSwitcherActiveStateDidChangeNotification
                             object:nil];
    [notificationCenter addObserver:service
                           selector:@selector(
                               handleForegroundDisplayStateDidChangeNotification:)
                               name:
                    MFSceneStateDidChangeNotification
                             object:nil];
    MFSmallWindowSynchronizePreferences();
    [notificationCenter addObserver:service selector:@selector(handleAppDiagnosticPulse:) name:MFAppDiagnosticPulseDidReceiveNotification object:nil];
    [notificationCenter addObserver:service selector:@selector(handleForegroundDisplayStateDidChangeNotification:)
        name:MFContentLayoutDidChangeNotification object:nil];
    // One lock-state observation for the dylib (audit R28): the shared
    // observer re-posts com.apple.springboard.lockstate on the main thread;
    // the launcher and the keyboard carrier observe the same notification.
    uint32_t lockRegistration = MFSystemLockStateStartObserving();
    // One preferences.changed observation for the dylib (audit D18); the
    // barrage cache and the App client flags observe the same notification.
    MFPreferencesStartObservingChanges();
    [notificationCenter addObserver:service selector:@selector(handlePreferencesDidChangeNotification:)
        name:MFPreferencesDidChangeNotification object:nil];
    [notificationCenter addObserver:service selector:@selector(handleSystemLockStateDidChangeNotification:)
        name:MFSystemLockStateDidChangeNotification object:nil];
    NSLog(@"[MeiFlow] small-window lock-state stage=registered registrationStatus=%u tokenAvailable=%d stateSemanticsApplied=0 behaviorMutated=0",
          lockRegistration, MFSystemLockStateTokenAvailable());
    [service clearLegacyReportKeys];
    // The notification module opens windows through this service (audit D3).
    [MFNotificationSmallWindowController setWindowOpener:service];
    __weak MFSmallWindowService *weakService = service;
    // Development evidence: started with verbose diagnostics, or at the first
    // front-display change after they are switched on (431).
    MFSceneOrientationAuthorityProbe *orientationAuthorityProbe =
        [MFSceneOrientationAuthorityProbe sharedProbe];
    if (MFVerboseLoggingEnabled()) {
        [orientationAuthorityProbe start];
    }
    MFVerboseLog(@"[MeiFlow] small-window evidence stage=workspace-orientation-clean-control-v180 activeWorkspaceEvidenceHooks=0 retainedOrientationTimeline=1 sceneLaunchProbeStarted=0 applicationContextBuilderStarted=0 layoutStateBuilderStarted=0 transactionFactoryStarted=0 appActivationTransactionStarted=0 launchPreparationStarted=0 workspaceCommitted=0 businessMutation=0");
    MFSceneTaskLifecycleBridge *taskBridge =
        [MFSceneTaskLifecycleBridge sharedBridge];
    taskBridge.frontDisplayDidChangeObserver = ^(id frontDisplay) {
        [weakService handleFrontDisplayDidChangeAtRoot:frontDisplay];
    };
    taskBridge.sceneDidDestroyObserver = ^(id sceneHandle, id scene) {
        [weakService handleSceneHandle:sceneHandle didDestroySceneAtRoot:scene];
    };
    [taskBridge installLifecycleHooks];
    MFWorkspaceRouteObserver *routeObserver =
        [MFWorkspaceRouteObserver sharedObserver];
    routeObserver.observerBlock = ^(
        NSDictionary<NSString *, id> *observation
    ) {
        [weakService handleWorkspaceRouteObservationAtRoot:observation];
    };
    [routeObserver installHooks];
    MFSceneOwnerHandoffController *presenterOwnerObserver =
        [MFSceneOwnerHandoffController sharedController];
    presenterOwnerObserver.observerBlock = ^(
        NSDictionary<NSString *, id> *observation
    ) {
        [weakService handleScenePresenterOwnerObservation:observation];
    };
    [presenterOwnerObserver installHook];
    NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=installed diagnostics=%@",
          [presenterOwnerObserver diagnosticSnapshot]);
    MFSmallWindowLauncherController *launcher = service.routingComponent.launcherController;
    launcher.launchHandler = ^(
        NSString *bundleIdentifier,
        MFSmallWindowRequestSource source,
        MFSmallWindowLauncherMiniAnchorSide side,
        BOOL anchorSideValid
    ) {
        MFSmallWindowMiniAnchorSide contextSide =
            side == MFSmallWindowLauncherMiniAnchorSideLeft ?
                MFSmallWindowMiniAnchorSideLeft :
                MFSmallWindowMiniAnchorSideRight;
        [weakService routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                                  fromSource:source
                                              miniAnchorSide:contextSide
                                             anchorSideValid:anchorSideValid
                                                     attempt:0];
    };
    launcher.appSelectionExpansionHandler = ^(BOOL expanded) {
        [weakService setLauncherAppSelectionExpandedForWorkers:expanded];
    };
    launcher.fullscreenShrinkIntentWillCommitHandler = ^BOOL(MFFullscreenShrinkGestureRecognizer *gesture) {
        return [weakService beginFullscreenShrinkTakeoverForGesture:gesture];
    };
    launcher.fullscreenShrinkCandidateSampleHandler = ^(MFFullscreenShrinkGestureRecognizer *gesture) {
        [weakService.routingComponent.fullscreenShrinkTransition sampleCandidateForGesture:gesture];
    };
    launcher.fullscreenShrinkProgressHandler = ^(MFFullscreenShrinkGestureRecognizer *gesture) {
        [weakService.routingComponent.fullscreenShrinkTransition handleProgressForGesture:gesture];
    };
    launcher.interactionEventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        [weakService recordLauncherInteractionEvent:event details:details];
    };
    BOOL foundVisibleSwitcherWindow = NO;
    for (UIWindow *window in MFMainSpringBoardWindowScene().windows ?: @[]) {
        if (!MFSmallWindowIsMainSwitcherWindow(window) || window.hidden ||
            window.alpha <= 0.01) {
            continue;
        }
        foundVisibleSwitcherWindow = YES;
        [service handleSwitcherWindowVisibilityNotification:
            [NSNotification notificationWithName:
                UIWindowDidBecomeVisibleNotification
                                        object:window]];
        break;
    }
    if (!foundVisibleSwitcherWindow) {
        MFSystemAppSwitcherObserveSwitcherWindowHidden();
    }
    [launcher start];
}

@end
