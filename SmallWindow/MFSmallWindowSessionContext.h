#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowRequest.h"
#import "MFSmallWindowSurfaceLease.h"

NS_ASSUME_NONNULL_BEGIN

@class MFFlymeWindowShellPresenter;
@class MFPassThroughWindow;
@class MFSmallWindowCoordinator;
@class MFSmallWindowOpenTransaction;
@class MFWorkspaceHandoffTransaction;
@protocol MFHostedSceneSession;

typedef NS_ENUM(NSUInteger, MFSmallWindowInitialPresentation) {
    MFSmallWindowInitialPresentationLightweight = 0,
    MFSmallWindowInitialPresentationMini
};

typedef NS_ENUM(NSInteger, MFSmallWindowMiniAnchorSide) {
    MFSmallWindowMiniAnchorSideLeft = -1,
    MFSmallWindowMiniAnchorSideRight = 1
};

// All mutable state that belongs to one bundle's owner/presentation lifecycle.
// A context is never rebound to another bundle identifier.
@interface MFSmallWindowSessionContext : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *contextIdentifier;
@property (nonatomic, strong, nullable) MFSmallWindowCoordinator *coordinator;
@property (nonatomic, strong, nullable) MFFlymeWindowShellPresenter *presenter;
@property (nonatomic, strong) MFSmallWindowOpenTransaction *openTransaction;
@property (nonatomic, assign) MFSmallWindowSurfaceLease surfaceLease;
@property (nonatomic, assign) NSUInteger surfaceLeaseGeneration;
@property (nonatomic, copy) NSString *surfaceLeaseBundleIdentifier;
@property (nonatomic, strong, nullable) id expectedDemotionScene;
@property (nonatomic, strong, nullable) id expectedDemotionHandle;
@property (nonatomic, strong, nullable) id expectedDemotionClientProcess;
@property (nonatomic, assign) NSUInteger homeUnderlayGeneration;
@property (nonatomic, assign) NSUInteger workspaceOpenGeneration;
@property (nonatomic, assign) NSUInteger workspaceColdLaunchGeneration;
@property (nonatomic, assign) NSUInteger
    workspaceColdLaunchScheduleGeneration;
@property (nonatomic, assign) NSUInteger workspaceColdLaunchPollIndex;
@property (nonatomic, strong, nullable) NSDate *workspaceColdLaunchStartedAt;
@property (nonatomic, assign) BOOL activeOpenUsesWorkspaceColdLaunch;
// The existing cold-bootstrap state machine also owns system activation of an
// exact retained/background Scene. This flag distinguishes process-cold from
// process-warm activation without reintroducing the rejected direct presenter.
@property (nonatomic, assign) BOOL
    workspaceActivationStartedWithExistingScene;
@property (nonatomic, assign) MFSmallWindowRequestSource
    workspaceColdLaunchRequestSource;
@property (nonatomic, strong) dispatch_queue_t workspaceOpenQueue;
@property (nonatomic, assign) BOOL workspaceOpenMethodReturned;
@property (nonatomic, assign) BOOL workspaceOpenReportedSuccess;
@property (nonatomic, copy) NSString *workspaceOpenExceptionName;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, id>
    *activeReport;
@property (nonatomic, strong, nullable)
    NSMutableArray<NSDictionary<NSString *, id> *> *activeReportEvents;
@property (nonatomic, assign) BOOL activeReportTerminal;
@property (nonatomic, strong, nullable) MFPassThroughWindow *startupCoverWindow;
@property (nonatomic, strong, nullable) UIView *startupUnderlayShieldView;
@property (nonatomic, strong, nullable) UIView *startupCoverContentView;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *startupRepresentationMetadata;
@property (nonatomic, assign) NSUInteger startupCoverGeneration;
@property (nonatomic, assign) BOOL startupCoverObscuresWorkspace;
@property (nonatomic, assign) NSUInteger surfaceReadinessGeneration;
@property (nonatomic, assign) NSUInteger surfaceReadinessScheduleGeneration;
@property (nonatomic, assign) NSUInteger surfaceReadinessPollIndex;
@property (nonatomic, strong, nullable) NSDate *surfaceReadinessStartedAt;
@property (nonatomic, assign) BOOL stagedHostGeometryReconciled;
@property (nonatomic, assign) BOOL activeHostRevealed;
// Per-open native-orientation repair. At most one same-Scene presenter rebind
// is allowed when the App has published an exact target-orientation witness
// but the initial system presentation host still has the opposite aspect.
@property (nonatomic, assign) BOOL nativeOrientationPresenterRefreshAttempted;
@property (nonatomic, assign) BOOL nativeOrientationPresenterRefreshInFlight;
@property (nonatomic, assign) BOOL nativeOrientationPresenterRefreshSucceeded;
@property (nonatomic, copy) NSString *nativeOrientationInitialLayerSignature;
@property (nonatomic, copy) NSString
    *nativeOrientationReplacementLayerSignature;
// Diagnostic-only semantic snapshot used to suppress identical opening
// Surface evidence. It never participates in readiness or owner decisions.
@property (nonatomic, copy) NSString *nativeSurfaceEvidenceSignature;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *> *surfaceTimelineSamples;
@property (nonatomic, assign) NSUInteger surfaceTimelineGeneration;
@property (nonatomic, assign) BOOL activeRequestStartedFromTargetFullscreen;
@property (nonatomic, assign) BOOL activeOpenUsesExactExistingScene;
// Explicit route ownership: both an existing foreground App and a newly
// bootstrapped cold primary Scene may enter the same make-before-break
// SceneSurfaceHandoff after exact identity is known.
@property (nonatomic, assign) BOOL activeOpenUsesSceneSurfaceHandoff;
@property (nonatomic, assign) BOOL workspaceRouteReacquiredDuringFloatingOpen;
@property (nonatomic, copy) NSString
    *activeRequestWorkspaceSourceBundleIdentifier;
@property (nonatomic, assign) NSUInteger workspaceHandoffGeneration;
@property (nonatomic, strong, nullable) MFWorkspaceHandoffTransaction
    *activeWorkspaceHandoff;
// Exact session object preserved after Workspace adopts this bundle.  A
// WorkspaceFull record is invalid unless this object is the same session that
// owned the preceding floating presenter and its Scene/handle/process tokens
// still match the Registry record.
@property (nonatomic, strong, nullable) id<MFHostedSceneSession>
    workspaceFullRetainedSession;
@property (nonatomic, assign) NSUInteger closeOwnerGeneration;
@property (nonatomic, assign) NSUInteger ownerResolutionGeneration;
@property (nonatomic, assign) BOOL ownerResolutionInFlight;
@property (nonatomic, assign) MFFrontmostApplicationResolutionState
    ownerResolutionLastFrontmostState;
@property (nonatomic, copy) NSString
    *ownerResolutionLastFrontmostBundleIdentifier;
@property (nonatomic, assign) NSUInteger
    ownerResolutionStableFrontmostSampleCount;
@property (nonatomic, assign) NSUInteger callbackGeneration;
@property (nonatomic, assign, getter=isTransitionInFlight) BOOL transitionInFlight;
// Per-open intent. Current presentation remains owned by Coordinator/Registry;
// these fields only carry the requested initial role through the asynchronous
// owner handoff and are reset after commit/abort.
@property (nonatomic, assign) MFSmallWindowInitialPresentation
    pendingInitialPresentation;
@property (nonatomic, assign) MFSmallWindowMiniAnchorSide pendingMiniAnchorSide;
@property (nonatomic, assign) BOOL pendingMiniAnchorSideValid;
// Per-notification opaque QuickReply handle. Raw WeChat identities never enter
// the SmallWindow request/context contract.
@property (nonatomic, copy, nullable) NSString
    *pendingNotificationConversationIdentifier;
@property (nonatomic, assign) NSUInteger
    notificationConversationActivationGeneration;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                          openTransaction:(MFSmallWindowOpenTransaction *)openTransaction
    NS_DESIGNATED_INITIALIZER;
- (BOOL)matchesBundleIdentifier:(NSString *)bundleIdentifier;
- (MFSmallWindowSurfaceLease *)surfaceLeasePointer;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
