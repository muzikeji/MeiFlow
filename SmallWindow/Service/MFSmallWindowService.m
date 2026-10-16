#import "MFSmallWindowInterfaceOrientation.h"
#import "MFOpenTimeline.h"
#import "MFSceneSessionRuntimeProbe.h"
#import "../../Runtime/MFConstants.h"
#import "Runtime/MFCandidateIdentity.h"
#import "MFSmallWindowService.h"
#import "Runtime/MFPresentationContinuityDiagnostics.h"
#import "Runtime/MFVerboseLogging.h"
#import "Runtime/MFContentLayout.h"
#import "MFVersion.h"
#import "Runtime/MFSceneStateBridge.h"
#import "Runtime/MFContentLayout.h"
#import "Runtime/MFCameraAccessState.h"
#import "Barrage/MFBarrageEventBridge.h"
#import "Runtime/MFKeyboardStateBridge.h"
#import "QuickReply/MFPlatformQuickReplyTransport.h"
#import "QuickReply/MFQuickReplyPlatform.h"
#import "QuickReply/MFQuickSessionDockCoordinator.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <float.h>
#include <math.h>
#include <notify.h>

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
#import "MFSmallWindowBootstrapRevealPolicy.h"
#import "MFSmallWindowColdBootstrapPolicy.h"
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowLightweightGeometry.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowOpenRoutePolicy.h"
#import "MFSmallWindowInstalledOrientationPolicy.h"
#import "MFSmallWindowNativeLandscapeGeometry.h"
#import "MFSmallWindowNativeSurfaceReadiness.h"
#import "MFSmallWindowOrientationGeometry.h"
#import "MFSmallWindowPresentationGeometry.h"
#import "MFSmallWindowTransitionGeometry.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowStartupRoleGeometry.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowServiceSupport.h"
#import "MFSmallWindowSurfaceLease.h"
#import "MFSmallWindowIdentityValidator.h"
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "Runtime/MFAsyncOperationPolicy.h"
#import "MFSystemLockState.h"
#import "MFWorkspaceHandoffTransaction.h"
#import "MFWorkspaceVisualHandoff.h"
#import "MFWorkspaceRouteObserver.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowWorker.h"
#import "MFSmallWindowWorkerExecution.h"
#import "MFSmallWindowFacadeLookup.h"
#import "MFLandscapeHorizontalResetRequest.h"

static CFStringRef const MFSmallWindowPreferencesChangedNotification =
    CFSTR(MF_PREFERENCES_CHANGED_NOTIFICATION);
static CFStringRef const MFSmallWindowLockStateNotification =
    CFSTR("com.apple.springboard.lockstate");
static CFStringRef const MFSmallWindowPreferencesDomain =
    CFSTR(MF_PREFERENCES_DOMAIN);
static CFStringRef const MFSmallWindowProductionReportKey =
    CFSTR("SmallWindowProductionReport");
static CFStringRef const MFSmallWindowProductionReportHistoryKey =
    CFSTR("SmallWindowProductionReportHistory");
static NSString * const MFSmallWindowProductionReportPath =
    @"/var/mobile/Library/Preferences/com.xcode.meiflow.production-report.plist";
static NSString * const MFSmallWindowProductionReportHistoryPath =
    @"/var/mobile/Library/Preferences/com.xcode.meiflow.production-history.plist";
static NSUInteger const MFSmallWindowMaximumOwnerResolutionRetries = 5;
static NSTimeInterval const MFSmallWindowOwnerResolutionRetryInterval = 0.04;
static NSString * const MFSmallWindowWeChatBundleIdentifier = MF_NS(MF_BUNDLE_ID_WECHAT);
static NSString * const MFSmallWindowQQBundleIdentifier = MF_NS(MF_BUNDLE_ID_QQ);
static NSString * const MFSmallWindowDouyinBundleIdentifier =
    MF_NS(MF_BUNDLE_ID_DOUYIN);
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationRetryInterval = 0.25;
static NSUInteger const
    MFSmallWindowNotificationConversationActivationMaximumAttempts = 48;
// Covers the App's ready wait (<= 1.5 s) plus its settle deadline (3 s).
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationTimeToLive = 6.0;
static NSTimeInterval const MFLauncherIntentMaximumAgeSeconds = 10.0;
static NSTimeInterval const MFLauncherIntentRecheckInterval = 0.10;
static NSTimeInterval const MFBootstrapHandoffMaximumDuration = 8.0;
static NSTimeInterval const MFBootstrapHandoffPollInterval = 0.05;
static NSTimeInterval const MFBootstrapHandoffReservationDuration = 10.0;
static NSTimeInterval const
    MFRootActiveSessionIndexPersistCoalescingInterval = 0.05;
static int MFSmallWindowLockStateNotifyToken = -1;
static uint32_t MFSmallWindowLockStateRegistrationStatus = UINT32_MAX;

static BOOL MFSmallWindowBundleSupportsConversation(
    NSString *bundleIdentifier
) {
    return MFQuickReplyPlatformFromBundleIdentifier(bundleIdentifier) !=
        MFQuickReplyPlatformUnknown;
}

// Every conversation platform names a notification's conversation by a
// one-time challenge (Douyin too since 425).
static BOOL MFSmallWindowBundleUsesLiveNotificationChallenge(
    NSString *bundleIdentifier
) {
    return [bundleIdentifier isEqualToString:
                MFSmallWindowWeChatBundleIdentifier] ||
        [bundleIdentifier isEqualToString:MFSmallWindowQQBundleIdentifier] ||
        [bundleIdentifier isEqualToString:MFSmallWindowDouyinBundleIdentifier];
}

static BOOL MFSmallWindowConversationHandleExists(
    NSString *bundleIdentifier,
    NSString *opaqueHandle
) {
    if (opaqueHandle.length == 0 ||
        !MFSmallWindowBundleSupportsConversation(bundleIdentifier)) {
        return NO;
    }
    if (MFSmallWindowBundleUsesLiveNotificationChallenge(bundleIdentifier)) {
        return [MFPlatformQuickReplyTransport
            notificationIdentityChallengeExists:opaqueHandle
            bundleIdentifier:bundleIdentifier];
    }
    return [MFPlatformQuickReplyTransport
        recordExistsForOpaqueHandle:opaqueHandle
        bundleIdentifier:bundleIdentifier];
}

static NSDictionary<NSString *, id> *MFSmallWindowConversationSnapshot(
    NSString *bundleIdentifier
) {
    return [MFPlatformQuickReplyTransport
        latestSpringBoardSnapshotForBundleIdentifier:bundleIdentifier];
}

static id MFSmallWindowInstalledApplicationForBundleIdentifier(
    NSString *bundleIdentifier
) {
    Class controllerClass = NSClassFromString(@"SBApplicationController");
    Method sharedMethod = class_getClassMethod(
        controllerClass, NSSelectorFromString(@"sharedInstance"));
    Method lookupMethod = class_getInstanceMethod(
        controllerClass,
        NSSelectorFromString(@"applicationWithBundleIdentifier:"));
    const char *sharedTypes = sharedMethod == NULL ? NULL :
        method_getTypeEncoding(sharedMethod);
    const char *lookupTypes = lookupMethod == NULL ? NULL :
        method_getTypeEncoding(lookupMethod);
    if (sharedTypes == NULL || lookupTypes == NULL ||
        sharedTypes[0] != '@' || lookupTypes[0] != '@' ||
        method_getNumberOfArguments(sharedMethod) != 2 ||
        method_getNumberOfArguments(lookupMethod) != 3) {
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id controller = sendObject(
            controllerClass, NSSelectorFromString(@"sharedInstance"));
        id (*sendObjectArgument)(id, SEL, id) = (void *)objc_msgSend;
        return sendObjectArgument(
            controller,
            NSSelectorFromString(@"applicationWithBundleIdentifier:"),
            bundleIdentifier
        );
    } @catch (__unused NSException *exception) {
        return nil;
    }
}


static NSString *MFSmallWindowNativeLayerSignature(
    NSDictionary<NSString *, id> *sessionSnapshot
) {
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            sessionSnapshot[@"presentationReadiness"] : @{};
    NSArray *layers = [readiness[@"layers"] isKindOfClass:NSArray.class] ?
        readiness[@"layers"] : @[];
    NSMutableArray<NSString *> *contextIdentifiers = [NSMutableArray array];
    for (id candidate in layers) {
        if (![candidate isKindOfClass:NSDictionary.class]) {
            continue;
        }
        NSDictionary *values = [candidate[@"values"]
            isKindOfClass:NSDictionary.class] ? candidate[@"values"] : @{};
        NSDictionary *context = [values[@"contextID"]
            isKindOfClass:NSDictionary.class] ? values[@"contextID"] : @{};
        NSNumber *value = [context[@"value"] isKindOfClass:NSNumber.class] ?
            context[@"value"] : nil;
        if ([context[@"available"] boolValue] && value != nil) {
            [contextIdentifiers addObject:value.stringValue];
        }
    }
    [contextIdentifiers sortUsingSelector:@selector(compare:)];
    return contextIdentifiers.count == 0 ? @"" :
        [contextIdentifiers componentsJoinedByString:@","];
}

static NSDictionary<NSString *, id> *MFSmallWindowClientGeometryWitness(
    id<MFHostedSceneSession> session,
    NSString *bundleIdentifier,
    MFSmallWindowOrientationAspect requiredAspect
) {
    NSDictionary<NSString *, id> *sample =
        [MFSceneStateBridge latestForegroundState] ?: @{};
    NSString *sampleBundle = [sample[@"bundleIdentifier"]
        isKindOfClass:NSString.class] ? sample[@"bundleIdentifier"] : @"";
    NSString *sampleScene = [sample[@"sceneIdentifier"]
        isKindOfClass:NSString.class] ? sample[@"sceneIdentifier"] : @"";
    NSString *expectedScene =
        [session respondsToSelector:@selector(sceneIdentifierValue)] ?
            session.sceneIdentifierValue : @"";
    NSDate *receivedAt = [sample[@"receivedAt"] isKindOfClass:NSDate.class] ?
        sample[@"receivedAt"] : nil;
    NSTimeInterval receiveAge = receivedAt == nil ? DBL_MAX :
        -receivedAt.timeIntervalSinceNow;
    NSInteger interfaceOrientation =
        [sample[@"interfaceOrientation"] integerValue];
    BOOL orientationMatches = requiredAspect ==
            MFSmallWindowOrientationAspectLandscape ?
        UIInterfaceOrientationIsLandscape(
            (UIInterfaceOrientation)interfaceOrientation) :
        (requiredAspect == MFSmallWindowOrientationAspectPortrait &&
         UIInterfaceOrientationIsPortrait(
            (UIInterfaceOrientation)interfaceOrientation));
    MFSmallWindowOrientationSize clientSize = {
        [sample[@"width"] doubleValue],
        [sample[@"height"] doubleValue]
    };
    BOOL boundsMatch = MFSmallWindowOrientationAspectMatchesSize(
        requiredAspect, clientSize);
    BOOL exactIdentity = bundleIdentifier.length > 0 &&
        [sampleBundle isEqualToString:bundleIdentifier] &&
        expectedScene.length > 0 &&
        [sampleScene isEqualToString:expectedScene];
    BOOL fresh = isfinite(receiveAge) && receiveAge >= 0.0 &&
        receiveAge <= 2.0;
    BOOL windowGeometryReady = [sample[@"active"] boolValue] &&
        exactIdentity && boundsMatch;
    // The target UIWindow bounds are the rendered client coordinate space.
    // UIWindowScene.interfaceOrientation may lag that geometry while a Scene
    // is hosted by an external presenter (observed on iOS 17 as 852x393 with
    // interfaceOrientation still reporting portrait).  Keep the semantic
    // orientation as diagnostics, but never reject an exact active Scene whose
    // native window bounds already match the target App aspect.
    BOOL ready = windowGeometryReady;
    return @{
        @"ready": @(ready),
        @"windowGeometryReady": @(windowGeometryReady),
        @"active": @([sample[@"active"] boolValue]),
        @"exactIdentity": @(exactIdentity),
        @"fresh": @(fresh),
        @"receiveAgeSeconds": isfinite(receiveAge) ? @(receiveAge) : @(-1),
        @"expectedSceneIdentifier": expectedScene,
        @"sampleSceneIdentifier": sampleScene,
        @"interfaceOrientation": @(interfaceOrientation),
        @"orientationMatches": @(orientationMatches),
        @"orientationIsAdvisory": @YES,
        @"geometryAuthority": @"exact-active-window-bounds",
        @"boundsMatches": @(boundsMatch),
        @"width": sample[@"width"] ?: @0,
        @"height": sample[@"height"] ?: @0,
        @"geometryGeneration": sample[@"geometryGeneration"] ?: @0
    };
}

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

@implementation MFSmallWindowLockRecoveryWitness
@end

@interface MFSmallWindowService () <MFSmallWindowRouterWorkerDelegate>
- (void)reconcileContentLayoutForWorker:(MFSmallWindowService *)worker state:(nullable NSDictionary *)state;
- (BOOL)isRouterFacade;
- (BOOL)routerMode;
- (void)setRouterMode:(BOOL)value;
- (MFSmallWindowLauncherController *)launcherController;
- (MFSmallWindowReportStore *)reportStore;
- (BOOL)started;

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
- (MFSmallWindowSessionRegistry *)sessionRegistry;
- (void)setSessionRegistry:(MFSmallWindowSessionRegistry *)sessionRegistry;
- (NSMutableDictionary<NSString *, MFSmallWindowService *> *)workersByBundle;
- (void)setWorkersByBundle:
    (NSMutableDictionary<NSString *, MFSmallWindowService *> *)value;
- (NSMutableArray<NSDictionary<NSString *, id> *> *)pendingOpenRequests;
- (NSMutableArray<NSDictionary<NSString *, NSString *> *> *)pendingCloseRequests;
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
@end

static void MFSmallWindowServicePreferencesCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFSmallWindowService *service = [MFSmallWindowService sharedService];
        MFSmallWindowSynchronizePreferences();
        [service.launcherController reloadPreferences];
        [service reconcileKeyboardExternalizationStateForReason:
            @"preference-changed"];
        if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
            [service closeActiveWindowWithReason:@"preference-disabled"];
        }
    });
}

static void MFSmallWindowServiceLockStateCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFSmallWindowService *service = [MFSmallWindowService sharedService];
        [service.launcherController reloadPreferences];
        [service handleLockStateDiagnosticNotification];
    });
}

@implementation MFSmallWindowService

- (BOOL)isRouterFacade {
    return self.router == nil || self.workerComponent == nil;
}

- (BOOL)routerMode {
    return [self isRouterFacade];
}

- (void)setRouterMode:(BOOL)value {
    // Compatibility selector for extracted fixtures and old slices; role
    // ownership is derived from Router/Worker composition and never stored.
    (void)value;
}

- (MFSmallWindowLauncherController *)launcherController {
    return [self routingComponent].launcherController;
}
- (void)setLauncherController:(MFSmallWindowLauncherController *)value {
    [self routingComponent].launcherController = value;
}
- (MFSmallWindowReportStore *)reportStore {
    return [self routingComponent].reportStore;
}
- (void)setReportStore:(MFSmallWindowReportStore *)value {
    [self routingComponent].reportStore = value;
}
- (BOOL)started { return [self routingComponent].started; }
- (void)setStarted:(BOOL)value { [self routingComponent].started = value; }
- (MFSmallWindowRequestOutcome *)activeNotificationOutcome {
    return [self routingComponent].activeNotificationOutcome;
}
- (void)setActiveNotificationOutcome:(MFSmallWindowRequestOutcome *)value {
    [self routingComponent].activeNotificationOutcome = value;
}
- (void (^)(NSDictionary<NSString *, id> *))notificationOutcomeHandler {
    return [self routingComponent].notificationOutcomeHandler;
}
- (void)setNotificationOutcomeHandler:
    (void (^)(NSDictionary<NSString *, id> *))value {
    [self routingComponent].notificationOutcomeHandler = [value copy];
}
- (NSString *)routerTransitionNotificationRequestIdentifier {
    return [self routingComponent].routerTransitionNotificationRequestIdentifier;
}
- (void)setRouterTransitionNotificationRequestIdentifier:(NSString *)value {
    [self routingComponent].routerTransitionNotificationRequestIdentifier =
        [value copy];
}
- (unsigned long long)keyboardExternalizationGeneration {
    return [self routingComponent].keyboardExternalizationGeneration;
}
- (void)setKeyboardExternalizationGeneration:(unsigned long long)value {
    [self routingComponent].keyboardExternalizationGeneration = value;
}
- (NSString *)keyboardExternalizationFingerprint {
    return [self routingComponent].keyboardExternalizationFingerprint;
}
- (void)setKeyboardExternalizationFingerprint:(NSString *)value {
    [self routingComponent].keyboardExternalizationFingerprint = [value copy];
}
- (MFSmallWindowInteractiveShrink *)interactiveShrink {
    return [self routingComponent].interactiveShrink;
}
- (void)setInteractiveShrink:(MFSmallWindowInteractiveShrink *)value {
    [self routingComponent].interactiveShrink = value;
}
- (MFFullscreenShrinkGestureRecognizer *)lastFullscreenShrinkRecognizer {
    return [self routingComponent].lastFullscreenShrinkRecognizer;
}
- (void)setLastFullscreenShrinkRecognizer:
    (MFFullscreenShrinkGestureRecognizer *)value {
    [self routingComponent].lastFullscreenShrinkRecognizer = value;
}
- (NSUInteger)lastFullscreenShrinkIntentSequence {
    return [self routingComponent].lastFullscreenShrinkIntentSequence;
}
- (void)setLastFullscreenShrinkIntentSequence:(NSUInteger)value {
    [self routingComponent].lastFullscreenShrinkIntentSequence = value;
}
- (UIWindow *)visibleSwitcherWindow {
    return [self routingComponent].visibleSwitcherWindow;
}
- (void)setVisibleSwitcherWindow:(UIWindow *)value {
    [self routingComponent].visibleSwitcherWindow = value;
}
- (BOOL)switcherVisualOcclusionActive {
    return [self routingComponent].switcherVisualOcclusionActive;
}
- (void)setSwitcherVisualOcclusionActive:(BOOL)value {
    [self routingComponent].switcherVisualOcclusionActive = value;
}
- (NSUInteger)lockStateDiagnosticSequence { return [self routingComponent].lockStateDiagnosticSequence; }
- (void)setLockStateDiagnosticSequence:(NSUInteger)value { [self routingComponent].lockStateDiagnosticSequence = value; }
- (NSUInteger)lockStateRecoveryDebounceGeneration { return [self routingComponent].lockStateRecoveryDebounceGeneration; }
- (void)setLockStateRecoveryDebounceGeneration:(NSUInteger)value { [self routingComponent].lockStateRecoveryDebounceGeneration = value; }
- (BOOL)lockStateRecoveryWitnessArmed { return [self routingComponent].lockStateRecoveryWitnessArmed; }
- (void)setLockStateRecoveryWitnessArmed:(BOOL)value { [self routingComponent].lockStateRecoveryWitnessArmed = value; }
- (BOOL)lockStateRecoveryInFlight { return [self routingComponent].lockStateRecoveryInFlight; }
- (void)setLockStateRecoveryInFlight:(BOOL)value { [self routingComponent].lockStateRecoveryInFlight = value; }
- (NSUInteger)lockStateRecoveryOperationGeneration { return [self routingComponent].lockStateRecoveryOperationGeneration; }
- (void)setLockStateRecoveryOperationGeneration:(NSUInteger)value { [self routingComponent].lockStateRecoveryOperationGeneration = value; }
- (BOOL)lockStateRecoveryVisualFreezeActive { return [self routingComponent].lockStateRecoveryVisualFreezeActive; }
- (void)setLockStateRecoveryVisualFreezeActive:(BOOL)value { [self routingComponent].lockStateRecoveryVisualFreezeActive = value; }
- (NSUInteger)lockStateRecoveryVisualFreezeSequence { return [self routingComponent].lockStateRecoveryVisualFreezeSequence; }
- (void)setLockStateRecoveryVisualFreezeSequence:(NSUInteger)value { [self routingComponent].lockStateRecoveryVisualFreezeSequence = value; }
- (NSUInteger)lockStateRecoveryWitnessSequence { return [self routingComponent].lockStateRecoveryWitnessSequence; }
- (void)setLockStateRecoveryWitnessSequence:(NSUInteger)value { [self routingComponent].lockStateRecoveryWitnessSequence = value; }
- (NSMutableArray *)pendingLockStateRecoveryWitnesses { return [self routingComponent].pendingLockStateRecoveryWitnesses; }
- (void)setPendingLockStateRecoveryWitnesses:(NSMutableArray *)value {
    NSMutableArray *owned = [self routingComponent].pendingLockStateRecoveryWitnesses;
    [owned removeAllObjects];
    if (value != nil) [owned addObjectsFromArray:value];
}
- (MFSmallWindowSessionRecord *)lockStateRecoveryWitnessRecord { return [self routingComponent].lockStateRecoveryWitnessRecord; }
- (void)setLockStateRecoveryWitnessRecord:(MFSmallWindowSessionRecord *)value { [self routingComponent].lockStateRecoveryWitnessRecord = value; }
- (MFSmallWindowService *)lockStateRecoveryWitnessWorker {
    return [self routingComponent].lockStateRecoveryWitnessWorker.serviceFacade;
}
- (void)setLockStateRecoveryWitnessWorker:(MFSmallWindowService *)value {
    [self routingComponent].lockStateRecoveryWitnessWorker =
        value.workerComponent;
}
- (MFSmallWindowSessionContext *)lockStateRecoveryWitnessContext { return [self routingComponent].lockStateRecoveryWitnessContext; }
- (void)setLockStateRecoveryWitnessContext:(MFSmallWindowSessionContext *)value { [self routingComponent].lockStateRecoveryWitnessContext = value; }
- (MFSmallWindowCoordinator *)lockStateRecoveryWitnessCoordinator { return [self routingComponent].lockStateRecoveryWitnessCoordinator; }
- (void)setLockStateRecoveryWitnessCoordinator:(MFSmallWindowCoordinator *)value { [self routingComponent].lockStateRecoveryWitnessCoordinator = value; }
- (id<MFHostedSceneSession>)lockStateRecoveryWitnessSession { return [self routingComponent].lockStateRecoveryWitnessSession; }
- (void)setLockStateRecoveryWitnessSession:(id<MFHostedSceneSession>)value { [self routingComponent].lockStateRecoveryWitnessSession = value; }
- (NSUInteger)lockStateRecoveryWitnessRecordGeneration { return [self routingComponent].lockStateRecoveryWitnessRecordGeneration; }
- (void)setLockStateRecoveryWitnessRecordGeneration:(NSUInteger)value { [self routingComponent].lockStateRecoveryWitnessRecordGeneration = value; }
- (NSUInteger)lockStateRecoveryWitnessCallbackGeneration { return [self routingComponent].lockStateRecoveryWitnessCallbackGeneration; }
- (void)setLockStateRecoveryWitnessCallbackGeneration:(NSUInteger)value { [self routingComponent].lockStateRecoveryWitnessCallbackGeneration = value; }
- (NSString *)lockStateRecoveryWitnessRecordIdentifier { return [self routingComponent].lockStateRecoveryWitnessRecordIdentifier; }
- (void)setLockStateRecoveryWitnessRecordIdentifier:(NSString *)value { [self routingComponent].lockStateRecoveryWitnessRecordIdentifier = [value copy]; }
- (NSString *)lockStateRecoveryWitnessSessionIdentifier { return [self routingComponent].lockStateRecoveryWitnessSessionIdentifier; }
- (void)setLockStateRecoveryWitnessSessionIdentifier:(NSString *)value { [self routingComponent].lockStateRecoveryWitnessSessionIdentifier = [value copy]; }
- (NSString *)lockStateRecoveryWitnessSceneToken { return [self routingComponent].lockStateRecoveryWitnessSceneToken; }
- (void)setLockStateRecoveryWitnessSceneToken:(NSString *)value { [self routingComponent].lockStateRecoveryWitnessSceneToken = [value copy]; }
- (NSString *)lockStateRecoveryWitnessHandleToken { return [self routingComponent].lockStateRecoveryWitnessHandleToken; }
- (void)setLockStateRecoveryWitnessHandleToken:(NSString *)value { [self routingComponent].lockStateRecoveryWitnessHandleToken = [value copy]; }
- (NSString *)lockStateRecoveryWitnessProcessToken { return [self routingComponent].lockStateRecoveryWitnessProcessToken; }
- (void)setLockStateRecoveryWitnessProcessToken:(NSString *)value { [self routingComponent].lockStateRecoveryWitnessProcessToken = [value copy]; }
- (NSString *)lockStateRecoveryWitnessRole { return [self routingComponent].lockStateRecoveryWitnessRole; }
- (void)setLockStateRecoveryWitnessRole:(NSString *)value { [self routingComponent].lockStateRecoveryWitnessRole = [value copy]; }

- (MFSmallWindowRouter *)routingComponent {
    return [self isRouterFacade] ? self.routerComponent : self.router.routerComponent;
}

- (MFSmallWindowSessionRegistry *)sessionRegistry {
    return [self routingComponent].sessionRegistry;
}

- (void)setSessionRegistry:(MFSmallWindowSessionRegistry *)sessionRegistry {
    // Registry identity is established by Router construction.  Keep a
    // setter for the old façade source contract, but never install a second
    // root registry beside the Router-owned instance.
    if (sessionRegistry != nil && [self routingComponent] == nil) {
        (void)sessionRegistry;
    }
}

- (NSMutableArray<NSDictionary<NSString *, id> *> *)pendingOpenRequests {
    return [self routingComponent].pendingOpenRequests;
}

- (NSMutableArray<NSDictionary<NSString *, NSString *> *> *)pendingCloseRequests {
    return [self routingComponent].pendingCloseRequests;
}

- (NSMutableDictionary<NSString *, id> *)retainedBackgroundTasks {
    // Retained background sessions are indexed by bundle and survive a
    // Worker façade's transient Scene/Presenter lifecycle. Router is the only
    // owner; worker calls route through this façade selector for compatibility.
    return [self routingComponent].retainedBackgroundTasks;
}

- (void)setRetainedBackgroundTasks:(NSMutableDictionary<NSString *, id> *)value {
    // Router/Worker constructors allocate the appropriate owner map.  Keep
    // this legacy setter inert so a Service call cannot replace that state.
    (void)value;
}

- (NSMutableArray<NSDictionary<NSString *, id> *> *)pendingLauncherInteractionEvents {
    // Launcher interaction events are global root queue state.  A bundle
    // worker may consume the queue, but never owns a second per-bundle copy.
    return [self routingComponent].pendingLauncherInteractionEvents;
}

- (void)setPendingLauncherInteractionEvents:
    (NSMutableArray<NSDictionary<NSString *, id> *> *)value {
    (void)value;
}

- (NSMutableDictionary<NSString *, MFSmallWindowService *> *)workersByBundle {
    return (NSMutableDictionary<NSString *, MFSmallWindowService *> *)
        [[MFSmallWindowFacadeLookup alloc]
            initWithRouter:[self routingComponent]];
}

- (void)setWorkersByBundle:
    (NSMutableDictionary<NSString *, MFSmallWindowService *> *)value {
    // The Router owns the typed registry; the getter above is only a derived
    // compatibility view. Assignment cannot replace canonical root state.
    (void)value;
}

- (NSDictionary<NSString *, id> *)pendingRoleRequest {
    return [self routingComponent].pendingRoleRequest;
}

- (void)setPendingRoleRequest:(NSDictionary<NSString *, id> *)value {
    [self routingComponent].pendingRoleRequest = [value copy];
}

- (BOOL)keepAliveCloseInFlight { return [self routingComponent].keepAliveCloseInFlight; }
- (void)setKeepAliveCloseInFlight:(BOOL)value { [self routingComponent].keepAliveCloseInFlight = value; }
- (BOOL)keepAliveCloseSupersededByLauncher { return [self routingComponent].keepAliveCloseSupersededByLauncher; }
- (void)setKeepAliveCloseSupersededByLauncher:(BOOL)value { [self routingComponent].keepAliveCloseSupersededByLauncher = value; }

- (BOOL)pendingFloatingIntentDrainScheduled {
    return [self routingComponent].pendingFloatingIntentDrainScheduled;
}

- (void)setPendingFloatingIntentDrainScheduled:(BOOL)value {
    [self routingComponent].pendingFloatingIntentDrainScheduled = value;
}

- (NSDictionary<NSString *, id> *)pendingLauncherIntent {
    return [self routingComponent].pendingLauncherIntent;
}

- (void)setPendingLauncherIntent:(NSDictionary<NSString *, id> *)value {
    [self routingComponent].pendingLauncherIntent = [value copy];
}

- (NSUInteger)pendingLauncherIntentGeneration {
    return [self routingComponent].pendingLauncherIntentGeneration;
}

- (void)setPendingLauncherIntentGeneration:(NSUInteger)value {
    [self routingComponent].pendingLauncherIntentGeneration = value;
}

- (BOOL)pendingLauncherIntentDrainScheduled {
    return [self routingComponent].pendingLauncherIntentDrainScheduled;
}

- (void)setPendingLauncherIntentDrainScheduled:(BOOL)value {
    [self routingComponent].pendingLauncherIntentDrainScheduled = value;
}

- (NSString *)pendingInteractiveReplacementBundleIdentifier {
    return [self routingComponent].pendingInteractiveReplacementBundleIdentifier;
}

- (void)setPendingInteractiveReplacementBundleIdentifier:(NSString *)value {
    [self routingComponent].pendingInteractiveReplacementBundleIdentifier =
        [value copy];
}

- (NSString *)fullscreenTargetBundleIdentifier {
    return [self routingComponent].fullscreenTargetBundleIdentifier;
}

- (void)setFullscreenTargetBundleIdentifier:(NSString *)value {
    [self routingComponent].fullscreenTargetBundleIdentifier = [value copy];
}

- (NSString *)pendingInitialMiniBundleIdentifier {
    return [self routingComponent].pendingInitialMiniBundleIdentifier;
}

- (void)setPendingInitialMiniBundleIdentifier:(NSString *)value {
    [self routingComponent].pendingInitialMiniBundleIdentifier = [value copy];
}

- (MFSmallWindowMiniAnchorSide)pendingInitialMiniAnchorSide {
    return (MFSmallWindowMiniAnchorSide)[self routingComponent]
        .pendingInitialMiniAnchorSide;
}

- (void)setPendingInitialMiniAnchorSide:(MFSmallWindowMiniAnchorSide)value {
    [self routingComponent].pendingInitialMiniAnchorSide = value;
}

- (NSString *)pendingOpeningDemotedBundleIdentifier {
    return [self routingComponent].pendingOpeningDemotedBundleIdentifier;
}

- (void)setPendingOpeningDemotedBundleIdentifier:(NSString *)value {
    [self routingComponent].pendingOpeningDemotedBundleIdentifier = [value copy];
}

- (BOOL)routerTransitionInFlight {
    return [self routingComponent].transitionInFlight;
}

- (void)setRouterTransitionInFlight:(BOOL)value {
    [self routingComponent].transitionInFlight = value;
}

- (NSString *)routerTransitionBundleIdentifier {
    return [self routingComponent].transitionBundleIdentifier;
}

- (void)setRouterTransitionBundleIdentifier:(NSString *)value {
    [self routingComponent].transitionBundleIdentifier = [value copy];
}

- (NSUInteger)routerTransitionGeneration {
    return [self routingComponent].transitionGeneration;
}

- (void)setRouterTransitionGeneration:(NSUInteger)value {
    [self routingComponent].transitionGeneration = value;
}

- (BOOL)routerTransitionRequiresGeneration {
    return [self routingComponent].transitionRequiresGeneration;
}

- (void)setRouterTransitionRequiresGeneration:(BOOL)value {
    [self routingComponent].transitionRequiresGeneration = value;
}

- (BOOL)rootActiveSessionIndexPersistScheduled {
    return [self routingComponent].rootActiveSessionIndexPersistScheduled;
}

- (void)setRootActiveSessionIndexPersistScheduled:(BOOL)value {
    [self routingComponent].rootActiveSessionIndexPersistScheduled = value;
}

- (NSUInteger)rootActiveSessionIndexPersistGeneration {
    return [self routingComponent].rootActiveSessionIndexPersistGeneration;
}

- (void)setRootActiveSessionIndexPersistGeneration:(NSUInteger)value {
    [self routingComponent].rootActiveSessionIndexPersistGeneration = value;
}

- (void)router:(MFSmallWindowRouter *)router
    workerDidBecomeReady:(MFSmallWindowWorker *)worker {
    // The legacy Service map remains a compatibility index during this
    // migration. Router owns the typed Worker table; no second Context is
    // created here.
    (void)router;
    (void)worker;
}

- (void)router:(MFSmallWindowRouter *)router
    workerDidInvalidate:(MFSmallWindowWorker *)worker
            generation:(NSUInteger)generation {
    (void)router;
    (void)generation;
    (void)worker;
}

- (MFSmallWindowSessionContext *)context {
    return self.workerComponent.context;
}

- (MFIOS17SceneSessionProvider *)sessionProvider {
    return self.workerComponent.sessionProvider;
}

// Bundle-local report/presenter mutations cross the typed Worker execution
// boundary. The root façade keeps a direct fallback only for its own startup
// bookkeeping; a worker façade never mutates Context/Presenter directly.
- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    MFSmallWindowWorker *worker = self.workerComponent;
    if (worker != nil && worker.execution != nil) {
        [worker.execution recordReportEvent:event
                                    details:details
                                   terminal:terminal];
        return;
    }
    [self recordReportEventDirect:event details:details terminal:terminal];
}

- (void)replacePresenter:(MFSmallWindowShellPresenter *)presenter
              inContext:(MFSmallWindowSessionContext *)context {
    MFSmallWindowWorker *worker = self.workerComponent;
    if (worker != nil && worker.execution != nil) {
        (void)[worker.execution replacePresenter:presenter
                                       inContext:context
                                          reason:@"service-façade-forward"];
        return;
    }
    [self replacePresenterDirect:presenter inContext:context];
}

- (void)replacePresenterDirect:(MFSmallWindowShellPresenter *)presenter
                    inContext:(MFSmallWindowSessionContext *)context {
    NSAssert(NSThread.isMainThread, @"Presenter binding is main-thread-owned");
    // Bundle-local Presenter ownership is implemented by WorkerExecution.
    // Keep this selector as the façade surface consumed by legacy .inc
    // slices, but never let it mutate a Context belonging to another Worker.
    MFSmallWindowWorker *typedWorker = self.workerComponent;
    if (typedWorker != nil && typedWorker.context == context) {
        [typedWorker replacePresenter:presenter
                             inContext:context
                                reason:@"service-facade"];
        return;
    }
    if (context == nil || context.presenter == presenter) return;
    MFSmallWindowShellPresenter *previous = context.presenter;
    BOOL ownsDock = MFQuickReplyPlatformFromBundleIdentifier(
        context.bundleIdentifier) != MFQuickReplyPlatformUnknown;
    MFQuickSessionDockCoordinator *dock = ownsDock ?
        [MFQuickSessionDockCoordinator coordinatorForBundleIdentifier:
            context.bundleIdentifier] : nil;
    if (ownsDock) {
        [dock start];
        if (previous != nil) [dock detachPresenterIfCurrent:previous];
    }
    context.presenter = presenter;
    if (ownsDock && presenter != nil) [dock attachPresenter:presenter];
}

// Responsibility slices remain in this translation unit so private state,
// callback order, generation gates, and system-owner transactions stay unchanged.
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wnullability-completeness"
#include "MFSmallWindowService+LockRecovery.inc"
#include "MFSmallWindowService+SurfaceReadiness.inc"
#include "MFSmallWindowService+Reporting.inc"
#include "MFSmallWindowService+Diagnostics.inc"
#include "MFSmallWindowService+Lifecycle.inc"
#include "MFSmallWindowService+OpenFailure.inc"
#include "MFSmallWindowService+NotificationOutcome.inc"
#include "MFSmallWindowService+Router.inc"
#include "MFSmallWindowService+NativeApplication.inc"
#include "MFSmallWindowService+ExternalHandoff.inc"
#include "MFSmallWindowService+RoleContracts.inc"
#include "MFSmallWindowService+BootstrapWorkspaceLaunch.inc"
#include "MFSmallWindowService+UnderlayHandoff.inc"
#include "MFSmallWindowService+ColdBootstrapHandoff.inc"
#include "MFSmallWindowService+BootstrapHandoff.inc"
#include "MFSmallWindowService+OpenPipeline.inc"
#include "MFSmallWindowService+RoleInteraction.inc"
#include "MFSmallWindowService+RolePresentation.inc"
#include "MFSmallWindowService+FullscreenHandoff.inc"
#include "MFSmallWindowService+HandoffNormalization.inc"
#include "MFSmallWindowService+Close.inc"
#pragma clang diagnostic pop
@end
