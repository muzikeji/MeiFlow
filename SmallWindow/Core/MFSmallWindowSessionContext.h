#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowBootstrapUnderlayPolicy.h"
#import "MFSmallWindowOpenRoutePolicy.h"
#import "MFSmallWindowRequest.h"
#import "MFSmallWindowSurfaceLease.h"

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowShellPresenter;
@class MFPassThroughWindow;
@class MFSmallWindowCoordinator;
@class MFSmallWindowOpenTransaction;
@class MFSmallWindowWorkspaceIssuanceGate;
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
@class MFSmallWindowInteractiveShrink;
@interface MFSmallWindowSessionContext : NSObject
@property (nonatomic, strong, nullable) MFSmallWindowInteractiveShrink *interactiveShrink;
@property (nonatomic, assign) uint64_t contentLayoutGeneration;
@property (nonatomic, assign) NSInteger contentLayoutPID;

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, copy, readonly) NSString *contextIdentifier;
@property (nonatomic, strong, nullable) MFSmallWindowCoordinator *coordinator;
@property (nonatomic, strong, nullable) MFSmallWindowShellPresenter *presenter;
@property (nonatomic, strong) MFSmallWindowOpenTransaction *openTransaction;
@property (nonatomic, assign) MFSmallWindowSurfaceLease surfaceLease;
@property (nonatomic, assign) NSUInteger surfaceLeaseGeneration;
@property (nonatomic, copy) NSString *surfaceLeaseBundleIdentifier;
@property (nonatomic, strong, nullable) id expectedDemotionScene;
@property (nonatomic, strong, nullable) id expectedDemotionHandle;
@property (nonatomic, strong, nullable) id expectedDemotionClientProcess;
@property (nonatomic, assign) NSUInteger underlayHandoffGeneration;
@property (nonatomic, assign) MFSmallWindowBootstrapUnderlayKind
    bootstrapUnderlayKind;
@property (nonatomic, copy) NSString *bootstrapUnderlayBundleIdentifier;
@property (nonatomic, strong, nullable) id bootstrapUnderlayScene;
@property (nonatomic, strong, nullable) id bootstrapUnderlayHandle;
@property (nonatomic, strong, nullable) id bootstrapUnderlayClientProcess;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *bootstrapUnderlayIdentity;
@property (nonatomic, assign) BOOL bootstrapUnderlayRestoreIssued;
@property (nonatomic, strong, nullable)
    MFSmallWindowWorkspaceIssuanceGate *underlayWorkspaceIssuanceGate;
@property (nonatomic, assign) BOOL
    bootstrapUnderlayCompetingOwnerObserved;
@property (nonatomic, copy) NSString
    *bootstrapUnderlayCompetingOwnerBundleIdentifier;
@property (nonatomic, assign) NSUInteger workspaceOpenGeneration;
@property (nonatomic, strong) dispatch_queue_t workspaceOpenQueue;
@property (nonatomic, strong, nullable)
    MFSmallWindowWorkspaceIssuanceGate *bootstrapWorkspaceIssuanceGate;
// Optional failure/close restoration has a separate lifetime from mandatory
// presenter release. Only this gate may cross onto the Workspace queue.
@property (nonatomic, strong, nullable)
    MFSmallWindowWorkspaceIssuanceGate *pendingWorkspaceRestorationGate;
@property (nonatomic, copy, nullable) void
    (^pendingWorkspaceRestorationCancellation)(BOOL issuanceBegan,
                                               NSString *reason);
@property (nonatomic, assign) BOOL workspaceOpenMethodReturned;
@property (nonatomic, assign) BOOL workspaceOpenReportedSuccess;
@property (nonatomic, copy) NSString *workspaceOpenExceptionName;
@property (nonatomic, strong, nullable) NSMutableDictionary<NSString *, id>
    *activeReport;
@property (nonatomic, strong, nullable)
    NSMutableArray<NSDictionary<NSString *, id> *> *activeReportEvents;
@property (nonatomic, assign) BOOL activeReportTerminal;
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
@property (nonatomic, assign) MFSmallWindowOpenRoute activeOpenRoute;
@property (nonatomic, assign) BOOL activeOpenUsesExactExistingScene;
// Exact owner handoff is a separate capability-gated route. DirectSystemScene
// acquisition must leave this false even when it reuses an existing Scene.
@property (nonatomic, assign) BOOL activeOpenUsesSceneSurfaceHandoff;
// The landed hand-over presenter was (or could not be) replaced by the
// standard whole-Scene presenter; one attempt per open.
@property (nonatomic, assign) BOOL handoffPresenterNormalizationAttempted;
// Scheme A state for an exact background Scene whose declared aspect differs
// from the current Home canvas. It is never set for cold Scene creation,
// same-aspect DirectSystemScene, or an already-frontmost handoff.
@property (nonatomic, assign) BOOL activeOpenUsesBootstrapHandoff;
// Pre-bind state for an authoritative zero-Scene cross-aspect Workspace launch.
// After exact bind the reservation moves to the shared Bootstrap field below.
@property (nonatomic, assign) BOOL activeOpenUsesColdBootstrapHandoff;
@property (nonatomic, copy) NSString *coldBootstrapReservationIdentifier;
@property (nonatomic, strong, nullable) NSDate *coldBootstrapStartedAt;
@property (nonatomic, assign) BOOL coldBootstrapCandidateReceived;
@property (nonatomic, assign) BOOL coldBootstrapExactIdentityBound;
@property (nonatomic, assign) BOOL coldBootstrapWorkspaceLaunchIssued;
@property (nonatomic, assign) NSUInteger
    coldBootstrapIdentityResolutionAttempt;
@property (nonatomic, assign) NSUInteger bootstrapHandoffGeneration;
@property (nonatomic, assign) NSUInteger
    bootstrapHandoffScheduleGeneration;
@property (nonatomic, assign) NSUInteger bootstrapHandoffPollIndex;
@property (nonatomic, strong, nullable) NSDate *bootstrapHandoffStartedAt;
@property (nonatomic, copy) NSString *bootstrapHandoffReservationIdentifier;
@property (nonatomic, assign) MFSmallWindowRequestSource
    bootstrapHandoffRequestSource;
@property (nonatomic, assign) BOOL bootstrapHandoffAssignmentSourceOffered;
@property (nonatomic, assign) BOOL
    bootstrapHandoffRestoreUnderlayAfterTargetAcquired;
@property (nonatomic, assign) BOOL bootstrapHandoffClientLayerHeldHidden;
@property (nonatomic, assign) BOOL bootstrapHandoffFinalGeometryPrepared;
@property (nonatomic, assign) BOOL bootstrapHandoffExpectedDisplayLandscape;
@property (nonatomic, assign) BOOL bootstrapHandoffExpectedDisplayBasisValid;
@property (nonatomic, assign) NSUInteger
    bootstrapHandoffAtomicRevealReadySampleCount;
@property (nonatomic, assign) BOOL workspaceRouteReacquiredDuringFloatingOpen;
@property (nonatomic, copy) NSString
    *activeRequestWorkspaceSourceBundleIdentifier;
@property (nonatomic, assign) NSUInteger workspaceHandoffGeneration;
@property (nonatomic, strong, nullable) MFWorkspaceHandoffTransaction
    *activeWorkspaceHandoff;
// Bound to activeWorkspaceHandoff; clearing/replacing that owner revokes
// only the not-yet-issued fullscreen Workspace request.
@property (nonatomic, strong, nullable) MFSmallWindowWorkspaceIssuanceGate
    *fullscreenWorkspaceIssuanceGate;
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
@property (nonatomic, assign) BOOL sceneDestructionInvalidated;
@property (nonatomic, assign, getter=isTransitionInFlight) BOOL transitionInFlight;
// Per-open intent. Current presentation remains owned by Coordinator/Registry;
// these fields only carry the requested initial role through the asynchronous
// owner handoff and are reset after commit/abort.
@property (nonatomic, assign) MFSmallWindowInitialPresentation
    pendingInitialPresentation;
@property (nonatomic, assign) MFSmallWindowMiniAnchorSide pendingMiniAnchorSide;
@property (nonatomic, assign) BOOL pendingMiniAnchorSideValid;
// Per-notification value-only routing token: a QQ/WeChat live-v2 challenge UUID
// or a Douyin legacy opaque handle. Raw App identities never enter the
// SmallWindow request/context contract.
@property (nonatomic, copy, nullable) NSString
    *pendingNotificationConversationIdentifier;
@property (nonatomic, copy, nullable) NSString *notificationRequestIdentifier;
// The open operation is always identified, even when there is no notification
// or external callback correlation. Router replay preserves this value.
@property (nonatomic, copy, nullable) NSString *operationRequestIdentifier;
@property (nonatomic, copy, nullable) NSString
    *notificationActivationTransportRequestIdentifier;
@property (nonatomic, assign) NSUInteger
    notificationConversationActivationGeneration;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                          openTransaction:(MFSmallWindowOpenTransaction *)openTransaction
    NS_DESIGNATED_INITIALIZER;
- (BOOL)matchesBundleIdentifier:(NSString *)bundleIdentifier;
- (void)cancelPendingWorkspaceRestorationWithReason:(NSString *)reason;
- (MFSmallWindowSurfaceLease *)surfaceLeasePointer;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
