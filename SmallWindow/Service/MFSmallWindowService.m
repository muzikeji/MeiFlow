#import "MFSmallWindowInterfaceOrientation.h"
#import "MFOpenTimeline.h"
#import "MFSceneSessionRuntimeProbe.h"
#import "../../Runtime/MFConstants.h"
#import "Runtime/MFCandidateIdentity.h"
#import "MFSmallWindowService.h"
#import "Runtime/MFPresentationContinuityDiagnostics.h"
#import "Runtime/MFVerboseLogging.h"
#import "Runtime/MFLiveObjects.h"
#import "Runtime/MFContentLayout.h"
#import "MFVersion.h"
#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFCameraAccessState.h"
#import "Barrage/MFBarrageEventBridge.h"
#import "Runtime/MFKeyboardStateBridge.h"
#import "QuickReply/Shared/MFPlatformQuickReplyTransport.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"
#import "QuickReply/SpringBoard/MFQuickSessionDockCoordinator.h"
#import "QuickReply/Shared/MFQuickReplyLimits.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <float.h>
#include <math.h>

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
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowBootstrapRevealPolicy.h"
#import "MFSmallWindowColdBootstrapPolicy.h"
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowLightweightGeometry.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowOpenRoutePolicy.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowNativeSurfaceReadiness.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowPresentationGeometry.h"
#import "MFSmallWindowTransitionGeometry.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowStartupRoleGeometry.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowServiceSupport.h"
#import "MFSmallWindowSurfaceLease.h"
#import "MFSmallWindowIdentityValidator.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "Runtime/MFAsyncOperationPolicy.h"
#import "../../Runtime/MFSystemLockState.h"
#import "../../Runtime/MFPreferences.h"
#import "MFWorkspaceHandoffTransaction.h"
#import "MFWorkspaceVisualHandoff.h"
#import "MFWorkspaceRouteObserver.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowComposition.h"
#import "MFSmallWindowWorker.h"
#import "MFSmallWindowWorkerExecution.h"
#import "MFLandscapeHorizontalResetRequest.h"

static CFStringRef const MFSmallWindowProductionReportKey =
    CFSTR("SmallWindowProductionReport");
static CFStringRef const MFSmallWindowProductionReportHistoryKey =
    CFSTR("SmallWindowProductionReportHistory");
static NSString * const MFSmallWindowProductionReportPath =
    @"/var/mobile/Library/Preferences/com.xcode.meiflow.production-report.plist";
static NSString * const MFSmallWindowProductionReportHistoryPath =
    @"/var/mobile/Library/Preferences/com.xcode.meiflow.production-history.plist";
static NSString * const MFSmallWindowWeChatBundleIdentifier = MF_NS(MF_BUNDLE_ID_WECHAT);
static NSString * const MFSmallWindowQQBundleIdentifier = MF_NS(MF_BUNDLE_ID_QQ);
static NSString * const MFSmallWindowDouyinBundleIdentifier =
    MF_NS(MF_BUNDLE_ID_DOUYIN);
static NSTimeInterval const
    MFRootActiveSessionIndexPersistCoalescingInterval = 0.05;

#import "MFSmallWindowService+Private.h"
#import "MFSmallWindowServiceInternal.h"

@implementation MFSmallWindowLockRecoveryWitness
@end

@implementation MFSmallWindowService

- (BOOL)isRouterFacade {
    return self.router == nil || self.workerComponent == nil;
}

- (BOOL)routerMode {
    return [self isRouterFacade];
}

- (MFSmallWindowRouter *)routingComponent {
    return [self isRouterFacade] ? self.routerComponent : self.router.routerComponent;
}

- (void)router:(MFSmallWindowRouter *)router
    workerDidBecomeReady:(MFSmallWindowWorker *)worker {
    // The legacy Service map remains a compatibility index during this
    // migration. Router owns the typed Worker table; no second Context is
    // created here.
    (void)router;
    (void)worker;
}

- (void)router:(MFSmallWindowRouter *)router
    workerDidInvalidate:(MFSmallWindowWorker *)worker
            generation:(NSUInteger)generation {
    (void)router;
    (void)generation;
    (void)worker;
}

// Audit D9: the Router's MFFullscreenShrinkTransition owns the live Full ->
// Mini interaction and the finger-tracked progress; it asks the root to begin
// the shrink of a bundle, which the Router slice admits as usual.
- (void)fullscreenShrinkTransition:(MFFullscreenShrinkTransition *)transition
      beginShrinkOfBundleIdentifier:(NSString *)bundleIdentifier
                   toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side {
    (void)transition;
    [self shrinkFullscreenBundleIdentifier:bundleIdentifier toMiniAnchorSide:side];
}

- (MFSmallWindowSessionContext *)context {
    return self.workerComponent.context;
}

- (MFIOS17SceneSessionProvider *)sessionProvider {
    return self.workerComponent.sessionProvider;
}

// Bundle-local report/presenter mutations cross the typed Worker execution
// boundary. The root façade keeps a direct fallback only for its own startup
// bookkeeping; a worker façade never mutates Context/Presenter directly.
- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    MFSmallWindowWorker *worker = self.workerComponent;
    if (worker != nil && worker.execution != nil) {
        [worker.execution recordReportEvent:event
                                    details:details
                                   terminal:terminal];
        return;
    }
    [self recordReportEventDirect:event details:details terminal:terminal];
}

- (void)replacePresenter:(MFSmallWindowShellPresenter *)presenter
              inContext:(MFSmallWindowSessionContext *)context {
    MFSmallWindowWorker *worker = self.workerComponent;
    if (worker != nil && worker.execution != nil) {
        (void)[worker.execution replacePresenter:presenter
                                       inContext:context
                                          reason:@"service-façade-forward"];
        return;
    }
    [self replacePresenterDirect:presenter inContext:context];
}

- (void)replacePresenterDirect:(MFSmallWindowShellPresenter *)presenter
                    inContext:(MFSmallWindowSessionContext *)context {
    NSAssert(NSThread.isMainThread, @"Presenter binding is main-thread-owned");
    // Bundle-local Presenter ownership is implemented by WorkerExecution. The
    // root façade reaches it through the Worker that owns `context`; a Context
    // without a registered Worker has no presenter to bind.
    MFSmallWindowWorker *typedWorker = self.workerComponent;
    if (typedWorker == nil || typedWorker.context != context) {
        typedWorker = context == nil ? nil :
            [self.routingComponent workerForBundleIdentifier:context.bundleIdentifier];
    }
    if (typedWorker == nil || typedWorker.context != context) {
        NSLog(@"[MeiFlow] small-window presenter-binding stage=rejected reason=no-owning-worker bundle=%@",
              context.bundleIdentifier ?: @"");
        return;
    }
    [typedWorker replacePresenter:presenter
                         inContext:context
                            reason:@"service-facade"];
}

// Responsibility slices remain in this translation unit so private state,
// callback order, generation gates, and system-owner transactions stay unchanged.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#include "MFSmallWindowService+LockRecovery.inc"
#include "MFSmallWindowService+Reporting.inc"
#include "MFSmallWindowService+Diagnostics.inc"
#include "MFSmallWindowService+Lifecycle.inc"
#include "MFSmallWindowService+OpenFailure.inc"
#include "MFSmallWindowService+NotificationOutcome.inc"
// Audit D14: the Router slice lives in MFSmallWindowAdmissionController. The
// public entry points and the slice selectors other slices call stay here as
// one-line forwarders, guarded exactly as the slice guarded them.
- (MFSmallWindowAdmissionController *)admissionController {
    return self.routingComponent.admissionController;
}

- (MFSmallWindowService *)rootService {
    return self.routerMode ? self : self.router;
}

- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source {
    if (!self.routerMode) {
        [self performOpenBundleIdentifier:bundleIdentifier fromSource:source];
        return;
    }
    [self.admissionController openBundleIdentifier:bundleIdentifier fromSource:source];
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier {
    return [self.admissionController openNotificationBundleIdentifierIfAdmissible:bundleIdentifier];
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier {
    return [self.admissionController openNotificationBundleIdentifierIfAdmissible:bundleIdentifier conversationIdentifier:conversationIdentifier];
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier
                                               goal:(MFSmallWindowRequestGoal)goal
                                     outcomeHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))outcomeHandler {
    return [self.admissionController openNotificationBundleIdentifierIfAdmissible:bundleIdentifier conversationIdentifier:conversationIdentifier goal:goal outcomeHandler:outcomeHandler];
}

- (BOOL)openBarrageBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                    conversationIdentifier:
        (NSString *)conversationIdentifier
                                      goal:(MFSmallWindowRequestGoal)goal
                            outcomeHandler:
        (void (^)(NSDictionary<NSString *, id> *snapshot))outcomeHandler {
    return [self.admissionController openBarrageBundleIdentifierIfAdmissible:bundleIdentifier conversationIdentifier:conversationIdentifier goal:goal outcomeHandler:outcomeHandler];
}

- (BOOL)admitApplicationBundleIdentifier:(NSString *)bundleIdentifier
                  conversationIdentifier:(NSString *)conversationIdentifier
                                    goal:(MFSmallWindowRequestGoal)goal
                                  source:(MFSmallWindowRequestSource)source
                          outcomeHandler:(void (^)(NSDictionary *snapshot))outcomeHandler {
    return [self.admissionController admitApplicationBundleIdentifier:bundleIdentifier conversationIdentifier:conversationIdentifier goal:goal source:source outcomeHandler:outcomeHandler];
}

- (void)supersedePendingOpenContinuationsWithReason:(NSString *)reason {
    [self.admissionController supersedePendingOpenContinuationsWithReason:reason];
}

- (NSString *)launcherIntentDeferralReason {
    return [self.admissionController launcherIntentDeferralReason];
}

- (void)capturePendingLauncherIntentForBundleIdentifier:
            (NSString *)bundleIdentifier
                                              fromSource:
            (MFSmallWindowRequestSource)source
                                          miniAnchorSide:
            (MFSmallWindowMiniAnchorSide)side
                                         anchorSideValid:
            (BOOL)anchorSideValid
                                                  reason:
            (NSString *)reason {
    [self.admissionController capturePendingLauncherIntentForBundleIdentifier:bundleIdentifier fromSource:source miniAnchorSide:side anchorSideValid:anchorSideValid reason:reason];
}

- (void)drainPendingLauncherIntentForReason:(NSString *)reason {
    [self.admissionController drainPendingLauncherIntentForReason:reason];
}

- (void)schedulePendingLauncherIntentDrainForReason:(NSString *)reason {
    [self.admissionController schedulePendingLauncherIntentDrainForReason:reason];
}

- (void)routeLauncherSelectionBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:(MFSmallWindowRequestSource)source
                                  miniAnchorSide:(MFSmallWindowMiniAnchorSide)side
                                 anchorSideValid:(BOOL)anchorSideValid
                                         attempt:(NSUInteger)attempt {
    [self.admissionController routeLauncherSelectionBundleIdentifier:bundleIdentifier fromSource:source miniAnchorSide:side anchorSideValid:anchorSideValid attempt:attempt];
}

- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side {
    [self.admissionController shrinkFullscreenBundleIdentifier:bundleIdentifier toMiniAnchorSide:side];
}

- (NSDictionary<NSString *, id> *)fullscreenShrinkPendingRequestForBundleIdentifier:
        (NSString *)bundleIdentifier anchorSide:(MFSmallWindowMiniAnchorSide)side {
    return [self.admissionController fullscreenShrinkPendingRequestForBundleIdentifier:bundleIdentifier anchorSide:side];
}

- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side {
    if (!self.routerMode) return;
    [self.admissionController routeFullscreenShrinkBundleIdentifier:bundleIdentifier anchorSide:side];
}

- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record
                      error:(NSError **)error {
    return [self.admissionController demoteRecordToMini:record error:error];
}

- (BOOL)exchangeInteractiveRecord:(MFSmallWindowSessionRecord *)interactiveRecord
                withMountedRecord:(MFSmallWindowSessionRecord *)mountedRecord
 preserveInteractivePendingAnchor:(BOOL)preserveInteractivePendingAnchor
                         error:(NSError **)error {
    return [self.admissionController exchangeInteractiveRecord:interactiveRecord withMountedRecord:mountedRecord preserveInteractivePendingAnchor:preserveInteractivePendingAnchor error:error];
}

- (void)stageNotificationConversationIdentifier:
        (NSString *)conversationIdentifier
                                         forWorker:
        (MFSmallWindowService *)worker {
    if (!self.routerMode) return;
    [self.admissionController stageNotificationConversationIdentifier:conversationIdentifier forWorker:worker];
}

- (void)attemptNotificationConversationActivationForWorker:
        (MFSmallWindowService *)worker
                                               opaqueHandle:
        (NSString *)opaqueHandle
                                                  generation:
        (NSUInteger)generation
                                                     attempt:
        (NSUInteger)attempt {
    [self.admissionController attemptNotificationConversationActivationForWorker:worker opaqueHandle:opaqueHandle generation:generation attempt:attempt];
}

- (void)scheduleNotificationConversationRetryForWorker:(MFSmallWindowService *)worker
                                           opaqueHandle:(NSString *)opaqueHandle
                                             generation:(NSUInteger)generation
                                                attempt:(NSUInteger)attempt {
    [self.admissionController scheduleNotificationConversationRetryForWorker:worker opaqueHandle:opaqueHandle generation:generation attempt:attempt];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source {
    [self.admissionController routeOpenBundleIdentifier:bundleIdentifier fromSource:source];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier {
    [self.admissionController routeOpenBundleIdentifier:bundleIdentifier fromSource:source conversationIdentifier:conversationIdentifier];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier
     notificationRequestIdentifier:(NSString *)requestIdentifier {
    [self.admissionController routeOpenBundleIdentifier:bundleIdentifier fromSource:source conversationIdentifier:conversationIdentifier notificationRequestIdentifier:requestIdentifier];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier
     notificationRequestIdentifier:(NSString *)requestIdentifier
        operationRequestIdentifier:(NSString *)operationIdentifier {
    [self.admissionController routeOpenBundleIdentifier:bundleIdentifier fromSource:source conversationIdentifier:conversationIdentifier notificationRequestIdentifier:requestIdentifier operationRequestIdentifier:operationIdentifier];
}

- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                           reason:(NSString *)reason {
    [self.admissionController finishRouterTransitionForBundleIdentifier:bundleIdentifier reason:reason];
}

- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                expectedGeneration:(NSUInteger)expectedGeneration
                                            reason:(NSString *)reason {
    if (!self.routerMode) return;
    [self.admissionController finishRouterTransitionForBundleIdentifier:bundleIdentifier expectedGeneration:expectedGeneration reason:reason];
}

- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason {
    [self.admissionController rollbackPendingOpeningDemotionWithReason:reason];
}

- (void)drainPendingRouterRequest {
    [self.admissionController drainPendingRouterRequest];
}

- (BOOL)enqueueLatestPendingOpenRequest:
        (NSDictionary<NSString *, id> *)request {
    if (!self.routerMode) return NO;
    return [self.admissionController enqueueLatestPendingOpenRequest:request];
}

- (void)enqueueCloseForRecord:(MFSmallWindowSessionRecord *)record reason:(NSString *)reason {
    if (!self.routerMode) return;
    [self.admissionController enqueueCloseForRecord:record reason:reason];
}

- (BOOL)beginNextPendingRouterClose {
    return [self.admissionController beginNextPendingRouterClose];
}

- (void)requestCloseWorker:(MFSmallWindowService *)worker
                     reason:(NSString *)reason {
    if (!self.routerMode) return;
    [self.admissionController requestCloseWorker:worker reason:reason];
}

#include "MFSmallWindowService+NativeApplication.inc"
#include "MFSmallWindowService+ExternalHandoff.inc"
#include "MFSmallWindowService+RoleContracts.inc"
#include "MFSmallWindowService+UnderlayHandoff.inc"
#include "MFSmallWindowService+OpenPipeline.inc"
#include "MFSmallWindowService+RoleInteraction.inc"
#include "MFSmallWindowService+RolePresentation.inc"
#include "MFSmallWindowService+Close.inc"
#pragma clang diagnostic pop
@end
