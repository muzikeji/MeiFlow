#import "MFSmallWindowAdmissionController.h"
#import "MFSmallWindowService.h"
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
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowNativeSurfaceReadiness.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowSurfaceLease.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "../../Runtime/MFSystemLockState.h"
#import "MFWorkspaceHandoffTransaction.h"
#import "MFWorkspaceRouteObserver.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowComposition.h"
#import "MFSmallWindowWorker.h"
#import "MFSmallWindowWorkerExecution.h"
#import "MFLandscapeHorizontalResetRequest.h"
#import "MFSmallWindowService+Private.h"
#import "MFSmallWindowServiceInternal.h"

@interface MFSmallWindowAdmissionController ()
@property (nonatomic, weak, readwrite) MFSmallWindowService *service;
@property (nonatomic, strong, readwrite) MFSmallWindowRouter *routingComponent;
// Always nil: the controller is the root. The slice text reads it only on
// the worker branch of its root checks.
@property (nonatomic, weak) MFSmallWindowAdmissionController *router;
@end

@implementation MFSmallWindowAdmissionController

- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router {
    self = [super init];
    if (self != nil) {
        _service = service;
        _routingComponent = router;
        _pendingOpenRequests = [NSMutableArray array];
        _pendingLauncherInteractionEvents = [NSMutableArray array];
        _pendingCloseRequests = [NSMutableArray array];
    }
    return self;
}

- (MFSmallWindowRouter *)routerComponent {
    return self.routingComponent;
}

// The Router slice reads the lock-state recovery through the service's accessor name.
- (MFSmallWindowLockRecoveryController *)lockRecovery {
    return self.routingComponent.lockRecovery;
}

- (MFSmallWindowSwitcherOcclusionController *)switcherOcclusion {
    return self.routingComponent.switcherOcclusion;
}

- (MFSmallWindowService *)rootService {
    return self.service;
}

#include "MFSmallWindowService+Router.inc"

// What the slice still asks of the service.
- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error {
    return [self.service validateFloatingContractForWorker:worker expectedPresentation:presentation requireSettled:requireSettled diagnostics:diagnostics error:error];
}

- (void)finishNotificationRequestWithIdentifier:(nullable NSString *)identifier
                                        reason:(NSString *)reason
                                    superseded:(BOOL)superseded {
    [self.service finishNotificationRequestWithIdentifier:identifier reason:reason superseded:superseded];
}

- (NSString *)floatingIntentDeferralReason {
    return [self.service floatingIntentDeferralReason];
}

- (BOOL)synchronizeRecordForWorker:(MFSmallWindowService *)worker
                        presentation:(MFSmallWindowSessionPresentation)presentation {
    return [self.service synchronizeRecordForWorker:worker presentation:presentation];
}

- (void)finishNotificationConversationForWorker:(MFSmallWindowService *)worker
                              requestIdentifier:(NSString *)identifier
                                        success:(BOOL)success
                                         reason:(NSString *)reason {
    [self.service finishNotificationConversationForWorker:worker requestIdentifier:identifier success:success reason:reason];
}

- (void)reconcileKeyboardExternalizationStateForReason:(NSString *)reason {
    [self.service reconcileKeyboardExternalizationStateForReason:reason];
}

- (void)commitNotificationRequestForWorker:(MFSmallWindowService *)worker {
    [self.service commitNotificationRequestForWorker:worker];
}

- (NSString *)floatingEnvironmentDeferralReason {
    return [self.service floatingEnvironmentDeferralReason];
}

- (void)reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
            (nullable NSString *)frontmostBundleIdentifier
                                                   resolutionState:
            (MFFrontmostApplicationResolutionState)resolutionState
                                                            reason:
            (NSString *)reason {
    [self.service reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:frontmostBundleIdentifier resolutionState:resolutionState reason:reason];
}

- (void)persistRootActiveSessionIndex {
    [self.service persistRootActiveSessionIndex];
}

- (BOOL)drainPendingRoleRequest {
    return [self.service drainPendingRoleRequest];
}

- (BOOL)hasPendingSceneDestructionCleanup {
    return [self.service hasPendingSceneDestructionCleanup];
}

- (void)publishNotificationRequestOutcome:(MFSmallWindowRequestOutcome *)outcome {
    [self.service publishNotificationRequestOutcome:outcome];
}

@end
