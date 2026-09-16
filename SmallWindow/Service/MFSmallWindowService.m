#import "MFSmallWindowInterfaceOrientation.h"
#import "Runtime/MFCandidateIdentity.h"
#import "MFSmallWindowService.h"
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
#import "MFExistingSceneSessionProvider.h"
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
#import "MFSmallWindowWorkspaceIssuanceGate.h"
#import "MFSceneTaskLifecycleBridge.h"
#import "Runtime/MFAsyncOperationPolicy.h"
#import "MFSystemLockState.h"
#import "MFWorkspaceHandoffTransaction.h"
#import "MFWorkspaceRouteObserver.h"

static CFStringRef const MFSmallWindowPreferencesChangedNotification =
    CFSTR("com.xcode.meiflow/preferences.changed");
static CFStringRef const MFSmallWindowLockStateNotification =
    CFSTR("com.apple.springboard.lockstate");
static CFStringRef const MFSmallWindowPreferencesDomain =
    CFSTR("com.xcode.meiflow");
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
static NSString * const MFSmallWindowWeChatBundleIdentifier = @"com.tencent.xin";
static NSString * const MFSmallWindowQQBundleIdentifier = @"com.tencent.mqq";
static NSString * const MFSmallWindowDouyinBundleIdentifier =
    @"com.ss.iphone.ugc.Aweme";
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationRetryInterval = 0.25;
static NSUInteger const
    MFSmallWindowNotificationConversationActivationMaximumAttempts = 48;
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationTimeToLive = 4.0;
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

static BOOL MFSmallWindowBundleUsesLiveNotificationChallenge(
    NSString *bundleIdentifier
) {
    return [bundleIdentifier isEqualToString:
                MFSmallWindowWeChatBundleIdentifier] ||
        [bundleIdentifier isEqualToString:MFSmallWindowQQBundleIdentifier];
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

@interface MFSmallWindowService ()
- (void)reconcileContentLayoutForWorker:(MFSmallWindowService *)worker state:(nullable NSDictionary *)state;

@property (nonatomic, strong) MFIOS17SceneSessionProvider *sessionProvider;
@property (nonatomic, strong) MFSmallWindowLauncherController *launcherController;
@property (nonatomic, strong) MFSmallWindowReportStore *reportStore;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *>
        *pendingLauncherInteractionEvents;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, id<MFHostedSceneSession>>
        *retainedBackgroundTasks;
@property (nonatomic, strong, nullable) MFSmallWindowSessionContext *context;

// The shared instance is only a global router. Every admitted bundle gets an
// immutable worker whose mutable owner/presentation state lives in `context`.
// A worker is never rebound to another bundle identifier.
@property (nonatomic, assign) BOOL routerMode;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pendingRoleRequest;
@property (nonatomic, assign) BOOL pendingFloatingIntentDrainScheduled;
@property (nonatomic, weak, nullable) MFSmallWindowService *router;
@property (nonatomic, strong, nullable) MFSmallWindowSessionRegistry
    *sessionRegistry;
@property (nonatomic, strong)
    NSMutableDictionary<NSString *, MFSmallWindowService *> *workersByBundle;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, id> *> *pendingOpenRequests;
@property (nonatomic, strong)
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *pendingCloseRequests;
// Latest user-owned Launcher selection only. Backend owner transactions remain
// serialized; a newer gesture intentionally replaces an older pending intent.
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id>
    *pendingLauncherIntent;
@property (nonatomic, assign) NSUInteger pendingLauncherIntentGeneration;
@property (nonatomic, assign) BOOL pendingLauncherIntentDrainScheduled;
@property (nonatomic, assign) BOOL keepAliveCloseInFlight;
@property (nonatomic, assign) BOOL keepAliveCloseSupersededByLauncher;
@property (nonatomic, strong) MFSmallWindowRequestOutcome
    *activeNotificationOutcome;
@property (nonatomic, copy) NSString *routerTransitionNotificationRequestIdentifier;
@property (nonatomic, copy) void (^notificationOutcomeHandler)(
    NSDictionary<NSString *, id> *snapshot);
@property (nonatomic, assign) BOOL routerTransitionInFlight;
@property (nonatomic, copy, nullable) NSString *routerTransitionBundleIdentifier;
@property (nonatomic, assign) NSUInteger routerTransitionGeneration;
@property (nonatomic, assign) BOOL routerTransitionRequiresGeneration;
@property (nonatomic, assign) BOOL rootActiveSessionIndexPersistScheduled;
@property (nonatomic, assign) NSUInteger
    rootActiveSessionIndexPersistGeneration;
@property (nonatomic, assign) unsigned long long
    keyboardExternalizationGeneration;
@property (nonatomic, copy) NSString *keyboardExternalizationFingerprint;
@property (nonatomic, copy, nullable) NSString
    *pendingInteractiveReplacementBundleIdentifier;
@property (nonatomic, copy, nullable) NSString *fullscreenTargetBundleIdentifier;
@property (nonatomic, strong) MFSmallWindowInteractiveShrink *interactiveShrink;
@property (nonatomic, weak) MFFullscreenShrinkGestureRecognizer *lastFullscreenShrinkRecognizer;
@property (nonatomic, assign) NSUInteger lastFullscreenShrinkIntentSequence;
@property (nonatomic, copy, nullable) NSString
    *pendingInitialMiniBundleIdentifier;
@property (nonatomic, assign) MFSmallWindowMiniAnchorSide
    pendingInitialMiniAnchorSide;
@property (nonatomic, copy, nullable) NSString
    *pendingOpeningDemotedBundleIdentifier;
@property (nonatomic, weak, nullable) UIWindow *visibleSwitcherWindow;
@property (nonatomic, assign) BOOL switcherVisualOcclusionActive;
@property (nonatomic, assign) NSUInteger lockStateDiagnosticSequence;
@property (nonatomic, assign) NSUInteger lockStateRecoveryDebounceGeneration;
@property (nonatomic, assign) BOOL lockStateRecoveryWitnessArmed;
@property (nonatomic, assign) BOOL lockStateRecoveryInFlight;
@property (nonatomic, assign) NSUInteger lockStateRecoveryOperationGeneration;
@property (nonatomic, assign) BOOL lockStateRecoveryVisualFreezeActive;
@property (nonatomic, assign) NSUInteger lockStateRecoveryVisualFreezeSequence;
@property (nonatomic, assign) NSUInteger lockStateRecoveryWitnessSequence;
@property (nonatomic, strong)
    NSMutableArray<MFSmallWindowLockRecoveryWitness *>
        *pendingLockStateRecoveryWitnesses;
@property (nonatomic, weak, nullable) MFSmallWindowSessionRecord
    *lockStateRecoveryWitnessRecord;
@property (nonatomic, weak, nullable) MFSmallWindowService
    *lockStateRecoveryWitnessWorker;
@property (nonatomic, weak, nullable) MFSmallWindowSessionContext
    *lockStateRecoveryWitnessContext;
@property (nonatomic, weak, nullable) MFSmallWindowCoordinator
    *lockStateRecoveryWitnessCoordinator;
@property (nonatomic, strong, nullable) id<MFHostedSceneSession>
    lockStateRecoveryWitnessSession;
@property (nonatomic, assign) NSUInteger
    lockStateRecoveryWitnessRecordGeneration;
@property (nonatomic, assign) NSUInteger
    lockStateRecoveryWitnessCallbackGeneration;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessRecordIdentifier;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessSessionIdentifier;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessSceneToken;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessHandleToken;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessProcessToken;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessRole;

- (void)closeActiveWindowWithReason:(NSString *)reason;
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

// The worker owns feature integration; assigning a Context property does not
// start or bind another business component.
- (void)replacePresenter:(MFSmallWindowShellPresenter *)presenter
              inContext:(MFSmallWindowSessionContext *)context {
    NSAssert(NSThread.isMainThread, @"Presenter binding is main-thread-owned");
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
#include "MFSmallWindowService+Close.inc"
#pragma clang diagnostic pop
@end
