#import "MFSmallWindowSessionContext.h"
#import "MFFlymeWindowShellPresenter.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"

static NSString * const MFQuickReplyWeChatBundleIdentifier =
    @"com.tencent.xin";

@implementation MFSmallWindowSessionContext

@synthesize presenter = _presenter;
@synthesize transitionInFlight = _transitionInFlight;

- (void)setPresenter:(MFFlymeWindowShellPresenter *)presenter {
    MFFlymeWindowShellPresenter *previousPresenter = _presenter;
    BOOL ownsQuickSessionDock = [self.bundleIdentifier
        isEqualToString:MFQuickReplyWeChatBundleIdentifier];
    if (ownsQuickSessionDock && previousPresenter != presenter &&
        previousPresenter != nil) {
        [[MFQuickSessionDockCoordinator sharedCoordinator]
            detachPresenterIfCurrent:previousPresenter];
    }
    _presenter = presenter;
    _presenter.quickSessionDockTransitionActive = _transitionInFlight;
    if (ownsQuickSessionDock && presenter != nil) {
        [[MFQuickSessionDockCoordinator sharedCoordinator]
            attachPresenter:presenter];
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
        @"pendingInitialPresentation": @(self.pendingInitialPresentation),
        @"pendingMiniAnchorSide": @(self.pendingMiniAnchorSide),
        @"pendingMiniAnchorSideValid": @(self.pendingMiniAnchorSideValid)
    };
}

@end
