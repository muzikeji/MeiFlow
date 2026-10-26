#import "MFSmallWindowLockRecoveryController.h"
#import "MFSmallWindowInterfaceOrientation.h"
#import "MFOpenTimeline.h"
#import "../../Runtime/MFConstants.h"
#import "Runtime/MFCandidateIdentity.h"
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
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowOpenRoutePolicy.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowNativeSurfaceReadiness.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowServiceSupport.h"
#import "MFSmallWindowSurfaceLease.h"
#import "MFSmallWindowIdentityValidator.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "../../Runtime/MFSystemLockState.h"
#import "../../Runtime/MFPreferences.h"
#import "MFWorkspaceHandoffTransaction.h"
#import "MFWorkspaceRouteObserver.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowComposition.h"
#import "MFSmallWindowWorker.h"
#import "MFSmallWindowWorkerExecution.h"
#import "MFLandscapeHorizontalResetRequest.h"
#import "MFSmallWindowService+Private.h"
#import "MFSmallWindowServiceInternal.h"

@interface MFSmallWindowLockRecoveryController ()
@property (nonatomic, weak, readwrite) MFSmallWindowService *service;
@property (nonatomic, strong, readwrite) MFSmallWindowRouter *routingComponent;
@end

@implementation MFSmallWindowLockRecoveryController

- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router {
    self = [super init];
    if (self != nil) {
        _service = service;
        _routingComponent = router;
        _pendingWitnesses = [NSMutableArray array];
        _witnessRecordIdentifier = @"";
        _witnessSessionIdentifier = @"";
        _witnessSceneToken = @"";
        _witnessHandleToken = @"";
        _witnessProcessToken = @"";
        _witnessRole = @"";
    }
    return self;
}

// The slice reads the admission state through the service's accessor name.
- (MFSmallWindowAdmissionController *)admissionController {
    return self.routingComponent.admissionController;
}

#include "MFSmallWindowLockRecoveryController.inc"

// What the slice still asks of the service.
- (void)reconcileCameraAccessScope {
    [self.service reconcileCameraAccessScope];
}

- (void)drainPendingLauncherIntentForReason:(NSString *)reason {
    [self.service drainPendingLauncherIntentForReason:reason];
}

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

- (void)requestCloseWorker:(MFSmallWindowService *)worker
                     reason:(NSString *)reason {
    [self.service requestCloseWorker:worker reason:reason];
}

@end
