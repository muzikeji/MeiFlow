#import "MFSmallWindowSessionContext.h"
#import "MFFlymeWindowShellPresenter.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"

static BOOL MFQuickReplyBundleOwnsDock(NSString *bundleIdentifier) {
    return [bundleIdentifier isEqualToString:@"com.tencent.xin"] ||
        [bundleIdentifier isEqualToString:@"com.tencent.mqq"] ||
        [bundleIdentifier isEqualToString:
            @"com.ss.iphone.ugc.Aweme"];
}

@implementation MFSmallWindowSessionContext

@synthesize presenter = _presenter;
@synthesize transitionInFlight = _transitionInFlight;

- (void)setPresenter:(MFFlymeWindowShellPresenter *)presenter {
    MFFlymeWindowShellPresenter *previousPresenter = _presenter;
    BOOL ownsQuickSessionDock =
        MFQuickReplyBundleOwnsDock(self.bundleIdentifier);
    MFQuickSessionDockCoordinator *dockCoordinator =
        [MFQuickSessionDockCoordinator coordinatorForBundleIdentifier:
            self.bundleIdentifier];
    if (ownsQuickSessionDock) {
        [dockCoordinator start];
    }
    if (ownsQuickSessionDock && previousPresenter != presenter &&
        previousPresenter != nil) {
        [dockCoordinator detachPresenterIfCurrent:previousPresenter];
    }
    _presenter = presenter;
    _presenter.quickSessionDockTransitionActive = _transitionInFlight;
    if (ownsQuickSessionDock && presenter != nil) {
        [dockCoordinator attachPresenter:presenter];
    }
}

- (void)setTransitionInFlight:(BOOL)transitionInFlight {
    _transitionInFlight = transitionInFlight;
    _presenter.quickSessionDockTransitionActive = transitionInFlight;
}

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                          openTransaction:(MFSmallWindowOpenTransaction *)openTransaction {
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [bundleIdentifier copy];
        _contextIdentifier = NSUUID.UUID.UUIDString;
        _openTransaction = openTransaction;
        _surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyPreserveCurrentApp
        );
        _surfaceLeaseBundleIdentifier = [bundleIdentifier copy];
        _workspaceOpenExceptionName = @"";
        _startupRepresentationMetadata = @{};
        _nativeOrientationInitialLayerSignature = @"";
        _nativeOrientationReplacementLayerSignature = @"";
        _nativeSurfaceEvidenceSignature = @"";
        _surfaceTimelineSamples = [NSMutableArray array];
        _activeRequestWorkspaceSourceBundleIdentifier = @"";
        _ownerResolutionLastFrontmostBundleIdentifier = @"";
        _pendingInitialPresentation =
            MFSmallWindowInitialPresentationLightweight;
        _pendingMiniAnchorSide = MFSmallWindowMiniAnchorSideRight;
        _pendingMiniAnchorSideValid = NO;
        NSString *label = [NSString stringWithFormat:
            @"com.xcode.meiflow.small-window.workspace-open.%@.%@",
            bundleIdentifier,
            _contextIdentifier];
        _workspaceOpenQueue = dispatch_queue_create(
            label.UTF8String, DISPATCH_QUEUE_SERIAL);
    }
    return self;
}

- (BOOL)matchesBundleIdentifier:(NSString *)bundleIdentifier {
    return bundleIdentifier.length > 0 &&
        [self.bundleIdentifier isEqualToString:bundleIdentifier];
}

- (MFSmallWindowSurfaceLease *)surfaceLeasePointer {
    return &_surfaceLease;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"bundleIdentifier": self.bundleIdentifier,
        @"contextIdentifier": self.contextIdentifier,
        @"callbackGeneration": @(self.callbackGeneration),
        @"transitionInFlight": @(self.isTransitionInFlight),
        @"hasCoordinator": @(self.coordinator != nil),
        @"hasPresenter": @(self.presenter != nil),
        @"hasWorkspaceFullRetainedSession":
            @(self.workspaceFullRetainedSession != nil),
        @"surfaceOwner": @(self.surfaceLease.owner),
        @"surfaceTargetOwner": @(self.surfaceLease.targetOwner),
        @"surfaceTransferPhase": @(self.surfaceLease.transferPhase),
        @"surfaceGeneration": @(self.surfaceLease.generation),
        @"underlayBundleIdentifier":
            self.activeRequestWorkspaceSourceBundleIdentifier ?: @"",
        @"activeOpenUsesWorkspaceColdLaunch": @(
            self.activeOpenUsesWorkspaceColdLaunch),
        @"workspaceActivationStartedWithExistingScene": @(
            self.workspaceActivationStartedWithExistingScene),
        @"activeOpenUsesSceneSurfaceHandoff": @(
            self.activeOpenUsesSceneSurfaceHandoff),
        @"workspaceColdLaunchRequestSource": @(
            self.workspaceColdLaunchRequestSource),
        @"workspaceColdLaunchGeneration": @(
            self.workspaceColdLaunchGeneration),
        @"workspaceColdLaunchScheduleGeneration": @(
            self.workspaceColdLaunchScheduleGeneration),
        @"workspaceColdLaunchPollIndex": @(
            self.workspaceColdLaunchPollIndex),
        @"workspaceColdLaunchStartedAt":
            self.workspaceColdLaunchStartedAt ?: [NSNull null],
        @"startupCoverObscuresWorkspace": @(
            self.startupCoverObscuresWorkspace),
        @"hasStartupUnderlayShield": @(
            self.startupUnderlayShieldView != nil),
        @"pendingInitialPresentation": @(self.pendingInitialPresentation),
        @"pendingMiniAnchorSide": @(self.pendingMiniAnchorSide),
        @"pendingMiniAnchorSideValid": @(self.pendingMiniAnchorSideValid),
        @"nativeOrientationPresenterRefreshAttempted": @(
            self.nativeOrientationPresenterRefreshAttempted),
        @"nativeOrientationPresenterRefreshInFlight": @(
            self.nativeOrientationPresenterRefreshInFlight),
        @"nativeOrientationPresenterRefreshSucceeded": @(
            self.nativeOrientationPresenterRefreshSucceeded),
        @"nativeOrientationInitialLayerSignature":
            self.nativeOrientationInitialLayerSignature ?: @"",
        @"nativeOrientationReplacementLayerSignature":
            self.nativeOrientationReplacementLayerSignature ?: @"",
        @"nativeSurfaceEvidenceSignature":
            self.nativeSurfaceEvidenceSignature ?: @"",
        @"surfaceReadinessScheduleGeneration": @(
            self.surfaceReadinessScheduleGeneration),
        @"surfaceReadinessPollIndex": @(self.surfaceReadinessPollIndex),
        @"surfaceReadinessStartedAt": self.surfaceReadinessStartedAt ?:
            [NSNull null],
        @"stagedHostGeometryReconciled": @(
            self.stagedHostGeometryReconciled)
    };
}

@end
