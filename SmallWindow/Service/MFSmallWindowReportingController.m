#import "MFSmallWindowReportingController.h"
#import "MFVersion.h"
#import "../../Runtime/MFCandidateIdentity.h"
#import "Runtime/MFLiveObjects.h"
#import "../../Runtime/MFPreferences.h"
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
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeSurfaceReadiness.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowServiceSupport.h"
#import "MFSmallWindowSurfaceLease.h"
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

@interface MFSmallWindowReportingController ()
@property (nonatomic, weak, readwrite) MFSmallWindowService *service;
@property (nonatomic, strong, readwrite) MFSmallWindowRouter *routingComponent;
@end

// The root report keys and the persist debounce interval moved here with the
// reporting (Router command interface, third step, 2026-10-27).
static CFStringRef const MFSmallWindowProductionReportKey =
    CFSTR("SmallWindowProductionReport");
static CFStringRef const MFSmallWindowProductionReportHistoryKey =
    CFSTR("SmallWindowProductionReportHistory");
static NSTimeInterval const
    MFRootActiveSessionIndexPersistCoalescingInterval = 0.05;

@implementation MFSmallWindowReportingController

- (instancetype)initWithService:(MFSmallWindowService *)service router:(MFSmallWindowRouter *)router {
    self = [super init];
    if (self != nil) {
        _service = service;
        _routingComponent = router;
        _keyboardExternalizationFingerprint = @"";
    }
    return self;
}

// The slice reads the other root objects through the service's accessor names.
- (MFSmallWindowAdmissionController *)admissionController {
    return self.routingComponent.admissionController;
}

- (MFSmallWindowLockRecoveryController *)lockRecovery {
    return self.routingComponent.lockRecovery;
}

- (MFSmallWindowSwitcherOcclusionController *)switcherOcclusion {
    return self.routingComponent.switcherOcclusion;
}

#include "MFSmallWindowReportingController.inc"

@end
