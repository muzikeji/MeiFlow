// The service's private interface (audit D14, 2026-10-22): one class
// extension that MFSmallWindowService.m and MFSmallWindowAdmissionController.m
// both include, so the Router slice compiled into the controller sees what
// the other slices see. Internal to SmallWindow/Service.
#import "MFSmallWindowService.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowWorker.h"
#import "MFSmallWindowAdmissionController.h"
#import "MFSmallWindowBundleSession.h"
#import "MFFullscreenShrinkTransition.h"

// The extension carries the slices' declarations as the implementation file
// held them: a few `nullable` marks, the rest unaudited, which a header may
// not mix. The completeness check stays off here as it was off in the .m.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"

@interface MFSmallWindowLockRecoveryWitness : NSObject

@property (nonatomic, weak) MFSmallWindowSessionRecord *record;
@property (nonatomic, weak) MFSmallWindowService *worker;
@property (nonatomic, weak) MFSmallWindowSessionContext *context;
@property (nonatomic, weak) MFSmallWindowCoordinator *coordinator;
@property (nonatomic, strong) id<MFHostedSceneSession> session;
@property (nonatomic, assign) MFSmallWindowSessionPresentation presentation;
@property (nonatomic, copy) NSString *role;
@property (nonatomic, assign) NSUInteger sequence;
@property (nonatomic, assign) NSUInteger recordGeneration;
@property (nonatomic, assign) NSUInteger callbackGeneration;
@property (nonatomic, copy) NSString *recordIdentifier;
@property (nonatomic, copy) NSString *sessionIdentifier;
@property (nonatomic, copy) NSString *sceneToken;
@property (nonatomic, copy) NSString *handleToken;
@property (nonatomic, copy) NSString *processToken;
@property (nonatomic, assign) BOOL visualFrozen;

@end

@interface MFSmallWindowService () <MFSmallWindowRouterWorkerDelegate, MFFullscreenShrinkTransitionDelegate>
- (void)reconcileContentLayoutForWorker:(MFSmallWindowService *)worker state:(nullable NSDictionary *)state;
- (BOOL)isRouterFacade;
- (BOOL)routerMode;
- (MFSmallWindowRouter *)routingComponent;

@property (nonatomic, strong, readonly) MFIOS17SceneSessionProvider *sessionProvider;
@property (nonatomic, strong, nullable, readonly) MFSmallWindowSessionContext *context;
// Composition objects are the first physical ownership boundary. The
// Service façade keeps the legacy method surface while these objects own the
// bundle-local Context/Provider and root typed registry respectively.
@property (nonatomic, strong, nullable) MFSmallWindowRouter *routerComponent;
// Worker and its Service façade intentionally retain each other while the
// typed registry owns the active entry. Router detaches the pair at the end
// of the current main-loop turn so cleanup code that removes the registry
// entry can still finish through the façade synchronously.
@property (nonatomic, strong, nullable) MFSmallWindowWorker *workerComponent;

// The shared instance is only a global router. Every admitted bundle gets an
// immutable worker whose mutable owner/presentation state lives in `context`.
// A worker is never rebound to another bundle identifier.
@property (nonatomic, weak, nullable) MFSmallWindowService *router;
// Latest user-owned Launcher selection only. Backend owner transactions remain
// serialized; a newer gesture intentionally replaces an older pending intent.
- (void)closeActiveWindowWithReason:(NSString *)reason;
// After a fullscreen hand-over lands: swap the single-layer presenter for the
// standard whole-Scene presenter (keyboard hosting). One attempt per open.
- (void)normalizeHandoffPresenterAfterLandingWithReason:(NSString *)reason;
- (void)performOpenBundleIdentifier:(NSString *)bundleIdentifier
                         fromSource:(MFSmallWindowRequestSource)source;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(nullable NSString *)conversationIdentifier;
- (void)stageNotificationConversationIdentifier:
    (nullable NSString *)conversationIdentifier
                                         forWorker:(MFSmallWindowService *)worker;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(nullable NSString *)conversationIdentifier
     notificationRequestIdentifier:(nullable NSString *)requestIdentifier;
- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(nullable NSString *)conversationIdentifier
     notificationRequestIdentifier:(nullable NSString *)requestIdentifier
        operationRequestIdentifier:(nullable NSString *)operationIdentifier;
- (void)publishNotificationRequestOutcome:(MFSmallWindowRequestOutcome *)outcome;
- (void)prepareForUserDockSelectionFromWorker:(MFSmallWindowService *)worker;
- (void)finishNotificationRequestWithIdentifier:(nullable NSString *)identifier
                                        reason:(NSString *)reason
                                    superseded:(BOOL)superseded;
- (void)commitNotificationRequestForWorker:(MFSmallWindowService *)worker;
- (void)finishNotificationConversationForWorker:(MFSmallWindowService *)worker
                              requestIdentifier:(NSString *)identifier
                                        success:(BOOL)success
                                         reason:(NSString *)reason;
- (void)attemptNotificationConversationActivationForWorker:
    (MFSmallWindowService *)worker
                                           opaqueHandle:(NSString *)opaqueHandle
                                              generation:(NSUInteger)generation
                                                 attempt:(NSUInteger)attempt;
- (void)routeLauncherSelectionBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:(MFSmallWindowRequestSource)source
                                  miniAnchorSide:(MFSmallWindowMiniAnchorSide)side
                                 anchorSideValid:(BOOL)anchorSideValid
                                         attempt:(NSUInteger)attempt;
- (NSString *)launcherIntentDeferralReason;
- (void)capturePendingLauncherIntentForBundleIdentifier:
            (NSString *)bundleIdentifier
                                              fromSource:
            (MFSmallWindowRequestSource)source
                                          miniAnchorSide:
            (MFSmallWindowMiniAnchorSide)side
                                         anchorSideValid:
            (BOOL)anchorSideValid
                                                  reason:
            (NSString *)reason;
- (void)drainPendingLauncherIntentForReason:(NSString *)reason;
- (void)schedulePendingLauncherIntentDrainForReason:(NSString *)reason;
- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason;
- (NSArray<NSValue *> *)globalInputExclusionRectsForPresenter:(MFSmallWindowShellPresenter *)presenter;
- (void)requestRoleChangeForWorker:(MFSmallWindowService *)worker action:(MFSmallWindowRoleAction)action;
- (BOOL)drainPendingRoleRequest;
- (NSString *)floatingIntentDeferralReason;
- (void)supersedePendingOpenContinuationsWithReason:(NSString *)reason;
- (void)schedulePendingFloatingIntentDrain;
- (void)executeRoleChangeForWorker:(MFSmallWindowService *)worker action:(MFSmallWindowRoleAction)action replay:(BOOL)replay;
- (void)performMinimizeActiveWindow;
- (void)performRestoreMinimizedActiveWindow;
- (void)performHideActiveWindowAtEdge;

- (void)requestCloseWorker:(MFSmallWindowService *)worker
                     reason:(NSString *)reason;
- (void)invalidateWorkerForDestroyedScene:(MFSmallWindowService *)worker
                               sceneHandle:(id)sceneHandle
                                     scene:(id)scene;
- (BOOL)yieldFullscreenCanvasWithEvidence:(NSDictionary *)visual
                              transaction:(MFWorkspaceHandoffTransaction *)transaction
                                   reason:(NSString *)reason;
- (void)handleScenePresenterOwnerObservation:
    (NSDictionary<NSString *, id> *)observation;
- (void)beginExternalPresenterTakeoverForWorker:
        (MFSmallWindowService *)worker
                                     observation:
        (NSDictionary<NSString *, id> *)observation;
- (void)handleSwitcherWindowVisibilityNotification:
    (NSNotification *)notification;
- (void)handleSystemAppSwitcherStateDidChangeNotification:
    (NSNotification *)notification;
- (void)handleSystemLockStateDidChangeNotification:(NSNotification *)notification;
- (void)handlePreferencesDidChangeNotification:(NSNotification *)notification;
- (void)handleLockStateDiagnosticNotification;
- (void)captureLockStateDiagnosticSequence:(NSUInteger)sequence
                                sampleIndex:(NSUInteger)sampleIndex;
- (void)armLockStateRecoveryWitnessForSequence:(NSUInteger)sequence
                                         record:(MFSmallWindowSessionRecord *)record
                                         worker:(MFSmallWindowService *)worker
                                        context:(MFSmallWindowSessionContext *)context
                                    coordinator:(MFSmallWindowCoordinator *)coordinator
                                        session:(id<MFHostedSceneSession>)session
                                sessionSnapshot:(NSDictionary<NSString *, id> *)sessionSnapshot;
- (void)capturePendingLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence
                                                     record:
            (MFSmallWindowSessionRecord *)record
                                                       role:(NSString *)role;
- (BOOL)advanceToNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence;
- (BOOL)promoteNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence;
- (void)attemptLockStateRecoveryForSequence:(NSUInteger)sequence
                         debounceGeneration:(NSUInteger)debounceGeneration
                               finalAttempt:(BOOL)finalAttempt;
- (void)finishLockStateRecoveryForSequence:(NSUInteger)sequence
                                rebindError:(nullable NSError *)rebindError
                                    attempt:(NSUInteger)attempt;
- (BOOL)thawLockStateRecoveryVisualForWorker:
            (nullable MFSmallWindowService *)worker
                                         reason:(NSString *)reason;
- (void)clearLockStateRecoveryWitness;
- (void)reconcileSwitcherVisualOcclusionForReason:(NSString *)reason
                                          occluded:(BOOL)occluded
                                             level:(CGFloat)level;
- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                           reason:(NSString *)reason;
- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                expectedGeneration:(NSUInteger)expectedGeneration
                                            reason:(NSString *)reason;
- (BOOL)workerDidCommitFloatingPresentation:(MFSmallWindowService *)worker;
- (void)worker:(MFSmallWindowService *)worker
    didReachTerminalEvent:(NSString *)event;
- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record
                      error:(NSError **)error;
- (BOOL)exchangeInteractiveRecord:(MFSmallWindowSessionRecord *)interactiveRecord
                withMountedRecord:(MFSmallWindowSessionRecord *)mountedRecord
 preserveInteractivePendingAnchor:(BOOL)preserveInteractivePendingAnchor
                         error:(NSError **)error;
- (void)drainPendingRouterRequest;
- (BOOL)enqueueLatestPendingOpenRequest:
    (NSDictionary<NSString *, id> *)request;
- (void)enqueueCloseForRecord:(MFSmallWindowSessionRecord *)record reason:(NSString *)reason;
- (BOOL)beginNextPendingRouterClose;
- (BOOL)synchronizeRecordForWorker:(MFSmallWindowService *)worker
                        presentation:(MFSmallWindowSessionPresentation)presentation;
- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error;
- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
            allowAuthoritativeSurfaceLoss:
                          (BOOL)allowAuthoritativeSurfaceLoss
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error;
- (BOOL)validateWorkspaceFullContractForWorker:
            (MFSmallWindowService *)worker
                                     diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics
                                           error:(NSError **)error;
- (void)retireWorkspaceFullRecordToBackgroundTask:
            (MFSmallWindowSessionRecord *)record
                                             reason:(NSString *)reason;
- (void)reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
            (nullable NSString *)frontmostBundleIdentifier
                                                   resolutionState:
            (MFFrontmostApplicationResolutionState)resolutionState
                                                            reason:
            (NSString *)reason;
- (void)retireWorkspaceFullRecordsExceptBundleIdentifier:
            (NSString *)bundleIdentifier
                                                     reason:
            (NSString *)reason;
- (BOOL)prepareTargetForFullscreenWorker:(MFSmallWindowService *)worker
                                      error:(NSError **)error;
- (void)cancelPreparedFullscreenForWorker:(MFSmallWindowService *)worker
                                    reason:(NSString *)reason;
- (BOOL)validateCallbackContext:(MFSmallWindowSessionContext *)context
                     generation:(NSUInteger)generation
                    coordinator:(MFSmallWindowCoordinator *)coordinator;
- (void)minimizeActiveWindow;
- (BOOL)restoreLightweightBeforeFloatingCommitForCoordinator:(MFSmallWindowCoordinator *)coordinator;
- (void)restoreMinimizedActiveWindow;
- (void)hideActiveWindowAtEdge;
- (void)enterFullscreen;
- (void)waitForSurfaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                           pollIndex:(NSUInteger)pollIndex;
- (void)scheduleSurfaceReadinessForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                               bundleIdentifier:(NSString *)bundleIdentifier
                                     generation:(NSUInteger)generation
                                          delay:(NSTimeInterval)delay;
- (void)sampleSurfaceTimelineForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                           presenter:(MFSmallWindowShellPresenter *)presenter
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                         sampleIndex:(NSUInteger)sampleIndex;
- (void)beginReportForBundleIdentifier:(NSString *)bundleIdentifier
                                source:(MFSmallWindowRequestSource)source;
- (void)persistActiveReportTerminal:(BOOL)terminal;
- (void)requestRootActiveSessionIndexPersist;
- (void)persistRootActiveSessionIndex;
- (void)reconcileKeyboardExternalizationStateForReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)rootActiveSessionIndexSnapshot;
- (NSDictionary<NSString *, id> *)compactActiveSessionEntryForRecord:
    (MFSmallWindowSessionRecord *)record;
- (void)recordReportEvent:(NSString *)event
                  details:(nullable NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal;
- (void)recordReportEventDirect:(NSString *)event
                        details:(nullable NSDictionary<NSString *, id> *)details
                       terminal:(BOOL)terminal;
- (void)replacePresenterDirect:(nullable MFSmallWindowShellPresenter *)presenter
                    inContext:(nullable MFSmallWindowSessionContext *)context;
- (void)resolveOpenOwnerForBundleIdentifier:(NSString *)bundleIdentifier
                                  fromSource:(MFSmallWindowRequestSource)source
                                  generation:(NSUInteger)generation
                                     attempt:(NSUInteger)attempt;
- (void)continueOpeningBundleIdentifier:(NSString *)bundleIdentifier
                              fromSource:(MFSmallWindowRequestSource)source
                         exactSceneOnly:(BOOL)exactSceneOnly;
- (void)beginBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source;
- (void)scheduleBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                           generation:(NSUInteger)generation
                                                delay:(NSTimeInterval)delay;
- (void)pollBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          generation:(NSUInteger)generation
                                           pollIndex:(NSUInteger)pollIndex;
- (void)handleBootstrapHandoffAssignmentSourceOfferForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                     generation:
        (NSUInteger)generation
                                          reservationIdentifier:
        (NSString *)reservationIdentifier;
- (void)failBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              reason:(NSString *)reason
                                             details:
        (nullable NSDictionary<NSString *, id> *)details;
- (BOOL)cancelBootstrapHandoffWithReason:(NSString *)reason;
- (void)beginColdBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              fromSource:
        (MFSmallWindowRequestSource)source;
- (void)handleColdBootstrapCandidate:
        (MFSceneSurfaceColdCandidate *)candidate
                            bundleIdentifier:(NSString *)bundleIdentifier
                                  generation:(NSUInteger)generation
                                     attempt:(NSUInteger)attempt;
- (BOOL)prepareExactBootstrapClaimForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                scene:(id)scene
                                               handle:(id)handle
                                        clientProcess:(id)clientProcess
                                reservationIdentifier:
        (NSString *)reservationIdentifier
                                           fromSource:
        (MFSmallWindowRequestSource)source
                                           generation:(NSUInteger)generation;
- (void)failColdBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                  reason:(NSString *)reason
                                                 details:
        (nullable NSDictionary<NSString *, id> *)details;
- (BOOL)cancelColdBootstrapHandoffWithReason:(NSString *)reason;
- (BOOL)cancelAnyBootstrapHandoffWithReason:(NSString *)reason;
- (void)issueBootstrapWorkspaceOpenForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                generation:
        (NSUInteger)generation
                                     reservationIdentifier:
        (NSString *)reservationIdentifier
                                                completion:
        (void (^)(BOOL attempted,
                  BOOL issued,
                  NSTimeInterval duration,
                  NSException * _Nullable exception))completion;
- (NSDictionary<NSString *, id> *)bootstrapUnderlaySnapshot;
- (BOOL)captureBootstrapUnderlayForTargetBundleIdentifier:
        (NSString *)targetBundleIdentifier
                                           frontmostState:
        (MFFrontmostApplicationResolutionState)frontmostState
                                frontmostBundleIdentifier:
        (NSString *)frontmostBundleIdentifier
                                                   details:
        (NSDictionary<NSString *, id> * _Nullable * _Nullable)details;
- (void)clearBootstrapUnderlayWithReason:(NSString *)reason;
- (BOOL)isExpectedBootstrapUnderlayAuthoritativeForFrontmostState:
        (MFFrontmostApplicationResolutionState)frontmostState
                                                  bundleIdentifier:
        (NSString *)frontmostBundleIdentifier
                                                             details:
        (NSDictionary<NSString *, id> * _Nullable * _Nullable)details;
- (BOOL)abortBootstrapUnderlayForBundleIdentifier:
        (NSString *)bundleIdentifier
                                               reason:(NSString *)reason
                                              details:
        (nullable NSDictionary<NSString *, id> *)details;
- (void)requestExpectedBootstrapUnderlayForBundleIdentifier:
        (NSString *)bundleIdentifier
                                               completion:
        (void (^)(BOOL issued,
                  NSDictionary<NSString *, id> *details))completion;
- (void)beginBootstrapUnderlayRestorationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                   fromSource:
        (MFSmallWindowRequestSource)source;
- (void)pollBootstrapUnderlayRestorationForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              fromSource:
        (MFSmallWindowRequestSource)source
                                              generation:(NSUInteger)generation
                                               pollIndex:(NSUInteger)pollIndex
                                      consecutiveSamples:
        (NSUInteger)consecutiveSamples;
- (void)restoreExpectedUnderlayAfterBootstrapFailureForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                        completion:
        (void (^)(BOOL issued,
                  NSDictionary<NSString *, id> *details))completion;
- (void)pollFullscreenOwnerAdoptionForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                      transaction:
        (MFWorkspaceHandoffTransaction *)transaction
                                         pollIndex:(NSUInteger)pollIndex;
- (void)handleFrontDisplayDidChange:(nullable id)frontDisplay;
- (void)handleLandscapeWorkspaceExitForReason:(NSString *)reason;
- (void)handleForegroundDisplayStateDidChangeNotification:
    (NSNotification *)notification;
- (void)handleSceneHandle:(id)sceneHandle
          didDestroyScene:(nullable id)scene;
- (void)handleWorkspaceRouteObservation:
    (NSDictionary<NSString *, id> *)observation;
- (void)finishOpenTransactionWithFailureReason:(NSString *)reason;
- (void)restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
    (NSString *)bundleIdentifier
                                                        reason:
    (NSString *)reason
                                                    completion:
    (void (^ _Nullable)(NSDictionary<NSString *, id> *result))completion;
- (void)abortFloatingOpenForCoordinator:
        (nullable MFSmallWindowCoordinator *)coordinator
                         bundleIdentifier:(NSString *)bundleIdentifier
                                    reason:(NSString *)reason
                                   details:
        (nullable NSDictionary<NSString *, id> *)details
                         restoreFullscreen:(BOOL)restoreFullscreen;
- (void)beginKeepAliveCloseForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                  session:
        (id<MFHostedSceneSession>)session
                                   reason:(NSString *)reason;
- (void)preserveCurrentWorkspaceForKeepAliveCloseBundleIdentifier:
        (NSString *)bundleIdentifier
                                                            record:
        (nullable MFSmallWindowSessionRecord *)record;
// Declared for the admission controller (audit D14); defined in the
// RoleInteraction slice.
- (NSString *)floatingEnvironmentDeferralReason;
- (BOOL)hasPendingSceneDestructionCleanup;
// The worker initializer (defined in the Lifecycle slice), declared for the
// admission controller which creates workers.
- (instancetype)initWorkerWithBundleIdentifier:(NSString *)bundleIdentifier router:(MFSmallWindowService *)router;
@end

// Defined in MFSmallWindowService.m, declared for the bundle session (audit D1).
@interface MFSmallWindowService (PresenterReplacement)
- (void)replacePresenter:(MFSmallWindowShellPresenter *)presenter
              inContext:(MFSmallWindowSessionContext *)context;
@end

// The worker-only slices live in MFSmallWindowBundleSession (audit D1, first
// step). The base declares their selectors because the five worker slices
// that still compile into the base call them on `self`, which is a worker
// (an MFSmallWindowBundleSession) whenever those methods run.
@interface MFSmallWindowService (BundleSessionSlices)
- (void)resetBootstrapHandoffStateCancellingReservation:(NSString *)reservation
                                                  reason:(NSString *)reason
                                       issuanceCancelled:(BOOL *)issuanceCancelledOut
                                           issuanceBegan:(BOOL *)issuanceBeganOut;
- (BOOL)cancelBootstrapHandoffWithReason:(NSString *)reason;
- (void)beginBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source;
- (BOOL)prepareExactBootstrapClaimForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                scene:(id)scene
                                               handle:(id)handle
                                        clientProcess:(id)clientProcess
                                reservationIdentifier:
        (NSString *)reservationIdentifier
                                           fromSource:
        (MFSmallWindowRequestSource)source
                                           generation:(NSUInteger)generation;
- (void)handleBootstrapHandoffAssignmentSourceOfferForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                     generation:
        (NSUInteger)generation
                                          reservationIdentifier:
        (NSString *)reservationIdentifier;
- (void)scheduleBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                           generation:(NSUInteger)generation
                                                delay:(NSTimeInterval)delay;
- (void)pollBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          generation:(NSUInteger)generation
                                           pollIndex:(NSUInteger)pollIndex;
- (void)failBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              reason:(NSString *)reason
                                             details:
        (NSDictionary<NSString *, id> *)details;
- (void)finishFailedBootstrapHandoffForBundleIdentifier:(NSString *)bundleIdentifier
                                                  reason:(NSString *)reason
                                                 details:(NSDictionary<NSString *, id> *)details
                                     underlayClearReason:(NSString *)underlayClearReason
                                             reportEvent:(NSString *)reportEvent
                                                logStage:(NSString *)logStage
                                             logMutation:(NSString *)logMutation;
- (void)issueBootstrapWorkspaceOpenForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                generation:
        (NSUInteger)generation
                                     reservationIdentifier:
        (NSString *)reservationIdentifier
                                                completion:
        (void (^)(BOOL attempted,
                  BOOL issued,
                  NSTimeInterval duration,
                  NSException *exception))completion;
- (void)beginColdBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                              fromSource:
        (MFSmallWindowRequestSource)source;
- (void)handleColdBootstrapCandidate:
        (MFSceneSurfaceColdCandidate *)candidate
                            bundleIdentifier:(NSString *)bundleIdentifier
                                  generation:(NSUInteger)generation
                                     attempt:(NSUInteger)attempt;
- (BOOL)cancelColdBootstrapHandoffWithReason:(NSString *)reason;
- (BOOL)cancelAnyBootstrapHandoffWithReason:(NSString *)reason;
- (void)failColdBootstrapHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                  reason:(NSString *)reason
                                                 details:
        (NSDictionary<NSString *, id> *)details;
- (void)enterFullscreen;
- (void)fullscreenShrinkTransition:(MFFullscreenShrinkTransition *)transition
      beginShrinkOfBundleIdentifier:(NSString *)bundleIdentifier
                   toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)awaitFullscreenVisualForCoordinator:(MFSmallWindowCoordinator *)coordinator
                               transaction:(MFWorkspaceHandoffTransaction *)transaction
                                  deadline:(NSDate *)deadline;
- (void)issueFullscreenWorkspaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                                   transaction:(MFWorkspaceHandoffTransaction *)transaction;
- (BOOL)yieldFullscreenCanvasWithEvidence:(NSDictionary *)visual
                              transaction:(MFWorkspaceHandoffTransaction *)transaction
                                   reason:(NSString *)reason;
- (void)pollFullscreenOwnerAdoptionForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                      transaction:
        (MFWorkspaceHandoffTransaction *)transaction
                                         pollIndex:(NSUInteger)pollIndex;
- (void)logFullscreenTargetAfterRelease:(id<MFHostedSceneSession>)session
                         expectedTarget:(NSString *)expectedTarget
                          expectedScene:(NSString *)expectedScene
                                handoff:(NSString *)handoff
                                  stage:(NSString *)stage;
- (void)normalizeHandoffPresenterAfterLandingWithReason:(NSString *)reason;
- (void)scheduleSurfaceReadinessForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                               bundleIdentifier:(NSString *)bundleIdentifier
                                     generation:(NSUInteger)generation
                                          delay:(NSTimeInterval)delay;
- (void)waitForSurfaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                           pollIndex:(NSUInteger)pollIndex;
@end

@interface MFSmallWindowService (AdmissionController)
/// The root admission controller (audit D14); a worker reaches the root's.
- (MFSmallWindowAdmissionController *)admissionController;
/// The root service: self on the root, the router on a worker.
- (MFSmallWindowService *)rootService;
@end

#pragma clang diagnostic pop
