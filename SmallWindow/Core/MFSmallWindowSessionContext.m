#import "MFSmallWindowSessionContext.h"
#import "Runtime/MFLiveObjects.h"
#import "MFSmallWindowShellPresenter.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"

@implementation MFSmallWindowSessionContext
MF_LIVE_OBJECTS_TRACK(MFSmallWindowSessionContext)

@synthesize presenter = _presenter;
@synthesize transitionInFlight = _transitionInFlight;
@synthesize activeWorkspaceHandoff = _activeWorkspaceHandoff;

- (void)setPresenter:(MFSmallWindowShellPresenter *)presenter {
    _presenter = presenter;
    _presenter.quickSessionDockTransitionActive = _transitionInFlight;
}

- (void)setTransitionInFlight:(BOOL)transitionInFlight {
    _transitionInFlight = transitionInFlight;
    _presenter.quickSessionDockTransitionActive = transitionInFlight;
}

- (void)setActiveWorkspaceHandoff:(MFWorkspaceHandoffTransaction *)transaction {
    if (_activeWorkspaceHandoff == transaction) return;
    [_fullscreenWorkspaceIssuanceGate cancelBeforeIssuance];
    _fullscreenWorkspaceIssuanceGate = nil;
    _activeWorkspaceHandoff = transaction;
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

- (void)cancelPendingWorkspaceRestorationWithReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Workspace restoration ownership must change on main.");
    MFSmallWindowWorkspaceIssuanceGate *gate =
        self.pendingWorkspaceRestorationGate;
    [gate cancelBeforeIssuance];
    void (^completion)(BOOL, NSString *) =
        self.pendingWorkspaceRestorationCancellation;
    // Detach before notifying the owner: terminal cleanup may synchronously
    // cancel again or admit another request on this same context.
    self.pendingWorkspaceRestorationGate = nil;
    self.pendingWorkspaceRestorationCancellation = nil;
    if (completion != nil) {
        completion(gate.issuanceBegan, reason ?: @"restoration-cancelled");
    }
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
