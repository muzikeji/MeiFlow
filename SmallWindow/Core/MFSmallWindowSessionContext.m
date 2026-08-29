#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowShellPresenter.h"
#import "MFStartupPlaceholderController.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"
#import "QuickReply/MFQuickReplyPlatform.h"

static BOOL MFQuickReplyBundleOwnsDock(NSString *bundleIdentifier) {
    return MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier) !=
        MFQuickReplyPlatformUnknown;
}

@implementation MFSmallWindowSessionContext

@synthesize presenter = _presenter;
@synthesize transitionInFlight = _transitionInFlight;

- (void)setPresenter:(MFSmallWindowShellPresenter *)presenter {
    MFSmallWindowShellPresenter *previousPresenter = _presenter;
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
        _activeOpenRoute = MFSmallWindowOpenRouteRejected;
        _workspaceOpenExceptionName = @"";
        _startupPlaceholderController =
            [MFStartupPlaceholderController new];
        _nativeOrientationInitialLayerSignature = @"";
        _nativeOrientationReplacementLayerSignature = @"";
        _nativeSurfaceEvidenceSignature = @"";
        _coldBootstrapReservationIdentifier = @"";
        _bootstrapHandoffReservationIdentifier = @"";
        _bootstrapUnderlayKind =
            MFSmallWindowBootstrapUnderlayKindUnresolved;
        _bootstrapUnderlayBundleIdentifier = @"";
        _bootstrapUnderlayIdentity = @{};
        _bootstrapUnderlayCompetingOwnerBundleIdentifier = @"";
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
        @"bootstrapUnderlayKind": @(self.bootstrapUnderlayKind),
        @"bootstrapUnderlayBundleIdentifier":
            self.bootstrapUnderlayBundleIdentifier ?: @"",
        @"bootstrapUnderlayScenePresent": @(
            self.bootstrapUnderlayScene != nil),
        @"bootstrapUnderlayHandlePresent": @(
            self.bootstrapUnderlayHandle != nil),
        @"bootstrapUnderlayClientProcessPresent": @(
            self.bootstrapUnderlayClientProcess != nil),
        @"bootstrapUnderlayIdentity":
            self.bootstrapUnderlayIdentity ?: @{},
        @"bootstrapUnderlayRestoreIssued": @(
            self.bootstrapUnderlayRestoreIssued),
        @"underlayWorkspaceIssuanceGate": @{
            @"present": @(self.underlayWorkspaceIssuanceGate != nil),
            @"generation": @(
                self.underlayWorkspaceIssuanceGate.generation),
            @"reservationIdentifier":
                self.underlayWorkspaceIssuanceGate
                    .reservationIdentifier ?: @"",
            @"issuanceBegan": @(
                self.underlayWorkspaceIssuanceGate.issuanceBegan),
            @"cancelled": @(
                self.underlayWorkspaceIssuanceGate.cancelled)
        },
        @"bootstrapUnderlayCompetingOwnerObserved": @(
            self.bootstrapUnderlayCompetingOwnerObserved),
        @"bootstrapUnderlayCompetingOwnerBundleIdentifier":
            self.bootstrapUnderlayCompetingOwnerBundleIdentifier ?: @"",
        @"underlayHandoffGeneration": @(
            self.underlayHandoffGeneration),
        @"activeOpenRoute": @(
            self.activeOpenRoute),
        @"activeOpenRouteName": [NSString stringWithUTF8String:
            MFSmallWindowOpenRouteName(self.activeOpenRoute)] ?: @"rejected",
        @"activeOpenUsesSceneSurfaceHandoff": @(
            self.activeOpenUsesSceneSurfaceHandoff),
        @"activeOpenUsesBootstrapHandoff": @(
            self.activeOpenUsesBootstrapHandoff),
        @"activeOpenUsesColdBootstrapHandoff": @(
            self.activeOpenUsesColdBootstrapHandoff),
        @"coldBootstrapReservationIdentifier":
            self.coldBootstrapReservationIdentifier ?: @"",
        @"coldBootstrapStartedAt":
            self.coldBootstrapStartedAt ?: [NSNull null],
        @"coldBootstrapCandidateReceived": @(
            self.coldBootstrapCandidateReceived),
        @"coldBootstrapExactIdentityBound": @(
            self.coldBootstrapExactIdentityBound),
        @"coldBootstrapWorkspaceLaunchIssued": @(
            self.coldBootstrapWorkspaceLaunchIssued),
        @"coldBootstrapIdentityResolutionAttempt": @(
            self.coldBootstrapIdentityResolutionAttempt),
        @"bootstrapHandoffGeneration": @(
            self.bootstrapHandoffGeneration),
        @"bootstrapWorkspaceIssuanceGate": @{
            @"present": @(self.bootstrapWorkspaceIssuanceGate != nil),
            @"generation": @(
                self.bootstrapWorkspaceIssuanceGate.generation),
            @"reservationIdentifier":
                self.bootstrapWorkspaceIssuanceGate
                    .reservationIdentifier ?: @"",
            @"issuanceBegan": @(
                self.bootstrapWorkspaceIssuanceGate.issuanceBegan),
            @"cancelled": @(
                self.bootstrapWorkspaceIssuanceGate.cancelled)
        },
        @"bootstrapHandoffScheduleGeneration": @(
            self.bootstrapHandoffScheduleGeneration),
        @"bootstrapHandoffPollIndex": @(
            self.bootstrapHandoffPollIndex),
        @"bootstrapHandoffStartedAt":
            self.bootstrapHandoffStartedAt ?: [NSNull null],
        @"bootstrapHandoffReservationIdentifier":
            self.bootstrapHandoffReservationIdentifier ?: @"",
        @"bootstrapHandoffAssignmentSourceOffered": @(
            self.bootstrapHandoffAssignmentSourceOffered),
        @"bootstrapHandoffRestoreUnderlayAfterTargetAcquired": @(
            self.bootstrapHandoffRestoreUnderlayAfterTargetAcquired),
        @"bootstrapHandoffClientLayerHeldHidden": @(
            self.bootstrapHandoffClientLayerHeldHidden),
        @"bootstrapHandoffFinalGeometryPrepared": @(
            self.bootstrapHandoffFinalGeometryPrepared),
        @"bootstrapHandoffExpectedDisplayLandscape": @(
            self.bootstrapHandoffExpectedDisplayLandscape),
        @"bootstrapHandoffExpectedDisplayBasisValid": @(
            self.bootstrapHandoffExpectedDisplayBasisValid),
        @"bootstrapHandoffAtomicRevealReadySampleCount": @(
            self.bootstrapHandoffAtomicRevealReadySampleCount),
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
