#import "MFSmallWindowService.h"
#import "../MFVersion.h"
#import "../Barrage/MFBridgeTransport.h"
#import "../QuickReply/MFQuickReplySpringBoardStore.h"
#import "../QuickReply/MFQuickReplyTransport.h"

#import <UIKit/UIKit.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <float.h>
#include <math.h>
#include <notify.h>

#import "MFFlymeWindowShellPresenter.h"
#import "MFKeyboardCarrierController.h"
#import "MFLaunchRepresentationProvider.h"
#import "MFSceneSessionProviderIOS17.h"
#import "MFScenePresenterOwnerObserver.h"
#import "MFPassThroughWindow.h"
#import "MFSmallWindowCoordinator.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowLauncherController.h"
#import "MFSmallWindowLightweightGeometry.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowReportStore.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowSessionRegistry.h"
#import "MFSmallWindowServiceSupport.h"
#import "MFSmallWindowSurfaceLease.h"
#import "MFSmallWindowTaskBridge.h"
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
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationRetryInterval = 0.25;
static NSUInteger const
    MFSmallWindowNotificationConversationActivationMaximumAttempts = 48;
static NSTimeInterval const
    MFSmallWindowNotificationConversationActivationTimeToLive = 4.0;
static CGFloat const MFSmallWindowStartupFrameAlignmentTolerance = 1.0;
static NSTimeInterval const MFManualCloseParkGraceSeconds = 5.0;
static NSTimeInterval const MFLauncherIntentMaximumAgeSeconds = 10.0;
static NSTimeInterval const MFLauncherIntentRecheckInterval = 0.10;
static int MFSmallWindowLockStateNotifyToken = -1;
static uint32_t MFSmallWindowLockStateRegistrationStatus = UINT32_MAX;

typedef NS_ENUM(NSUInteger, MFManualCloseParkRestoreDisposition) {
    MFManualCloseParkRestoreDispositionNotApplicable = 0,
    MFManualCloseParkRestoreDispositionRestored,
    MFManualCloseParkRestoreDispositionDeferred,
    MFManualCloseParkRestoreDispositionFallbackClose
};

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

static MFSmallWindowGeometryRect MFSmallWindowGeometryRectFromCGRect(
    CGRect rect
) {
    return (MFSmallWindowGeometryRect){
        rect.origin.x, rect.origin.y, rect.size.width, rect.size.height
    };
}

static CGRect MFSmallWindowCGRectFromGeometryRect(
    MFSmallWindowGeometryRect rect
) {
    return CGRectMake(rect.x, rect.y, rect.width, rect.height);
}

static MFSmallWindowLightweightGeometry MFSmallWindowStartupGeometry(
    NSString *bundleIdentifier,
    CGRect sceneBounds,
    UIEdgeInsets safeInsets,
    CGSize nativeHostSize
) {
    return MFSmallWindowCalculateLightweightGeometry(
        MFSmallWindowGeometryRectFromCGRect(sceneBounds),
        (MFSmallWindowGeometryInsets){
            safeInsets.top,
            safeInsets.left,
            safeInsets.bottom,
            safeInsets.right
        },
        (MFSmallWindowGeometrySize){nativeHostSize.width,
                                    nativeHostSize.height},
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"Scale", bundleIdentifier, 1.0),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterXRatio", bundleIdentifier, 0.50),
        MFSmallWindowGlobalGeometryPreferenceCGFloat(
            @"CenterYRatio", bundleIdentifier, 0.50)
    );
}

static NSDictionary<NSString *, id> *MFSmallWindowStartupGeometryMetadata(
    MFSmallWindowLightweightGeometry geometry,
    CGSize nativeHostSize,
    NSString *phase
) {
    if (!geometry.valid) {
        return @{
            @"valid": @NO,
            @"phase": phase ?: @"",
            @"nativeHostSize": NSStringFromCGSize(nativeHostSize)
        };
    }
    return @{
        @"valid": @YES,
        @"phase": phase ?: @"",
        @"nativeHostSize": NSStringFromCGSize(nativeHostSize),
        @"scale": @(geometry.scale),
        @"shellCenter": NSStringFromCGPoint(CGPointMake(
            geometry.shellCenterX, geometry.shellCenterY)),
        @"contentSize": NSStringFromCGSize(CGSizeMake(
            geometry.contentSize.width, geometry.contentSize.height)),
        @"shellSize": NSStringFromCGSize(CGSizeMake(
            geometry.shellSize.width, geometry.shellSize.height)),
        @"shellVisualFrame": NSStringFromCGRect(
            MFSmallWindowCGRectFromGeometryRect(geometry.shellVisualFrame)),
        @"contentVisualFrame": NSStringFromCGRect(
            MFSmallWindowCGRectFromGeometryRect(geometry.contentVisualFrame)),
        @"geometryStorageScope": @"global"
    };
}

@interface MFExactExistingSceneSessionAdapter : NSObject
    <MFSceneSessionProviding>

@property (nonatomic, strong) MFSceneSessionProviderIOS17 *provider;
@property (nonatomic, strong) id expectedScene;
@property (nonatomic, strong) id expectedHandle;
@property (nonatomic, strong) id expectedClientProcess;

@end

@implementation MFExactExistingSceneSessionAdapter

- (void)prepareSessionForRequest:(MFSmallWindowRequest *)request
                       completion:(MFSceneSessionPreparationCompletion)completion {
    [self.provider prepareExactExistingSessionForRequest:request
                                           expectedScene:self.expectedScene
                                          expectedHandle:self.expectedHandle
                                   expectedClientProcess:self.expectedClientProcess
                                              completion:completion];
}

@end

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

@property (nonatomic, strong) MFSceneSessionProviderIOS17 *sessionProvider;
@property (nonatomic, strong) MFLaunchRepresentationProvider
    *launchRepresentationProvider;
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
@property (nonatomic, assign) NSUInteger manualCloseParkGeneration;
@property (nonatomic, strong, nullable) NSDate *manualCloseParkedAt;
@property (nonatomic, assign) BOOL keepAliveCloseInFlight;
@property (nonatomic, assign) BOOL keepAliveCloseSupersededByLauncher;
@property (nonatomic, assign) BOOL routerTransitionInFlight;
@property (nonatomic, copy, nullable) NSString *routerTransitionBundleIdentifier;
@property (nonatomic, assign) NSUInteger routerTransitionGeneration;
@property (nonatomic, assign) BOOL routerTransitionRequiresGeneration;
@property (nonatomic, assign) unsigned long long
    keyboardExternalizationGeneration;
@property (nonatomic, copy) NSString *keyboardExternalizationFingerprint;
@property (nonatomic, copy, nullable) NSString
    *pendingInteractiveReplacementBundleIdentifier;
@property (nonatomic, copy, nullable) NSString *fullscreenTargetBundleIdentifier;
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
- (MFManualCloseParkRestoreDisposition)
    restoreParkedManualCloseForBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:
        (MFSmallWindowRequestSource)source;
- (BOOL)parkManualCloseForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                  reason:(NSString *)reason;
- (void)commitParkedManualCloseForReason:(NSString *)reason;
- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side;
- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason;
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
- (void)showStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier;
- (void)reconcileStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier
                                  nativeHostSize:(CGSize)nativeHostSize
                                       presenter:
        (MFFlymeWindowShellPresenter *)presenter;
- (void)hideStartupCover;
- (void)hideStartupCoverAnimated:(BOOL)animated;
- (void)waitForSurfaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                           pollIndex:(NSUInteger)pollIndex;
- (void)sampleSurfaceTimelineForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                           presenter:(MFFlymeWindowShellPresenter *)presenter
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
- (void)beginHomeUnderlayDemotionForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source;
- (void)pollHomeUnderlayDemotionForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source
                                          generation:(NSUInteger)generation
                                           pollIndex:(NSUInteger)pollIndex
                                  consecutiveSamples:
        (NSUInteger)consecutiveSamples;
- (void)pollFullscreenOwnerAdoptionForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                      transaction:
        (MFWorkspaceHandoffTransaction *)transaction
                                         pollIndex:(NSUInteger)pollIndex;
- (void)handleFrontDisplayDidChange:(nullable id)frontDisplay;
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
- (void)finishLauncherSupersededKeepAliveCloseForSession:
            (id<MFHostedSceneSession>)session
                                                bundleIdentifier:
            (NSString *)bundleIdentifier
                                        switcherSnapshot:
            (NSDictionary<NSString *, id> *)switcherSnapshot
                                                   reason:
            (NSString *)reason;
- (void)pollKeepAliveCloseForSession:
        (id<MFHostedSceneSession>)session
                         bundleIdentifier:(NSString *)bundleIdentifier
                               generation:(NSUInteger)generation
                            expectedScene:(id)expectedScene
                           expectedHandle:(id)expectedHandle
                     expectedProcessToken:(NSString *)expectedProcessToken
                                pollIndex:(NSUInteger)pollIndex
                       consecutiveSamples:(NSUInteger)consecutiveSamples
                         switcherSnapshot:
        (NSDictionary<NSString *, id> *)switcherSnapshot
                                   reason:(NSString *)reason;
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

- (void)handleLockStateDiagnosticNotification {
    NSAssert(NSThread.isMainThread,
             @"Lock-state diagnostics must run on the main thread.");
    self.lockStateDiagnosticSequence += 1;
    self.lockStateRecoveryDebounceGeneration += 1;
    NSUInteger sequence = self.lockStateDiagnosticSequence;
    [self captureLockStateDiagnosticSequence:sequence sampleIndex:0];
    for (NSUInteger sampleIndex = 1; sampleIndex <= 2; sampleIndex += 1) {
        NSTimeInterval delay = sampleIndex == 1 ? 0.25 : 0.75;
        __weak typeof(self) weakSelf = self;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [weakSelf captureLockStateDiagnosticSequence:sequence
                                              sampleIndex:sampleIndex];
        });
    }
}

- (void)captureLockStateDiagnosticSequence:(NSUInteger)sequence
                                sampleIndex:(NSUInteger)sampleIndex {
    NSAssert(NSThread.isMainThread,
             @"Lock-state diagnostic samples must run on the main thread.");
    uint64_t rawState = UINT64_MAX;
    uint32_t stateStatus = MFSmallWindowLockStateNotifyToken < 0 ?
        UINT32_MAX : notify_get_state(MFSmallWindowLockStateNotifyToken,
                                      &rawState);
    if (stateStatus == NOTIFY_STATUS_OK && sampleIndex == 0) {
        MFSystemOverlayObserveLockState(rawState == 0);
    }
    MFSmallWindowSessionRecord *record = self.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker = record == nil ? nil :
        self.workersByBundle[record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *shellSnapshot = presenter == nil ? @{} :
        MFCompactShellDiagnostics([presenter diagnosticSnapshot]);
    NSDictionary<NSString *, id> *bindingSnapshot = presenter == nil ? @{} :
        MFCompactSurfaceBindingDiagnostics(
            [presenter surfaceBindingSnapshotForSession:session]);
    NSLog(@"[MeiFlow] small-window lock-state stage=sample sequence=%lu sampleIndex=%lu registrationStatus=%u tokenAvailable=%d stateStatus=%u rawState=%llu stateSemanticsApplied=1 behaviorMutated=0 recordPresent=%d bundle=%@ presentation=%@ recordTransition=%d recordGeneration=%lu workerPresent=%d coordinatorPresent=%d coordinatorState=%@ requestBundle=%@ sessionPresent=%d sessionToken=%@ sceneIdentifier=%@ sceneToken=%@ handleToken=%@ sessionPhase=%@ presentationReadiness=%@ shell=%@ surfaceBinding=%@",
          (unsigned long)sequence,
          (unsigned long)sampleIndex,
          MFSmallWindowLockStateRegistrationStatus,
          MFSmallWindowLockStateNotifyToken >= 0,
          stateStatus,
          (unsigned long long)rawState,
          record != nil,
          record.bundleIdentifier ?: @"",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          record.isTransitionInFlight,
          (unsigned long)record.operationGeneration,
          worker != nil,
          coordinator != nil,
          coordinator == nil ? @"none" :
              MFSmallWindowStateName(coordinator.state),
          coordinator.activeRequest.bundleIdentifier ?: @"",
          session != nil,
          MFSmallWindowObjectToken(session),
          sessionSnapshot[@"sceneIdentifier"] ?: @"",
          sessionSnapshot[@"sceneToken"] ?: @"",
          sessionSnapshot[@"handleToken"] ?: @"",
          sessionSnapshot[@"phase"] ?: @(-1),
          sessionSnapshot[@"presentationReadiness"] ?: @{},
          shellSnapshot,
          bindingSnapshot);
    if (stateStatus == NOTIFY_STATUS_OK && rawState == 1) {
        if (sampleIndex == 0 && !self.lockStateRecoveryInFlight &&
            self.lockStateRecoveryWitnessSequence != sequence) {
            self.pendingLockStateRecoveryWitnesses =
                [NSMutableArray array];
            MFSmallWindowSessionRecord *interactiveRecord =
                self.sessionRegistry.interactiveRecord;
            MFSmallWindowSessionRecord *mountedRecord =
                self.sessionRegistry.mountedRecord;
            MFSmallWindowSessionRecord *primaryRecord = interactiveRecord ?:
                mountedRecord;
            MFSmallWindowService *primaryWorker = primaryRecord == nil ? nil :
                self.workersByBundle[primaryRecord.bundleIdentifier ?: @""];
            MFSmallWindowSessionContext *primaryContext =
                primaryWorker.context;
            MFSmallWindowCoordinator *primaryCoordinator =
                primaryContext.coordinator;
            id<MFHostedSceneSession> primarySession =
                primaryCoordinator.activeSession;
            NSDictionary<NSString *, id> *primarySnapshot =
                MFSmallWindowSessionDiagnostics(primarySession);
            [self armLockStateRecoveryWitnessForSequence:sequence
                                                  record:primaryRecord
                                                  worker:primaryWorker
                                                 context:primaryContext
                                             coordinator:primaryCoordinator
                                                 session:primarySession
                                         sessionSnapshot:primarySnapshot];
            if (mountedRecord != nil && mountedRecord != primaryRecord) {
                [self capturePendingLockStateRecoveryWitnessForSequence:
                    sequence record:mountedRecord role:@"mounted"];
            }
            if (!self.lockStateRecoveryWitnessArmed) {
                [self promoteNextLockStateRecoveryWitnessForSequence:sequence];
            }
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-batch-armed sequence=%lu witnessCount=%lu interactivePresent=%d mountedPresent=%d allFloatingRolesEnumerated=1",
                  (unsigned long)sequence,
                  (unsigned long)(self.lockStateRecoveryWitnessArmed +
                      self.pendingLockStateRecoveryWitnesses.count),
                  interactiveRecord != nil,
                  mountedRecord != nil);
        }
    } else if (stateStatus == NOTIFY_STATUS_OK && rawState == 0 &&
               !self.lockStateRecoveryInFlight) {
        [self attemptLockStateRecoveryForSequence:sequence
                               debounceGeneration:
            self.lockStateRecoveryDebounceGeneration
                                     finalAttempt:sampleIndex == 2];
    }
}

- (void)armLockStateRecoveryWitnessForSequence:(NSUInteger)sequence
                                         record:(MFSmallWindowSessionRecord *)record
                                         worker:(MFSmallWindowService *)worker
                                        context:(MFSmallWindowSessionContext *)context
                                    coordinator:(MFSmallWindowCoordinator *)coordinator
                                        session:(id<MFHostedSceneSession>)session
                                sessionSnapshot:(NSDictionary<NSString *, id> *)sessionSnapshot {
    NSAssert(NSThread.isMainThread,
             @"Lock-state recovery witnesses must be armed on the main thread.");
    if (self.lockStateRecoveryInFlight ||
        (self.lockStateRecoveryWitnessArmed &&
         (self.lockStateRecoveryWitnessSequence == sequence ||
          self.lockStateRecoveryVisualFreezeActive))) {
        return;
    }
    BOOL replacedExistingWitness = self.lockStateRecoveryWitnessArmed;
    if (replacedExistingWitness) {
        [self clearLockStateRecoveryWitness];
    }
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL coordinatorStateAllowed = coordinator != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    BOOL presentationMatches = record != nil && coordinatorStateAllowed &&
        MFSmallWindowPresentationForCoordinatorState(coordinator.state) ==
            record.presentation;
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL identityAvailable = record != nil && worker != nil && context != nil &&
        coordinator != nil && session != nil &&
        record.recordIdentifier.length > 0 &&
        session.sessionIdentifier.length > 0 &&
        [sessionSnapshot[@"sceneToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"sceneToken"] length] > 0 &&
        [sessionSnapshot[@"handleToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"handleToken"] length] > 0 &&
        MFSmallWindowSessionProcessToken(session).length > 0;
    BOOL admitted = !self.routerTransitionInFlight &&
        identityAvailable && !record.isTransitionInFlight &&
        !context.isTransitionInFlight && presentationMatches &&
        coordinator.activeSession == session &&
        coordinator.activeRequest != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            record.bundleIdentifier] &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        [readiness[@"ready"] isKindOfClass:NSNumber.class] &&
        [readiness[@"ready"] boolValue] && stableFloatingOwner;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-arm-evaluated sequence=%lu admitted=%d routerTransition=%d recordTransition=%d contextTransition=%d presentationMatches=%d sessionReady=%d surfaceReady=%d stableFloatingOwner=%d identityAvailable=%d behaviorMutated=0",
          (unsigned long)sequence,
          admitted,
          self.routerTransitionInFlight,
          record.isTransitionInFlight,
          context.isTransitionInFlight,
          presentationMatches,
          session.phase == MFHostedSceneSessionPhaseReady,
          [readiness[@"ready"] boolValue],
          stableFloatingOwner,
          identityAvailable);
    if (!admitted) {
        if (replacedExistingWitness) {
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-witness-replaced"];
        }
        return;
    }
    self.lockStateRecoveryWitnessArmed = YES;
    self.lockStateRecoveryWitnessSequence = sequence;
    self.lockStateRecoveryWitnessRecord = record;
    self.lockStateRecoveryWitnessWorker = worker;
    self.lockStateRecoveryWitnessContext = context;
    self.lockStateRecoveryWitnessCoordinator = coordinator;
    self.lockStateRecoveryWitnessSession = session;
    self.lockStateRecoveryWitnessRecordGeneration =
        record.operationGeneration;
    self.lockStateRecoveryWitnessCallbackGeneration =
        context.callbackGeneration;
    self.lockStateRecoveryWitnessRecordIdentifier =
        record.recordIdentifier ?: @"";
    self.lockStateRecoveryWitnessSessionIdentifier =
        session.sessionIdentifier ?: @"";
    self.lockStateRecoveryWitnessSceneToken =
        sessionSnapshot[@"sceneToken"] ?: @"";
    self.lockStateRecoveryWitnessHandleToken =
        sessionSnapshot[@"handleToken"] ?: @"";
    self.lockStateRecoveryWitnessProcessToken =
        MFSmallWindowSessionProcessToken(session);
    self.lockStateRecoveryWitnessRole =
        record == self.sessionRegistry.mountedRecord ? @"mounted" :
        @"interactive";
    NSError *freezeError = nil;
    BOOL alreadyFrozen = self.lockStateRecoveryVisualFreezeActive;
    BOOL visualFrozen = alreadyFrozen;
    if (!visualFrozen) {
        visualFrozen = [context.presenter
            freezeClientSurfaceWithReason:@"lock-state-witness-armed"
                                    error:&freezeError];
        self.lockStateRecoveryVisualFreezeActive = visualFrozen;
    }
    if (visualFrozen) {
        self.lockStateRecoveryVisualFreezeSequence = sequence;
    }
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-captured sequence=%lu role=%@ presentation=%@ success=%d alreadyFrozen=%d sceneToken=%@ handleToken=%@ processToken=%@ error=%@ inMemoryOnly=1 interactiveSnapshot=0",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(record.presentation),
          visualFrozen,
          alreadyFrozen,
          self.lockStateRecoveryWitnessSceneToken,
          self.lockStateRecoveryWitnessHandleToken,
          self.lockStateRecoveryWitnessProcessToken,
          freezeError.localizedDescription ?: @"");
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-armed sequence=%lu role=%@ presentation=%@ recordGeneration=%lu callbackGeneration=%lu sessionToken=%@ sceneToken=%@ handleToken=%@ processToken=%@ stateSemanticsApplied=1 behaviorMutated=%d visualFreezeActive=%d",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(record.presentation),
          (unsigned long)self.lockStateRecoveryWitnessRecordGeneration,
          (unsigned long)self.lockStateRecoveryWitnessCallbackGeneration,
          MFSmallWindowObjectToken(session),
          self.lockStateRecoveryWitnessSceneToken,
          self.lockStateRecoveryWitnessHandleToken,
          self.lockStateRecoveryWitnessProcessToken,
          visualFrozen,
          self.lockStateRecoveryVisualFreezeActive);
}

- (void)capturePendingLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence
                                                     record:
            (MFSmallWindowSessionRecord *)record
                                                       role:(NSString *)role {
    MFSmallWindowService *worker = record == nil ? nil :
        self.workersByBundle[record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL coordinatorStateAllowed = coordinator != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    BOOL presentationMatches = record != nil && coordinatorStateAllowed &&
        MFSmallWindowPresentationForCoordinatorState(coordinator.state) ==
            record.presentation;
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL identityAvailable = record != nil && worker != nil && context != nil &&
        coordinator != nil && session != nil &&
        record.recordIdentifier.length > 0 &&
        session.sessionIdentifier.length > 0 &&
        [sessionSnapshot[@"sceneToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"sceneToken"] length] > 0 &&
        [sessionSnapshot[@"handleToken"] isKindOfClass:NSString.class] &&
        [sessionSnapshot[@"handleToken"] length] > 0 &&
        MFSmallWindowSessionProcessToken(session).length > 0;
    BOOL admitted = !self.routerTransitionInFlight && identityAvailable &&
        !record.isTransitionInFlight && !context.isTransitionInFlight &&
        presentationMatches && coordinator.activeSession == session &&
        coordinator.activeRequest != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            record.bundleIdentifier] &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        [readiness[@"ready"] boolValue] && stableFloatingOwner;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-role-arm-evaluated sequence=%lu role=%@ presentation=%@ admitted=%d presentationMatches=%d sessionReady=%d surfaceReady=%d stableFloatingOwner=%d identityAvailable=%d behaviorMutated=0",
          (unsigned long)sequence,
          role ?: @"mounted",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          admitted,
          presentationMatches,
          session.phase == MFHostedSceneSessionPhaseReady,
          [readiness[@"ready"] boolValue],
          stableFloatingOwner,
          identityAvailable);
    if (!admitted) {
        return;
    }

    NSError *freezeError = nil;
    BOOL visualFrozen = [context.presenter
        freezeClientSurfaceWithReason:@"lock-state-witness-armed"
                                error:&freezeError];
    MFSmallWindowLockRecoveryWitness *witness =
        [MFSmallWindowLockRecoveryWitness new];
    witness.record = record;
    witness.worker = worker;
    witness.context = context;
    witness.coordinator = coordinator;
    witness.session = session;
    witness.presentation = record.presentation;
    witness.role = role.length > 0 ? role : @"mounted";
    witness.sequence = sequence;
    witness.recordGeneration = record.operationGeneration;
    witness.callbackGeneration = context.callbackGeneration;
    witness.recordIdentifier = record.recordIdentifier ?: @"";
    witness.sessionIdentifier = session.sessionIdentifier ?: @"";
    witness.sceneToken = sessionSnapshot[@"sceneToken"] ?: @"";
    witness.handleToken = sessionSnapshot[@"handleToken"] ?: @"";
    witness.processToken = MFSmallWindowSessionProcessToken(session);
    witness.visualFrozen = visualFrozen;
    if (self.pendingLockStateRecoveryWitnesses == nil) {
        self.pendingLockStateRecoveryWitnesses = [NSMutableArray array];
    }
    [self.pendingLockStateRecoveryWitnesses addObject:witness];
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-captured sequence=%lu role=%@ presentation=%@ success=%d alreadyFrozen=0 sceneToken=%@ handleToken=%@ processToken=%@ error=%@ inMemoryOnly=1 interactiveSnapshot=0",
          (unsigned long)sequence,
          witness.role,
          MFSmallWindowPresentationName(witness.presentation),
          visualFrozen,
          witness.sceneToken,
          witness.handleToken,
          witness.processToken,
          freezeError.localizedDescription ?: @"");
}

- (BOOL)promoteNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence {
    if (self.pendingLockStateRecoveryWitnesses.count == 0) {
        return NO;
    }
    MFSmallWindowLockRecoveryWitness *witness =
        self.pendingLockStateRecoveryWitnesses.firstObject;
    [self.pendingLockStateRecoveryWitnesses removeObjectAtIndex:0];
    self.lockStateRecoveryWitnessArmed = YES;
    self.lockStateRecoveryWitnessSequence = witness.sequence;
    self.lockStateRecoveryWitnessRecord = witness.record;
    self.lockStateRecoveryWitnessWorker = witness.worker;
    self.lockStateRecoveryWitnessContext = witness.context;
    self.lockStateRecoveryWitnessCoordinator = witness.coordinator;
    self.lockStateRecoveryWitnessSession = witness.session;
    self.lockStateRecoveryWitnessRecordGeneration = witness.recordGeneration;
    self.lockStateRecoveryWitnessCallbackGeneration =
        witness.callbackGeneration;
    self.lockStateRecoveryWitnessRecordIdentifier =
        witness.recordIdentifier ?: @"";
    self.lockStateRecoveryWitnessSessionIdentifier =
        witness.sessionIdentifier ?: @"";
    self.lockStateRecoveryWitnessSceneToken = witness.sceneToken ?: @"";
    self.lockStateRecoveryWitnessHandleToken = witness.handleToken ?: @"";
    self.lockStateRecoveryWitnessProcessToken = witness.processToken ?: @"";
    self.lockStateRecoveryWitnessRole = witness.role ?: @"mounted";
    self.lockStateRecoveryVisualFreezeActive = witness.visualFrozen;
    self.lockStateRecoveryVisualFreezeSequence = witness.visualFrozen ?
        witness.sequence : 0;
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-role-activated sequence=%lu role=%@ presentation=%@ remainingWitnessCount=%lu visualFreezeActive=%d",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole,
          MFSmallWindowPresentationName(witness.presentation),
          (unsigned long)self.pendingLockStateRecoveryWitnesses.count,
          self.lockStateRecoveryVisualFreezeActive);
    return YES;
}

- (BOOL)advanceToNextLockStateRecoveryWitnessForSequence:
            (NSUInteger)sequence {
    if (![self promoteNextLockStateRecoveryWitnessForSequence:sequence]) {
        return NO;
    }
    [self attemptLockStateRecoveryForSequence:sequence
                           debounceGeneration:
        self.lockStateRecoveryDebounceGeneration
                                 finalAttempt:YES];
    return YES;
}

- (void)attemptLockStateRecoveryForSequence:(NSUInteger)sequence
                         debounceGeneration:(NSUInteger)debounceGeneration
                               finalAttempt:(BOOL)finalAttempt {
    NSAssert(NSThread.isMainThread,
             @"Lock-state recovery must run on the main thread.");
    uint64_t rawState = UINT64_MAX;
    uint32_t stateStatus = MFSmallWindowLockStateNotifyToken < 0 ?
        UINT32_MAX : notify_get_state(MFSmallWindowLockStateNotifyToken,
                                      &rawState);
    MFSmallWindowSessionRecord *record =
        self.lockStateRecoveryWitnessRecord ?:
            self.sessionRegistry.focusedRecord;
    MFSmallWindowService *worker = self.lockStateRecoveryWitnessWorker ?:
        (record == nil ? nil :
            self.workersByBundle[record.bundleIdentifier ?: @""]);
    MFSmallWindowSessionContext *context =
        self.lockStateRecoveryWitnessContext ?: worker.context;
    MFSmallWindowCoordinator *coordinator =
        self.lockStateRecoveryWitnessCoordinator ?: context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSDictionary<NSString *, id> *sessionSnapshot =
        MFSmallWindowSessionDiagnostics(session);
    NSDictionary<NSString *, id> *readiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
        sessionSnapshot[@"presentationReadiness"] : @{};
    BOOL debounceStable = debounceGeneration ==
        self.lockStateRecoveryDebounceGeneration &&
        sequence == self.lockStateDiagnosticSequence;
    BOOL rawUnlockStable = stateStatus == NOTIFY_STATUS_OK && rawState == 0;
    NSString *sharedLockRoute = nil;
    MFSystemLockStateResolution sharedLockState =
        MFResolveSystemLockState(&sharedLockRoute);
    BOOL explicitlyUnlocked = sharedLockState ==
        MFSystemLockStateResolutionUnlocked;
    BOOL exactObjectIdentity = self.lockStateRecoveryWitnessArmed &&
        record == self.lockStateRecoveryWitnessRecord &&
        worker == self.lockStateRecoveryWitnessWorker &&
        context == self.lockStateRecoveryWitnessContext &&
        coordinator == self.lockStateRecoveryWitnessCoordinator &&
        session == self.lockStateRecoveryWitnessSession;
    BOOL exactValueIdentity = exactObjectIdentity &&
        [record.recordIdentifier isEqualToString:
            self.lockStateRecoveryWitnessRecordIdentifier] &&
        [session.sessionIdentifier isEqualToString:
            self.lockStateRecoveryWitnessSessionIdentifier] &&
        [sessionSnapshot[@"sceneToken"] isEqualToString:
            self.lockStateRecoveryWitnessSceneToken] &&
        [sessionSnapshot[@"handleToken"] isEqualToString:
            self.lockStateRecoveryWitnessHandleToken] &&
        [MFSmallWindowSessionProcessToken(session) isEqualToString:
            self.lockStateRecoveryWitnessProcessToken];
    BOOL generationMatches = exactObjectIdentity &&
        record.operationGeneration ==
            self.lockStateRecoveryWitnessRecordGeneration &&
        context.callbackGeneration ==
            self.lockStateRecoveryWitnessCallbackGeneration;
    BOOL coordinatorStateAllowed = coordinator != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    BOOL presentationMatches = coordinatorStateAllowed && record != nil &&
        MFSmallWindowPresentationForCoordinatorState(coordinator.state) ==
            record.presentation;
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL stateAllowsRebind = !self.routerTransitionInFlight && record != nil &&
        !record.isTransitionInFlight && context != nil &&
        !context.isTransitionInFlight && coordinatorStateAllowed &&
        presentationMatches && session != nil &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        coordinator.activeRequest != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            record.bundleIdentifier] && stableFloatingOwner;
    BOOL readinessAuthoritativelyLost =
        MFSmallWindowLockRecoveryReadinessIsAuthoritativelyLost(readiness);
    BOOL readinessRequiresImmediateRebind =
        MFSmallWindowLockRecoveryReadinessRequiresImmediateRebind(readiness);
    BOOL readinessLost = readinessAuthoritativelyLost ||
        readinessRequiresImmediateRebind;
    BOOL admitted = !self.lockStateRecoveryInFlight && debounceStable &&
        rawUnlockStable && explicitlyUnlocked && exactValueIdentity &&
        generationMatches &&
        stateAllowsRebind && readinessLost;
    NSString *reason = admitted ? @"same-scene-rebind" :
        (!debounceStable ? @"debounce-superseded" :
        (!rawUnlockStable ? @"not-stably-unlocked" :
        (!explicitlyUnlocked ? @"shared-lock-not-unlocked" :
        (!exactValueIdentity ? @"identity-changed" :
        (!generationMatches ? @"generation-changed" :
        (!stateAllowsRebind ? @"state-or-owner-ineligible" :
        (!readinessLost ? @"surface-not-authoritatively-lost" :
         @"recovery-already-in-flight")))))));
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-evaluated sequence=%lu lockSequence=%lu role=%@ sampleZeroImmediate=1 finalAttempt=%d debounceStable=%d rawUnlockStable=%d explicitlyUnlocked=%d sharedLockRoute=%@ exactObjectIdentity=%d exactValueIdentity=%d generationMatches=%d stateAllowsRebind=%d readinessAuthoritativelyLost=%d readinessRequiresImmediateRebind=%d recoveryInFlight=%d admitted=%d reason=%@ recordGeneration=%lu callbackGeneration=%lu coordinatorState=%@ presentation=%@ readiness=%@ sameSceneOnly=1 behaviorMutated=0",
          (unsigned long)sequence,
          (unsigned long)self.lockStateRecoveryWitnessSequence,
          self.lockStateRecoveryWitnessRole ?: @"interactive",
          finalAttempt,
          debounceStable,
          rawUnlockStable,
          explicitlyUnlocked,
          sharedLockRoute ?: @"",
          exactObjectIdentity,
          exactValueIdentity,
          generationMatches,
          stateAllowsRebind,
          readinessAuthoritativelyLost,
          readinessRequiresImmediateRebind,
          self.lockStateRecoveryInFlight,
          admitted,
          reason,
          (unsigned long)record.operationGeneration,
          (unsigned long)context.callbackGeneration,
          coordinator == nil ? @"none" :
              MFSmallWindowStateName(coordinator.state),
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          readiness);
    if (!admitted) {
        BOOL stableIdentityState = exactValueIdentity && generationMatches &&
            stateAllowsRebind;
        NSDictionary<NSString *, id> *existingFrozenBinding = nil;
        BOOL existingReadinessLive = [readiness[@"ready"] boolValue] &&
            [readiness[@"presenterReady"] boolValue] &&
            [readiness[@"contentStateReadable"] boolValue] &&
            [readiness[@"contentState"] integerValue] == 2 &&
            [readiness[@"layerCount"] unsignedIntegerValue] > 0;
        BOOL existingBindingLive =
            !self.lockStateRecoveryVisualFreezeActive ||
            [context.presenter
                hasRecoverableFrozenSurfaceBindingForSession:session
                                                 diagnostics:
                    &existingFrozenBinding];
        BOOL canThawWithoutRebind = debounceStable && rawUnlockStable &&
            explicitlyUnlocked && stableIdentityState &&
            !readinessLost && existingReadinessLive && existingBindingLive &&
            finalAttempt;
        if (canThawWithoutRebind) {
            BOOL thawed = [self thawLockStateRecoveryVisualForWorker:worker
                                                              reason:
                @"surface-remained-live"];
            NSDictionary<NSString *, id> *contract = nil;
            NSError *contractError = nil;
            BOOL stable = thawed && [self validateFloatingContractForWorker:
                worker
                expectedPresentation:record.presentation
                requireSettled:YES
                diagnostics:&contract
                error:&contractError];
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-not-needed-live success=%d sequence=%lu thawed=%d binding=%@ contract=%@ error=%@",
                  stable,
                  (unsigned long)sequence,
                  thawed,
                  existingFrozenBinding ?: @{},
                  contract ?: @{},
                  contractError.localizedDescription ?: @"");
            [self clearLockStateRecoveryWitness];
            if (!stable) {
                self.lockStateRecoveryVisualFreezeActive = NO;
                self.lockStateRecoveryVisualFreezeSequence = 0;
                [self requestCloseWorker:worker
                                  reason:@"lock-recovery-live-thaw-failed"];
                if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                        sequence]) {
                    return;
                }
                [self drainPendingLauncherIntentForReason:
                    @"lock-recovery-role-failed"];
                return;
            }
            if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                    sequence]) {
                return;
            }
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-not-needed-live"];
            return;
        }
        BOOL awaitNextSample = debounceStable && rawUnlockStable &&
            stableIdentityState && !finalAttempt &&
            (!explicitlyUnlocked || !readinessLost);
        if (awaitNextSample) {
            NSLog(@"[MeiFlow] small-window lock-state stage=recovery-awaiting-readiness sequence=%lu finalAttempt=0 visualFreezeActive=%d",
                  (unsigned long)sequence,
                  self.lockStateRecoveryVisualFreezeActive);
            return;
        }
        if (debounceStable) {
            BOOL noRecoveryNeeded = rawUnlockStable &&
                explicitlyUnlocked && stableIdentityState &&
                !readinessLost;
            BOOL thawed = noRecoveryNeeded &&
                [self thawLockStateRecoveryVisualForWorker:worker
                                                    reason:
                    @"lock-recovery-not-needed"];
            BOOL mustCloseFrozenVisual =
                self.lockStateRecoveryVisualFreezeActive && !thawed;
            if (mustCloseFrozenVisual) {
                self.lockStateRecoveryVisualFreezeActive = NO;
                self.lockStateRecoveryVisualFreezeSequence = 0;
            }
            [self clearLockStateRecoveryWitness];
            if (mustCloseFrozenVisual && worker != nil) {
                [self requestCloseWorker:worker
                                  reason:@"lock-recovery-no-safe-thaw"];
                if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                        sequence]) {
                    return;
                }
                [self drainPendingLauncherIntentForReason:
                    @"lock-recovery-role-failed"];
                return;
            }
            if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                    sequence]) {
                return;
            }
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-not-needed"];
        }
        return;
    }

    self.lockStateRecoveryInFlight = YES;
    self.lockStateRecoveryWitnessArmed = NO;
    NSString *expectedSessionIdentifier =
        [self.lockStateRecoveryWitnessSessionIdentifier copy];
    NSString *expectedSceneToken =
        [self.lockStateRecoveryWitnessSceneToken copy];
    NSString *expectedHandleToken =
        [self.lockStateRecoveryWitnessHandleToken copy];
    NSString *expectedProcessToken =
        [self.lockStateRecoveryWitnessProcessToken copy];
    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-started sequence=%lu role=%@ presentation=%@ sessionIdentifier=%@ sceneToken=%@ handleToken=%@ processToken=%@ immediateFromRawUnlock=1 oldVisibleDebounceMs=0 visualFreezeActive=%d sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1",
          (unsigned long)sequence,
          self.lockStateRecoveryWitnessRole ?: @"interactive",
          record == nil ? @"none" :
              MFSmallWindowPresentationName(record.presentation),
          expectedSessionIdentifier,
          expectedSceneToken,
          expectedHandleToken,
          expectedProcessToken,
          self.lockStateRecoveryVisualFreezeActive);
    __weak typeof(self) weakSelf = self;
    [coordinator rebindActiveSurfaceWithCompletion:^(NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            return;
        }
        [self finishLockStateRecoveryForSequence:sequence
                                     rebindError:error
                                         attempt:0];
    }];
}

- (BOOL)thawLockStateRecoveryVisualForWorker:
            (MFSmallWindowService *)worker
                                         reason:(NSString *)reason {
    if (!self.lockStateRecoveryVisualFreezeActive) {
        return YES;
    }
    MFFlymeWindowShellPresenter *presenter = worker.context.presenter;
    NSError *resumeError = nil;
    BOOL resumed = presenter != nil &&
        [presenter resumeClientSurfaceWithReason:@"lock-recovery-live-ready"
                                           error:&resumeError];
    NSLog(@"[MeiFlow] small-window lock-state stage=visual-freeze-thawed success=%d role=%@ presentation=%@ reason=%@ freezeSequence=%lu bundle=%@ error=%@ liveInputRestored=%d",
          resumed,
          self.lockStateRecoveryWitnessRole ?: @"interactive",
          self.lockStateRecoveryWitnessRecord == nil ? @"none" :
              MFSmallWindowPresentationName(
                  self.lockStateRecoveryWitnessRecord.presentation),
          reason ?: @"",
          (unsigned long)self.lockStateRecoveryVisualFreezeSequence,
          worker.context.bundleIdentifier ?: @"",
          resumeError.localizedDescription ?: @"",
          resumed);
    if (resumed) {
        self.lockStateRecoveryVisualFreezeActive = NO;
        self.lockStateRecoveryVisualFreezeSequence = 0;
    }
    return resumed;
}

- (void)finishLockStateRecoveryForSequence:(NSUInteger)sequence
                                rebindError:(NSError *)rebindError
                                    attempt:(NSUInteger)attempt {
    NSAssert(NSThread.isMainThread,
             @"Lock recovery visual completion must run on main.");
    MFSmallWindowSessionRecord *record =
        self.lockStateRecoveryWitnessRecord;
    MFSmallWindowService *worker = self.lockStateRecoveryWitnessWorker;
    MFSmallWindowSessionContext *context =
        self.lockStateRecoveryWitnessContext;
    MFSmallWindowCoordinator *coordinator =
        self.lockStateRecoveryWitnessCoordinator;
    id<MFHostedSceneSession> oldSession =
        self.lockStateRecoveryWitnessSession;
    if (record == nil || worker == nil || context == nil ||
        coordinator == nil || oldSession == nil) {
        self.lockStateRecoveryInFlight = NO;
        [self clearLockStateRecoveryWitness];
        if (![self advanceToNextLockStateRecoveryWitnessForSequence:
                sequence]) {
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-role-missing"];
        }
        return;
    }
    MFSmallWindowSessionRecord *liveRecord =
        [self.sessionRegistry recordForBundleIdentifier:
            record.bundleIdentifier ?: @""];
    MFSmallWindowService *liveWorker = liveRecord == nil ? nil :
        self.workersByBundle[liveRecord.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *liveContext = liveWorker.context;
    MFSmallWindowCoordinator *liveCoordinator = liveContext.coordinator;
    id<MFHostedSceneSession> liveSession = liveCoordinator.activeSession;
    NSDictionary<NSString *, id> *liveSnapshot =
        MFSmallWindowSessionDiagnostics(liveSession);
    NSDictionary<NSString *, id> *readiness =
        [liveSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            liveSnapshot[@"presentationReadiness"] : @{};
    BOOL sameSceneObjectAfter =
        [liveSession respondsToSelector:@selector(sceneObject)] &&
        [oldSession respondsToSelector:@selector(sceneObject)] &&
        liveSession.sceneObject == oldSession.sceneObject;
    BOOL sameHandleObjectAfter =
        [liveSession respondsToSelector:@selector(sceneHandleObject)] &&
        [oldSession respondsToSelector:@selector(sceneHandleObject)] &&
        liveSession.sceneHandleObject == oldSession.sceneHandleObject;
    BOOL sameIdentityAfter = liveRecord == record &&
        liveWorker == worker && liveContext == context &&
        liveCoordinator == coordinator && liveSession != nil &&
        sameSceneObjectAfter && sameHandleObjectAfter &&
        [liveSnapshot[@"sceneToken"] isEqualToString:
            self.lockStateRecoveryWitnessSceneToken] &&
        [liveSnapshot[@"handleToken"] isEqualToString:
            self.lockStateRecoveryWitnessHandleToken] &&
        [MFSmallWindowSessionProcessToken(liveSession) isEqualToString:
            self.lockStateRecoveryWitnessProcessToken];
    NSString *lockRoute = nil;
    MFSystemLockStateResolution lockState =
        MFResolveSystemLockState(&lockRoute);
    BOOL explicitlyUnlocked = lockState ==
        MFSystemLockStateResolutionUnlocked;
    BOOL replacementReady = [readiness[@"ready"] boolValue] &&
        [readiness[@"presenterReady"] boolValue] &&
        [readiness[@"contentStateReadable"] boolValue] &&
        [readiness[@"contentState"] integerValue] == 2 &&
        [readiness[@"layerCount"] unsignedIntegerValue] > 0;
    NSDictionary<NSString *, id> *binding = nil;
    BOOL liveBinding = sameIdentityAfter &&
        (self.lockStateRecoveryVisualFreezeActive ?
            [liveContext.presenter
                hasRecoverableFrozenSurfaceBindingForSession:liveSession
                                                 diagnostics:&binding] :
            [liveContext.presenter hasLiveSurfaceBindingForSession:liveSession
                                                       diagnostics:&binding]);
    BOOL readyToThaw = rebindError == nil && sameIdentityAfter &&
        explicitlyUnlocked && replacementReady && liveBinding;
    if (readyToThaw) {
        BOOL visualFreezeCoveredGap =
            self.lockStateRecoveryVisualFreezeActive;
        BOOL thawed = [self thawLockStateRecoveryVisualForWorker:liveWorker
                                                          reason:
            @"replacement-live-ready"];
        NSDictionary<NSString *, id> *contract = nil;
        NSError *contractError = nil;
        BOOL stable = thawed && [self validateFloatingContractForWorker:
            liveWorker
            expectedPresentation:liveRecord.presentation
            requireSettled:YES
            diagnostics:&contract
            error:&contractError];
        NSLog(@"[MeiFlow] small-window lock-state stage=recovery-completed sequence=%lu role=%@ presentation=%@ success=%d sameIdentityAfter=%d sameSessionLease=%d sameSceneObject=%d sameHandleObject=%d previousSessionIdentifier=%@ sessionIdentifier=%@ sceneToken=%@ handleToken=%@ processToken=%@ readiness=%@ liveBinding=%d binding=%@ thawed=%d stableAfterThaw=%d contract=%@ error=%@ contractError=%@ ownerResumeUsed=1 immediateFromRawUnlock=1 visualFreezeCoveredGap=%d sameSceneOnly=1 restartApp=0 createScene=0 behaviorMutated=1",
              (unsigned long)sequence,
              self.lockStateRecoveryWitnessRole ?: @"interactive",
              liveRecord == nil ? @"none" :
                  MFSmallWindowPresentationName(liveRecord.presentation),
              stable,
              sameIdentityAfter,
              liveSession == oldSession,
              sameSceneObjectAfter,
              sameHandleObjectAfter,
              self.lockStateRecoveryWitnessSessionIdentifier ?: @"",
              liveSession.sessionIdentifier ?: @"",
              liveSnapshot[@"sceneToken"] ?: @"",
              liveSnapshot[@"handleToken"] ?: @"",
              MFSmallWindowSessionProcessToken(liveSession),
              readiness,
              liveBinding,
              binding ?: @{},
              thawed,
              stable,
              contract ?: @{},
              rebindError.localizedDescription ?: @"",
              contractError.localizedDescription ?: @"",
              visualFreezeCoveredGap);
        self.lockStateRecoveryInFlight = NO;
        if (!stable) {
            self.lockStateRecoveryVisualFreezeActive = NO;
            self.lockStateRecoveryVisualFreezeSequence = 0;
            [self clearLockStateRecoveryWitness];
            [self requestCloseWorker:liveWorker
                              reason:@"lock-recovery-thaw-contract-failed"];
            if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                    sequence]) {
                return;
            }
            [self drainPendingLauncherIntentForReason:
                @"lock-recovery-role-failed"];
            return;
        }
        [self clearLockStateRecoveryWitness];
        if ([self advanceToNextLockStateRecoveryWitnessForSequence:
                sequence]) {
            return;
        }
        [self drainPendingLauncherIntentForReason:
            @"lock-recovery-completed"];
        return;
    }

    if (!explicitlyUnlocked) {
        NSLog(@"[MeiFlow] small-window lock-state stage=recovery-relocked sequence=%lu attempt=%lu lockState=%@ lockRoute=%@ visualFreezeActive=%d revealIssued=0",
              (unsigned long)sequence,
              (unsigned long)attempt,
              MFSystemLockStateResolutionName(lockState),
              lockRoute ?: @"",
              self.lockStateRecoveryVisualFreezeActive);
        self.lockStateRecoveryInFlight = NO;
        [self clearLockStateRecoveryWitness];
        [self.pendingLockStateRecoveryWitnesses removeAllObjects];
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleLockStateDiagnosticNotification];
        });
        return;
    }

    if (rebindError == nil && sameIdentityAfter && attempt < 6) {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
            (int64_t)(0.05 * NSEC_PER_SEC)),
            dispatch_get_main_queue(), ^{
            [self finishLockStateRecoveryForSequence:sequence
                                         rebindError:nil
                                             attempt:attempt + 1];
        });
        return;
    }

    NSLog(@"[MeiFlow] small-window lock-state stage=recovery-live-timeout sequence=%lu attempts=%lu sameIdentityAfter=%d replacementReady=%d liveBinding=%d visualFreezeActive=%d error=%@ staticSnapshotInteractive=0 failClosedClose=1",
          (unsigned long)sequence,
          (unsigned long)(attempt + 1),
          sameIdentityAfter,
          replacementReady,
          liveBinding,
          self.lockStateRecoveryVisualFreezeActive,
          rebindError.localizedDescription ?: @"");
    self.lockStateRecoveryInFlight = NO;
    self.lockStateRecoveryVisualFreezeActive = NO;
    self.lockStateRecoveryVisualFreezeSequence = 0;
    [self clearLockStateRecoveryWitness];
    if (liveWorker != nil) {
        [self requestCloseWorker:liveWorker
                          reason:@"lock-recovery-live-timeout"];
    }
    if ([self advanceToNextLockStateRecoveryWitnessForSequence:sequence]) {
        return;
    }
    [self drainPendingLauncherIntentForReason:
        @"lock-recovery-role-failed"];
}

- (void)clearLockStateRecoveryWitness {
    self.lockStateRecoveryWitnessArmed = NO;
    self.lockStateRecoveryWitnessSequence = 0;
    self.lockStateRecoveryWitnessRecord = nil;
    self.lockStateRecoveryWitnessWorker = nil;
    self.lockStateRecoveryWitnessContext = nil;
    self.lockStateRecoveryWitnessCoordinator = nil;
    self.lockStateRecoveryWitnessSession = nil;
    self.lockStateRecoveryWitnessRecordGeneration = 0;
    self.lockStateRecoveryWitnessCallbackGeneration = 0;
    self.lockStateRecoveryWitnessRecordIdentifier = @"";
    self.lockStateRecoveryWitnessSessionIdentifier = @"";
    self.lockStateRecoveryWitnessSceneToken = @"";
    self.lockStateRecoveryWitnessHandleToken = @"";
    self.lockStateRecoveryWitnessProcessToken = @"";
    self.lockStateRecoveryWitnessRole = @"";
}

- (void)showStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier {
    [self hideStartupCover];
    self.context.startupRepresentationMetadata = @{};
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    if (scene == nil) {
        return;
    }
    CGRect bounds = scene.coordinateSpace.bounds;
    if (CGRectIsEmpty(bounds)) {
        return;
    }
    MFPassThroughWindow *window = [[MFPassThroughWindow alloc]
        initWithWindowScene:scene];
    window.frame = bounds;
    window.backgroundColor = UIColor.clearColor;
    window.windowLevel = MFSmallWindowStartupRepresentationWindowLevel();
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    BOOL switcherOccluded = root.switcherVisualOcclusionActive;
    window.alpha = switcherOccluded ? 0.0 : 1.0;
    window.userInteractionEnabled = !switcherOccluded;
    UIViewController *rootController = [UIViewController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    window.rootViewController = rootController;
    window.passThroughBackgroundView = rootController.view;

    CGSize estimatedNativeHostSize = bounds.size;
    MFSmallWindowLightweightGeometry geometry =
        MFSmallWindowStartupGeometry(
            bundleIdentifier,
            bounds,
            window.safeAreaInsets,
            estimatedNativeHostSize
        );
    if (!geometry.valid) {
        window.hidden = YES;
        window.rootViewController = nil;
        self.context.startupRepresentationMetadata = @{
            @"kind": @"unavailable-invalid-lightweight-geometry",
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"geometry": MFSmallWindowStartupGeometryMetadata(
                geometry, estimatedNativeHostSize, @"estimated")
        };
        return;
    }
    NSDictionary<NSString *, id> *metadata = nil;
    UIView *card = [self.launchRepresentationProvider
        representationViewForBundleIdentifier:bundleIdentifier
                                         frame:CGRectMake(
                                             0.0, 0.0,
                                             geometry.contentSize.width,
                                             geometry.contentSize.height)
                                      metadata:&metadata];
    NSMutableDictionary<NSString *, id> *representationMetadata =
        [metadata mutableCopy] ?: [NSMutableDictionary dictionary];
    representationMetadata[@"geometry"] =
        MFSmallWindowStartupGeometryMetadata(
            geometry, estimatedNativeHostSize, @"estimated");
    representationMetadata[@"geometryPreferenceKeys"] = @{
        @"scale": MFSmallWindowGlobalGeometryPreferenceKey(@"Scale"),
        @"centerXRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterXRatio"),
        @"centerYRatio":
            MFSmallWindowGlobalGeometryPreferenceKey(@"CenterYRatio")
    };
    representationMetadata[@"geometryStorageScope"] = @"global";
    representationMetadata[@"legacyPerBundleGeometryFallbackEnabled"] = @YES;
    self.context.startupRepresentationMetadata =
        [representationMetadata copy];
    if (card == nil) {
        window.hidden = YES;
        window.rootViewController = nil;
        return;
    }
    card.userInteractionEnabled = NO;
    CGRect targetContentFrame = MFSmallWindowCGRectFromGeometryRect(
        geometry.contentVisualFrame);
    card.center = CGPointMake(CGRectGetMidX(targetContentFrame),
                              CGRectGetMidY(targetContentFrame));
    [rootController.view addSubview:card];
    card.alpha = 0.0;
    card.transform = CGAffineTransformMakeScale(geometry.scale * 0.94,
                                                geometry.scale * 0.94);
    window.hidden = NO;
    [UIView animateWithDuration:0.16 animations:^{
        card.alpha = 1.0;
        card.transform = CGAffineTransformMakeScale(geometry.scale,
                                                    geometry.scale);
    }];
    self.context.startupCoverWindow = window;
    self.context.startupCoverContentView = card;
    self.context.startupCoverGeneration += 1;
    NSUInteger generation = self.context.startupCoverGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(10.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.context.startupCoverGeneration == generation) {
            [self hideStartupCover];
        }
    });
}

- (void)reconcileStartupCoverForBundleIdentifier:(NSString *)bundleIdentifier
                                  nativeHostSize:(CGSize)nativeHostSize
                                       presenter:
        (MFFlymeWindowShellPresenter *)presenter {
    MFPassThroughWindow *window = self.context.startupCoverWindow;
    UIView *contentView = self.context.startupCoverContentView;
    if (window == nil || contentView == nil || presenter == nil ||
        bundleIdentifier.length == 0 || nativeHostSize.width <= 0.0 ||
        nativeHostSize.height <= 0.0) {
        return;
    }
    MFSmallWindowLightweightGeometry geometry =
        MFSmallWindowStartupGeometry(
            bundleIdentifier,
            window.bounds,
            window.safeAreaInsets,
            nativeHostSize
        );
    if (!geometry.valid) {
        return;
    }

    NSDictionary<NSString *, id> *shell = [presenter diagnosticSnapshot];
    CGRect actualShellFrame = CGRectFromString(
        [shell[@"shellFrame"] isKindOfClass:NSString.class] ?
            shell[@"shellFrame"] : @"");
    CGRect expectedShellFrame = MFSmallWindowCGRectFromGeometryRect(
        geometry.shellVisualFrame);
    double shellFrameDelta = CGRectIsEmpty(actualShellFrame) ? INFINITY :
        MFSmallWindowGeometryRectMaximumDelta(
            MFSmallWindowGeometryRectFromCGRect(expectedShellFrame),
            MFSmallWindowGeometryRectFromCGRect(actualShellFrame)
        );
    // The attached presenter is authoritative for this exact transition. Use
    // its already-staged shell origin as a final bridge if UIKit reported a
    // different safe-area value between the two sibling windows. Width,
    // height and scale still come from the shared pure geometry contract.
    CGRect targetContentFrame = MFSmallWindowCGRectFromGeometryRect(
        geometry.contentVisualFrame);
    BOOL usedAttachedShellOrigin = !CGRectIsEmpty(actualShellFrame) &&
        isfinite(actualShellFrame.origin.x) &&
        isfinite(actualShellFrame.origin.y);
    if (usedAttachedShellOrigin) {
        targetContentFrame.origin = actualShellFrame.origin;
    }
    CGRect frameBeforeReconcile = contentView.frame;
    [contentView.layer removeAllAnimations];
    [UIView performWithoutAnimation:^{
        contentView.bounds = CGRectMake(
            0.0, 0.0,
            geometry.contentSize.width,
            geometry.contentSize.height
        );
        contentView.center = CGPointMake(CGRectGetMidX(targetContentFrame),
                                         CGRectGetMidY(targetContentFrame));
        contentView.transform = CGAffineTransformMakeScale(geometry.scale,
                                                           geometry.scale);
        contentView.alpha = 1.0;
        [contentView setNeedsLayout];
        [contentView layoutIfNeeded];
    }];

    double coverFrameDelta = MFSmallWindowGeometryRectMaximumDelta(
        MFSmallWindowGeometryRectFromCGRect(targetContentFrame),
        MFSmallWindowGeometryRectFromCGRect(contentView.frame)
    );
    double reconciliationDelta = MFSmallWindowGeometryRectMaximumDelta(
        MFSmallWindowGeometryRectFromCGRect(frameBeforeReconcile),
        MFSmallWindowGeometryRectFromCGRect(targetContentFrame)
    );
    BOOL aligned = isfinite(shellFrameDelta) &&
        shellFrameDelta <= MFSmallWindowStartupFrameAlignmentTolerance &&
        coverFrameDelta <= MFSmallWindowStartupFrameAlignmentTolerance;
    NSDictionary<NSString *, id> *alignment = @{
        @"targetContentFrame": NSStringFromCGRect(targetContentFrame),
        @"actualCoverFrame": NSStringFromCGRect(contentView.frame),
        @"expectedShellFrame": NSStringFromCGRect(expectedShellFrame),
        @"actualShellFrame": NSStringFromCGRect(actualShellFrame),
        @"coverFrameDeltaMaxPoints": @(coverFrameDelta),
        @"shellFrameDeltaMaxPoints": isfinite(shellFrameDelta) ?
            @(shellFrameDelta) : @(-1.0),
        @"estimatedToNativeFrameDeltaMaxPoints": @(reconciliationDelta),
        @"alignmentTolerancePoints": @(
            MFSmallWindowStartupFrameAlignmentTolerance),
        @"aligned": @(aligned),
        @"targetOriginSource": usedAttachedShellOrigin ?
            @"attached-presenter-shell" : @"shared-geometry",
        @"reusedExistingRepresentationView": @YES,
        @"createdSecondCard": @NO
    };
    NSMutableDictionary<NSString *, id> *metadata =
        [self.context.startupRepresentationMetadata mutableCopy] ?:
            [NSMutableDictionary dictionary];
    metadata[@"geometry"] = MFSmallWindowStartupGeometryMetadata(
        geometry, nativeHostSize, @"native-host-reconciled");
    metadata[@"alignment"] = alignment;
    self.context.startupRepresentationMetadata = [metadata copy];
    NSLog(@"[MeiFlow] startup-representation geometry bundle=%@ aligned=%d coverDelta=%.3f shellDelta=%.3f estimatedDelta=%.3f target=%@ shell=%@",
          bundleIdentifier,
          aligned,
          coverFrameDelta,
          isfinite(shellFrameDelta) ? shellFrameDelta : -1.0,
          reconciliationDelta,
          NSStringFromCGRect(targetContentFrame),
          NSStringFromCGRect(actualShellFrame));
    [self recordReportEvent:@"startup-representation-geometry-reconciled"
                    details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"geometry": metadata[@"geometry"] ?: @{},
        @"alignment": alignment
    }
                   terminal:NO];
}

- (void)hideStartupCover {
    [self hideStartupCoverAnimated:NO];
}

- (void)hideStartupCoverAnimated:(BOOL)animated {
    self.context.startupCoverGeneration += 1;
    NSUInteger generation = self.context.startupCoverGeneration;
    MFPassThroughWindow *window = self.context.startupCoverWindow;
    UIView *contentView = self.context.startupCoverContentView;
    void (^cleanup)(void) = ^{
        if (self.context.startupCoverGeneration != generation ||
            self.context.startupCoverWindow != window) {
            return;
        }
        window.hidden = YES;
        window.rootViewController = nil;
        self.context.startupCoverWindow = nil;
        self.context.startupCoverContentView = nil;
    };
    if (!animated || window == nil || contentView == nil) {
        cleanup();
        return;
    }
    // The real shell performs its bounded first-layer reveal behind this
    // representation. Hold the exact matching frame until that animation has
    // settled, then fade only the representation away. This prevents two
    // differently-scaled cards from being visible at once without weakening
    // the stable-surface or SurfaceLease commit gates.
    [UIView animateWithDuration:0.16
                          delay:0.24
                        options:UIViewAnimationOptionBeginFromCurrentState |
                                UIViewAnimationOptionCurveEaseOut
                     animations:^{
        contentView.alpha = 0.0;
    } completion:^(__unused BOOL finished) {
        cleanup();
    }];
}

- (void)waitForSurfaceForCoordinator:(MFSmallWindowCoordinator *)coordinator
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                           pollIndex:(NSUInteger)pollIndex {
    if (self.context.coordinator != coordinator ||
        self.context.surfaceReadinessGeneration != generation ||
        coordinator.activeSession == nil) {
        return;
    }
    NSDictionary<NSString *, id> *snapshot =
        coordinator.activeSession.diagnosticSnapshot;
    NSDictionary<NSString *, id> *readiness =
        [snapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class]
                ? snapshot[@"presentationReadiness"] : @{};
    NSUInteger layerCount = [readiness[@"layerCount"]
        respondsToSelector:@selector(unsignedIntegerValue)] ?
        [readiness[@"layerCount"] unsignedIntegerValue] : 0;
    NSDictionary<NSString *, id> *surfaceBinding = @{};
    BOOL liveSurfaceBinding = [self.context.presenter
        hasLiveSurfaceBindingForSession:coordinator.activeSession
                              diagnostics:&surfaceBinding];
    if (self.context.workspaceRouteReacquiredDuringFloatingOpen) {
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:@"workspace-reacquired-during-floating-open"
                                       details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"workspaceAlreadyAuthoritative": @YES
        }
                             restoreFullscreen:NO];
        return;
    }
    BOOL firstClientLayerAvailable =
        [readiness[@"presenterReady"] boolValue] && layerCount > 0 &&
        liveSurfaceBinding;
    if (firstClientLayerAvailable && !self.context.activeHostRevealed) {
        NSError *revealError = nil;
        MFSmallWindowRequest *request = coordinator.activeRequest;
        BOOL revealed = request != nil &&
            [self.context.presenter revealClientLayerForRequest:request
                                                  error:&revealError];
        if (!revealed) {
            [self recordReportEvent:@"client-layer-reveal-failed"
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"error": revealError.localizedDescription ?: @"",
                @"readiness": readiness,
                @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding)
            }
                           terminal:NO];
            [self abortFloatingOpenForCoordinator:coordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:@"client-layer-reveal-failed"
                                           details:@{
                @"readiness": readiness,
                @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
                @"error": revealError.localizedDescription ?: @""
            }
                                 restoreFullscreen:
                self.context.activeOpenUsesExactExistingScene];
            return;
        }
        self.context.activeHostRevealed = YES;
        [self recordReportEvent:@"client-first-layer-revealed"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"representation": self.context.startupRepresentationMetadata ?: @{},
            @"representationHeldUntilStableSurface": @YES,
            @"shell": [self.context.presenter diagnosticSnapshot]
        }
                       terminal:NO];
    }
    BOOL stableReady = [readiness[@"ready"] boolValue] &&
        liveSurfaceBinding && self.context.activeHostRevealed;
    if (stableReady) {
        [self recordReportEvent:@"client-surface-ready"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"representation": self.context.startupRepresentationMetadata ?: @{},
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
        {
            id<MFHostedSceneSession> committedSession =
                coordinator.activeSession;
            NSString *actualSceneToken = MFSmallWindowObjectToken(
                [committedSession respondsToSelector:@selector(sceneObject)] ?
                    committedSession.sceneObject : nil);
            NSString *actualHandleToken = MFSmallWindowObjectToken(
                [committedSession respondsToSelector:
                    @selector(sceneHandleObject)] ?
                    committedSession.sceneHandleObject : nil);
            NSString *actualProcessToken =
                MFSmallWindowSessionProcessToken(committedSession);
            NSString *expectedSceneToken =
                self.context.openTransaction.expectedSceneToken ?: @"";
            NSString *expectedHandleToken =
                self.context.openTransaction.expectedHandleToken ?: @"";
            NSString *expectedProcessToken =
                self.context.openTransaction.expectedClientProcessToken ?: @"";
            BOOL expectedExistingIdentity = expectedSceneToken.length > 0 ||
                expectedHandleToken.length > 0 ||
                expectedProcessToken.length > 0;
            BOOL exactExistingIdentity = !expectedExistingIdentity ||
                (expectedSceneToken.length > 0 &&
                 expectedHandleToken.length > 0 &&
                 expectedProcessToken.length > 0 &&
                 [expectedSceneToken isEqualToString:actualSceneToken] &&
                 [expectedHandleToken isEqualToString:actualHandleToken] &&
                 [expectedProcessToken isEqualToString:actualProcessToken]);
            if (!exactExistingIdentity) {
                [self recordReportEvent:
                    @"floating-owner-identity-drift-rejected"
                                details:@{
                    @"expectedSceneToken": expectedSceneToken,
                    @"expectedHandleToken": expectedHandleToken,
                    @"expectedProcessToken": expectedProcessToken,
                    @"actualSceneToken": actualSceneToken,
                    @"actualHandleToken": actualHandleToken,
                    @"actualProcessToken": actualProcessToken,
                    @"failClosed": @YES
                }
                               terminal:NO];
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:
                    @"floating-owner-identity-drift"
                                               details:@{
                    @"expectedSceneToken": expectedSceneToken,
                    @"expectedHandleToken": expectedHandleToken,
                    @"expectedProcessToken": expectedProcessToken,
                    @"actualSceneToken": actualSceneToken,
                    @"actualHandleToken": actualHandleToken,
                    @"actualProcessToken": actualProcessToken
                }
                                     restoreFullscreen:
                    self.context.activeOpenUsesExactExistingScene];
                return;
            }
            BOOL leaseCommitted =
                self.context.surfaceLease.transferPhase ==
                    MFSmallWindowSurfaceTransferPhaseSourceReleased &&
                self.context.surfaceLease.targetOwner ==
                    MFSmallWindowSurfaceOwnerMeiFlowFloating &&
                MFSmallWindowSurfaceLeaseCommitTarget(
                    [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
            if (!leaseCommitted) {
                [self recordReportEvent:@"floating-surface-lease-commit-failed"
                                details:@{
                    @"bundleIdentifier": bundleIdentifier,
                    @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                        [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                    @"hostRevealed": @YES,
                    @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding)
                }
                               terminal:NO];
                [self abortFloatingOpenForCoordinator:coordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:@"surface-lease-commit-failed"
                                               details:@{
                    @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding)
                }
                                     restoreFullscreen:
                    self.context.activeOpenUsesExactExistingScene];
                return;
            }
            [self.context.openTransaction markCommittedAtDate:[NSDate date]];
            [self hideStartupCoverAnimated:YES];
            [self recordReportEvent:@"floating-surface-owner-committed"
                            details:@{
                @"bundleIdentifier": bundleIdentifier,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"exactExistingSceneOnly": @(
                    self.context.activeOpenUsesExactExistingScene),
                @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
                @"openTransaction": [self.context.openTransaction
                    diagnosticSnapshotAtDate:[NSDate date]],
                @"taskProtectionStartedAfterPresenterAttach": @YES
            }
                           terminal:NO];
            if (self.context.isTransitionInFlight &&
                ![self.router workerDidCommitFloatingPresentation:self]) {
                return;
            }
            NSDictionary<NSString *, id> *switcher =
                [[MFSmallWindowTaskBridge sharedBridge]
                    persistSwitcherTaskForSession:coordinator.activeSession
                                             reason:@"floating-surface-committed"
                                             policy:
                    MFSmallWindowTaskPersistencePolicyEnsureSwitcherTaskExists];
            [self recordReportEvent:@"switcher-task-identity-synchronized"
                            details:switcher
                           terminal:NO];
            self.context.expectedDemotionScene = nil;
            self.context.expectedDemotionHandle = nil;
            self.context.expectedDemotionClientProcess = nil;
            self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        }
        return;
    }
    if (pollIndex == 0 || pollIndex % 10 == 0) {
        [self recordReportEvent:@"client-surface-binding-observation"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
    }
    if (pollIndex + 1 >= 160) {
        [self recordReportEvent:(self.context.activeHostRevealed ?
             @"client-interactive-timeout" : @"client-first-layer-timeout")
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"representation": self.context.startupRepresentationMetadata ?: @{},
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                       terminal:NO];
        [self abortFloatingOpenForCoordinator:coordinator
                             bundleIdentifier:bundleIdentifier
                                        reason:@"client-live-surface-timeout"
                                       details:@{
            @"pollIndex": @(pollIndex),
            @"readiness": readiness,
            @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
            @"hostRevealed": @(self.context.activeHostRevealed)
        }
                             restoreFullscreen:
            self.context.activeOpenUsesExactExistingScene];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self waitForSurfaceForCoordinator:coordinator
                          bundleIdentifier:bundleIdentifier
                                generation:generation
                                 pollIndex:pollIndex + 1];
    });
}

- (void)persistActiveReport {
    [self persistActiveReportTerminal:NO];
}

- (void)persistActiveReportTerminal:(BOOL)terminal {
    if (self.context.activeReport == nil || self.context.activeReportTerminal) {
        return;
    }
    self.context.activeReport[@"events"] = [self.context.activeReportEvents copy] ?: @[];
    self.context.activeReport[@"surfaceTimelineSamples"] =
        [self.context.surfaceTimelineSamples copy] ?: @[];
    self.context.activeReport[@"surfaceLease"] = MFSmallWindowSurfaceLeaseSnapshot(
        [self.context surfaceLeasePointer],
        self.context.surfaceLeaseBundleIdentifier
    );
    self.context.activeReport[@"openTransaction"] = [self.context.openTransaction
        diagnosticSnapshotAtDate:[NSDate date]];
    NSDictionary<NSString *, id> *snapshot = [self.context.activeReport copy];
    if (terminal) {
        // Terminal worker reports remain the durable per-request history.
        // The root index is enqueued after router state is mutated, so this
        // temporary current write is deterministically replaced on the same
        // serial ReportStore queue.
        [self.reportStore enqueueReport:snapshot terminal:YES];
    } else {
        [self requestRootActiveSessionIndexPersist];
    }
}

- (void)requestRootActiveSessionIndexPersist {
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil) {
        return;
    }
    if (![NSThread isMainThread]) {
        __weak MFSmallWindowService *weakRoot = root;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakRoot persistRootActiveSessionIndex];
        });
        return;
    }
    [root persistRootActiveSessionIndex];
}

- (NSDictionary<NSString *, id> *)compactActiveSessionEntryForRecord:
        (MFSmallWindowSessionRecord *)record {
    MFSmallWindowService *worker = self.workersByBundle[record.bundleIdentifier];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFSmallWindowSurfaceLease lease = context == nil ?
        MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyPreserveCurrentApp
        ) : context.surfaceLease;
    NSDictionary<NSString *, id> *openSnapshot = context == nil ? @{} :
        [context.openTransaction diagnosticSnapshotAtDate:[NSDate date]];
    NSDictionary<NSString *, id> *handoffSnapshot =
        context.activeWorkspaceHandoff == nil ? @{} :
            [context.activeWorkspaceHandoff diagnosticSnapshot];
    NSDictionary<NSString *, id> *activeReport =
        [context.activeReport isKindOfClass:NSDictionary.class] ?
            context.activeReport : @{};
    NSArray<NSDictionary<NSString *, id> *> *events =
        [context.activeReportEvents isKindOfClass:NSArray.class] ?
            context.activeReportEvents : @[];
    NSDictionary<NSString *, id> *presenterSummary = context.presenter == nil ?
        @{} : MFCompactShellDiagnostics(
            [context.presenter diagnosticSnapshot]);

    NSMutableDictionary<NSString *, id> *activeReportSummary =
        [NSMutableDictionary dictionaryWithDictionary:@{
            @"requestIdentifier":
                [activeReport[@"requestIdentifier"] isKindOfClass:NSString.class] ?
                    activeReport[@"requestIdentifier"] : @"",
            @"status": [activeReport[@"status"] isKindOfClass:NSString.class] ?
                activeReport[@"status"] : @"",
            @"source": [activeReport[@"source"] isKindOfClass:NSString.class] ?
                activeReport[@"source"] : @"",
            @"terminal": @(context == nil || context.activeReportTerminal),
            @"eventCount": @(events.count),
            @"events": MFCompactReportEventTail(events)
        }];
    if ([activeReport[@"startedAt"] isKindOfClass:NSDate.class]) {
        activeReportSummary[@"startedAt"] = activeReport[@"startedAt"];
    }

    NSMutableDictionary<NSString *, id> *openSummary =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"token", @"generation", @"state", @"inFlight", @"terminal",
            @"deadlineExpired", @"terminalReason", @"startedAt", @"deadline",
            @"finishedAt"
        ]) {
        if (openSnapshot[key] != nil) {
            openSummary[key] = openSnapshot[key];
        }
    }
    NSMutableDictionary<NSString *, id> *handoffSummary =
        [NSMutableDictionary dictionary];
    for (NSString *key in @[
            @"handoffIdentifier", @"generation", @"direction", @"phase",
            @"sourceBundleIdentifier", @"targetBundleIdentifier",
            @"expectedSceneIdentifier", @"expectedSceneToken",
            @"expectedHandleToken", @"expectedClientProcessToken",
            @"workspaceRouteObserved", @"frontDisplayTransitionObserved",
            @"rollbackReason", @"startedAt", @"finishedAt"
        ]) {
        if (handoffSnapshot[key] != nil) {
            handoffSummary[key] = handoffSnapshot[key];
        }
    }

    return @{
        @"record": @{
            @"bundleIdentifier": record.bundleIdentifier ?: @"",
            @"recordIdentifier": record.recordIdentifier ?: @"",
            @"presentation": MFSmallWindowPresentationName(record.presentation),
            @"presentationValue": @(record.presentation),
            @"workspaceFullRetained": @(record.workspaceFullRetained),
            @"transitionInFlight": @(record.isTransitionInFlight),
            @"focusSequence": @(record.focusSequence),
            @"operationGeneration": @(record.operationGeneration),
            @"processToken": record.processToken ?: @"",
            @"sceneToken": record.sceneToken ?: @"",
            @"handleToken": record.handleToken ?: @"",
            @"underlayBundleIdentifier":
                record.underlayBundleIdentifier ?: @""
        },
        @"context": @{
            @"contextIdentifier": context.contextIdentifier ?: @"",
            @"transitionInFlight": @(context.isTransitionInFlight),
            @"generations": @{
                @"callback": @(context.callbackGeneration),
                @"surfaceLease": @(context.surfaceLeaseGeneration),
                @"surfaceReadiness": @(context.surfaceReadinessGeneration),
                @"surfaceTimeline": @(context.surfaceTimelineGeneration),
                @"ownerResolution": @(context.ownerResolutionGeneration),
                @"homeUnderlay": @(context.homeUnderlayGeneration),
                @"workspaceOpen": @(context.workspaceOpenGeneration),
                @"workspaceHandoff": @(context.workspaceHandoffGeneration),
                @"closeOwner": @(context.closeOwnerGeneration),
                @"startupCover": @(context.startupCoverGeneration)
            }
        },
        @"coordinator": @{
            @"state": MFSmallWindowStateName(
                coordinator == nil ? MFSmallWindowStateClosed : coordinator.state),
            @"stateValue": @(coordinator == nil ?
                MFSmallWindowStateClosed : coordinator.state),
            @"hasActiveRequest": @(coordinator.activeRequest != nil),
            @"hasActiveSession": @(coordinator.activeSession != nil)
        },
        @"presenter": presenterSummary,
        @"surfaceLease": @{
            @"owner": MFSmallWindowSurfaceOwnerName(lease.owner),
            @"ownerValue": @(lease.owner),
            @"sourceOwnerValue": @(lease.sourceOwner),
            @"targetOwner": MFSmallWindowSurfaceOwnerName(lease.targetOwner),
            @"targetOwnerValue": @(lease.targetOwner),
            @"transferPhase": @(lease.transferPhase),
            @"generation": @(lease.generation),
            @"underlayPolicy": MFSmallWindowUnderlayPolicyName(
                lease.underlayPolicy),
            @"targetUnderlayPolicy": MFSmallWindowUnderlayPolicyName(
                lease.targetUnderlayPolicy)
        },
        @"openTransaction": [openSummary copy],
        @"workspaceHandoff": [handoffSummary copy],
        @"activeReport": [activeReportSummary copy]
    };
}

- (NSDictionary<NSString *, id> *)rootActiveSessionIndexSnapshot {
    if (!self.routerMode) {
        return @{};
    }
    NSArray<MFSmallWindowSessionRecord *> *allRecords =
        self.sessionRegistry.records ?: @[];
    NSUInteger includedStart = allRecords.count > 8 ? allRecords.count - 8 : 0;
    NSArray<MFSmallWindowSessionRecord *> *includedRecords =
        allRecords.count == 0 ? @[] : [allRecords subarrayWithRange:NSMakeRange(
            includedStart, allRecords.count - includedStart)];
    NSArray<MFSmallWindowSessionRecord *> *omittedRecords =
        includedStart == 0 ? @[] : [allRecords subarrayWithRange:
            NSMakeRange(0, includedStart)];
    NSMutableDictionary<NSString *, id> *activeByBundle =
        [NSMutableDictionary dictionaryWithCapacity:includedRecords.count];
    NSMutableArray<NSString *> *includedBundles = [NSMutableArray array];
    NSMutableArray<NSString *> *omittedBundles = [NSMutableArray array];
    for (MFSmallWindowSessionRecord *record in includedRecords) {
        activeByBundle[record.bundleIdentifier] =
            [self compactActiveSessionEntryForRecord:record];
        [includedBundles addObject:record.bundleIdentifier];
    }
    NSUInteger omittedBundleListCount = MIN((NSUInteger)16,
                                             omittedRecords.count);
    for (NSUInteger index = 0; index < omittedBundleListCount; index += 1) {
        MFSmallWindowSessionRecord *record = omittedRecords[index];
        [omittedBundles addObject:record.bundleIdentifier];
    }
    NSDictionary<NSString *, id> *registrySnapshot =
        self.sessionRegistry.diagnosticSnapshot ?: @{};
    MFSmallWindowService *transitionWorker = self.workersByBundle[
        self.routerTransitionBundleIdentifier ?: @""];
    MFSmallWindowCoordinator *transitionCoordinator =
        transitionWorker.context.coordinator;
    NSDate *manualCloseParkedAt = transitionWorker.manualCloseParkedAt;
    return @{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFMeiFlowVersion,
        @"reportKind": @"root-active-session-index",
        @"generatedAt": [NSDate date],
        @"status": self.routerTransitionInFlight ?
            @"router-transition-in-flight" : @"stable",
        @"sizeTargetBytes": @(256 * 1024),
        @"router": @{
            @"transitionInFlight": @(self.routerTransitionInFlight),
            @"transitionBundleIdentifier":
                self.routerTransitionBundleIdentifier ?: @"",
            @"transitionGeneration":
                @(self.routerTransitionGeneration),
            @"transitionRequiresGeneration":
                @(self.routerTransitionRequiresGeneration),
            @"pendingOpenCount": @(self.pendingOpenRequests.count),
            @"pendingCloseCount": @(self.pendingCloseRequests.count),
            @"pendingLauncherIntentPresent": @(
                self.pendingLauncherIntent != nil),
            @"pendingLauncherIntentGeneration":
                self.pendingLauncherIntent[@"intentGeneration"] ?: @0,
            @"pendingLauncherIntentBundleIdentifier":
                self.pendingLauncherIntent[@"bundleIdentifier"] ?: @"",
            @"pendingLauncherIntentSource":
                self.pendingLauncherIntent[@"source"] ?: @0,
            @"pendingLauncherIntentDrainScheduled": @(
                self.pendingLauncherIntentDrainScheduled),
            @"manualCloseParked": @(
                transitionCoordinator.manualCloseParked),
            @"manualCloseParkGeneration": @(
                transitionWorker.manualCloseParkGeneration),
            @"manualCloseParkAgeMs": @(
                manualCloseParkedAt == nil ? 0.0 :
                    -[manualCloseParkedAt timeIntervalSinceNow] * 1000.0),
            @"lockStateRecoveryWitnessArmed": @(
                self.lockStateRecoveryWitnessArmed),
            @"lockStateRecoveryInFlight": @(
                self.lockStateRecoveryInFlight),
            @"lockStateRecoveryVisualFreezeActive": @(
                self.lockStateRecoveryVisualFreezeActive),
            @"lockStateRecoveryVisualFreezeSequence": @(
                self.lockStateRecoveryVisualFreezeSequence),
            @"lockStateRecoveryPendingWitnessCount": @(
                self.pendingLockStateRecoveryWitnesses.count),
            @"pendingLauncherInteractionEventCount":
                @(self.pendingLauncherInteractionEvents.count),
            @"switcherVisualOcclusionActive": @(
                self.switcherVisualOcclusionActive),
            @"visibleSwitcherWindowToken":
                MFSmallWindowObjectToken(self.visibleSwitcherWindow),
            @"visibleSwitcherWindowLevel": @(
                self.visibleSwitcherWindow == nil ? -1.0 :
                self.visibleSwitcherWindow.windowLevel),
            @"pendingInteractiveReplacementBundleIdentifier":
                self.pendingInteractiveReplacementBundleIdentifier ?: @"",
            @"fullscreenTargetBundleIdentifier":
                self.fullscreenTargetBundleIdentifier ?: @""
        },
        @"registry": @{
            @"maximumFloatingSessionCount":
                registrySnapshot[@"maximumFloatingSessionCount"] ?: @0,
            @"recordCount": registrySnapshot[@"recordCount"] ?: @0,
            @"floatingRecordCount":
                registrySnapshot[@"floatingRecordCount"] ?: @0,
            @"focusedBundleIdentifier":
                registrySnapshot[@"focusedBundleIdentifier"] ?: @"",
            @"invariantsValid": registrySnapshot[@"invariantsValid"] ?: @NO
        },
        @"scenePresenterOwnerObserver":
            [[MFScenePresenterOwnerObserver sharedObserver]
                diagnosticSnapshot],
        @"keyboardCarrier":
            [[MFKeyboardCarrierController sharedController]
                diagnosticSnapshot],
        @"globalLauncher":
            [self.launcherController diagnosticSnapshot],
        @"entryLimit": @8,
        @"includedEntryCount": @(includedBundles.count),
        @"omittedEntryCount": @(omittedRecords.count),
        @"listedOmittedEntryCount": @(omittedBundles.count),
        @"omittedBundleIdentifierListTruncated":
            @(omittedRecords.count > omittedBundles.count),
        @"includedBundleIdentifiers": [includedBundles copy],
        @"omittedBundleIdentifiers": [omittedBundles copy],
        @"activeReportsByBundle": [activeByBundle copy]
    };
}

- (void)reconcileKeyboardExternalizationStateForReason:(NSString *)reason {
    if (!self.routerMode || ![NSThread isMainThread]) {
        return;
    }
    MFSmallWindowSessionRecord *record = self.sessionRegistry.interactiveRecord;
    MFSmallWindowService *worker =
        self.workersByBundle[record.bundleIdentifier ?: @""];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSString *sceneIdentifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)]
            ? session.sceneIdentifierValue : @"";
    BOOL stableFloatingOwner = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    BOOL externalizationEnabled = MFSmallWindowPreferenceBool(
        @"KeyboardExternalizationEnabled", NO);
    BOOL active = externalizationEnabled &&
        !self.routerTransitionInFlight && record != nil &&
        worker != nil && context != nil && coordinator != nil &&
        presenter != nil && session != nil &&
        record.presentation ==
            MFSmallWindowSessionPresentationLightweight &&
        !record.isTransitionInFlight && !context.isTransitionInFlight &&
        record.sessionContext == context && record.coordinator == coordinator &&
        record.presenter == presenter &&
        coordinator.state == MFSmallWindowStateLightweight &&
        presenter.presentationMode ==
            MFFlymeWindowPresentationModeLightweight &&
        coordinator.activeSession == session &&
        session.phase == MFHostedSceneSessionPhaseReady &&
        sceneIdentifier.length > 0 && stableFloatingOwner;
    NSString *bundleIdentifier = active ? record.bundleIdentifier : @"";
    if (!active) {
        sceneIdentifier = @"";
    }
    NSString *fingerprint = [NSString stringWithFormat:@"%d|%@|%@",
        active,
        bundleIdentifier ?: @"",
        sceneIdentifier ?: @""];
    if ([self.keyboardExternalizationFingerprint isEqualToString:fingerprint]) {
        return;
    }
    self.keyboardExternalizationFingerprint = fingerprint;
    self.keyboardExternalizationGeneration += 1;
    [MFBridgeTransport publishKeyboardExternalizationStateDictionary:@{
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"sceneIdentifier": sceneIdentifier ?: @"",
        @"active": @(active),
        @"generation": @(self.keyboardExternalizationGeneration),
        @"publishedAt": [NSDate date]
    }];
    NSLog(@"[MeiFlow] small-window keyboard-externalization stage=reconciled enabled=%d active=%d bundle=%@ scene=%@ generation=%llu reason=%@",
          externalizationEnabled,
          active,
          bundleIdentifier ?: @"",
          sceneIdentifier ?: @"",
          self.keyboardExternalizationGeneration,
          reason ?: @"");
}

- (void)persistRootActiveSessionIndex {
    if (!self.routerMode) {
        [self.router persistRootActiveSessionIndex];
        return;
    }
    [self reconcileKeyboardExternalizationStateForReason:
        @"active-session-index-persist"];
    NSDictionary<NSString *, id> *snapshot =
        [self rootActiveSessionIndexSnapshot];
    if (snapshot.count > 0) {
        [self.reportStore enqueueReport:snapshot terminal:NO];
    }
}

- (void)beginReportForBundleIdentifier:(NSString *)bundleIdentifier
                                source:(MFSmallWindowRequestSource)source {
    self.context.activeReportEvents = [NSMutableArray array];
    self.context.activeReportTerminal = NO;
    self.context.activeReport = [@{
        @"schemaVersion": MFMeiFlowReportSchema,
        @"packageVersion": MFMeiFlowVersion,
        @"businessLogicBaseline": @"bundle-context-registry-two-floating-one-large-same-scene-owner-handoff",
        @"requestIdentifier": NSUUID.UUID.UUIDString,
        @"source": MFSmallWindowRequestSourceName(source),
        @"targetBundleIdentifier": bundleIdentifier,
        @"startedAt": [NSDate date],
        @"status": @"opening",
        @"containsNotificationContent": @NO,
        @"diagnosticOnlyBuild": @NO,
        @"surfaceTimelineIntervalSeconds": @0.05,
        @"surfaceTimelineDurationSeconds": @6.0,
        @"globalLauncher": [self.launcherController diagnosticSnapshot],
        @"scenePresenterOwnerObserver":
            [[MFScenePresenterOwnerObserver sharedObserver]
                diagnosticSnapshot],
        @"taskBridge": [[MFSmallWindowTaskBridge sharedBridge]
            diagnosticSnapshot],
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier
        ),
        @"openTransaction": [self.context.openTransaction
            diagnosticSnapshotAtDate:[NSDate date]],
        @"reportStore": @{
            @"currentReportPath": self.reportStore.currentReportPath ?: @"",
            @"historyReportPath": self.reportStore.historyReportPath ?: @"",
            @"maximumCurrentBytes": @(self.reportStore.maximumCurrentBytes),
            @"maximumHistoryBytes": @(self.reportStore.maximumHistoryBytes),
            @"maximumHistoryEntries": @(self.reportStore.maximumHistoryEntries),
            @"writesAreAsynchronous": @YES
        }
    } mutableCopy];
    self.context.surfaceTimelineSamples = [NSMutableArray array];
    // Launcher events are produced by the global root controller. The newly
    // admitted worker atomically drains that queue and binds only the gesture
    // whose explicit selection/commit tag matches this immutable bundle.
    NSMutableArray<NSDictionary<NSString *, id> *> *launcherQueue =
        self.router != nil ? self.router.pendingLauncherInteractionEvents :
                             self.pendingLauncherInteractionEvents;
    NSArray<NSDictionary<NSString *, id> *> *pendingLauncherEvents =
        [launcherQueue copy];
    [launcherQueue removeAllObjects];
    for (NSDictionary<NSString *, id> *entry in pendingLauncherEvents) {
        NSString *event = [entry[@"event"] isKindOfClass:NSString.class]
            ? entry[@"event"] : @"";
        NSMutableDictionary<NSString *, id> *details =
            [([entry[@"details"] isKindOfClass:NSDictionary.class]
                ? entry[@"details"] : @{}) mutableCopy];
        NSString *taggedBundle =
            [details[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
                details[@"bundleIdentifier"] :
            ([details[@"selectedIdentifier"] isKindOfClass:NSString.class] ?
                details[@"selectedIdentifier"] : @"");
        if (taggedBundle.length > 0 &&
            ![taggedBundle isEqualToString:bundleIdentifier]) {
            continue;
        }
        if (entry[@"capturedAt"] != nil) {
            details[@"capturedAt"] = entry[@"capturedAt"];
        }
        [self recordReportEvent:event details:[details copy] terminal:NO];
    }
    [self recordReportEvent:@"request-received" details:nil terminal:NO];
}

- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    if (self.context.activeReport == nil || self.context.activeReportTerminal ||
        event.length == 0) {
        return;
    }
    NSMutableDictionary<NSString *, id> *entry = [@{
        @"event": event,
        @"date": [NSDate date],
        @"state": MFSmallWindowStateName(self.context.coordinator == nil
            ? MFSmallWindowStateClosed
            : self.context.coordinator.state)
    } mutableCopy];
    if (details.count > 0) {
        entry[@"details"] = details;
    }
    if (self.context.activeReportEvents.count >= 180) {
        [self.context.activeReportEvents removeObjectAtIndex:0];
    }
    [self.context.activeReportEvents addObject:[entry copy]];
    self.context.activeReport[@"status"] = event;
    BOOL activePresentationRemains = self.context.coordinator != nil &&
        self.context.coordinator.state != MFSmallWindowStateClosed;
    if (terminal && !activePresentationRemains &&
        self.context.openTransaction.isInFlight) {
        BOOL closeCancelledOpen = [event isEqualToString:@"closed"] ||
            [event isEqualToString:@"closed-keepalive"];
        if (closeCancelledOpen) {
            [self.context.openTransaction markCancelledWithReason:event
                                                   atDate:[NSDate date]];
        } else {
            [self.context.openTransaction markFailedWithReason:event
                                                atDate:[NSDate date]];
        }
    }
    BOOL resetsTerminalTransaction = terminal &&
        !activePresentationRemains && self.context.openTransaction.isTerminal;
    if (terminal) {
        self.context.activeReport[@"finishedAt"] = [NSDate date];
        self.context.activeReport[@"success"] = @(
            [event isEqualToString:@"closed"] ||
            [event isEqualToString:@"closed-keepalive"] ||
            [event isEqualToString:@"fullscreen-handoff-completed"]
        );
        self.context.activeReport[@"launcherUnlockAfterTerminal"] =
            @(!activePresentationRemains);
        self.context.activeReport[@"openTransactionResetAfterTerminalReport"] =
            @(resetsTerminalTransaction);
    }
    [self persistActiveReportTerminal:terminal];
    if (terminal) {
        // Seal the request immediately after enqueueing its terminal snapshot.
        // Late Home/Workspace callbacks belong to the old generation and must
        // never overwrite the persisted terminal status.
        self.context.activeReportTerminal = YES;
        self.context.activeReport = nil;
        self.context.activeReportEvents = nil;
        [self.context.surfaceTimelineSamples removeAllObjects];
        if (!activePresentationRemains) {
            [self.launcherController setHiddenForActiveWindow:NO];
            if (resetsTerminalTransaction) {
                [self.context.openTransaction resetToIdle];
            }
        }
        [self.router worker:self didReachTerminalEvent:event];
    }
}

- (void)sampleSurfaceTimelineForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                           presenter:(MFFlymeWindowShellPresenter *)presenter
                    bundleIdentifier:(NSString *)bundleIdentifier
                          generation:(NSUInteger)generation
                         sampleIndex:(NSUInteger)sampleIndex {
    if (self.context.coordinator != coordinator ||
        self.context.presenter != presenter ||
        self.context.surfaceTimelineGeneration != generation ||
        coordinator.activeSession == nil) {
        return;
    }
    NSDictionary<NSString *, id> *session =
        coordinator.activeSession.diagnosticSnapshot;
    NSDictionary<NSString *, id> *readiness =
        [session[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            session[@"presentationReadiness"] : @{};
    NSDate *startedAt = [self.context.activeReport[@"startedAt"]
        isKindOfClass:NSDate.class] ? self.context.activeReport[@"startedAt"] : nil;
    NSDictionary<NSString *, id> *surfaceBinding =
        [presenter surfaceBindingSnapshotForSession:
            coordinator.activeSession];
    [self.context.surfaceTimelineSamples addObject:@{
        @"capturedAt": [NSDate date],
        @"offsetSeconds": startedAt == nil ? @0 :
            @(-[startedAt timeIntervalSinceNow]),
        @"sampleIndex": @(sampleIndex),
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"coordinatorState": MFSmallWindowStateName(coordinator.state),
        @"hostRevealed": @(self.context.activeHostRevealed),
        @"sceneToken": session[@"sceneToken"] ?: @"",
        @"handleToken": session[@"handleToken"] ?: @"",
        @"hostClass": session[@"hostClass"] ?: @"",
        @"hostWindowAttached": session[@"hostWindowAttached"] ?: @NO,
        @"presentationReadiness": readiness,
        @"surfaceBinding": MFCompactSurfaceBindingDiagnostics(surfaceBinding),
        @"shell": MFCompactShellDiagnostics(
            [presenter diagnosticSnapshot]
        ),
        @"startupCover": @{
            @"available": @(self.context.startupCoverWindow != nil),
            @"hidden": @(self.context.startupCoverWindow == nil ? YES :
                self.context.startupCoverWindow.hidden),
            @"windowAlpha": @(self.context.startupCoverWindow == nil ? -1.0 :
                self.context.startupCoverWindow.alpha),
            @"windowInteractionEnabled": @(
                self.context.startupCoverWindow != nil &&
                self.context.startupCoverWindow.userInteractionEnabled),
            @"contentAlpha": @(self.context.startupCoverContentView == nil ? -1.0 :
                self.context.startupCoverContentView.alpha)
        }
    }];
    if (sampleIndex % 20 == 0) {
        [self persistActiveReport];
    }
    if (sampleIndex + 1 >= 120) {
        [self persistActiveReport];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self sampleSurfaceTimelineForCoordinator:coordinator
                                         presenter:presenter
                                  bundleIdentifier:bundleIdentifier
                                        generation:generation
                                       sampleIndex:sampleIndex + 1];
    });
}

+ (instancetype)sharedService {
    static MFSmallWindowService *service;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        service = [self new];
        service.routerMode = YES;
        service.launcherController = [MFSmallWindowLauncherController new];
        service.reportStore = [[MFSmallWindowReportStore alloc]
            initWithCurrentReportPath:MFSmallWindowProductionReportPath
                    historyReportPath:MFSmallWindowProductionReportHistoryPath
                  maximumCurrentBytes:512 * 1024
                  maximumHistoryBytes:2 * 1024 * 1024
                maximumHistoryEntries:8];
        service.sessionRegistry = [[MFSmallWindowSessionRegistry alloc]
            initWithMaximumFloatingSessionCount:2];
        service.workersByBundle = [NSMutableDictionary dictionary];
        service.pendingOpenRequests = [NSMutableArray array];
        service.pendingCloseRequests = [NSMutableArray array];
        service.retainedBackgroundTasks = [NSMutableDictionary dictionary];
        service.pendingLauncherInteractionEvents =
            [NSMutableArray array];
    });
    return service;
}

- (instancetype)initWorkerWithBundleIdentifier:(NSString *)bundleIdentifier
                                         router:(MFSmallWindowService *)router {
    self = [super init];
    if (self != nil) {
        _routerMode = NO;
        _router = router;
        _sessionProvider = [MFSceneSessionProviderIOS17 new];
        _launchRepresentationProvider = [MFLaunchRepresentationProvider new];
        _launcherController = router.launcherController;
        _reportStore = router.reportStore;
        _context = [[MFSmallWindowSessionContext alloc]
            initWithBundleIdentifier:bundleIdentifier
                      openTransaction:[MFSmallWindowOpenTransaction new]];
        _retainedBackgroundTasks = [NSMutableDictionary dictionary];
        _pendingLauncherInteractionEvents = [NSMutableArray array];
    }
    return self;
}

- (void)reconcileSwitcherVisualOcclusionForReason:(NSString *)reason
                                          occluded:(BOOL)occluded
                                             level:(CGFloat)level {
    NSAssert([NSThread isMainThread],
             @"Switcher visual occlusion must run on the main thread.");
    if (!self.routerMode) {
        return;
    }
    BOOL authorityResolved = NO;
    NSDictionary<NSString *, id> *authorityDetails = nil;
    BOOL authorityActive = MFSystemAppSwitcherIsActive(
        &authorityResolved, &authorityDetails);
    [[MFKeyboardCarrierController sharedController]
        setSystemSwitcherVisuallyOccluded:occluded
                                    reason:reason ?: @""];
    [self.launcherController setSystemSwitcherVisuallyOccluded:occluded
                                                        reason:reason ?: @""];
    NSUInteger presenterCount = 0;
    NSUInteger appliedCount = 0;
    NSUInteger startupCoverCount = 0;
    NSMutableArray<NSDictionary<NSString *, id> *> *presenters =
        [NSMutableArray array];
    for (MFSmallWindowService *worker in
            [self.workersByBundle.allValues copy]) {
        MFPassThroughWindow *startupCover =
            worker.context.startupCoverWindow;
        if (startupCover != nil && !startupCover.hidden) {
            startupCover.alpha = occluded ? 0.0 : 1.0;
            startupCover.userInteractionEnabled = !occluded;
            startupCoverCount += 1;
        }
        MFFlymeWindowShellPresenter *presenter = worker.context.presenter;
        if (presenter == nil) {
            continue;
        }
        presenterCount += 1;
        NSDictionary<NSString *, id> *before =
            [presenter diagnosticSnapshot];
        [presenter setSystemSwitcherVisuallyOccluded:occluded
                                              reason:reason ?: @"unspecified"];
        NSDictionary<NSString *, id> *after =
            [presenter diagnosticSnapshot];
        BOOL applied =
            [after[@"systemSwitcherVisuallyOccluded"] boolValue] ==
                occluded &&
            [after[@"systemSwitcherOcclusionApplied"] boolValue] ==
                occluded;
        if (applied) {
            appliedCount += 1;
        }
        if (presenters.count < 2) {
            [presenters addObject:@{
                @"bundleIdentifier": worker.context.bundleIdentifier ?: @"",
                @"presenterToken": MFSmallWindowObjectToken(presenter),
                @"presentationMode":
                    before[@"presentationMode"] ?: @"",
                @"beforeOverlayAlpha": before[@"overlayAlpha"] ?: @(-1),
                @"afterOverlayAlpha": after[@"overlayAlpha"] ?: @(-1),
                @"beforeOverlayInteraction":
                    before[@"overlayInteractionEnabled"] ?: @NO,
                @"afterOverlayInteraction":
                    after[@"overlayInteractionEnabled"] ?: @NO,
                @"shellFrameBefore": before[@"shellFrame"] ?: @"",
                @"shellFrameAfter": after[@"shellFrame"] ?: @"",
                @"miniTargetIdentityBefore":
                    before[@"miniSystemTargetIdentity"] ?: @"",
                @"miniTargetIdentityAfter":
                    after[@"miniSystemTargetIdentity"] ?: @"",
                @"miniTargetGenerationBefore":
                    before[@"miniSystemTargetGeneration"] ?: @0,
                @"miniTargetGenerationAfter":
                    after[@"miniSystemTargetGeneration"] ?: @0,
                @"applied": @(applied),
                @"inputContractSatisfied":
                    after[@"inputContractSatisfied"] ?: @NO
            }];
        }
    }
    NSLog(@"[MeiFlow] small-window switcher-visual-occlusion reason=%@ "
          "occluded=%d "
          "switcherWindow=%@ switcherWindowLevel=%.3f "
          "presenters=%lu applied=%lu details=%@",
          reason ?: @"",
          occluded,
          MFSmallWindowObjectToken(self.visibleSwitcherWindow),
          level,
          (unsigned long)presenterCount,
          (unsigned long)appliedCount,
          @{
              @"presenters": [presenters copy],
              @"startupCoverCount": @(startupCoverCount),
              @"authorityResolved": @(authorityResolved),
              @"authorityActive": @(authorityActive),
              @"authority": authorityDetails ?: @{}
          });
}

- (void)handleSystemAppSwitcherStateDidChangeNotification:
    (NSNotification *)notification {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleSystemAppSwitcherStateDidChangeNotification:
                notification];
        });
        return;
    }
    BOOL resolved = NO;
    NSDictionary<NSString *, id> *details = nil;
    BOOL semanticActive = MFSystemAppSwitcherIsActive(&resolved, &details);
    (void)semanticActive;
    BOOL exactApplicationKeyVisualEvidence =
        self.visibleSwitcherWindow != nil &&
        !self.visibleSwitcherWindow.hidden &&
        self.visibleSwitcherWindow.alpha > 0.01 &&
        self.visibleSwitcherWindow.isKeyWindow;
    // Window identity/key state is necessary but not sufficient: the same
    // retained SBMainSwitcherWindow becomes key during ordinary App launches.
    // Only a classified AppSwitcher destination may arm the visual gate.
    BOOL occluded = MFSmallWindowSwitcherVisualOcclusionAllowed(
        resolved, semanticActive, exactApplicationKeyVisualEvidence);
    self.switcherVisualOcclusionActive = occluded;
    CGFloat level = self.visibleSwitcherWindow == nil ? -1.0 :
        self.visibleSwitcherWindow.windowLevel;
    NSString *route = [details[@"route"] isKindOfClass:NSString.class] ?
        details[@"route"] : @"unknown";
    [self reconcileSwitcherVisualOcclusionForReason:
              [NSString stringWithFormat:
                  @"switcher-authority-%@", route]
                                             occluded:occluded
                                                level:level];
}

- (void)handleSwitcherWindowVisibilityNotification:
    (NSNotification *)notification {
    if (![NSThread isMainThread]) {
        __weak typeof(self) weakSelf = self;
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf handleSwitcherWindowVisibilityNotification:notification];
        });
        return;
    }
    UIWindow *window = [notification.object isKindOfClass:UIWindow.class] ?
        notification.object : nil;
    if ([notification.name isEqualToString:
            UIWindowDidBecomeHiddenNotification]) {
        Class coverSheetClass = NSClassFromString(@"SBCoverSheetWindow");
        if (window != nil && coverSheetClass != Nil &&
            [window isKindOfClass:coverSheetClass]) {
            MFSystemOverlayObserveCoverSheetHidden();
        }
    }
    if (!MFSmallWindowIsMainSwitcherWindow(window)) {
        return;
    }
    // The transition observer remains the semantic authority used by gesture
    // policy. Exact application-key state is a separate, narrower visual-only
    // signal: it suppresses MeiFlow's overlay without publishing transition
    // state or changing Environment gesture classification.
    [[MFSmallWindowTaskBridge sharedBridge]
        ensureSwitcherDescriptionHookForTrigger:
            @"switcher-window-notification"];
    BOOL becameVisible = [notification.name isEqualToString:
        UIWindowDidBecomeVisibleNotification];
    BOOL becameKey = [notification.name isEqualToString:
        UIWindowDidBecomeKeyNotification];
    if (becameVisible || becameKey) {
        [[MFSmallWindowTaskBridge sharedBridge]
            refreshProtectedSessionSnapshotsForTrigger:
                (becameVisible ? @"switcher-window-became-visible" :
                                 @"switcher-window-became-key")];
        self.visibleSwitcherWindow = window;
        BOOL resolved = NO;
        NSDictionary<NSString *, id> *details = nil;
        BOOL semanticActive = MFSystemAppSwitcherIsActive(
            &resolved, &details);
        (void)semanticActive;
        BOOL exactApplicationKeyVisualEvidence =
            window.isKeyWindow && !window.hidden && window.alpha > 0.01;
        BOOL occluded = MFSmallWindowSwitcherVisualOcclusionAllowed(
            resolved, semanticActive, exactApplicationKeyVisualEvidence);
        self.switcherVisualOcclusionActive = occluded;
        NSString *visualReason = occluded ?
            @"switcher-window-semantic-app-switcher-and-application-key" :
            (exactApplicationKeyVisualEvidence ?
                @"switcher-window-key-non-switcher-transition-ignored" :
                @"switcher-window-visible-without-application-key");
        [self reconcileSwitcherVisualOcclusionForReason:visualReason
                                                 occluded:occluded
                                                     level:window.windowLevel];
        return;
    }
    BOOL resignedKey = [notification.name isEqualToString:
        UIWindowDidResignKeyNotification];
    if (resignedKey && self.visibleSwitcherWindow == window) {
        self.switcherVisualOcclusionActive = NO;
        [self reconcileSwitcherVisualOcclusionForReason:
                  @"switcher-window-resigned-application-key-visual-evidence"
                                                 occluded:NO
                                                     level:window.windowLevel];
        return;
    }
    if (![notification.name isEqualToString:
            UIWindowDidBecomeHiddenNotification] ||
        (self.visibleSwitcherWindow != nil &&
         self.visibleSwitcherWindow != window)) {
        return;
    }
    CGFloat priorLevel = window.windowLevel;
    self.visibleSwitcherWindow = nil;
    MFSystemAppSwitcherObserveSwitcherWindowHidden();
    BOOL resolved = NO;
    BOOL active = MFSystemAppSwitcherIsActive(&resolved, NULL);
    BOOL occluded = resolved && active;
    self.switcherVisualOcclusionActive = occluded;
    [self reconcileSwitcherVisualOcclusionForReason:
              @"switcher-window-hidden-negative-evidence"
                                             occluded:occluded
                                                 level:priorLevel];
}

- (void)start {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.started) {
        return;
    }
    self.started = YES;
    NSNotificationCenter *notificationCenter =
        NSNotificationCenter.defaultCenter;
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeVisibleNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeKeyNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidResignKeyNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSwitcherWindowVisibilityNotification:)
                               name:UIWindowDidBecomeHiddenNotification
                             object:nil];
    [notificationCenter addObserver:self
                           selector:@selector(
                               handleSystemAppSwitcherStateDidChangeNotification:)
                               name:
                    MFSystemAppSwitcherActiveStateDidChangeNotification
                             object:nil];
    MFSmallWindowSynchronizePreferences();
    // Remove obsolete report keys from older releases; normal preferences are
    // intentionally left untouched.
    CFPreferencesSetAppValue(
        MFSmallWindowProductionReportKey,
        NULL,
        MFSmallWindowPreferencesDomain
    );
    CFPreferencesSetAppValue(
        MFSmallWindowProductionReportHistoryKey,
        NULL,
        MFSmallWindowPreferencesDomain
    );
    BOOL legacyReportKeysRemoved =
        CFPreferencesAppSynchronize(MFSmallWindowPreferencesDomain);
    NSLog(@"[MeiFlow] small-window report-store stage=legacy-keys-cleared synchronized=%@",
          legacyReportKeysRemoved ? @"yes" : @"no");
    __weak typeof(self) weakSelf = self;
    MFSmallWindowTaskBridge *taskBridge =
        [MFSmallWindowTaskBridge sharedBridge];
    taskBridge.frontDisplayDidChangeObserver = ^(id frontDisplay) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil) {
            return;
        }
        [self.launcherController refreshOrientationForReason:
            @"front-display-did-change"];
        NSString *frontmostBundleIdentifier = @"";
        MFFrontmostApplicationResolutionState frontmostState =
            MFResolveFrontmostApplication(
                &frontmostBundleIdentifier, NULL);
        if (!self.routerTransitionInFlight &&
            frontmostState ==
                MFFrontmostApplicationResolutionStateApplication &&
            frontmostBundleIdentifier.length > 0 &&
            self.retainedBackgroundTasks[frontmostBundleIdentifier] != nil) {
            [self.retainedBackgroundTasks removeObjectForKey:
                frontmostBundleIdentifier];
            NSLog(@"[MeiFlow] small-window retained-task stage=invalidated reason=external-front-display bundle=%@",
                  frontmostBundleIdentifier);
        }
        [self reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
                    frontmostBundleIdentifier
                                                   resolutionState:
                    frontmostState
                                                            reason:
                    @"front-display-owner-changed"];
        for (MFSmallWindowService *worker in
                [self.workersByBundle.allValues copy]) {
            [worker handleFrontDisplayDidChange:frontDisplay];
        }
    };
    taskBridge.sceneDidDestroyObserver = ^(id sceneHandle, id scene) {
        __strong typeof(weakSelf) self = weakSelf;
        NSMutableArray<NSString *> *destroyedRetainedBundles =
            [NSMutableArray array];
        [self.retainedBackgroundTasks enumerateKeysAndObjectsUsingBlock:^(
            NSString *bundleIdentifier,
            id<MFHostedSceneSession> retainedSession,
            __unused BOOL *stop
        ) {
            id retainedScene =
                [retainedSession respondsToSelector:@selector(sceneObject)] ?
                    retainedSession.sceneObject : nil;
            id retainedHandle =
                [retainedSession respondsToSelector:@selector(sceneHandleObject)] ?
                    retainedSession.sceneHandleObject : nil;
            if (scene != nil && sceneHandle != nil &&
                retainedScene == scene && retainedHandle == sceneHandle) {
                [destroyedRetainedBundles addObject:bundleIdentifier];
            }
        }];
        [self.retainedBackgroundTasks removeObjectsForKeys:
            destroyedRetainedBundles];
        for (MFSmallWindowService *worker in
                [self.workersByBundle.allValues copy]) {
            [worker handleSceneHandle:sceneHandle didDestroyScene:scene];
        }
    };
    [taskBridge installLifecycleHooks];
    MFWorkspaceRouteObserver *routeObserver =
        [MFWorkspaceRouteObserver sharedObserver];
    routeObserver.observerBlock = ^(
        NSDictionary<NSString *, id> *observation
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        NSString *routeTarget = [observation[@"targetBundleIdentifier"]
            isKindOfClass:NSString.class] ?
            observation[@"targetBundleIdentifier"] : @"";
        NSString *routeStage = [observation[@"stage"]
            isKindOfClass:NSString.class] ? observation[@"stage"] : @"";
        if (!self.routerTransitionInFlight && routeTarget.length > 0 &&
            [routeStage isEqualToString:@"will-handle"] &&
            self.retainedBackgroundTasks[routeTarget] != nil) {
            [self.retainedBackgroundTasks removeObjectForKey:routeTarget];
            NSLog(@"[MeiFlow] small-window retained-task stage=invalidated reason=external-workspace-route bundle=%@",
                  routeTarget);
        }
        for (MFSmallWindowService *worker in
                [self.workersByBundle.allValues copy]) {
            [worker handleWorkspaceRouteObservation:observation];
        }
    };
    [routeObserver installHooks];
    MFScenePresenterOwnerObserver *presenterOwnerObserver =
        [MFScenePresenterOwnerObserver sharedObserver];
    presenterOwnerObserver.observerBlock = ^(
        NSDictionary<NSString *, id> *observation
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        [self handleScenePresenterOwnerObservation:observation];
    };
    [presenterOwnerObserver installHook];
    NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=installed diagnostics=%@",
          [presenterOwnerObserver diagnosticSnapshot]);
    self.launcherController.launchHandler = ^(
        NSString *bundleIdentifier,
        MFSmallWindowRequestSource source,
        MFSmallWindowLauncherMiniAnchorSide side,
        BOOL anchorSideValid
    ) {
        MFSmallWindowMiniAnchorSide contextSide =
            side == MFSmallWindowLauncherMiniAnchorSideLeft ?
                MFSmallWindowMiniAnchorSideLeft :
                MFSmallWindowMiniAnchorSideRight;
        [weakSelf routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                               fromSource:source
                                           miniAnchorSide:contextSide
                                          anchorSideValid:anchorSideValid
                                                  attempt:0];
    };
    self.launcherController.fullscreenShrinkHandler = ^(
        NSString *bundleIdentifier,
        MFSmallWindowLauncherMiniAnchorSide side
    ) {
        MFSmallWindowMiniAnchorSide contextSide =
            side == MFSmallWindowLauncherMiniAnchorSideLeft ?
                MFSmallWindowMiniAnchorSideLeft :
                MFSmallWindowMiniAnchorSideRight;
        [weakSelf shrinkFullscreenBundleIdentifier:bundleIdentifier
                                  toMiniAnchorSide:contextSide];
    };
    self.launcherController.interactionEventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || event.length == 0) {
            return;
        }
        MFSmallWindowSessionRecord *focused = self.sessionRegistry.focusedRecord;
        MFSmallWindowService *worker =
            self.workersByBundle[focused.bundleIdentifier ?: @""];
        if (worker.context.activeReport != nil &&
            worker.context.coordinator != nil &&
            ((MFSmallWindowCoordinator *)worker.context.coordinator).state !=
                MFSmallWindowStateClosed) {
            [worker recordReportEvent:event details:details terminal:NO];
            return;
        }
        if (self.pendingLauncherInteractionEvents.count >= 24) {
            [self.pendingLauncherInteractionEvents removeObjectAtIndex:0];
        }
        [self.pendingLauncherInteractionEvents addObject:@{
            @"event": event,
            @"details": details ?: @{},
            @"capturedAt": [NSDate date]
        }];
        [self persistRootActiveSessionIndex];
    };
    BOOL foundVisibleSwitcherWindow = NO;
    for (UIWindow *window in MFMainSpringBoardWindowScene().windows ?: @[]) {
        if (!MFSmallWindowIsMainSwitcherWindow(window) || window.hidden ||
            window.alpha <= 0.01) {
            continue;
        }
        foundVisibleSwitcherWindow = YES;
        [self handleSwitcherWindowVisibilityNotification:
            [NSNotification notificationWithName:
                UIWindowDidBecomeVisibleNotification
                                        object:window]];
        break;
    }
    if (!foundVisibleSwitcherWindow) {
        MFSystemAppSwitcherObserveSwitcherWindowHidden();
    }
    [self.launcherController start];

    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    if (MFSmallWindowLockStateNotifyToken < 0) {
        int token = -1;
        MFSmallWindowLockStateRegistrationStatus = notify_register_check(
            "com.apple.springboard.lockstate", &token);
        if (MFSmallWindowLockStateRegistrationStatus == NOTIFY_STATUS_OK) {
            MFSmallWindowLockStateNotifyToken = token;
        }
        NSLog(@"[MeiFlow] small-window lock-state stage=registered registrationStatus=%u tokenAvailable=%d stateSemanticsApplied=0 behaviorMutated=0",
              MFSmallWindowLockStateRegistrationStatus,
              MFSmallWindowLockStateNotifyToken >= 0);
    }
    CFNotificationCenterAddObserver(center,
                                    NULL,
                                    MFSmallWindowServicePreferencesCallback,
                                    MFSmallWindowPreferencesChangedNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(center,
                                    NULL,
                                    MFSmallWindowServiceLockStateCallback,
                                    MFSmallWindowLockStateNotification,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    NSLog(@"[MeiFlow] small-window service stage=started fullscreenContract=%@",
          MFSystemWorkspaceOpenContractAvailable() ? @"available" : @"unavailable");
    [self persistRootActiveSessionIndex];
}

- (void)handleFrontDisplayDidChange:(id)frontDisplay {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleFrontDisplayDidChange:frontDisplay];
        });
        return;
    }
    if (self.context.activeReport == nil) {
        return;
    }
    NSString *frontmostBundleIdentifier =
        MFFrontmostApplicationBundleIdentifier();
    NSString *activeTarget = self.context.coordinator.activeRequest.bundleIdentifier;
    BOOL workspaceReacquiredDuringFloatingOpen =
        self.context.activeOpenUsesExactExistingScene &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingSurface &&
        activeTarget.length > 0 &&
        [frontmostBundleIdentifier isEqualToString:activeTarget];
    if (workspaceReacquiredDuringFloatingOpen) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
    }
    if (self.context.activeWorkspaceHandoff == nil && activeTarget.length > 0 &&
        ![frontmostBundleIdentifier isEqualToString:activeTarget]) {
        self.context.activeRequestWorkspaceSourceBundleIdentifier =
            frontmostBundleIdentifier ?: @"";
    }
    BOOL matchedActiveHandoff = self.context.activeWorkspaceHandoff != nil &&
        [self.context.activeWorkspaceHandoff
            observeFrontmostBundleIdentifier:frontmostBundleIdentifier];
    [self recordReportEvent:@"front-display-did-change-observed"
                    details:@{
        @"frontDisplayClass": frontDisplay == nil ? @"" :
            NSStringFromClass([frontDisplay class]),
        @"frontDisplayToken": MFSmallWindowObjectToken(frontDisplay),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
        @"capturedWorkspaceUnderlayBundleIdentifier":
            self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @"",
        @"matchedActiveHandoff": @(matchedActiveHandoff),
        @"workspaceReacquiredDuringFloatingOpen": @(
            workspaceReacquiredDuringFloatingOpen),
        @"observerOnly": @YES,
        @"switcherStateInferred": @NO,
        @"taskBridge": [[MFSmallWindowTaskBridge sharedBridge]
            diagnosticSnapshot]
    }
                   terminal:NO];
}

- (void)handleSceneHandle:(id)sceneHandle didDestroyScene:(id)scene {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleSceneHandle:sceneHandle didDestroyScene:scene];
        });
        return;
    }
    id<MFHostedSceneSession> activeSession =
        self.context.coordinator.activeSession ?:
        self.context.workspaceFullRetainedSession ?:
        self.retainedBackgroundTasks[self.context.bundleIdentifier];
    id expectedHandle =
        [activeSession respondsToSelector:@selector(sceneHandleObject)] ?
            activeSession.sceneHandleObject : nil;
    id expectedScene =
        [activeSession respondsToSelector:@selector(sceneObject)] ?
            activeSession.sceneObject : nil;
    BOOL matchesActiveHandle = expectedHandle != nil &&
        sceneHandle != nil && expectedHandle == sceneHandle;
    BOOL matchesActiveScene = expectedScene != nil && scene != nil &&
        expectedScene == scene;
    MFSmallWindowSessionRecord *record =
        [self.router.sessionRegistry recordForBundleIdentifier:
            self.context.bundleIdentifier];
    NSString *destroyedHandleToken = MFSmallWindowObjectToken(sceneHandle);
    NSString *destroyedSceneToken = MFSmallWindowObjectToken(scene);
    BOOL matchesRetainedHandle = record.handleToken.length > 0 &&
        [record.handleToken isEqualToString:destroyedHandleToken];
    BOOL matchesRetainedScene = record.sceneToken.length > 0 &&
        [record.sceneToken isEqualToString:destroyedSceneToken];
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(activeSession);
    BOOL processIdentityStable = record.processToken.length > 0 &&
        expectedProcessToken.length > 0 &&
        [record.processToken isEqualToString:expectedProcessToken];
    BOOL exactObjectPairDestroyed = matchesActiveHandle &&
        matchesActiveScene;
    BOOL exactTokenPairDestroyed = matchesRetainedHandle &&
        matchesRetainedScene;
    // The hook reports the exact handle receiver and destroyed Scene object
    // as one pair.  That pair is authoritative even if original teardown has
    // already cleared scene.clientProcess before our observer runs.
    BOOL exactSessionDestroyed = exactObjectPairDestroyed ||
        exactTokenPairDestroyed;
    if (self.context.activeReport != nil) {
        [self recordReportEvent:@"scene-did-destroy-observed"
                        details:@{
            @"sceneHandleClass": sceneHandle == nil ? @"" :
                NSStringFromClass([sceneHandle class]),
            @"sceneHandleToken": MFSmallWindowObjectToken(sceneHandle),
            @"sceneClass": scene == nil ? @"" :
                NSStringFromClass([scene class]),
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"expectedHandleToken": MFSmallWindowObjectToken(expectedHandle),
            @"expectedSceneToken": MFSmallWindowObjectToken(expectedScene),
            @"matchesActiveHandle": @(matchesActiveHandle),
            @"matchesActiveScene": @(matchesActiveScene),
            @"matchesRetainedHandle": @(matchesRetainedHandle),
            @"matchesRetainedScene": @(matchesRetainedScene),
            @"expectedProcessToken": expectedProcessToken ?: @"",
            @"recordProcessToken": record.processToken ?: @"",
            @"processIdentityStable": @(processIdentityStable),
            @"exactObjectPairDestroyed": @(exactObjectPairDestroyed),
            @"exactTokenPairDestroyed": @(exactTokenPairDestroyed),
            @"observerOnly": @(!exactSessionDestroyed),
            @"shellMutationIssued": @(exactSessionDestroyed),
            @"taskBridge": [[MFSmallWindowTaskBridge sharedBridge]
                diagnosticSnapshot]
        }
                       terminal:NO];
    }
    if (exactSessionDestroyed) {
        [self.router invalidateWorkerForDestroyedScene:self
                                           sceneHandle:sceneHandle
                                                 scene:scene];
    }
}

- (void)handleWorkspaceRouteObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleWorkspaceRouteObservation:observation];
        });
        return;
    }
    if (![observation isKindOfClass:NSDictionary.class]) {
        return;
    }
    MFWorkspaceHandoffTransaction *transaction =
        self.context.activeWorkspaceHandoff;
    BOOL matchedActiveHandoff = transaction != nil &&
        [transaction observeWorkspaceRoute:observation];
    NSString *routeTarget = [observation[@"targetBundleIdentifier"]
        isKindOfClass:NSString.class] ?
        observation[@"targetBundleIdentifier"] : @"";
    NSString *routeStage = [observation[@"stage"]
        isKindOfClass:NSString.class] ? observation[@"stage"] : @"";
    NSString *activeFloatingTarget =
        self.context.coordinator.activeRequest.bundleIdentifier ?: @"";
    BOOL workspaceReacquiredDuringFloatingOpen =
        self.context.activeOpenUsesExactExistingScene &&
        self.context.openTransaction.state ==
            MFSmallWindowOpenTransactionStateWaitingSurface &&
        activeFloatingTarget.length > 0 &&
        [routeTarget isEqualToString:activeFloatingTarget] &&
        [routeStage isEqualToString:@"will-handle"];
    if (workspaceReacquiredDuringFloatingOpen) {
        self.context.workspaceRouteReacquiredDuringFloatingOpen = YES;
    }
    if (self.context.activeReport != nil) {
        [self recordReportEvent:@"workspace-open-route-observed"
                        details:@{
            @"route": observation,
            @"matchedActiveHandoff": @(matchedActiveHandoff),
            @"workspaceReacquiredDuringFloatingOpen": @(
                workspaceReacquiredDuringFloatingOpen),
            @"methodReturnIsCompletion": @NO,
            @"handoff": transaction == nil ? @{} :
                [transaction diagnosticSnapshot]
        }
                       terminal:NO];
    }
}

- (void)finishOpenTransactionWithFailureReason:(NSString *)reason {
    if (self.context.openTransaction.isInFlight) {
        [self.context.openTransaction markFailedWithReason:
            (reason.length > 0 ? reason : @"unknown-open-failure")
                                            atDate:[NSDate date]];
    }
}

- (void)restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
        (NSString *)bundleIdentifier
                                                        reason:
        (NSString *)reason
                                                    completion:
        (void (^)(NSDictionary<NSString *, id> *result))completion {
    if (bundleIdentifier.length == 0) {
        if (completion != nil) {
            completion(@{
                @"issued": @NO,
                @"reason": reason ?: @"",
                @"failure": @"missing-bundle-identifier"
            });
        }
        return;
    }
    [self recordReportEvent:@"floating-open-rollback-fullscreen-requested"
                    details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"reason": reason ?: @"",
        @"policy": @"flyme-fail-safe-restore-original-fullscreen-task",
        @"createsSecondScene": @NO
    }
                   terminal:NO];
    self.context.workspaceOpenGeneration += 1;
    NSUInteger rollbackGeneration =
        self.context.workspaceOpenGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (self.context.workspaceOpenGeneration != rollbackGeneration) {
            return;
        }
        self.context.workspaceOpenGeneration += 1;
        if (completion != nil) {
            completion(@{
                @"issued": @NO,
                @"reportedReturnIsOwnerCompletion": @NO,
                @"reason": reason ?: @"",
                @"failure": @"workspace-open-call-deadline-exceeded",
                @"deadlineSeconds": @2.0,
                @"ownerState": @"indeterminate-fail-closed"
            });
        }
    });
    dispatch_async(self.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            BOOL issued = NO;
            NSException *caughtException = nil;
            @try {
                issued = MFOpenApplicationWithSystemWorkspace(bundleIdentifier);
            } @catch (NSException *exception) {
                caughtException = exception;
            }
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (self.context.workspaceOpenGeneration !=
                        rollbackGeneration) {
                    NSLog(@"[MeiFlow] small-window stage=late-rollback-workspace-open-return-ignored bundle=%@ duration=%.3f",
                          bundleIdentifier, duration);
                    return;
                }
                self.context.workspaceOpenGeneration += 1;
                NSDictionary<NSString *, id> *result = @{
                    @"issued": @(issued),
                    @"reportedReturnIsOwnerCompletion": @NO,
                    @"durationSeconds": @(duration),
                    @"reason": reason ?: @"",
                    @"exceptionName": caughtException.name ?: @"",
                    @"exceptionReason": caughtException.reason ?: @""
                };
                if (completion != nil) {
                    completion(result);
                }
            });
        }
    });
}

- (void)abortFloatingOpenForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                         bundleIdentifier:(NSString *)bundleIdentifier
                                    reason:(NSString *)reason
                                   details:(NSDictionary<NSString *, id> *)details
                         restoreFullscreen:(BOOL)restoreFullscreen {
    BOOL preserveExactApplicationTask =
        self.context.activeOpenUsesExactExistingScene ||
        self.context.workspaceRouteReacquiredDuringFloatingOpen;
    [self hideStartupCover];
    self.context.activeHostRevealed = NO;
    self.context.surfaceReadinessGeneration += 1;
    self.context.surfaceTimelineGeneration += 1;
    if (self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
    }
    [self finishOpenTransactionWithFailureReason:reason];
    id<MFHostedSceneSession> session = coordinator.activeSession ?:
        self.context.workspaceFullRetainedSession ?:
        self.retainedBackgroundTasks[bundleIdentifier];
    if (session != nil) {
        [[MFSmallWindowTaskBridge sharedBridge]
            stopProtectingSession:session];
    }
    void (^finishAbort)(id<MFHostedSceneSession>, NSError *) = ^(
        id<MFHostedSceneSession> preservedSession,
        NSError *closeError
    ) {
        if (coordinator != nil && self.context.coordinator != coordinator) {
            return;
        }
        BOOL exactSessionRetained = preserveExactApplicationTask &&
            session != nil && preservedSession == session &&
            [preservedSession.bundleIdentifier isEqualToString:
                bundleIdentifier];
        if (exactSessionRetained) {
            self.retainedBackgroundTasks[bundleIdentifier] = preservedSession;
            self.context.workspaceFullRetainedSession = preservedSession;
        } else if (preserveExactApplicationTask) {
            [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
            self.context.workspaceFullRetainedSession = nil;
        }
        self.context.coordinator = nil;
        self.context.presenter = nil;
        // Initial-Mini is a one-request presentation intent. A failed exact
        // existing-Scene attempt may retain this worker/record for reuse, so
        // never let a later ordinary Launcher request inherit the old role or
        // anchor.
        self.context.pendingInitialPresentation =
            MFSmallWindowInitialPresentationLightweight;
        self.context.pendingMiniAnchorSideValid = NO;
        self.context.activeOpenUsesExactExistingScene = NO;
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        void (^persistTerminal)(NSDictionary<NSString *, id> *) =
            ^(NSDictionary<NSString *, id> *rollback) {
            NSMutableDictionary<NSString *, id> *terminalDetails =
                [details mutableCopy] ?: [NSMutableDictionary dictionary];
            terminalDetails[@"reason"] = reason ?: @"unknown";
            terminalDetails[@"closeError"] =
                closeError.localizedDescription ?: @"";
            terminalDetails[@"rollbackFullscreen"] = rollback ?: @{};
            if (preserveExactApplicationTask) {
                // The synchronous Workspace open return is explicitly not an
                // owner-completion signal.  Preserve the exact task object for
                // later owner resolution, but drop this worker/record instead
                // of fabricating a stable WorkspaceFull state.
                self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                    MFSmallWindowSurfaceOwnerNone,
                    MFSmallWindowUnderlayPolicyHome
                );
            }
            terminalDetails[@"exactSessionRetained"] =
                @(exactSessionRetained);
            terminalDetails[@"expectedSessionToken"] =
                MFSmallWindowObjectToken(session);
            terminalDetails[@"preservedSessionToken"] =
                MFSmallWindowObjectToken(preservedSession);
            terminalDetails[@"registryWorkerMustBeRemoved"] =
                @(preserveExactApplicationTask);
            terminalDetails[@"surfaceLease"] =
                MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
            terminalDetails[@"openTransaction"] = [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]];
            [self recordReportEvent:(preserveExactApplicationTask ?
                @"floating-open-aborted-owner-indeterminate-failed-closed" :
                @"floating-open-aborted")
                            details:[terminalDetails copy]
                           terminal:YES];
            self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        };
        if (restoreFullscreen) {
            [self restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
                bundleIdentifier
                                                                   reason:reason
                                                               completion:
                persistTerminal];
        } else {
            persistTerminal(@{
                @"issued": @NO,
                @"reason": @"workspace-already-authoritative-or-not-required"
            });
        }
    };
    if (coordinator == nil || coordinator.state == MFSmallWindowStateClosed) {
        finishAbort(preserveExactApplicationTask ? session : nil, nil);
        return;
    }
    if (preserveExactApplicationTask) {
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(
            id<MFHostedSceneSession> preservedSession,
            NSError *error
        ) {
            finishAbort(preservedSession, error);
        }];
    } else {
        [coordinator closeWithCompletion:^(NSError *error) {
            finishAbort(nil, error);
        }];
    }
}

- (void)openBundleIdentifier:(NSString *)bundleIdentifier
                  fromSource:(MFSmallWindowRequestSource)source {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self openBundleIdentifier:bundleIdentifier fromSource:source];
        });
        return;
    }
    if (self.routerMode) {
        [self routeOpenBundleIdentifier:bundleIdentifier fromSource:source];
    } else {
        [self performOpenBundleIdentifier:bundleIdentifier fromSource:source];
    }
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier {
    return [self openNotificationBundleIdentifierIfAdmissible:bundleIdentifier
                                       conversationIdentifier:nil];
}

- (BOOL)openNotificationBundleIdentifierIfAdmissible:
        (NSString *)bundleIdentifier
                             conversationIdentifier:
        (NSString *)conversationIdentifier {
    if (![NSThread isMainThread]) {
        return NO;
    }
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    NSString *normalized = [bundleIdentifier
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (root == nil || !root.started || normalized.length == 0 ||
        normalized.length > 255 ||
        ![normalized isEqualToString:bundleIdentifier] ||
        !MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES) ||
        MFSmallWindowInstalledApplicationForBundleIdentifier(normalized) == nil) {
        return NO;
    }
    BOOL WeChatConversationRequest = conversationIdentifier.length > 0 &&
        [normalized isEqualToString:MFSmallWindowWeChatBundleIdentifier] &&
        [[MFQuickReplySpringBoardStore sharedStore]
            recordForOpaqueHandle:conversationIdentifier] != nil;
    NSString *admittedConversationIdentifier = WeChatConversationRequest ?
        conversationIdentifier : nil;

    if (root.routerTransitionInFlight) {
        // Notification transitions are never allowed to evict an older queued
        // user request merely to report admission to SpringBoard.
        if (root.pendingOpenRequests.count >= 8) {
            return NO;
        }
        [root routeOpenBundleIdentifier:normalized
                             fromSource:MFSmallWindowRequestSourceNotificationAction
                 conversationIdentifier:admittedConversationIdentifier];
        return YES;
    }

    MFSmallWindowSessionSelectionPlan *plan =
        [root.sessionRegistry selectionPlanForBundleIdentifier:normalized
                                                        atDate:[NSDate date]];
    if (plan.kind == MFSmallWindowSessionSelectionRejected) {
        NSLog(@"[MeiFlow] notification-small-window stage=preflight-rejected section=%@ reason=%@",
              normalized,
              plan.rejectionReason ?: @"");
        return NO;
    }
    [root routeOpenBundleIdentifier:normalized
                         fromSource:MFSmallWindowRequestSourceNotificationAction
             conversationIdentifier:admittedConversationIdentifier];
    return YES;
}

- (NSString *)launcherIntentDeferralReason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent state must be read on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil) {
        return @"router-unavailable";
    }
    if (root.routerTransitionInFlight) {
        return @"router-transition";
    }
    if (root.lockStateRecoveryInFlight) {
        return @"lock-recovery-in-flight";
    }
    if (root.lockStateRecoveryWitnessArmed) {
        return @"lock-recovery-witness";
    }
    return @"";
}

- (void)capturePendingLauncherIntentForBundleIdentifier:
            (NSString *)bundleIdentifier
                                              fromSource:
            (MFSmallWindowRequestSource)source
                                          miniAnchorSide:
            (MFSmallWindowMiniAnchorSide)side
                                         anchorSideValid:
            (BOOL)anchorSideValid
                                                  reason:
            (NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent capture must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || bundleIdentifier.length == 0) {
        return;
    }
    root.pendingLauncherIntentGeneration += 1;
    root.pendingLauncherIntent = @{
        @"bundleIdentifier": bundleIdentifier,
        @"source": @(source),
        @"anchorSide": @(side),
        @"anchorSideValid": @(anchorSideValid),
        @"capturedAt": [NSDate date],
        @"intentGeneration": @(root.pendingLauncherIntentGeneration)
    };
    NSLog(@"[MeiFlow] small-window launcher-intent event=captured generation=%lu bundle=%@ source=%@ anchorSide=%@ anchorSideValid=%d reason=%@ latestWins=1 sceneMutation=0",
          (unsigned long)root.pendingLauncherIntentGeneration,
          bundleIdentifier,
          MFSmallWindowRequestSourceName(source),
          side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right",
          anchorSideValid,
          reason ?: @"");
}

- (void)drainPendingLauncherIntentForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent drain must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil) {
        return;
    }
    root.pendingLauncherIntentDrainScheduled = NO;
    NSDictionary<NSString *, id> *intent = root.pendingLauncherIntent;
    if (intent == nil) {
        return;
    }

    NSString *bundleIdentifier =
        [intent[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            intent[@"bundleIdentifier"] : @"";
    NSNumber *sourceValue =
        [intent[@"source"] isKindOfClass:NSNumber.class] ?
            intent[@"source"] : nil;
    NSNumber *sideValue =
        [intent[@"anchorSide"] isKindOfClass:NSNumber.class] ?
            intent[@"anchorSide"] : nil;
    NSNumber *anchorValidValue =
        [intent[@"anchorSideValid"] isKindOfClass:NSNumber.class] ?
            intent[@"anchorSideValid"] : nil;
    MFSmallWindowRequestSource source =
        (MFSmallWindowRequestSource)sourceValue.unsignedIntegerValue;
    MFSmallWindowMiniAnchorSide side =
        (MFSmallWindowMiniAnchorSide)sideValue.integerValue;
    BOOL anchorSideValid = anchorValidValue.boolValue;
    NSDate *capturedAt = [intent[@"capturedAt"] isKindOfClass:NSDate.class] ?
        intent[@"capturedAt"] : nil;
    NSTimeInterval age = capturedAt == nil ? DBL_MAX :
        -[capturedAt timeIntervalSinceNow];
    BOOL shapeValid = bundleIdentifier.length > 0 && sourceValue != nil &&
        sideValue != nil && anchorValidValue != nil &&
        (side == MFSmallWindowMiniAnchorSideLeft ||
         side == MFSmallWindowMiniAnchorSideRight) &&
        source <= MFSmallWindowRequestSourceFloatingOrb;
    BOOL smallWindowEnabled = MFSmallWindowPreferenceBool(
        @"SmallWindowEnabled", YES);
    BOOL sourceEnabled = source == MFSmallWindowRequestSourceFloatingOrb ?
        MFSmallWindowPreferenceBool(@"FloatingOrbEnabled", YES) :
        (source == MFSmallWindowRequestSourceEdgeGesture ?
            MFSmallWindowPreferenceBool(@"EdgeGestureEnabled", YES) : YES);
    BOOL expired = age > MFLauncherIntentMaximumAgeSeconds;
    if (!shapeValid || !smallWindowEnabled || !sourceEnabled || expired) {
        root.pendingLauncherIntent = nil;
        NSLog(@"[MeiFlow] small-window launcher-intent event=cancelled-permanent generation=%@ bundle=%@ source=%@ trigger=%@ shapeValid=%d smallWindowEnabled=%d sourceEnabled=%d expired=%d ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              bundleIdentifier,
              sourceValue == nil ? @"invalid" :
                  MFSmallWindowRequestSourceName(source),
              reason ?: @"",
              shapeValid,
              smallWindowEnabled,
              sourceEnabled,
              expired,
              age * 1000.0);
        return;
    }

    MFSmallWindowService *transitionWorker =
        root.workersByBundle[root.routerTransitionBundleIdentifier ?: @""];
    if (root.routerTransitionInFlight &&
        transitionWorker.context.coordinator.manualCloseParked &&
        [root.routerTransitionBundleIdentifier isEqualToString:
            bundleIdentifier]) {
        [root routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                          fromSource:source
                                      miniAnchorSide:side
                                     anchorSideValid:anchorSideValid
                                             attempt:0];
        return;
    }

    NSString *deferralReason = [root launcherIntentDeferralReason];
    if (deferralReason.length > 0) {
        NSLog(@"[MeiFlow] small-window launcher-intent event=drain-deferred generation=%@ reason=%@ trigger=%@ ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              deferralReason,
              reason ?: @"",
              age * 1000.0);
        return;
    }

    NSString *lockRoute = nil;
    MFSystemLockStateResolution lockState =
        MFResolveSystemLockState(&lockRoute);
    NSDictionary<NSString *, id> *overlayDetails = nil;
    BOOL overlayBlocksLauncher = MFSystemOverlayBlocksLauncherInput(
        lockState == MFSystemLockStateResolutionUnlocked,
        &overlayDetails);
    BOOL transientBlocked =
        lockState != MFSystemLockStateResolutionUnlocked ||
        root.switcherVisualOcclusionActive || overlayBlocksLauncher;
    if (transientBlocked) {
        NSLog(@"[MeiFlow] small-window launcher-intent event=deferred-transient generation=%@ bundle=%@ source=%@ trigger=%@ lockState=%@ lockRoute=%@ switcherOccluded=%d overlayBlocksLauncher=%d overlayRoute=%@ ageMs=%.0f latestWins=1 sceneMutation=0",
              intent[@"intentGeneration"] ?: @0,
              bundleIdentifier,
              MFSmallWindowRequestSourceName(source),
              reason ?: @"",
              MFSystemLockStateResolutionName(lockState),
              lockRoute ?: @"",
              root.switcherVisualOcclusionActive,
              overlayBlocksLauncher,
              overlayDetails[@"route"] ?: @"",
              age * 1000.0);
        [root schedulePendingLauncherIntentDrainForReason:
            @"transient-environment-recheck"];
        return;
    }

    MFMainDisplayOrientationResolutionState orientation =
        MFResolveMainDisplayOrientation(NULL);
    if (source == MFSmallWindowRequestSourceEdgeGesture &&
        orientation != MFMainDisplayOrientationResolutionStatePortrait) {
        anchorSideValid = NO;
    }
    root.pendingLauncherIntent = nil;
    NSLog(@"[MeiFlow] small-window launcher-intent event=drained generation=%@ bundle=%@ source=%@ trigger=%@ anchorSide=%@ anchorSideValid=%d orientation=%@ latestWins=1 sceneMutation=0",
          intent[@"intentGeneration"] ?: @0,
          bundleIdentifier,
          MFSmallWindowRequestSourceName(source),
          reason ?: @"",
          side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right",
          anchorSideValid,
          MFMainDisplayOrientationResolutionStateName(orientation));
    [root routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                      fromSource:source
                                  miniAnchorSide:side
                                 anchorSideValid:anchorSideValid
                                         attempt:0];
}

- (void)schedulePendingLauncherIntentDrainForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Launcher intent drain scheduling must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || root.pendingLauncherIntent == nil ||
        root.pendingLauncherIntentDrainScheduled) {
        return;
    }
    root.pendingLauncherIntentDrainScheduled = YES;
    NSUInteger generation = root.pendingLauncherIntentGeneration;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFLauncherIntentRecheckInterval * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        root.pendingLauncherIntentDrainScheduled = NO;
        if (root.pendingLauncherIntent == nil ||
            root.pendingLauncherIntentGeneration != generation) {
            if (root.pendingLauncherIntent != nil) {
                [root schedulePendingLauncherIntentDrainForReason:
                    @"newer-intent-recheck"];
            }
            return;
        }
        [root drainPendingLauncherIntentForReason:
            reason.length > 0 ? reason : @"scheduled-recheck"];
    });
}

- (MFManualCloseParkRestoreDisposition)
    restoreParkedManualCloseForBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:
        (MFSmallWindowRequestSource)source {
    NSAssert(NSThread.isMainThread,
             @"Manual-close park restore must run on the main thread.");
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || !root.routerTransitionInFlight ||
        ![root.routerTransitionBundleIdentifier isEqualToString:
            bundleIdentifier]) {
        return MFManualCloseParkRestoreDispositionNotApplicable;
    }
    MFSmallWindowService *worker = root.workersByBundle[bundleIdentifier];
    MFSmallWindowSessionRecord *record =
        [root.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    if (worker == nil || record == nil || record.sessionContext != context ||
        root.workersByBundle[bundleIdentifier] != worker ||
        coordinator == nil || !coordinator.manualCloseParked) {
        return MFManualCloseParkRestoreDispositionNotApplicable;
    }

    NSString *lockRoute = nil;
    MFSystemLockStateResolution lockState =
        MFResolveSystemLockState(&lockRoute);
    NSDictionary<NSString *, id> *overlayDetails = nil;
    BOOL overlayBlocksLauncher = MFSystemOverlayBlocksLauncherInput(
        lockState == MFSystemLockStateResolutionUnlocked,
        &overlayDetails);
    if (lockState != MFSystemLockStateResolutionUnlocked ||
        root.switcherVisualOcclusionActive || overlayBlocksLauncher) {
        NSLog(@"[MeiFlow] small-window manual-close-park event=restore-deferred bundle=%@ source=%@ lockState=%@ lockRoute=%@ switcherOccluded=%d overlayBlocksLauncher=%d overlayRoute=%@ sameSceneOnly=1 sceneMutation=0",
              bundleIdentifier,
              MFSmallWindowRequestSourceName(source),
              MFSystemLockStateResolutionName(lockState),
              lockRoute ?: @"",
              root.switcherVisualOcclusionActive,
              overlayBlocksLauncher,
              overlayDetails[@"route"] ?: @"");
        return MFManualCloseParkRestoreDispositionDeferred;
    }

    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSString *sceneToken = MFSmallWindowObjectToken(
        [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil);
    NSString *handleToken = MFSmallWindowObjectToken(
        [session respondsToSelector:@selector(sceneHandleObject)] ?
            session.sceneHandleObject : nil);
    NSString *processToken = MFSmallWindowSessionProcessToken(session);
    BOOL exactIdentity = session != nil &&
        [coordinator.activeRequest.bundleIdentifier isEqualToString:
            bundleIdentifier] &&
        record.transitionInFlight && context.transitionInFlight &&
        record.sceneToken.length > 0 && record.handleToken.length > 0 &&
        record.processToken.length > 0 &&
        [record.sceneToken isEqualToString:sceneToken] &&
        [record.handleToken isEqualToString:handleToken] &&
        [record.processToken isEqualToString:processToken] &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle;
    if (!exactIdentity) {
        [worker recordReportEvent:@"manual-close-park-restore-rejected"
                          details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"reason": @"exact-identity-or-lease-mismatch",
            @"sceneTokenMatches": @(
                [record.sceneToken isEqualToString:sceneToken]),
            @"handleTokenMatches": @(
                [record.handleToken isEqualToString:handleToken]),
            @"processTokenMatches": @(
                [record.processToken isEqualToString:processToken]),
            @"recordTransition": @(record.transitionInFlight),
            @"contextTransition": @(context.transitionInFlight),
            @"sameSceneOnly": @YES,
            @"sceneMutation": @NO
        }
                         terminal:NO];
        return MFManualCloseParkRestoreDispositionFallbackClose;
    }

    NSError *restoreError = nil;
    BOOL restored = [coordinator
        restoreFromManualCloseParkWithError:&restoreError];
    record.transitionInFlight = NO;
    context.transitionInFlight = NO;
    NSError *zOrderError = nil;
    BOOL broughtToFront = restored &&
        [context.presenter bringPresentationToFrontWithError:&zOrderError];
    NSDictionary<NSString *, id> *contract = nil;
    NSError *contractError = nil;
    BOOL stable = broughtToFront && [root validateFloatingContractForWorker:
        worker
        expectedPresentation:record.presentation
        requireSettled:YES
        diagnostics:&contract
        error:&contractError];
    if (!stable) {
        record.transitionInFlight = YES;
        context.transitionInFlight = YES;
        [worker recordReportEvent:@"manual-close-park-restore-failed"
                          details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"restoreError": restoreError.localizedDescription ?: @"",
            @"zOrderError": zOrderError.localizedDescription ?: @"",
            @"contractError": contractError.localizedDescription ?: @"",
            @"contract": contract ?: @{},
            @"sameSceneOnly": @YES,
            @"sceneMutation": @NO
        }
                         terminal:NO];
        return MFManualCloseParkRestoreDispositionFallbackClose;
    }

    worker.manualCloseParkGeneration += 1;
    worker.manualCloseParkedAt = nil;
    root.pendingLauncherIntent = nil;
    [worker recordReportEvent:@"manual-close-parked-restored"
                      details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"source": MFSmallWindowRequestSourceName(source),
        @"sceneToken": sceneToken,
        @"handleToken": handleToken,
        @"processToken": processToken,
        @"sameScene": @YES,
        @"sameHandle": @YES,
        @"sameProcess": @YES,
        @"presenterRecreated": @NO,
        @"sceneMutation": @NO,
        @"contract": contract ?: @{}
    }
                     terminal:NO];
    [root finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                             reason:
        @"manual-close-parked-restored"];
    return MFManualCloseParkRestoreDispositionRestored;
}

- (void)routeLauncherSelectionBundleIdentifier:(NSString *)bundleIdentifier
                                      fromSource:(MFSmallWindowRequestSource)source
                                  miniAnchorSide:(MFSmallWindowMiniAnchorSide)side
                                 anchorSideValid:(BOOL)anchorSideValid
                                         attempt:(NSUInteger)attempt {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                                fromSource:source
                                            miniAnchorSide:side
                                           anchorSideValid:anchorSideValid
                                                   attempt:attempt];
        });
        return;
    }
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    if (root == nil || bundleIdentifier.length == 0) {
        return;
    }
    NSDictionary<NSString *, id> *queuedIntent = root.pendingLauncherIntent;
    BOOL queuedIntentMatchesSelection =
        [queuedIntent[@"bundleIdentifier"] isEqualToString:bundleIdentifier] &&
        [queuedIntent[@"source"] isKindOfClass:NSNumber.class] &&
        [queuedIntent[@"source"] unsignedIntegerValue] == source &&
        [queuedIntent[@"anchorSide"] isKindOfClass:NSNumber.class] &&
        [queuedIntent[@"anchorSide"] integerValue] == side &&
        [queuedIntent[@"anchorSideValid"] isKindOfClass:NSNumber.class] &&
        [queuedIntent[@"anchorSideValid"] boolValue] == anchorSideValid;
    MFManualCloseParkRestoreDisposition parkDisposition =
        [root restoreParkedManualCloseForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
    if (parkDisposition ==
            MFManualCloseParkRestoreDispositionRestored) {
        return;
    }
    if (parkDisposition ==
            MFManualCloseParkRestoreDispositionDeferred) {
        if (!queuedIntentMatchesSelection) {
            [root capturePendingLauncherIntentForBundleIdentifier:
                        bundleIdentifier
                                                       fromSource:source
                                                   miniAnchorSide:side
                                                  anchorSideValid:
                        anchorSideValid
                                                           reason:
                @"manual-close-parked-transient"];
        }
        [root schedulePendingLauncherIntentDrainForReason:
            @"manual-close-parked-transient"];
        return;
    }
    if (parkDisposition ==
            MFManualCloseParkRestoreDispositionFallbackClose) {
        if (!queuedIntentMatchesSelection) {
            [root capturePendingLauncherIntentForBundleIdentifier:
                        bundleIdentifier
                                                       fromSource:source
                                                   miniAnchorSide:side
                                                  anchorSideValid:
                        anchorSideValid
                                                           reason:
                @"manual-close-parked-restore-failed"];
        }
        MFSmallWindowService *worker =
            root.workersByBundle[bundleIdentifier];
        if (worker.context.coordinator.manualCloseParked) {
            [worker commitParkedManualCloseForReason:
                @"manual-close-park-restore-failed"];
        } else {
            [worker closeActiveWindowWithReason:
                @"manual-close-park-restore-failed"];
        }
        return;
    }
    NSString *deferralReason = [root launcherIntentDeferralReason];
    if (deferralReason.length > 0) {
        [root capturePendingLauncherIntentForBundleIdentifier:bundleIdentifier
                                                   fromSource:source
                                               miniAnchorSide:side
                                              anchorSideValid:anchorSideValid
                                                       reason:deferralReason];
        MFSmallWindowService *transitionWorker =
            root.workersByBundle[
                root.routerTransitionBundleIdentifier ?: @""];
        if (transitionWorker.context.coordinator.manualCloseParked &&
            ![root.routerTransitionBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            [transitionWorker commitParkedManualCloseForReason:
                @"manual-close-superseded-by-launcher"];
        } else if (transitionWorker.keepAliveCloseInFlight) {
            transitionWorker.keepAliveCloseSupersededByLauncher = YES;
            [transitionWorker recordReportEvent:
                @"keepalive-close-superseded-by-launcher"
                                      details:@{
                @"replacementBundleIdentifier": bundleIdentifier,
                @"presenterReleaseRequiredBeforeRouterUnlock": @YES
            }
                                     terminal:NO];
        }
        return;
    }
    if (!anchorSideValid ||
        source != MFSmallWindowRequestSourceEdgeGesture) {
        [root openBundleIdentifier:bundleIdentifier fromSource:source];
        return;
    }

    // Selecting an already-floating App is a role/focus request, never a
    // Workspace-full shrink.  Only an exact current Workspace foreground App
    // consumes the corner side as its target Mini anchor.
    MFSmallWindowSessionRecord *existing =
        [root.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (existing.presentation != MFSmallWindowSessionPresentationNone) {
        [root openBundleIdentifier:bundleIdentifier fromSource:source];
        return;
    }

    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";
    if (frontmostState == MFFrontmostApplicationResolutionStateUnresolved) {
        if (attempt < 5) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)(0.04 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                [root routeLauncherSelectionBundleIdentifier:bundleIdentifier
                                                    fromSource:source
                                                miniAnchorSide:side
                                               anchorSideValid:YES
                                                       attempt:attempt + 1];
            });
        } else {
            NSLog(@"[MeiFlow] small-window router stage=launcher-owner-unresolved-failed-closed bundle=%@ side=%@",
                  bundleIdentifier,
                  side == MFSmallWindowMiniAnchorSideLeft ? @"left" : @"right");
        }
        return;
    }
    if (frontmostState == MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier]) {
        [root routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                         anchorSide:side];
        return;
    }
    [root openBundleIdentifier:bundleIdentifier fromSource:source];
}

- (void)shrinkFullscreenBundleIdentifier:(NSString *)bundleIdentifier
                         toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self shrinkFullscreenBundleIdentifier:bundleIdentifier
                                  toMiniAnchorSide:side];
        });
        return;
    }
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    [root routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                     anchorSide:side];
}

- (void)routeFullscreenShrinkBundleIdentifier:(NSString *)bundleIdentifier
                                   anchorSide:(MFSmallWindowMiniAnchorSide)side {
    if (!self.routerMode || bundleIdentifier.length == 0) {
        return;
    }
    if (self.routerTransitionInFlight) {
        if (self.pendingOpenRequests.count >= 8) {
            [self.pendingOpenRequests removeObjectAtIndex:0];
        }
        [self.pendingOpenRequests addObject:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(MFSmallWindowRequestSourceEdgeGesture),
            @"routeKind": @"fullscreen-shrink",
            @"anchorSide": @(side)
        }];
        return;
    }

    MFSmallWindowSessionRecord *interactive =
        self.sessionRegistry.interactiveRecord;
    MFSmallWindowSessionRecord *mounted = self.sessionRegistry.mountedRecord;
    if (interactive != nil && mounted != nil) {
        NSDictionary<NSString *, id> *homeDetails = nil;
        BOOL issued = MFReturnToHomeScreenWithCompletion(nil, &homeDetails);
        NSLog(@"[MeiFlow] small-window router stage=fullscreen-shrink-capacity-full bundle=%@ homeIssued=%@ details=%@",
              bundleIdentifier, issued ? @"yes" : @"no", homeDetails ?: @{});
        return;
    }

    if (interactive != nil && mounted == nil) {
        MFSmallWindowService *interactiveWorker =
            self.workersByBundle[interactive.bundleIdentifier];
        [interactiveWorker.context.presenter clearPendingMiniAnchorOverride];
        NSError *demotionError = nil;
        if (![self demoteRecordToMini:interactive error:&demotionError]) {
            NSDictionary<NSString *, id> *homeDetails = nil;
            MFReturnToHomeScreenWithCompletion(nil, &homeDetails);
            NSLog(@"[MeiFlow] small-window router stage=fullscreen-shrink-demotion-failed bundle=%@ error=%@ home=%@",
                  bundleIdentifier, demotionError, homeDetails ?: @{});
            return;
        }
        self.pendingOpeningDemotedBundleIdentifier =
            interactive.bundleIdentifier;
    } else if (interactive == nil && mounted == nil) {
        self.pendingInitialMiniBundleIdentifier = bundleIdentifier;
        self.pendingInitialMiniAnchorSide = side;
    }

    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:MFSmallWindowRequestSourceEdgeGesture];
}

- (BOOL)demoteRecordToMini:(MFSmallWindowSessionRecord *)record
                      error:(NSError **)error {
    if (record == nil) {
        return YES;
    }
    MFSmallWindowService *worker = self.workersByBundle[record.bundleIdentifier];
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowCoordinator *coordinator =
        (MFSmallWindowCoordinator *)context.coordinator;
    if (worker == nil || coordinator == nil || context.presenter == nil ||
        ![context matchesBundleIdentifier:record.bundleIdentifier]) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                         code:101
                                     userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Large session has no matching immutable worker context."
            }];
        }
        return NO;
    }
    if (coordinator.state != MFSmallWindowStateLightweight) {
        if (coordinator.state == MFSmallWindowStateMini) {
            return [self validateFloatingContractForWorker:worker
                    expectedPresentation:MFSmallWindowSessionPresentationMini
                         requireSettled:YES
                             diagnostics:NULL
                                    error:error];
        }
        if (error != NULL) {
            *error = [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                         code:102
                                     userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Only a stable Lightweight session can be mounted as Mini."
            }];
        }
        return NO;
    }
    NSError *sourceContractError = nil;
    NSDictionary<NSString *, id> *sourceContract = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [worker recordReportEvent:@"large-demotion-source-contract-rejected"
                          details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                         terminal:NO];
        if (error != NULL) {
            *error = sourceContractError;
        }
        [self requestCloseWorker:worker
                          reason:@"large-demotion-source-contract-invalid"];
        return NO;
    }
    // Programmatic replacement has no user-latched white-bar endpoint. Clear
    // any stale one-shot Shell override so the presenter chooses its normal
    // nearest/default mounted side. White-bar initiated exchange bypasses this
    // helper and therefore preserves the Shell's current pending side.
    [context.presenter clearPendingMiniAnchorOverride];
    NSError *demotionError = nil;
    if (![coordinator minimizeWithError:&demotionError]) {
        if (error != NULL) {
            *error = demotionError;
        }
        return NO;
    }
    NSDictionary<NSString *, id> *targetContract = nil;
    NSError *targetContractError = nil;
    BOOL targetCommitted = [self synchronizeRecordForWorker:worker
            presentation:MFSmallWindowSessionPresentationMini] &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&targetContract
                            error:&targetContractError];
    if (!targetCommitted) {
        NSError *rollbackError = nil;
        BOOL presenterRestored = [coordinator
            restoreLightweightWithError:&rollbackError];
        BOOL registryRestored = presenterRestored &&
            [self synchronizeRecordForWorker:worker
                presentation:MFSmallWindowSessionPresentationLightweight] &&
            [self validateFloatingContractForWorker:worker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:NULL
                                error:&rollbackError];
        [worker recordReportEvent:
            (registryRestored ? @"large-demotion-registry-rolled-back" :
                                @"large-demotion-registry-fail-closed")
                          details:@{
            @"rollbackError": rollbackError.localizedDescription ?: @"",
            @"targetError": targetContractError.localizedDescription ?: @"",
            @"targetContract": targetContract ?: @{},
            @"presenterRestored": @(presenterRestored),
            @"stableLightweightRestored": @(registryRestored)
        }
                         terminal:NO];
        if (!registryRestored) {
            [self requestCloseWorker:worker
                              reason:@"registry-presentation-sync-failed"];
        }
        if (error != NULL) {
            *error = targetContractError ?: rollbackError;
        }
        return NO;
    }
    [worker recordReportEvent:@"session-registry-demoted-before-focus"
                      details:@{ @"bundleIdentifier": record.bundleIdentifier }
                     terminal:NO];
    return YES;
}

- (BOOL)exchangeInteractiveRecord:(MFSmallWindowSessionRecord *)interactiveRecord
                withMountedRecord:(MFSmallWindowSessionRecord *)mountedRecord
 preserveInteractivePendingAnchor:(BOOL)preserveInteractivePendingAnchor
                         error:(NSError **)error {
    MFSmallWindowService *interactiveWorker =
        self.workersByBundle[interactiveRecord.bundleIdentifier];
    MFSmallWindowService *mountedWorker =
        self.workersByBundle[mountedRecord.bundleIdentifier];
    MFSmallWindowCoordinator *interactiveCoordinator =
        interactiveWorker.context.coordinator;
    MFSmallWindowCoordinator *mountedCoordinator = mountedWorker.context.coordinator;
    if (interactiveWorker == nil || mountedWorker == nil ||
        interactiveRecord.sessionContext != interactiveWorker.context ||
        mountedRecord.sessionContext != mountedWorker.context ||
        interactiveRecord.isTransitionInFlight ||
        mountedRecord.isTransitionInFlight ||
        interactiveWorker.context.presenter == nil ||
        mountedWorker.context.presenter == nil ||
        interactiveCoordinator.state != MFSmallWindowStateLightweight ||
        (mountedCoordinator.state != MFSmallWindowStateMini &&
         mountedCoordinator.state != MFSmallWindowStateEdgeHidden) ||
        interactiveWorker.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        mountedWorker.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        interactiveWorker.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle ||
        mountedWorker.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                         code:110
                                     userInfo:@{NSLocalizedDescriptionKey:
                @"Role exchange requires two stable floating owners."}];
        }
        return NO;
    }

    BOOL mountedWasEdgeHidden =
        mountedCoordinator.state == MFSmallWindowStateEdgeHidden;
    MFSmallWindowSessionPresentation mountedSourcePresentation =
        mountedWasEdgeHidden ? MFSmallWindowSessionPresentationEdgeHidden :
            MFSmallWindowSessionPresentationMini;
    NSError *sourceContractError = nil;
    NSDictionary<NSString *, id> *interactiveSourceContract = nil;
    NSDictionary<NSString *, id> *mountedSourceContract = nil;
    BOOL sourceContractsValid =
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&interactiveSourceContract
                            error:&sourceContractError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:mountedSourcePresentation
                 requireSettled:YES
                     diagnostics:&mountedSourceContract
                            error:&sourceContractError];
    if (!sourceContractsValid) {
        if (error != NULL) {
            *error = sourceContractError;
        }
        [interactiveWorker recordReportEvent:
            @"role-exchange-source-contract-rejected"
                                      details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"interactiveContract": interactiveSourceContract ?: @{},
            @"mountedContract": mountedSourceContract ?: @{}
        }
                                     terminal:NO];
        [self requestCloseWorker:interactiveWorker
                          reason:@"role-exchange-source-contract-invalid"];
        [self requestCloseWorker:mountedWorker
                          reason:@"role-exchange-source-contract-invalid"];
        return NO;
    }
    BOOL (^restoreSourcePresentations)(NSError **) =
        ^BOOL(NSError **rollbackError) {
        NSError *localError = nil;
        BOOL interactiveRestored = YES;
        if (interactiveCoordinator.state == MFSmallWindowStateEdgeHidden) {
            interactiveRestored = [interactiveCoordinator
                restoreMinimizedWithError:&localError];
        }
        if (interactiveRestored &&
            interactiveCoordinator.state == MFSmallWindowStateMini) {
            interactiveRestored = [interactiveCoordinator
                restoreLightweightWithError:&localError];
        }
        interactiveRestored = interactiveRestored &&
            interactiveCoordinator.state == MFSmallWindowStateLightweight;

        BOOL mountedRestored = YES;
        if (mountedSourcePresentation ==
                MFSmallWindowSessionPresentationMini) {
            if (mountedCoordinator.state == MFSmallWindowStateEdgeHidden) {
                mountedRestored = [mountedCoordinator
                    restoreMinimizedWithError:&localError];
            } else if (mountedCoordinator.state ==
                    MFSmallWindowStateLightweight) {
                mountedRestored = [mountedCoordinator
                    minimizeWithError:&localError];
            }
            mountedRestored = mountedRestored &&
                mountedCoordinator.state == MFSmallWindowStateMini;
        } else {
            if (mountedCoordinator.state == MFSmallWindowStateLightweight) {
                mountedRestored = [mountedCoordinator
                    minimizeWithError:&localError];
            }
            if (mountedRestored && mountedCoordinator.state ==
                    MFSmallWindowStateMini) {
                mountedRestored = [mountedCoordinator
                    hideAtEdgeWithError:&localError];
            }
            mountedRestored = mountedRestored &&
                mountedCoordinator.state == MFSmallWindowStateEdgeHidden;
        }

        BOOL stable = interactiveRestored && mountedRestored &&
            [self validateFloatingContractForWorker:interactiveWorker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:NULL
                                error:&localError] &&
            [self validateFloatingContractForWorker:mountedWorker
                expectedPresentation:mountedSourcePresentation
                     requireSettled:YES
                         diagnostics:NULL
                                error:&localError];
        if (!stable && rollbackError != NULL) {
            *rollbackError = localError ?: [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                                       code:122
                                                   userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Role exchange could not restore both exact source contracts."
            }];
        }
        return stable;
    };
    NSError *transitionError = nil;
    if (mountedWasEdgeHidden &&
        ![mountedCoordinator restoreMinimizedWithError:&transitionError]) {
        if (error != NULL) *error = transitionError;
        return NO;
    }
    if (!preserveInteractivePendingAnchor) {
        BOOL targetSideLeft =
            [mountedWorker.context.presenter isMiniAnchoredLeft];
        [interactiveWorker.context.presenter
            setNextMiniAnchorOnLeft:targetSideLeft];
    }
    if (![interactiveCoordinator minimizeWithError:&transitionError]) {
        NSError *rollbackError = nil;
        BOOL rolledBack = restoreSourcePresentations(&rollbackError);
        if (!rolledBack) {
            [self requestCloseWorker:interactiveWorker
                              reason:@"role-exchange-source-rollback-failed"];
            [self requestCloseWorker:mountedWorker
                              reason:@"role-exchange-source-rollback-failed"];
        }
        if (error != NULL) *error = transitionError ?: rollbackError;
        return NO;
    }
    if (![mountedCoordinator restoreLightweightWithError:&transitionError]) {
        NSError *rollbackError = nil;
        BOOL rolledBack = restoreSourcePresentations(&rollbackError);
        if (error != NULL) *error = transitionError ?: rollbackError;
        if (!rolledBack) {
            [self requestCloseWorker:interactiveWorker
                              reason:@"role-exchange-source-rollback-failed"];
            [self requestCloseWorker:mountedWorker
                              reason:@"role-exchange-source-rollback-failed"];
        }
        return NO;
    }

    NSError *registryError = nil;
    BOOL committed = [self.sessionRegistry
        exchangeInteractiveRecord:interactiveRecord
                 withMountedRecord:mountedRecord
                      focusedAtDate:[NSDate date]
                              error:&registryError];
    if (!committed) {
        NSError *rollbackError = nil;
        BOOL rolledBack = restoreSourcePresentations(&rollbackError);
        if (!rolledBack) {
            [self requestCloseWorker:interactiveWorker
                              reason:@"role-exchange-source-rollback-failed"];
            [self requestCloseWorker:mountedWorker
                              reason:@"role-exchange-source-rollback-failed"];
        }
        if (error != NULL) *error = registryError ?: rollbackError;
        return NO;
    }
    NSError *focusError = nil;
    BOOL focused = [mountedWorker.context.presenter
        bringPresentationToFrontWithError:&focusError];
    NSDictionary<NSString *, id> *interactiveTargetContract = nil;
    NSDictionary<NSString *, id> *mountedTargetContract = nil;
    NSError *targetContractError = nil;
    BOOL targetContractsValid = focused &&
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&interactiveTargetContract
                            error:&targetContractError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&mountedTargetContract
                            error:&targetContractError];
    if (targetContractsValid) {
        return YES;
    }

    NSError *mountedRollbackError = nil;
    NSError *interactiveRollbackError = nil;
    BOOL mountedUIRolledBack = [mountedCoordinator
        minimizeWithError:&mountedRollbackError];
    if (mountedUIRolledBack && mountedWasEdgeHidden) {
        mountedUIRolledBack = [mountedCoordinator
            hideAtEdgeWithError:&mountedRollbackError];
    }
    BOOL interactiveUIRolledBack = [interactiveCoordinator
        restoreLightweightWithError:&interactiveRollbackError];
    NSError *registryRollbackError = nil;
    BOOL registryRolledBack = mountedUIRolledBack &&
        interactiveUIRolledBack &&
        [self.sessionRegistry exchangeInteractiveRecord:mountedRecord
                                       withMountedRecord:interactiveRecord
                                            focusedAtDate:[NSDate date]
                                                    error:&registryRollbackError];
    if (registryRolledBack && mountedWasEdgeHidden) {
        registryRolledBack = [self.sessionRegistry updateRecord:mountedRecord
            presentation:MFSmallWindowSessionPresentationEdgeHidden
                   error:&registryRollbackError];
    }
    BOOL stableRollback = registryRolledBack &&
        [self validateFloatingContractForWorker:interactiveWorker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&registryRollbackError] &&
        [self validateFloatingContractForWorker:mountedWorker
            expectedPresentation:mountedSourcePresentation
                 requireSettled:YES
                     diagnostics:NULL
                            error:&registryRollbackError];
    [interactiveWorker recordReportEvent:
        (stableRollback ? @"role-exchange-contract-rolled-back" :
                          @"role-exchange-contract-fail-closed")
                                  details:@{
        @"focusError": focusError.localizedDescription ?: @"",
        @"targetError": targetContractError.localizedDescription ?: @"",
        @"interactiveTargetContract": interactiveTargetContract ?: @{},
        @"mountedTargetContract": mountedTargetContract ?: @{},
        @"mountedUIRolledBack": @(mountedUIRolledBack),
        @"interactiveUIRolledBack": @(interactiveUIRolledBack),
        @"registryRolledBack": @(registryRolledBack),
        @"rollbackError": registryRollbackError.localizedDescription ?: @""
    }
                                 terminal:NO];
    if (!stableRollback) {
        [self requestCloseWorker:interactiveWorker
                          reason:@"role-exchange-contract-failed"];
        [self requestCloseWorker:mountedWorker
                          reason:@"role-exchange-contract-failed"];
    }
    if (error != NULL) {
        *error = targetContractError ?: focusError ?: registryRollbackError ?:
            mountedRollbackError ?: interactiveRollbackError;
    }
    return NO;
}

- (void)stageNotificationConversationIdentifier:
        (NSString *)conversationIdentifier
                                         forWorker:
        (MFSmallWindowService *)worker {
    if (!self.routerMode || worker == nil ||
        conversationIdentifier.length == 0 ||
        ![worker.context.bundleIdentifier isEqualToString:
            MFSmallWindowWeChatBundleIdentifier] ||
        [[MFQuickReplySpringBoardStore sharedStore]
            recordForOpaqueHandle:conversationIdentifier] == nil) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    context.pendingNotificationConversationIdentifier = conversationIdentifier;
    context.notificationConversationActivationGeneration += 1;
    NSUInteger generation =
        context.notificationConversationActivationGeneration;
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    NSError *contractError = nil;
    BOOL stableLightweight = coordinator != nil &&
        coordinator.state == MFSmallWindowStateLightweight &&
        !context.isTransitionInFlight &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&contractError];
    NSLog(@"[MeiFlow] wechat-notification-conversation event=intent-staged generation=%lu stableLightweight=%d deferred=%d identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
          (unsigned long)generation,
          stableLightweight,
          !stableLightweight);
    if (stableLightweight) {
        [self attemptNotificationConversationActivationForWorker:worker
                                                     opaqueHandle:
                conversationIdentifier
                                                        generation:generation
                                                           attempt:0];
    }
}

- (void)attemptNotificationConversationActivationForWorker:
        (MFSmallWindowService *)worker
                                               opaqueHandle:
        (NSString *)opaqueHandle
                                                  generation:
        (NSUInteger)generation
                                                     attempt:
        (NSUInteger)attempt {
    if (!NSThread.isMainThread) {
        __weak typeof(self) weakSelf = self;
        __weak MFSmallWindowService *weakWorker = worker;
        NSString *handleCopy = [opaqueHandle copy];
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf attemptNotificationConversationActivationForWorker:
                    weakWorker
                                                         opaqueHandle:handleCopy
                                                            generation:generation
                                                               attempt:attempt];
        });
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:
            MFSmallWindowWeChatBundleIdentifier];
    NSError *contractError = nil;
    BOOL sameIntent = self.routerMode && worker != nil &&
        self.workersByBundle[MFSmallWindowWeChatBundleIdentifier] == worker &&
        record.sessionContext == context &&
        context.notificationConversationActivationGeneration == generation &&
        [context.pendingNotificationConversationIdentifier
            isEqualToString:opaqueHandle];
    BOOL stableLightweight = sameIntent &&
        context.coordinator.state == MFSmallWindowStateLightweight &&
        !context.isTransitionInFlight && !record.isTransitionInFlight &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:NULL
                            error:&contractError];
    if (!stableLightweight) {
        if (sameIntent) {
            context.pendingNotificationConversationIdentifier = nil;
        }
        NSLog(@"[MeiFlow] wechat-notification-conversation event=activation-cancelled generation=%lu attempt=%lu sameIntent=%d stableLightweight=0 reason=owner-contract-changed identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              (unsigned long)generation,
              (unsigned long)attempt,
              sameIntent);
        return;
    }

    NSDictionary<NSString *, id> *snapshot =
        [MFQuickReplyTransport latestSpringBoardSnapshotDictionary];
    NSArray *items = [snapshot[@"items"] isKindOfClass:NSArray.class] ?
        snapshot[@"items"] : @[];
    BOOL rebindComplete = [snapshot[@"rebindComplete"] boolValue];
    BOOL generationReady =
        [snapshot[@"processGeneration"] isKindOfClass:NSString.class] &&
        [snapshot[@"processGeneration"] length] == 36;
    BOOL handlePresent = NO;
    BOOL selected = NO;
    for (id candidate in items) {
        NSDictionary *item = [candidate isKindOfClass:NSDictionary.class] ?
            candidate : nil;
        if ([item[@"opaqueHandle"] isEqualToString:opaqueHandle]) {
            handlePresent = YES;
            selected = [item[@"selected"] boolValue];
            break;
        }
    }
    if (rebindComplete && generationReady && handlePresent && selected) {
        context.pendingNotificationConversationIdentifier = nil;
        NSLog(@"[MeiFlow] wechat-notification-conversation event=activation-completed generation=%lu attempt=%lu disposition=already-selected acknowledged=1 success=1 identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=1",
              (unsigned long)generation,
              (unsigned long)attempt);
        return;
    }

    if (rebindComplete && generationReady && handlePresent) {
        __weak typeof(self) weakSelf = self;
        __weak MFSmallWindowService *weakWorker = worker;
        __weak MFSmallWindowSessionContext *weakContext = context;
        NSString *requestIdentifier = [MFQuickReplyTransport
            enqueueActivationForOpaqueSessionHandle:opaqueHandle
            timeToLive:
                MFSmallWindowNotificationConversationActivationTimeToLive
            completion:^(NSString *completedRequestIdentifier,
                         BOOL acknowledged,
                         BOOL success,
                         NSString *reasonCode) {
                __strong typeof(weakSelf) self = weakSelf;
                MFSmallWindowService *callbackWorker = weakWorker;
                MFSmallWindowSessionContext *callbackContext = weakContext;
                BOOL current = self != nil && callbackWorker != nil &&
                    callbackContext != nil &&
                    self.workersByBundle[
                        MFSmallWindowWeChatBundleIdentifier] == callbackWorker &&
                    callbackContext.notificationConversationActivationGeneration ==
                        generation &&
                    [callbackContext.pendingNotificationConversationIdentifier
                        isEqualToString:opaqueHandle];
                if (current) {
                    callbackContext.pendingNotificationConversationIdentifier = nil;
                }
                NSLog(@"[MeiFlow] wechat-notification-conversation event=activation-completed generation=%lu requestPresent=%d current=%d acknowledged=%d success=%d reason=%@ identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=%d",
                      (unsigned long)generation,
                      completedRequestIdentifier.length > 0,
                      current,
                      acknowledged,
                      success,
                      reasonCode ?: @"",
                      current && acknowledged && success);
            }];
        if (requestIdentifier.length > 0) {
            NSLog(@"[MeiFlow] wechat-notification-conversation event=activation-enqueued generation=%lu attempt=%lu rebindComplete=1 generationReady=1 handlePresent=1 selected=0 identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
                  (unsigned long)generation,
                  (unsigned long)attempt);
            return;
        }
    }

    if (attempt >=
            MFSmallWindowNotificationConversationActivationMaximumAttempts) {
        context.pendingNotificationConversationIdentifier = nil;
        NSLog(@"[MeiFlow] wechat-notification-conversation event=activation-timeout generation=%lu attempts=%lu rebindComplete=%d generationReady=%d handlePresent=%d selected=%d identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              (unsigned long)generation,
              (unsigned long)(attempt + 1),
              rebindComplete,
              generationReady,
              handlePresent,
              selected);
        return;
    }
    if (attempt == 0) {
        NSLog(@"[MeiFlow] wechat-notification-conversation event=activation-waiting generation=%lu rebindComplete=%d generationReady=%d handlePresent=%d selected=%d maxWaitMs=%ld identityLogged=0 opaqueHandleLogged=0 systemActionExecuted=0 exactConversationRouted=0",
              (unsigned long)generation,
              rebindComplete,
              generationReady,
              handlePresent,
              selected,
              (long)llround(
                MFSmallWindowNotificationConversationActivationRetryInterval *
                MFSmallWindowNotificationConversationActivationMaximumAttempts *
                1000.0));
    }
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowService *weakWorker = worker;
    NSString *handleCopy = [opaqueHandle copy];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(
            MFSmallWindowNotificationConversationActivationRetryInterval *
            NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf attemptNotificationConversationActivationForWorker:weakWorker
                                                         opaqueHandle:handleCopy
                                                            generation:generation
                                                               attempt:attempt + 1];
    });
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source {
    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:source
             conversationIdentifier:nil];
}

- (void)routeOpenBundleIdentifier:(NSString *)bundleIdentifier
                        fromSource:(MFSmallWindowRequestSource)source
            conversationIdentifier:(NSString *)conversationIdentifier {
    if (bundleIdentifier.length == 0) {
        return;
    }
    if (self.routerTransitionInFlight) {
        if (self.pendingOpenRequests.count >= 8) {
            [self.pendingOpenRequests removeObjectAtIndex:0];
        }
        [self.pendingOpenRequests addObject:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(source),
            @"conversationIdentifier": conversationIdentifier ?: @""
        }];
        NSLog(@"[MeiFlow] small-window router stage=request-queued bundle=%@ active=%@",
              bundleIdentifier, self.routerTransitionBundleIdentifier ?: @"");
        return;
    }

    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    [self reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
                frontmostBundleIdentifier
                                               resolutionState:frontmostState
                                                        reason:
                @"open-selection-owner-reconciliation"];

    MFSmallWindowSessionSelectionPlan *plan =
        [self.sessionRegistry selectionPlanForBundleIdentifier:bundleIdentifier
                                                       atDate:[NSDate date]];
    if (plan.kind == MFSmallWindowSessionSelectionRejected) {
        NSLog(@"[MeiFlow] small-window router stage=request-rejected bundle=%@ reason=%@",
              bundleIdentifier, plan.rejectionReason);
        [self rollbackPendingOpeningDemotionWithReason:
            @"selection-plan-rejected"];
        if ([self.pendingInitialMiniBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.pendingInitialMiniBundleIdentifier = nil;
        }
        return;
    }

    self.routerTransitionInFlight = YES;
    self.routerTransitionBundleIdentifier = bundleIdentifier;
    self.routerTransitionGeneration += 1;
    self.routerTransitionRequiresGeneration = NO;
    [self reconcileKeyboardExternalizationStateForReason:
        @"router-open-transition-started"];
    [self.launcherController setInputSuppressedForTransition:YES];

    if (plan.interactiveRecordToReplace != nil) {
        MFSmallWindowService *victim =
            self.workersByBundle[
                plan.interactiveRecordToReplace.bundleIdentifier];
        if (victim == nil || victim.context.isTransitionInFlight) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"replacement-worker-invalid"];
            return;
        }
        self.pendingInteractiveReplacementBundleIdentifier =
            plan.interactiveRecordToReplace.bundleIdentifier;
        [self.pendingOpenRequests insertObject:@{
            @"bundleIdentifier": bundleIdentifier,
            @"source": @(source),
            @"conversationIdentifier": conversationIdentifier ?: @""
        } atIndex:0];
        victim.context.transitionInFlight = YES;
        plan.interactiveRecordToReplace.transitionInFlight = YES;
        [victim closeActiveWindowWithReason:@"interactive-role-replacement"];
        return;
    }

    if (plan.requiresAtomicRoleExchange) {
        NSError *exchangeError = nil;
        if (![self exchangeInteractiveRecord:plan.interactiveRecordToMount
                           withMountedRecord:plan.existingRecord
                preserveInteractivePendingAnchor:NO
                                        error:&exchangeError]) {
            NSLog(@"[MeiFlow] small-window router stage=role-exchange-failed bundle=%@ error=%@",
                  bundleIdentifier, exchangeError);
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"role-exchange-failed"];
            return;
        }
        MFSmallWindowService *targetWorker =
            self.workersByBundle[bundleIdentifier];
        [self stageNotificationConversationIdentifier:conversationIdentifier
                                             forWorker:targetWorker];
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"roles-exchanged"];
        return;
    }

    NSError *demotionError = nil;
    if (![self demoteRecordToMini:plan.interactiveRecordToMount
                            error:&demotionError]) {
        NSLog(@"[MeiFlow] small-window router stage=large-demotion-failed bundle=%@ error=%@",
              bundleIdentifier, demotionError);
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"large-demotion-failed"];
        return;
    }
    if (plan.interactiveRecordToMount != nil) {
        self.pendingOpeningDemotedBundleIdentifier =
            plan.interactiveRecordToMount.bundleIdentifier;
    }

    if (plan.kind == MFSmallWindowSessionSelectionFocusExisting) {
        MFSmallWindowSessionRecord *record = plan.existingRecord;
        MFSmallWindowService *worker = self.workersByBundle[record.bundleIdentifier];
        MFSmallWindowCoordinator *coordinator =
            (MFSmallWindowCoordinator *)worker.context.coordinator;
        if (worker != nil && coordinator == nil &&
            record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained) {
            if ([self.pendingInitialMiniBundleIdentifier
                    isEqualToString:bundleIdentifier]) {
                worker.context.pendingInitialPresentation =
                    MFSmallWindowInitialPresentationMini;
                worker.context.pendingMiniAnchorSide =
                    self.pendingInitialMiniAnchorSide;
                worker.context.pendingMiniAnchorSideValid = YES;
                self.pendingInitialMiniBundleIdentifier = nil;
            }
            record.transitionInFlight = YES;
            worker.context.transitionInFlight = YES;
            record.underlayBundleIdentifier = @"com.apple.springboard";
            worker.context.activeRequestWorkspaceSourceBundleIdentifier =
                record.underlayBundleIdentifier;
            [self stageNotificationConversationIdentifier:conversationIdentifier
                                                 forWorker:worker];
            [worker performOpenBundleIdentifier:bundleIdentifier fromSource:source];
            if (worker.context.activeReport != nil) {
                [worker recordReportEvent:
                    @"workspace-full-retained-context-selected-for-floating"
                                  details:@{
                    @"sameContextRequired": @YES,
                    @"sameSceneRequired": @YES,
                    @"homeUnderlayRequired": @YES,
                    @"callbackGenerationAtSelection":
                        @(worker.context.callbackGeneration)
                }
                                 terminal:NO];
            }
            return;
        }
        MFSmallWindowSessionPresentation originalPresentation = record.presentation;
        MFSmallWindowSessionRecord *previousFocusedRecord =
            self.sessionRegistry.focusedRecord;
        NSError *sourceContractError = nil;
        NSDictionary<NSString *, id> *sourceContract = nil;
        if (![self validateFloatingContractForWorker:worker
                expectedPresentation:originalPresentation
                     requireSettled:YES
                         diagnostics:&sourceContract
                                error:&sourceContractError]) {
            [worker recordReportEvent:@"existing-focus-source-contract-rejected"
                              details:@{
                @"error": sourceContractError.localizedDescription ?: @"",
                @"contract": sourceContract ?: @{}
            }
                             terminal:NO];
            [self requestCloseWorker:worker
                              reason:@"existing-source-contract-invalid"];
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:
                @"existing-source-contract-invalid"];
            return;
        }
        BOOL (^rollbackExistingPresentation)(NSError **) =
            ^BOOL(NSError **rollbackError) {
            NSError *localError = nil;
            BOOL uiRestored = YES;
            if (originalPresentation ==
                    MFSmallWindowSessionPresentationLightweight) {
                if (coordinator.state == MFSmallWindowStateEdgeHidden) {
                    uiRestored = [coordinator
                        restoreMinimizedWithError:&localError];
                }
                if (uiRestored &&
                    coordinator.state == MFSmallWindowStateMini) {
                    uiRestored = [coordinator
                        restoreLightweightWithError:&localError];
                }
            } else if (originalPresentation ==
                    MFSmallWindowSessionPresentationMini) {
                if (coordinator.state == MFSmallWindowStateEdgeHidden) {
                    uiRestored = [coordinator
                        restoreMinimizedWithError:&localError];
                } else if (coordinator.state ==
                        MFSmallWindowStateLightweight) {
                    uiRestored = [coordinator minimizeWithError:&localError];
                }
            } else if (originalPresentation ==
                    MFSmallWindowSessionPresentationEdgeHidden) {
                if (coordinator.state == MFSmallWindowStateLightweight) {
                    uiRestored = [coordinator minimizeWithError:&localError];
                }
                if (uiRestored &&
                    coordinator.state == MFSmallWindowStateMini) {
                    uiRestored = [coordinator hideAtEdgeWithError:&localError];
                }
            } else {
                uiRestored = NO;
            }
            BOOL registryRestored = uiRestored &&
                [self.sessionRegistry updateRecord:record
                                      presentation:originalPresentation
                                             error:&localError];
            if (registryRestored && previousFocusedRecord != nil &&
                previousFocusedRecord != record) {
                registryRestored = [self.sessionRegistry
                    markRecordFocused:previousFocusedRecord
                               atDate:[NSDate date]
                                error:&localError];
            }
            BOOL stable = registryRestored &&
                [self validateFloatingContractForWorker:worker
                    expectedPresentation:originalPresentation
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&localError];
            if (!stable && rollbackError != NULL) {
                *rollbackError = localError;
            }
            return stable;
        };
        NSError *restoreError = nil;
        BOOL restored = worker != nil && coordinator != nil;
        if (restored && coordinator.state == MFSmallWindowStateEdgeHidden) {
            restored = [coordinator restoreMinimizedWithError:&restoreError];
        }
        if (restored && coordinator.state == MFSmallWindowStateMini) {
            restored = [coordinator restoreLightweightWithError:&restoreError];
        }
        if (!restored || coordinator.state != MFSmallWindowStateLightweight) {
            NSLog(@"[MeiFlow] small-window router stage=existing-restore-failed bundle=%@ error=%@",
                  bundleIdentifier, restoreError);
            NSError *rollbackError = nil;
            BOOL rolledBack = rollbackExistingPresentation(&rollbackError);
            if (!rolledBack) {
                [self requestCloseWorker:worker
                                  reason:@"existing-restore-contract-failed"];
            }
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"existing-restore-failed"];
            return;
        }
        NSError *focusPresentationError = nil;
        if (![worker.context.presenter bringPresentationToFrontWithError:
                &focusPresentationError]) {
            NSLog(@"[MeiFlow] small-window router stage=existing-z-order-focus-failed bundle=%@ error=%@",
                  bundleIdentifier, focusPresentationError);
            NSError *rollbackError = nil;
            if (!rollbackExistingPresentation(&rollbackError)) {
                [self requestCloseWorker:worker
                                  reason:@"existing-z-order-contract-failed"];
            }
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"existing-z-order-focus-failed"];
            return;
        }
        NSError *registryError = nil;
        BOOL registryCommitted = [self.sessionRegistry updateRecord:record
                                    presentation:
                MFSmallWindowSessionPresentationLightweight
                                           error:&registryError] &&
            [self.sessionRegistry markRecordFocused:record
                                               atDate:[NSDate date]
                                                error:&registryError];
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = registryCommitted &&
            [self validateFloatingContractForWorker:worker
                expectedPresentation:
                    MFSmallWindowSessionPresentationLightweight
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (!targetStable) {
            NSLog(@"[MeiFlow] small-window router stage=existing-registry-commit-failed bundle=%@ error=%@",
                  bundleIdentifier, targetContractError ?: registryError);
            NSError *rollbackError = nil;
            BOOL rolledBack = rollbackExistingPresentation(&rollbackError);
            [worker recordReportEvent:
                (rolledBack ? @"existing-focus-contract-rolled-back" :
                              @"existing-focus-contract-fail-closed")
                              details:@{
                @"targetContract": targetContract ?: @{},
                @"targetError":
                    (targetContractError ?: registryError).localizedDescription ?:
                        @"",
                @"rollbackError": rollbackError.localizedDescription ?: @""
            }
                             terminal:NO];
            if (!rolledBack) {
                [self requestCloseWorker:worker
                                  reason:@"existing-registry-contract-failed"];
            }
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:@"existing-registry-commit-failed"];
            return;
        }
        [worker recordReportEvent:@"session-registry-focused-existing"
                          details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"focusSequence": @(record.focusSequence),
            @"shell": [worker.context.presenter diagnosticSnapshot]
        }
                         terminal:NO];
        [self stageNotificationConversationIdentifier:conversationIdentifier
                                             forWorker:worker];
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"focused-existing"];
        return;
    }

    NSError *admissionError = nil;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry admitBundleIdentifier:bundleIdentifier
                                             atDate:[NSDate date]
                                              error:&admissionError];
    if (record == nil) {
        NSLog(@"[MeiFlow] small-window router stage=admission-failed bundle=%@ error=%@",
              bundleIdentifier, admissionError);
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:@"admission-failed"];
        return;
    }
    MFSmallWindowService *worker = [[MFSmallWindowService alloc]
        initWorkerWithBundleIdentifier:bundleIdentifier router:self];
    record.sessionContext = worker.context;
    record.openTransaction = worker.context.openTransaction;
    record.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier() ?: @"";
    record.underlayBundleIdentifier =
        [frontmost isEqualToString:bundleIdentifier] ?
            @"com.apple.springboard" : frontmost;
    worker.context.activeRequestWorkspaceSourceBundleIdentifier =
        record.underlayBundleIdentifier;
    if ([self.pendingInitialMiniBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        worker.context.pendingInitialPresentation =
            MFSmallWindowInitialPresentationMini;
        worker.context.pendingMiniAnchorSide = self.pendingInitialMiniAnchorSide;
        worker.context.pendingMiniAnchorSideValid = YES;
        self.pendingInitialMiniBundleIdentifier = nil;
    }
    self.workersByBundle[bundleIdentifier] = worker;
    [self stageNotificationConversationIdentifier:conversationIdentifier
                                         forWorker:worker];
    [worker performOpenBundleIdentifier:bundleIdentifier fromSource:source];
}

- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                           reason:(NSString *)reason {
    [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                 expectedGeneration:0
                                             reason:reason];
}

- (void)finishRouterTransitionForBundleIdentifier:(NSString *)bundleIdentifier
                                expectedGeneration:(NSUInteger)expectedGeneration
                                            reason:(NSString *)reason {
    if (!self.routerMode) {
        return;
    }
    if ((self.routerTransitionRequiresGeneration && expectedGeneration == 0) ||
        (expectedGeneration > 0 &&
         self.routerTransitionGeneration != expectedGeneration)) {
        NSLog(@"[MeiFlow] small-window router stage=stale-generation-finish-ignored bundle=%@ active=%@ expectedGeneration=%lu activeGeneration=%lu reason=%@",
              bundleIdentifier ?: @"",
              self.routerTransitionBundleIdentifier ?: @"",
              (unsigned long)expectedGeneration,
              (unsigned long)self.routerTransitionGeneration,
              reason ?: @"");
        return;
    }
    if (self.routerTransitionBundleIdentifier.length > 0 &&
        bundleIdentifier.length > 0 &&
        ![self.routerTransitionBundleIdentifier isEqualToString:bundleIdentifier]) {
        NSLog(@"[MeiFlow] small-window router stage=stale-finish-ignored bundle=%@ active=%@ reason=%@",
              bundleIdentifier, self.routerTransitionBundleIdentifier, reason ?: @"");
        return;
    }
    if (self.pendingOpeningDemotedBundleIdentifier.length > 0) {
        if ([reason isEqualToString:@"floating-owner-committed"]) {
            self.pendingOpeningDemotedBundleIdentifier = nil;
        } else {
            [self rollbackPendingOpeningDemotionWithReason:reason];
        }
    }
    if ([self.pendingInitialMiniBundleIdentifier
            isEqualToString:bundleIdentifier]) {
        self.pendingInitialMiniBundleIdentifier = nil;
    }
    NSLog(@"[MeiFlow] small-window router stage=transition-finished bundle=%@ reason=%@ registry=%@",
          bundleIdentifier ?: @"", reason ?: @"", self.sessionRegistry.diagnosticSnapshot);
    self.routerTransitionInFlight = NO;
    self.routerTransitionBundleIdentifier = nil;
    self.routerTransitionRequiresGeneration = NO;
    [self.launcherController setHiddenForActiveWindow:NO];
    [self.launcherController setInputSuppressedForTransition:NO];
    [self persistRootActiveSessionIndex];
    [self drainPendingRouterRequest];
}

- (void)rollbackPendingOpeningDemotionWithReason:(NSString *)reason {
    NSString *bundleIdentifier =
        self.pendingOpeningDemotedBundleIdentifier;
    self.pendingOpeningDemotedBundleIdentifier = nil;
    if (bundleIdentifier.length == 0) {
        return;
    }
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowService *worker = self.workersByBundle[bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = worker.context.coordinator;
    if (record == nil || worker == nil ||
        coordinator.state != MFSmallWindowStateMini) {
        NSLog(@"[MeiFlow] small-window router stage=opening-demotion-rollback-skipped bundle=%@ reason=%@",
              bundleIdentifier, reason ?: @"");
        if (worker != nil) {
            [self requestCloseWorker:worker
                              reason:@"opening-demotion-rollback-source-invalid"];
        }
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [worker recordReportEvent:
            @"opening-demotion-rollback-source-contract-rejected"
                          details:@{
            @"reason": reason ?: @"unknown",
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                         terminal:NO];
        [self requestCloseWorker:worker
                          reason:@"opening-demotion-rollback-source-invalid"];
        return;
    }
    NSError *restoreError = nil;
    BOOL restored = [coordinator restoreLightweightWithError:&restoreError];
    NSDictionary<NSString *, id> *targetContract = nil;
    NSError *targetError = nil;
    BOOL committed = restored && [self synchronizeRecordForWorker:worker
        presentation:MFSmallWindowSessionPresentationLightweight] &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&targetContract
                            error:&targetError];
    BOOL sourceRestored = NO;
    NSError *sourceRestoreError = nil;
    if (!committed) {
        BOOL presenterRestored = coordinator.state == MFSmallWindowStateMini ||
            [coordinator minimizeWithError:&sourceRestoreError];
        sourceRestored = presenterRestored &&
            [self synchronizeRecordForWorker:worker
                presentation:MFSmallWindowSessionPresentationMini] &&
            [self validateFloatingContractForWorker:worker
                expectedPresentation:MFSmallWindowSessionPresentationMini
                     requireSettled:YES
                         diagnostics:NULL
                                error:&sourceRestoreError];
        if (!sourceRestored) {
            [self requestCloseWorker:worker
                              reason:@"opening-demotion-rollback-failed"];
        }
    }
    [worker recordReportEvent:(committed ?
         @"opening-demotion-rolled-back" :
         @"opening-demotion-rollback-failed")
                      details:@{
        @"reason": reason ?: @"unknown",
        @"restoreError": restoreError.localizedDescription ?: @"",
        @"targetError": targetError.localizedDescription ?: @"",
        @"targetContract": targetContract ?: @{},
        @"registryCommittedAfterUI": @(committed),
        @"sourceMiniRestoredAfterFailure": @(sourceRestored),
        @"sourceRestoreError": sourceRestoreError.localizedDescription ?: @""
    }
                     terminal:NO];
}

- (void)drainPendingRouterRequest {
    if (self.routerTransitionInFlight) {
        return;
    }
    if ([self beginNextPendingRouterClose]) {
        return;
    }
    if (self.pendingOpenRequests.count == 0) {
        [self drainPendingLauncherIntentForReason:@"router-queue-empty"];
        return;
    }
    NSDictionary<NSString *, id> *request = self.pendingOpenRequests.firstObject;
    [self.pendingOpenRequests removeObjectAtIndex:0];
    NSString *bundleIdentifier =
        [request[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            request[@"bundleIdentifier"] : @"";
    MFSmallWindowRequestSource source =
        (MFSmallWindowRequestSource)[request[@"source"] unsignedIntegerValue];
    NSString *conversationIdentifier =
        [request[@"conversationIdentifier"] isKindOfClass:NSString.class] ?
            request[@"conversationIdentifier"] : nil;
    if ([request[@"routeKind"] isEqualToString:@"fullscreen-shrink"]) {
        [self routeFullscreenShrinkBundleIdentifier:bundleIdentifier
                                         anchorSide:
            (MFSmallWindowMiniAnchorSide)[request[@"anchorSide"] integerValue]];
        return;
    }
    [self routeOpenBundleIdentifier:bundleIdentifier
                         fromSource:source
             conversationIdentifier:conversationIdentifier];
}

- (BOOL)beginNextPendingRouterClose {
    while (self.pendingCloseRequests.count > 0) {
        NSDictionary<NSString *, NSString *> *request =
            self.pendingCloseRequests.firstObject;
        [self.pendingCloseRequests removeObjectAtIndex:0];
        NSString *bundleIdentifier = request[@"bundleIdentifier"] ?: @"";
        MFSmallWindowService *worker = self.workersByBundle[bundleIdentifier];
        MFSmallWindowSessionRecord *record =
            [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
        if (worker == nil || record == nil || record.sessionContext != worker.context) {
            continue;
        }
        self.routerTransitionInFlight = YES;
        self.routerTransitionBundleIdentifier = bundleIdentifier;
        self.routerTransitionGeneration += 1;
        self.routerTransitionRequiresGeneration = NO;
        record.transitionInFlight = YES;
        worker.context.transitionInFlight = YES;
        [self reconcileKeyboardExternalizationStateForReason:
            @"router-close-transition-started"];
        [self.launcherController setInputSuppressedForTransition:YES];
        [worker closeActiveWindowWithReason:request[@"reason"] ?: @"external-request"];
        return YES;
    }
    return NO;
}

- (void)requestCloseWorker:(MFSmallWindowService *)worker
                     reason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self requestCloseWorker:worker reason:reason];
        });
        return;
    }
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return;
    }
    NSString *bundleIdentifier = worker.context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (bundleIdentifier.length == 0 || record == nil ||
        record.sessionContext != worker.context ||
        self.workersByBundle[bundleIdentifier] != worker) {
        return;
    }
    if (self.routerTransitionInFlight &&
        [self.routerTransitionBundleIdentifier isEqualToString:
            bundleIdentifier] &&
        worker.context.coordinator.manualCloseParked) {
        [worker commitParkedManualCloseForReason:
            reason.length > 0 ? reason : @"parked-close-requested"];
        return;
    }
    if (self.routerTransitionInFlight) {
        BOOL alreadyQueued = NO;
        for (NSDictionary<NSString *, NSString *> *pending in
                self.pendingCloseRequests) {
            if ([pending[@"bundleIdentifier"] isEqualToString:
                    bundleIdentifier]) {
                alreadyQueued = YES;
                break;
            }
        }
        if (!alreadyQueued) {
            [self.pendingCloseRequests addObject:@{
                @"bundleIdentifier": bundleIdentifier,
                @"reason": reason ?: @"external-request"
            }];
        }
        return;
    }
    self.routerTransitionInFlight = YES;
    self.routerTransitionBundleIdentifier = bundleIdentifier;
    self.routerTransitionGeneration += 1;
    self.routerTransitionRequiresGeneration = NO;
    record.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    [self reconcileKeyboardExternalizationStateForReason:
        @"worker-close-transition-started"];
    [self.launcherController setInputSuppressedForTransition:YES];
    [worker closeActiveWindowWithReason:reason ?: @"external-request"];
}

- (void)handleScenePresenterOwnerObservation:
        (NSDictionary<NSString *, id> *)observation {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleScenePresenterOwnerObservation:observation];
        });
        return;
    }
    if (!self.routerMode ||
        ![observation isKindOfClass:NSDictionary.class]) {
        return;
    }

    NSString *observationMode =
        [observation[@"observationMode"] isKindOfClass:NSString.class] ?
            observation[@"observationMode"] : @"";
    BOOL setterShadowMode = [observationMode isEqualToString:
        @"setter-shadow-v1"];
    BOOL setterShadowDiagnostic = [observationMode isEqualToString:
        @"setter-shadow-diagnostic"];
    NSString *oldPresenterToken = setterShadowMode ?
        observation[@"shadowPreviousPresenterToken"] :
        observation[@"oldPresenterToken"];
    oldPresenterToken =
        [oldPresenterToken isKindOfClass:NSString.class] ?
            oldPresenterToken : @"";
    NSString *newPresenterToken = setterShadowMode ?
        observation[@"shadowNewPresenterToken"] :
        observation[@"newPresenterToken"];
    newPresenterToken =
        [newPresenterToken isKindOfClass:NSString.class] ?
            newPresenterToken : @"";
    BOOL reportablePresenterChange = oldPresenterToken.length > 0 &&
        newPresenterToken.length > 0 &&
        ![oldPresenterToken isEqualToString:newPresenterToken];
    NSMutableArray<NSString *> *observerGateFailures =
        [NSMutableArray array];
    if (![observation[@"originalReturned"] boolValue]) {
        [observerGateFailures addObject:@"original-not-returned"];
    }
    if (![observation[@"observerOnly"] boolValue] ||
        [observation[@"argumentsMutated"] boolValue] ||
        [observation[@"ownerStateMutated"] boolValue]) {
        [observerGateFailures addObject:@"observer-contract-invalid"];
    }
    if (![observation[@"setterRanOnMainThread"] boolValue]) {
        [observerGateFailures addObject:@"setter-off-main"];
    }
    if (setterShadowMode) {
        if (![observation[@"authoritativeForTakeover"] boolValue] ||
            ![observation[@"mutationEligible"] boolValue] ||
            ![observation[@"shadowAuthorityCandidate"] boolValue] ||
            ![observation[@"shadowEvidenceAuthoritative"] boolValue]) {
            [observerGateFailures addObject:@"setter-shadow-not-authoritative"];
        }
        if (![observation[@"shadowKnownBefore"] boolValue] ||
            ![observation[@"shadowContinuityValidBefore"] boolValue] ||
            [observation[@"shadowSequence"] unsignedIntegerValue] < 2) {
            [observerGateFailures addObject:@"setter-shadow-unseeded"];
        }
        if (![observation[@"shadowSceneObjectsExact"] boolValue] ||
            ![observation[@"shadowTargetIntegrityValid"] boolValue] ||
            ![observation[@"shadowInvocationContinuitySafe"] boolValue]) {
            [observerGateFailures addObject:@"setter-shadow-scene-mismatch"];
        }
        if ([observation[@"prioritizedGetterAvailable"] boolValue] ||
            [observation[@"oldPresenterGetterSucceeded"] boolValue] ||
            [observation[@"currentPresenterGetterSucceeded"] boolValue] ||
            [observation[@"postCurrentMatchesArgument"] boolValue] ||
            observation[@"oldPresenterObject"] != NSNull.null ||
            observation[@"currentPresenterObject"] != NSNull.null) {
            [observerGateFailures addObject:
                @"setter-shadow-faked-getter-evidence"];
        }
        if (observation[@"shadowCapabilityObject"] == nil ||
            observation[@"shadowCapabilityObject"] == NSNull.null ||
            observation[@"shadowOwnerEpochObject"] == nil ||
            observation[@"shadowOwnerEpochObject"] == NSNull.null ||
            observation[@"shadowHookTargetClassObject"] == nil ||
            observation[@"shadowHookTargetClassObject"] == NSNull.null) {
            [observerGateFailures addObject:
                @"setter-shadow-capability-missing"];
        }
    } else if (setterShadowDiagnostic) {
        [observerGateFailures addObject:@"setter-shadow-diagnostic-only"];
    } else {
        if (![observation[@"prioritizedGetterAvailable"] boolValue]) {
            [observerGateFailures addObject:@"prioritized-getter-unavailable"];
        }
        if (![observation[@"oldPresenterGetterSucceeded"] boolValue]) {
            [observerGateFailures addObject:@"old-presenter-read-failed"];
        }
        if (![observation[@"currentPresenterGetterSucceeded"] boolValue]) {
            [observerGateFailures addObject:@"current-presenter-read-failed"];
        }
        if (![observation[@"postCurrentMatchesArgument"] boolValue]) {
            [observerGateFailures addObject:@"post-current-mismatch"];
        }
    }
    if (observerGateFailures.count > 0) {
        if (reportablePresenterChange) {
            NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=%@ old=%@ new=%@ current=%@ newClass=%@ scene=%@ ownerScene=%@ setterMain=%@ getterTypes=%@",
                  observerGateFailures,
                  oldPresenterToken,
                  newPresenterToken,
                  observation[@"currentPresenterToken"] ?: @"",
                  observation[@"newPresenterClass"] ?: @"",
                  observation[@"sceneToken"] ?: @"",
                  observation[@"ownerSceneToken"] ?: @"",
                  observation[@"setterRanOnMainThread"] ?: @NO,
                  observation[@"prioritizedGetterTypes"] ?: @"");
        }
        return;
    }

    id oldPresenter = setterShadowMode ?
        observation[@"shadowPreviousPresenterObject"] :
        observation[@"oldPresenterObject"];
    id newPresenter = setterShadowMode ?
        observation[@"shadowNewPresenterObject"] :
        observation[@"newPresenterObject"];
    id currentPresenter = setterShadowMode ? nil :
        observation[@"currentPresenterObject"];
    oldPresenter = oldPresenter == NSNull.null ? nil : oldPresenter;
    newPresenter = newPresenter == NSNull.null ? nil : newPresenter;
    currentPresenter = currentPresenter == NSNull.null ? nil :
        currentPresenter;
    BOOL rawObjectEvidenceValid = oldPresenter != nil &&
        newPresenter != nil && oldPresenter != newPresenter &&
        (setterShadowMode || currentPresenter == newPresenter);
    if (!rawObjectEvidenceValid) {
        if (reportablePresenterChange) {
            NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=(raw-object-evidence-invalid) old=%@ new=%@ current=%@",
                  oldPresenterToken,
                  newPresenterToken,
                  observation[@"currentPresenterToken"] ?: @"");
        }
        return;
    }
    if (setterShadowMode) {
        id shadowNewPresenter = newPresenter;
        if (observation[@"newPresenterObject"] != shadowNewPresenter ||
            ![oldPresenterToken isEqualToString:
                observation[@"shadowPreviousPresenterToken"] ?: @""] ||
            ![newPresenterToken isEqualToString:
                observation[@"shadowNewPresenterToken"] ?: @""]) {
            NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=(setter-shadow-raw-evidence-invalid) old=%@ new=%@ sequence=%@",
                  oldPresenterToken,
                  newPresenterToken,
                  observation[@"shadowSequence"] ?: @0);
            return;
        }
    }

    id presenterScene = observation[@"sceneObject"];
    id ownerScene = observation[@"ownerSceneObject"];
    id shadowPreviousScene =
        observation[@"shadowPreviousPresenterSceneObject"];
    NSMutableArray<NSDictionary<NSString *, id> *> *candidateDiagnostics =
        [NSMutableArray array];
    for (MFSmallWindowService *worker in
            [self.workersByBundle.allValues copy]) {
        MFSmallWindowSessionContext *context = worker.context;
        MFSmallWindowSessionRecord *record = context == nil ? nil :
            [self.sessionRegistry recordForBundleIdentifier:
                context.bundleIdentifier];
        MFSmallWindowCoordinator *coordinator = context.coordinator;
        MFFlymeWindowShellPresenter *presenter = context.presenter;
        id<MFHostedSceneSession> session = coordinator.activeSession;
        id sessionScene = [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil;
        id sessionHandle =
            [session respondsToSelector:@selector(sceneHandleObject)] ?
                session.sceneHandleObject : nil;
        id sessionPresenter =
            [session respondsToSelector:@selector(scenePresenterObject)] ?
                session.scenePresenterObject : nil;
        BOOL presenterSceneExact = sessionScene != nil &&
            presenterScene != nil && presenterScene != NSNull.null &&
            presenterScene == sessionScene;
        BOOL ownerSceneConsistent = setterShadowMode ?
            ownerScene != nil && ownerScene != NSNull.null &&
                ownerScene == sessionScene :
            ownerScene == nil || ownerScene == NSNull.null ||
                ownerScene == sessionScene;
        BOOL shadowPreviousSceneConsistent = !setterShadowMode ||
            (shadowPreviousScene != nil &&
             shadowPreviousScene != NSNull.null &&
             shadowPreviousScene == sessionScene);
        BOOL exactObservedScene = presenterSceneExact &&
            ownerSceneConsistent && shadowPreviousSceneConsistent;
        BOOL exactIdentity = sessionScene != nil && sessionHandle != nil &&
            record.sceneToken.length > 0 && record.handleToken.length > 0 &&
            record.processToken.length > 0 &&
            [record.sceneToken isEqualToString:
                MFSmallWindowObjectToken(sessionScene)] &&
            [record.handleToken isEqualToString:
                MFSmallWindowObjectToken(sessionHandle)] &&
            [record.processToken isEqualToString:
                MFSmallWindowSessionProcessToken(session)];
        BOOL exactObjectGraph = record != nil &&
            record.sessionContext == context &&
            self.workersByBundle[context.bundleIdentifier] == worker &&
            record.coordinator == coordinator && record.presenter == presenter &&
            coordinator != nil && presenter != nil && session != nil &&
            sessionPresenter == oldPresenter;
        BOOL floatingRole = record.presentation ==
                MFSmallWindowSessionPresentationLightweight ||
            record.presentation == MFSmallWindowSessionPresentationMini ||
            record.presentation == MFSmallWindowSessionPresentationEdgeHidden;
        BOOL settledSource = !record.isTransitionInFlight &&
            !context.isTransitionInFlight &&
            context.activeWorkspaceHandoff == nil;
        BOOL leaseStable =
            MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
            context.surfaceLease.owner ==
                MFSmallWindowSurfaceOwnerMeiFlowFloating &&
            context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhaseIdle;
        NSDictionary<NSString *, id> *contract = nil;
        NSError *contractError = nil;
        BOOL authoritativeOwnerLoss = exactObjectGraph && floatingRole &&
            exactObservedScene && exactIdentity && leaseStable;
        if (!authoritativeOwnerLoss) {
            if (candidateDiagnostics.count < 2) {
                [candidateDiagnostics addObject:@{
                    @"bundleIdentifier": context.bundleIdentifier ?: @"",
                    @"exactObjectGraph": @(exactObjectGraph),
                    @"floatingRole": @(floatingRole),
                    @"presenterSceneExact": @(presenterSceneExact),
                    @"ownerSceneConsistent": @(ownerSceneConsistent),
                    @"shadowPreviousSceneConsistent":
                        @(shadowPreviousSceneConsistent),
                    @"exactIdentity": @(exactIdentity),
                    @"leaseStable": @(leaseStable),
                    @"sessionPresenterMatchesOld":
                        @(sessionPresenter == oldPresenter)
                }];
            }
            continue;
        }
        BOOL sourceContractValid =
            [self validateFloatingContractForWorker:worker
                    expectedPresentation:record.presentation
                         requireSettled:setterShadowMode
          allowAuthoritativeSurfaceLoss:setterShadowMode
                             diagnostics:&contract
                                    error:&contractError];
        [worker recordReportEvent:
            @"external-prioritized-presenter-change-observed"
                          details:@{
            @"oldPresenterToken": oldPresenterToken,
            @"newPresenterToken": newPresenterToken,
            @"currentPresenterToken":
                observation[@"currentPresenterToken"] ?: @"",
            @"newPresenterClass":
                observation[@"newPresenterClass"] ?: @"",
            @"newPresenterIdentifier":
                observation[@"newPresenterIdentifier"] ?: @"",
            @"ownerEvidenceMode": observationMode,
            @"setterShadowSequence":
                observation[@"shadowSequence"] ?: @0,
            @"sceneToken": MFSmallWindowObjectToken(sessionScene),
            @"handleToken": MFSmallWindowObjectToken(sessionHandle),
            @"processToken": MFSmallWindowSessionProcessToken(session),
            @"typedSourceContract": contract ?: @{},
            @"sourceWasSettled": @(settledSource),
            @"sourceContractValid": @(sourceContractValid),
            @"sourceContractError":
                contractError.localizedDescription ?: @"",
            @"workspaceClassificationPerformed": @NO,
            @"authoritativeFact":
                @"exact-prioritized-presenter-changed-away-from-floating"
        }
                         terminal:NO];
        if (!setterShadowMode || sourceContractValid) {
            [self beginExternalPresenterTakeoverForWorker:worker
                                              observation:observation];
            return;
        }
        [worker recordReportEvent:
            @"setter-shadow-admission-contract-rejected"
                          details:@{
            @"typedSourceContract": contract ?: @{},
            @"sourceContractError":
                contractError.localizedDescription ?: @"",
            @"zeroMutation": @YES
        }
                         terminal:NO];
        return;
    }
    if (reportablePresenterChange) {
        NSLog(@"[MeiFlow] small-window presenter-owner-observer stage=takeover-admission-rejected reasons=(no-exact-floating-owner-match) old=%@ new=%@ newClass=%@ scene=%@ ownerScene=%@ candidates=%@",
              oldPresenterToken,
              newPresenterToken,
              observation[@"newPresenterClass"] ?: @"",
              observation[@"sceneToken"] ?: @"",
              observation[@"ownerSceneToken"] ?: @"",
              candidateDiagnostics);
    }
}

- (void)beginExternalPresenterTakeoverForWorker:
        (MFSmallWindowService *)worker
                                     observation:
        (NSDictionary<NSString *, id> *)observation {
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier ?: @"";
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
    id expectedScene =
        [expectedSession respondsToSelector:@selector(sceneObject)] ?
            expectedSession.sceneObject : nil;
    id expectedHandle =
        [expectedSession respondsToSelector:@selector(sceneHandleObject)] ?
            expectedSession.sceneHandleObject : nil;
    id expectedPresenter =
        [expectedSession respondsToSelector:@selector(scenePresenterObject)] ?
            expectedSession.scenePresenterObject : nil;
    MFSmallWindowRequest *expectedRequest = coordinator.activeRequest;
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(expectedSession);
    if (bundleIdentifier.length == 0 || record == nil ||
        record.sessionContext != context ||
        self.workersByBundle[bundleIdentifier] != worker ||
        record.coordinator != coordinator || record.presenter != presenter ||
        coordinator == nil || presenter == nil || expectedSession == nil ||
        expectedScene == nil || expectedHandle == nil ||
        expectedPresenter == nil || expectedRequest == nil ||
        expectedProcessToken.length == 0) {
        return;
    }

    BOOL sourceWasSettled = !record.isTransitionInFlight &&
        !context.isTransitionInFlight &&
        context.activeWorkspaceHandoff == nil;
    NSString *ownerEvidenceMode =
        [observation[@"observationMode"] isKindOfClass:NSString.class] ?
            observation[@"observationMode"] : @"";
    BOOL setterShadowMode = [ownerEvidenceMode isEqualToString:
        @"setter-shadow-v1"];
    id observedOldPresenter = setterShadowMode ?
        observation[@"shadowPreviousPresenterObject"] :
        observation[@"oldPresenterObject"];
    id observedNewPresenter = setterShadowMode ?
        observation[@"shadowNewPresenterObject"] :
        observation[@"newPresenterObject"];
    id observedCurrentPresenter = setterShadowMode ? nil :
        observation[@"currentPresenterObject"];
    id observedScene = observation[@"sceneObject"];
    id observedOwnerScene = observation[@"ownerSceneObject"];
    id observedPreviousScene =
        observation[@"shadowPreviousPresenterSceneObject"];
    observedOldPresenter = observedOldPresenter == NSNull.null ? nil :
        observedOldPresenter;
    observedNewPresenter = observedNewPresenter == NSNull.null ? nil :
        observedNewPresenter;
    observedCurrentPresenter =
        observedCurrentPresenter == NSNull.null ? nil :
            observedCurrentPresenter;
    observedScene = observedScene == NSNull.null ? nil : observedScene;
    observedOwnerScene = observedOwnerScene == NSNull.null ? nil :
        observedOwnerScene;
    observedPreviousScene = observedPreviousScene == NSNull.null ? nil :
        observedPreviousScene;
    NSString *expectedSceneToken = MFSmallWindowObjectToken(expectedScene);
    NSString *expectedHandleToken = MFSmallWindowObjectToken(expectedHandle);
    BOOL floatingRecordRole =
        record.presentation ==
            MFSmallWindowSessionPresentationLightweight ||
        record.presentation == MFSmallWindowSessionPresentationMini ||
        record.presentation ==
            MFSmallWindowSessionPresentationEdgeHidden;
    BOOL exactObservedPresenterChange =
        observedOldPresenter == expectedPresenter &&
        observedNewPresenter != nil &&
        (setterShadowMode ||
            observedCurrentPresenter == observedNewPresenter) &&
        observedOldPresenter != observedNewPresenter;
    BOOL exactObservedScene = observedScene == expectedScene &&
        (setterShadowMode ? observedOwnerScene == expectedScene :
            observedOwnerScene == nil || observedOwnerScene == expectedScene) &&
        (!setterShadowMode || observedPreviousScene == expectedScene);
    NSString *observedOldPresenterToken = setterShadowMode ?
        observation[@"shadowPreviousPresenterToken"] :
        observation[@"oldPresenterToken"];
    NSString *observedNewPresenterToken = setterShadowMode ?
        observation[@"shadowNewPresenterToken"] :
        observation[@"newPresenterToken"];
    BOOL exactObservedTokens =
        [observedOldPresenterToken isEqualToString:
            MFSmallWindowObjectToken(observedOldPresenter)] &&
        [observedNewPresenterToken isEqualToString:
            MFSmallWindowObjectToken(observedNewPresenter)] &&
        (setterShadowMode ||
            [observation[@"currentPresenterToken"] isEqualToString:
                MFSmallWindowObjectToken(observedCurrentPresenter)]) &&
        [observation[@"sceneToken"] isEqualToString:
            MFSmallWindowObjectToken(observedScene)] &&
        [observation[@"ownerSceneToken"] isEqualToString:
            MFSmallWindowObjectToken(observedOwnerScene)] &&
        (!setterShadowMode ||
            [observation[@"shadowPreviousPresenterSceneToken"]
                isEqualToString:
                    MFSmallWindowObjectToken(observedPreviousScene)]);
    BOOL exactSessionIdentity =
        [expectedSession.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [record.sceneToken isEqualToString:expectedSceneToken] &&
        [record.handleToken isEqualToString:expectedHandleToken] &&
        [record.processToken isEqualToString:expectedProcessToken];
    BOOL exactRequestIdentity =
        [expectedRequest.bundleIdentifier isEqualToString:bundleIdentifier];
    BOOL exactFloatingLease =
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            bundleIdentifier];
    BOOL commonObservationAuthority =
        [observation[@"originalReturned"] boolValue] &&
        [observation[@"observerOnly"] boolValue] &&
        ![observation[@"argumentsMutated"] boolValue] &&
        ![observation[@"ownerStateMutated"] boolValue] &&
        [observation[@"setterRanOnMainThread"] boolValue];
    id shadowPreviousPresenter =
        observation[@"shadowPreviousPresenterObject"];
    id shadowNewPresenter = observation[@"shadowNewPresenterObject"];
    shadowPreviousPresenter = shadowPreviousPresenter == NSNull.null ? nil :
        shadowPreviousPresenter;
    shadowNewPresenter = shadowNewPresenter == NSNull.null ? nil :
        shadowNewPresenter;
    BOOL exactSetterShadowAuthority = commonObservationAuthority &&
        setterShadowMode &&
        [observation[@"authoritativeForTakeover"] boolValue] &&
        [observation[@"mutationEligible"] boolValue] &&
        [observation[@"shadowEvidenceAuthoritative"] boolValue] &&
        [observation[@"shadowAuthorityCandidate"] boolValue] &&
        [observation[@"shadowKnownBefore"] boolValue] &&
        [observation[@"shadowContinuityValidBefore"] boolValue] &&
        [observation[@"shadowSceneObjectsExact"] boolValue] &&
        [observation[@"shadowTargetIntegrityValid"] boolValue] &&
        [observation[@"shadowInvocationContinuitySafe"] boolValue] &&
        [observation[@"shadowSequence"] unsignedIntegerValue] >= 2 &&
        shadowPreviousPresenter == observedOldPresenter &&
        shadowNewPresenter == observedNewPresenter &&
        observation[@"newPresenterObject"] == shadowNewPresenter &&
        observation[@"oldPresenterObject"] == NSNull.null &&
        observation[@"currentPresenterObject"] == NSNull.null &&
        ![observation[@"prioritizedGetterAvailable"] boolValue] &&
        ![observation[@"oldPresenterGetterSucceeded"] boolValue] &&
        ![observation[@"currentPresenterGetterSucceeded"] boolValue] &&
        ![observation[@"postCurrentMatchesArgument"] boolValue] &&
        observation[@"shadowCapabilityObject"] != nil &&
        observation[@"shadowCapabilityObject"] != NSNull.null &&
        observation[@"shadowOwnerEpochObject"] != nil &&
        observation[@"shadowOwnerEpochObject"] != NSNull.null &&
        observation[@"shadowHookTargetClassObject"] != nil &&
        observation[@"shadowHookTargetClassObject"] != NSNull.null &&
        [observation[@"shadowPreviousPresenterToken"] isEqualToString:
            MFSmallWindowObjectToken(shadowPreviousPresenter)] &&
        [observation[@"shadowNewPresenterToken"] isEqualToString:
            MFSmallWindowObjectToken(shadowNewPresenter)];
    BOOL exactGetterAuthority = commonObservationAuthority &&
        !setterShadowMode &&
        [observation[@"prioritizedGetterAvailable"] boolValue] &&
        [observation[@"oldPresenterGetterSucceeded"] boolValue] &&
        [observation[@"currentPresenterGetterSucceeded"] boolValue] &&
        [observation[@"postCurrentMatchesArgument"] boolValue];
    BOOL exactObservationAuthority =
        exactSetterShadowAuthority || exactGetterAuthority;
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    BOOL sourceContractValid =
        [self validateFloatingContractForWorker:worker
                expectedPresentation:record.presentation
                     requireSettled:setterShadowMode
      allowAuthoritativeSurfaceLoss:setterShadowMode
                         diagnostics:&sourceContract
                                error:&sourceContractError];
    if (!floatingRecordRole || !exactObservationAuthority ||
        !exactObservedPresenterChange ||
        !exactObservedScene || !exactObservedTokens ||
        !exactSessionIdentity || !exactRequestIdentity ||
        !exactFloatingLease || !sourceContractValid) {
        [worker recordReportEvent:
            @"external-presenter-takeover-revalidation-rejected"
                          details:@{
            @"floatingRecordRole": @(floatingRecordRole),
            @"ownerEvidenceMode": ownerEvidenceMode,
            @"exactObservationAuthority": @(exactObservationAuthority),
            @"exactSetterShadowAuthority":
                @(exactSetterShadowAuthority),
            @"exactGetterAuthority": @(exactGetterAuthority),
            @"setterShadowSequence":
                observation[@"shadowSequence"] ?: @0,
            @"exactObservedPresenterChange":
                @(exactObservedPresenterChange),
            @"exactObservedScene": @(exactObservedScene),
            @"exactObservedTokens": @(exactObservedTokens),
            @"exactSessionIdentity": @(exactSessionIdentity),
            @"exactRequestIdentity": @(exactRequestIdentity),
            @"exactFloatingLease": @(exactFloatingLease),
            @"sourceContractValid": @(sourceContractValid),
            @"sourceContract": sourceContract ?: @{},
            @"sourceContractError":
                sourceContractError.localizedDescription ?: @"",
            @"expectedOldPresenterToken":
                MFSmallWindowObjectToken(expectedPresenter),
            @"observedOldPresenterToken":
                MFSmallWindowObjectToken(observedOldPresenter),
            @"observedNewPresenterToken":
                MFSmallWindowObjectToken(observedNewPresenter),
            @"observedCurrentPresenterToken":
                MFSmallWindowObjectToken(observedCurrentPresenter),
            @"expectedSceneToken": expectedSceneToken,
            @"observedSceneToken": MFSmallWindowObjectToken(observedScene),
            @"expectedHandleToken": expectedHandleToken,
            @"expectedProcessToken": expectedProcessToken,
            @"recordProcessToken": record.processToken ?: @"",
            @"failClosedWithoutMutation": @YES
        }
                         terminal:NO];
        return;
    }

    if (setterShadowMode &&
        ![[MFScenePresenterOwnerObserver sharedObserver]
            consumeAuthoritativeShadowObservation:observation]) {
        [worker recordReportEvent:
            @"setter-shadow-aba-revalidation-rejected"
                          details:@{
            @"ownerToken": observation[@"ownerToken"] ?: @"",
            @"shadowSequence": observation[@"shadowSequence"] ?: @0,
            @"shadowOwnerEpochToken":
                observation[@"shadowOwnerEpochToken"] ?: @"",
            @"shadowCapabilityToken":
                observation[@"shadowCapabilityToken"] ?: @"",
            @"zeroBusinessMutation": @YES
        }
                         terminal:NO];
        return;
    }

    BOOL routerWasIdle = !self.routerTransitionInFlight;
    BOOL preemptsSameBundleRouter = self.routerTransitionInFlight &&
        [self.routerTransitionBundleIdentifier isEqualToString:
            bundleIdentifier];
    NSUInteger ownedRouterGeneration = 0;
    // Claim the exact record/context before invoking Launcher or any other
    // external Objective-C object.  A reentrant setter will now fail the
    // settled source contract even though the consumed capability is one-use.
    record.transitionInFlight = YES;
    context.transitionInFlight = YES;
    if (routerWasIdle || preemptsSameBundleRouter) {
        self.routerTransitionInFlight = YES;
        self.routerTransitionBundleIdentifier = bundleIdentifier;
        self.routerTransitionGeneration += 1;
        self.routerTransitionRequiresGeneration = YES;
        ownedRouterGeneration = self.routerTransitionGeneration;
        [self reconcileKeyboardExternalizationStateForReason:
            @"external-presenter-transition-started"];
    }
    context.callbackGeneration += 1;
    context.surfaceLeaseGeneration += 1;
    context.surfaceReadinessGeneration += 1;
    context.surfaceTimelineGeneration += 1;
    context.ownerResolutionGeneration += 1;
    context.homeUnderlayGeneration += 1;
    context.workspaceOpenGeneration += 1;
    context.workspaceHandoffGeneration += 1;
    context.closeOwnerGeneration += 1;
    context.ownerResolutionInFlight = NO;
    if (ownedRouterGeneration > 0) {
        [self.launcherController setInputSuppressedForTransition:YES];
    }
    [worker hideStartupCover];
    NSUInteger takeoverCallbackGeneration = context.callbackGeneration;
    NSUInteger takeoverSurfaceLeaseGeneration =
        context.surfaceLeaseGeneration;
    NSUInteger takeoverSurfaceReadinessGeneration =
        context.surfaceReadinessGeneration;
    NSUInteger takeoverSurfaceTimelineGeneration =
        context.surfaceTimelineGeneration;
    NSUInteger takeoverOwnerResolutionGeneration =
        context.ownerResolutionGeneration;
    NSUInteger takeoverHomeUnderlayGeneration =
        context.homeUnderlayGeneration;
    NSUInteger takeoverWorkspaceOpenGeneration =
        context.workspaceOpenGeneration;
    NSUInteger takeoverGeneration = context.workspaceHandoffGeneration;
    NSUInteger takeoverCloseOwnerGeneration = context.closeOwnerGeneration;
    NSUInteger takeoverStartupCoverGeneration =
        context.startupCoverGeneration;

    [[MFSmallWindowTaskBridge sharedBridge]
        stopProtectingSession:expectedSession];
    NSDictionary<NSString *, id> *oldSurfaceLease =
        MFSmallWindowSurfaceLeaseSnapshot(
            [context surfaceLeasePointer], context.surfaceLeaseBundleIdentifier);
    // The hook proves only that MeiFlow's exact prioritized presenter lost
    // ownership.  It deliberately does not classify the new private owner as
    // WorkspaceFull.  Remove the obsolete Floating claim immediately and let
    // the next normal owner-resolution pass classify the surviving task.
    context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyHome
    );
    [worker recordReportEvent:@"external-presenter-takeover-detaching"
                      details:@{
        @"takeoverGeneration": @(takeoverGeneration),
        @"oldSurfaceLease": oldSurfaceLease ?: @{},
        @"newSurfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [context surfaceLeasePointer], context.surfaceLeaseBundleIdentifier),
        @"oldPresenterToken":
            observedOldPresenterToken ?: @"",
        @"newPresenterToken":
            observedNewPresenterToken ?: @"",
        @"currentPresenterToken":
            observation[@"currentPresenterToken"] ?: @"",
        @"workspaceFullClaimed": @NO,
        @"rollbackFloatingAllowed": @NO,
        @"shellDetachIsSynchronous": @YES,
        @"sourceWasSettled": @(sourceWasSettled),
        @"preemptedSameBundleRouter": @(preemptsSameBundleRouter),
        @"ownedRouterGeneration": @(ownedRouterGeneration)
    }
                     terminal:NO];

    __block BOOL takeoverFinalized = NO;
    __block BOOL shellDetachedVerified = NO;
    __block BOOL synchronousInputRevokedVerified = NO;
    __block BOOL emergencyDetachAttempted = NO;
    __block NSError *emergencyDetachError = nil;
    void (^completeExternalTakeover)(
        id<MFHostedSceneSession>, NSError *) = ^(
        id<MFHostedSceneSession> preservedSession,
        NSError *cleanupError
    ) {
        if (takeoverFinalized) {
            return;
        }
        takeoverFinalized = YES;
        BOOL generationMatches =
            context.callbackGeneration == takeoverCallbackGeneration &&
            context.surfaceLeaseGeneration ==
                takeoverSurfaceLeaseGeneration &&
            context.surfaceReadinessGeneration ==
                takeoverSurfaceReadinessGeneration &&
            context.surfaceTimelineGeneration ==
                takeoverSurfaceTimelineGeneration &&
            context.ownerResolutionGeneration ==
                takeoverOwnerResolutionGeneration &&
            context.homeUnderlayGeneration == takeoverHomeUnderlayGeneration &&
            context.workspaceOpenGeneration ==
                takeoverWorkspaceOpenGeneration &&
            context.workspaceHandoffGeneration == takeoverGeneration &&
            context.closeOwnerGeneration == takeoverCloseOwnerGeneration &&
            context.startupCoverGeneration ==
                takeoverStartupCoverGeneration;
        BOOL mappingStillExact = generationMatches &&
            self.workersByBundle[bundleIdentifier] == worker &&
            [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier]
                == record && record.sessionContext == context;
        if (!mappingStillExact) {
            if (ownedRouterGeneration > 0 &&
                self.routerTransitionInFlight &&
                [self.routerTransitionBundleIdentifier isEqualToString:
                    bundleIdentifier] &&
                self.routerTransitionGeneration == ownedRouterGeneration) {
                [self finishRouterTransitionForBundleIdentifier:
                    bundleIdentifier
                                              expectedGeneration:
                    ownedRouterGeneration
                                                     reason:
                    @"external-takeover-stale-cleanup-finished"];
            }
            return;
        }

        NSString *preservedSceneToken = MFSmallWindowObjectToken(
            [preservedSession respondsToSelector:@selector(sceneObject)] ?
                preservedSession.sceneObject : nil);
        NSString *preservedHandleToken = MFSmallWindowObjectToken(
            [preservedSession respondsToSelector:@selector(sceneHandleObject)] ?
                preservedSession.sceneHandleObject : nil);
        NSString *preservedProcessToken =
            MFSmallWindowSessionProcessToken(preservedSession);
        BOOL exactTaskRetained = preservedSession == expectedSession &&
            [preservedSession.bundleIdentifier isEqualToString:
                bundleIdentifier] &&
            [preservedSceneToken isEqualToString:
                MFSmallWindowObjectToken(expectedScene)] &&
            [preservedHandleToken isEqualToString:
                MFSmallWindowObjectToken(expectedHandle)] &&
            [preservedProcessToken isEqualToString:expectedProcessToken];
        if (exactTaskRetained) {
            self.retainedBackgroundTasks[bundleIdentifier] = preservedSession;
        } else {
            [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        }

        context.coordinator = nil;
        context.presenter = nil;
        context.workspaceFullRetainedSession = nil;
        context.activeWorkspaceHandoff = nil;
        context.activeHostRevealed = NO;
        context.transitionInFlight = NO;
        record.transitionInFlight = NO;
        [worker.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        NSError *recordRemovalError = nil;
        BOOL floatingRecordRemoved =
            [self.sessionRegistry removeRecord:record
                                         error:&recordRemovalError];
        record.coordinator = nil;
        record.presenter = nil;
        record.openTransaction = nil;
        record.sessionContext = nil;
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
        if ([self.fullscreenTargetBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            self.fullscreenTargetBundleIdentifier = nil;
        }
        [worker recordReportEvent:
            @"external-prioritized-presenter-takeover-detached"
                          details:@{
            @"takeoverGeneration": @(takeoverGeneration),
            @"exactApplicationTaskRetained": @(exactTaskRetained),
            @"expectedSessionToken":
                MFSmallWindowObjectToken(expectedSession),
            @"preservedSessionToken":
                MFSmallWindowObjectToken(preservedSession),
            @"expectedSceneToken": MFSmallWindowObjectToken(expectedScene),
            @"preservedSceneToken": preservedSceneToken,
            @"expectedHandleToken": MFSmallWindowObjectToken(expectedHandle),
            @"preservedHandleToken": preservedHandleToken,
            @"expectedProcessToken": expectedProcessToken,
            @"preservedProcessToken": preservedProcessToken,
            @"cleanupError": cleanupError.localizedDescription ?: @"",
            @"emergencyDetachError":
                emergencyDetachError.localizedDescription ?: @"",
            @"shellDetached": @(shellDetachedVerified),
            @"inputRevoked": @(synchronousInputRevokedVerified),
            @"synchronousDetachBoundarySatisfied": @(
                shellDetachedVerified &&
                synchronousInputRevokedVerified),
            @"emergencyDetachAttempted": @(emergencyDetachAttempted),
            @"floatingRecordRemoved": @(floatingRecordRemoved),
            @"recordRemovalError":
                recordRemovalError.localizedDescription ?: @"",
            @"floatingPresenterReactivated": @NO,
            @"workspaceClassificationPerformed": @NO,
            @"workspaceFullClaimed": @NO,
            @"failClosed": @YES
        }
                         terminal:YES];
        [self persistRootActiveSessionIndex];
        if (ownedRouterGeneration > 0 &&
            self.routerTransitionInFlight &&
            [self.routerTransitionBundleIdentifier isEqualToString:
                bundleIdentifier] &&
            self.routerTransitionGeneration == ownedRouterGeneration) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                          expectedGeneration:
                ownedRouterGeneration
                                                     reason:
                @"external-prioritized-presenter-takeover-detached"];
        } else if (!self.routerTransitionInFlight) {
            [self drainPendingRouterRequest];
        }
    };

    BOOL coordinatorHasFloatingState =
        coordinator.state == MFSmallWindowStateLightweight ||
        coordinator.state == MFSmallWindowStateMini ||
        coordinator.state == MFSmallWindowStateEdgeHidden;
    __block BOOL coordinatorCallReturned = NO;
    __block BOOL deferredCoordinatorCompletion = NO;
    __block id<MFHostedSceneSession> deferredPreservedSession = nil;
    __block NSError *deferredCleanupError = nil;
    void (^coordinatorCompletion)(
        id<MFHostedSceneSession>, NSError *) = ^(
        id<MFHostedSceneSession> preservedSession,
        NSError *cleanupError
    ) {
        if (!coordinatorCallReturned) {
            deferredCoordinatorCompletion = YES;
            deferredPreservedSession = preservedSession;
            deferredCleanupError = cleanupError;
            return;
        }
        completeExternalTakeover(preservedSession, cleanupError);
    };

    // This is the irreversible boundary: withdraw the exact process-global
    // Mini owner first, then let Coordinator synchronously detach and update
    // its private host bookkeeping before any asynchronous presenter release.
    [presenter relinquishMiniSystemInputOwnership];
    if (coordinatorHasFloatingState) {
        [coordinator closeAfterWorkspaceCommitWithCompletion:
            coordinatorCompletion];
        shellDetachedVerified =
            presenter.presentationMode ==
                MFFlymeWindowPresentationModeDetached;
        synchronousInputRevokedVerified =
            presenter.inputContract == MFFlymeWindowInputContractNone;
        if (!shellDetachedVerified) {
            emergencyDetachAttempted = YES;
            @try {
                [presenter detachHostViewForRequest:expectedRequest];
            } @catch (NSException *exception) {
                emergencyDetachError = [NSError errorWithDomain:
                    MFSmallWindowSessionRegistryErrorDomain
                                                       code:190
                                                   userInfo:@{
                    NSLocalizedDescriptionKey:
                        @"Emergency external-owner detach raised an exception.",
                    @"exceptionName": exception.name ?: @"",
                    @"exceptionReason": exception.reason ?: @""
                }];
            }
            shellDetachedVerified =
                presenter.presentationMode ==
                    MFFlymeWindowPresentationModeDetached;
            synchronousInputRevokedVerified =
                presenter.inputContract == MFFlymeWindowInputContractNone;
        }
    } else {
        emergencyDetachAttempted = YES;
        @try {
            [presenter detachHostViewForRequest:expectedRequest];
        } @catch (NSException *exception) {
            emergencyDetachError = [NSError errorWithDomain:
                MFSmallWindowSessionRegistryErrorDomain
                                               code:190
                                           userInfo:@{
                NSLocalizedDescriptionKey:
                    @"Emergency external-owner detach raised an exception.",
                @"exceptionName": exception.name ?: @"",
                @"exceptionReason": exception.reason ?: @""
            }];
        }
        shellDetachedVerified =
            presenter.presentationMode ==
                MFFlymeWindowPresentationModeDetached;
        synchronousInputRevokedVerified =
            presenter.inputContract == MFFlymeWindowInputContractNone;
    }
    [worker recordReportEvent:
        @"external-presenter-synchronous-detach-verified"
                      details:@{
        @"coordinatorHadFloatingState": @(coordinatorHasFloatingState),
        @"presentationMode":
            MFFlymeWindowPresentationModeName(presenter.presentationMode),
        @"inputContract":
            MFFlymeWindowInputContractName(presenter.inputContract),
        @"shellDetached": @(shellDetachedVerified),
        @"inputRevoked": @(synchronousInputRevokedVerified),
        @"emergencyDetachAttempted": @(emergencyDetachAttempted),
        @"emergencyDetachError":
            emergencyDetachError.localizedDescription ?: @"",
        @"unknownExternalOwnerClassified": @NO,
        @"failClosed": @YES
    }
                     terminal:NO];
    coordinatorCallReturned = YES;
    if (coordinatorHasFloatingState && deferredCoordinatorCompletion) {
        completeExternalTakeover(deferredPreservedSession,
                                 deferredCleanupError);
    } else if (!coordinatorHasFloatingState) {
        completeExternalTakeover(expectedSession, emergencyDetachError);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                  (int64_t)(2.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (takeoverFinalized) {
            return;
        }
        NSError *timeoutError = [NSError errorWithDomain:
            MFSmallWindowSessionRegistryErrorDomain
                                                   code:191
                                               userInfo:@{
            NSLocalizedDescriptionKey:
                @"External presenter cleanup exceeded its bounded deadline."
        }];
        [worker recordReportEvent:@"external-presenter-cleanup-timeout"
                          details:@{
            @"takeoverGeneration": @(takeoverGeneration),
            @"deadlineSeconds": @2.0,
            @"shellAlreadyDetached": @(shellDetachedVerified),
            @"inputAlreadyRevoked": @(
                synchronousInputRevokedVerified)
        }
                         terminal:NO];
        completeExternalTakeover(expectedSession, timeoutError);
    });
}

- (void)invalidateWorkerForDestroyedScene:(MFSmallWindowService *)worker
                               sceneHandle:(id)sceneHandle
                                     scene:(id)scene {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self invalidateWorkerForDestroyedScene:worker
                                        sceneHandle:sceneHandle
                                              scene:scene];
        });
        return;
    }
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (record == nil || record.sessionContext != context ||
        self.workersByBundle[bundleIdentifier] != worker) {
        return;
    }
    NSIndexSet *pendingDestroyedIndexes =
        [self.pendingLockStateRecoveryWitnesses
            indexesOfObjectsPassingTest:
                ^BOOL(MFSmallWindowLockRecoveryWitness *witness,
                      NSUInteger index,
                      BOOL *stop) {
        (void)index;
        (void)stop;
        return witness.worker == worker;
    }];
    if (pendingDestroyedIndexes.count > 0) {
        [self.pendingLockStateRecoveryWitnesses
            removeObjectsAtIndexes:pendingDestroyedIndexes];
    }
    if (self.lockStateRecoveryWitnessWorker == worker) {
        self.lockStateRecoveryInFlight = NO;
        self.lockStateRecoveryVisualFreezeActive = NO;
        self.lockStateRecoveryVisualFreezeSequence = 0;
        [self clearLockStateRecoveryWitness];
        if (MFResolveSystemLockState(NULL) ==
                MFSystemLockStateResolutionUnlocked) {
            [self advanceToNextLockStateRecoveryWitnessForSequence:
                self.lockStateDiagnosticSequence];
        }
    }

    record.transitionInFlight = YES;
    context.transitionInFlight = YES;
    context.callbackGeneration += 1;
    context.surfaceReadinessGeneration += 1;
    context.surfaceTimelineGeneration += 1;
    context.ownerResolutionGeneration += 1;
    context.homeUnderlayGeneration += 1;
    context.workspaceHandoffGeneration += 1;
    context.closeOwnerGeneration += 1;
    context.ownerResolutionInFlight = NO;
    if (context.activeWorkspaceHandoff != nil) {
        [context.activeWorkspaceHandoff markRolledBackWithReason:
            @"exact-scene-destroyed"];
        context.activeWorkspaceHandoff = nil;
    }

    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    [[MFSmallWindowTaskBridge sharedBridge] stopProtectingSession:session];
    // Remove the visible shell synchronously. Private presenter cleanup may
    // finish a moment later, but a destroyed Scene must never leave a black
    // interaction surface on screen.
    if (presenter != nil) {
        [presenter detachHostViewForRequest:coordinator.activeRequest];
    }

    BOOL ownedRouterTransition = self.routerTransitionInFlight &&
        [self.routerTransitionBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL fulfilledPendingEviction =
        [self.pendingInteractiveReplacementBundleIdentifier
            isEqualToString:bundleIdentifier];
    NSString *routerTransitionToFinish = ownedRouterTransition ?
        bundleIdentifier : (fulfilledPendingEviction ?
            self.routerTransitionBundleIdentifier : nil);

    void (^finishInvalidation)(NSError *) = ^(NSError *cleanupError) {
        context.coordinator = nil;
        context.presenter = nil;
        context.transitionInFlight = NO;
        record.transitionInFlight = NO;
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [self.sessionRegistry removeRecord:record error:nil];
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
        if (fulfilledPendingEviction) {
            self.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        if ([self.fullscreenTargetBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            self.fullscreenTargetBundleIdentifier = nil;
        }
        [worker recordReportEvent:@"scene-destroyed-session-invalidated"
                          details:@{
            @"sceneHandleToken": MFSmallWindowObjectToken(sceneHandle),
            @"sceneToken": MFSmallWindowObjectToken(scene),
            @"cleanupError": cleanupError.localizedDescription ?: @"",
            @"oldCallbacksInvalidated": @YES,
            @"overlayDetached": @YES,
            @"applicationTaskPreserved": @NO
        }
                         terminal:YES];
        [self persistRootActiveSessionIndex];
        if (routerTransitionToFinish.length > 0) {
            [self finishRouterTransitionForBundleIdentifier:
                routerTransitionToFinish reason:@"exact-scene-destroyed"];
        } else if (!self.routerTransitionInFlight) {
            [self.launcherController setHiddenForActiveWindow:NO];
            [self.launcherController setInputSuppressedForTransition:NO];
            [self drainPendingRouterRequest];
        }
    };

    BOOL floatingCoordinator = coordinator != nil && session != nil &&
        coordinator.activeRequest != nil &&
        (coordinator.state == MFSmallWindowStateLightweight ||
         coordinator.state == MFSmallWindowStateMini ||
         coordinator.state == MFSmallWindowStateEdgeHidden);
    if (floatingCoordinator) {
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(
            __unused id<MFHostedSceneSession> preservedSession,
            NSError *cleanupError
        ) {
            finishInvalidation(cleanupError);
        }];
    } else {
        finishInvalidation(nil);
    }
}

- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error {
    return [self validateFloatingContractForWorker:worker
                         expectedPresentation:presentation
                              requireSettled:requireSettled
               allowAuthoritativeSurfaceLoss:NO
                                  diagnostics:diagnostics
                                         error:error];
}

- (BOOL)validateFloatingContractForWorker:(MFSmallWindowService *)worker
                      expectedPresentation:
                          (MFSmallWindowSessionPresentation)presentation
                           requireSettled:(BOOL)requireSettled
            allowAuthoritativeSurfaceLoss:
                          (BOOL)allowAuthoritativeSurfaceLoss
                               diagnostics:
                          (NSDictionary<NSString *, id> * _Nullable * _Nullable)
                              diagnostics
                                      error:(NSError **)error {
    MFSmallWindowSessionContext *context = worker.context;
    MFSmallWindowSessionRecord *record = context == nil ? nil :
        [self.sessionRegistry recordForBundleIdentifier:
            context.bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = context.coordinator;
    MFFlymeWindowShellPresenter *presenter = context.presenter;
    id<MFHostedSceneSession> session = coordinator.activeSession;

    MFSmallWindowState expectedState = MFSmallWindowStateClosed;
    MFFlymeWindowPresentationMode expectedMode =
        MFFlymeWindowPresentationModeDetached;
    MFFlymeWindowInputContract expectedInput =
        MFFlymeWindowInputContractNone;
    BOOL knownPresentation = YES;
    switch (presentation) {
        case MFSmallWindowSessionPresentationLightweight:
            expectedState = MFSmallWindowStateLightweight;
            expectedMode = MFFlymeWindowPresentationModeLightweight;
            expectedInput =
                MFFlymeWindowInputContractLightweightClientAndShell;
            break;
        case MFSmallWindowSessionPresentationMini:
            expectedState = MFSmallWindowStateMini;
            expectedMode = MFFlymeWindowPresentationModeMini;
            expectedInput = MFFlymeWindowInputContractMiniShield;
            break;
        case MFSmallWindowSessionPresentationEdgeHidden:
            expectedState = MFSmallWindowStateEdgeHidden;
            expectedMode = MFFlymeWindowPresentationModeEdgeHidden;
            expectedInput = MFFlymeWindowInputContractEdgeCapsule;
            break;
        case MFSmallWindowSessionPresentationNone:
            knownPresentation = NO;
            break;
    }

    id scene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)] ?
        session.sceneHandleObject : nil;
    NSDictionary<NSString *, id> *sessionSnapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ?
            session.diagnosticSnapshot : @{};
    NSDictionary<NSString *, id> *presentationReadiness =
        [sessionSnapshot[@"presentationReadiness"]
            isKindOfClass:NSDictionary.class] ?
            sessionSnapshot[@"presentationReadiness"] : @{};
    id rawProcessToken = sessionSnapshot[@"clientProcessToken"] ?:
        sessionSnapshot[@"processToken"] ?:
        presentationReadiness[@"clientProcessToken"];
    NSString *processToken = [rawProcessToken isKindOfClass:NSString.class] ?
        rawProcessToken : @"";
    NSString *sceneToken = MFSmallWindowObjectToken(scene);
    NSString *handleToken = MFSmallWindowObjectToken(handle);
    NSString *activeBundleIdentifier = coordinator.activeRequest.bundleIdentifier;

    NSError *registryError = nil;
    BOOL registryValid = record != nil && knownPresentation &&
        record.presentation == presentation &&
        !record.workspaceFullRetained &&
        (requireSettled ?
            [self.sessionRegistry validateStableRecord:record
                    expectedPresentation:presentation
                                   error:&registryError] :
            [self.sessionRegistry validateInvariantsWithError:&registryError]);
    BOOL contextStable = !requireSettled ||
        (!record.isTransitionInFlight && !context.isTransitionInFlight);
    BOOL identityStable = scene != nil && handle != nil &&
        processToken.length > 0 &&
        [record.sceneToken isEqualToString:sceneToken] &&
        [record.handleToken isEqualToString:handleToken] &&
        [record.processToken isEqualToString:processToken];
    BOOL leaseStable = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            context.bundleIdentifier];
    BOOL presenterStable = presenter != nil && presenter.hostRevealed &&
        context.activeHostRevealed &&
        presenter.presentationMode == expectedMode &&
        presenter.inputContract == expectedInput &&
        presenter.inputContractSatisfied;
    NSDictionary<NSString *, id> *surfaceBinding =
        presenter != nil && session != nil ?
            [presenter surfaceBindingSnapshotForSession:session] : @{};
    BOOL exactStructuralBinding =
        [surfaceBinding[@"sessionPhaseReady"] boolValue] &&
        [surfaceBinding[@"expectedHostMatchesPresentationView"] boolValue] &&
        [surfaceBinding[@"shellHostMatchesExpectedHost"] boolValue] &&
        [surfaceBinding[@"hostAttachedToShell"] boolValue] &&
        [surfaceBinding[@"hostWindowMatchesOverlay"] boolValue] &&
        [surfaceBinding[@"hostWindowSceneMatchesOverlay"] boolValue];
    BOOL liveSurfaceBindingValid =
        [surfaceBinding[@"liveSurfaceBindingValid"] boolValue];
    BOOL structuralBindingValid =
        [surfaceBinding[@"structuralBindingValid"] boolValue];
    BOOL authoritativeSurfaceLossAccepted = requireSettled &&
        allowAuthoritativeSurfaceLoss && structuralBindingValid &&
        !liveSurfaceBindingValid;
    BOOL surfaceBindingStable = !requireSettled ||
        (presentation == MFSmallWindowSessionPresentationEdgeHidden ?
            exactStructuralBinding :
            (liveSurfaceBindingValid ||
             authoritativeSurfaceLossAccepted));
    BOOL objectStable = self.routerMode && worker != nil && context != nil &&
        record != nil && record.sessionContext == context &&
        self.workersByBundle[context.bundleIdentifier] == worker &&
        record.coordinator == coordinator && record.presenter == presenter &&
        coordinator != nil && session != nil &&
        coordinator.state == expectedState &&
        [activeBundleIdentifier isEqualToString:context.bundleIdentifier];
    BOOL stable = registryValid && contextStable && identityStable &&
        leaseStable && presenterStable && surfaceBindingStable &&
        objectStable;

    NSDictionary<NSString *, id> *snapshot = @{
        @"bundleIdentifier": context.bundleIdentifier ?: @"",
        @"expectedPresentation": MFSmallWindowPresentationName(presentation),
        @"actualPresentation": record == nil ? @"missing" :
            MFSmallWindowPresentationName(record.presentation),
        @"expectedCoordinatorState": MFSmallWindowStateName(expectedState),
        @"actualCoordinatorState": coordinator == nil ? @"missing" :
            MFSmallWindowStateName(coordinator.state),
        @"expectedPresenterMode":
            MFFlymeWindowPresentationModeName(expectedMode),
        @"actualPresenterMode": presenter == nil ? @"missing" :
            MFFlymeWindowPresentationModeName(presenter.presentationMode),
        @"expectedInputContract": MFFlymeWindowInputContractName(expectedInput),
        @"actualInputContract": presenter == nil ? @"missing" :
            MFFlymeWindowInputContractName(presenter.inputContract),
        @"requireSettled": @(requireSettled),
        @"registryValid": @(registryValid),
        @"contextStable": @(contextStable),
        @"identityStable": @(identityStable),
        @"leaseStable": @(leaseStable),
        @"presenterStable": @(presenterStable),
        @"inputContractSatisfied": @(presenter.inputContractSatisfied),
        @"surfaceBindingStable": @(surfaceBindingStable),
        @"liveSurfaceBindingValid": @(liveSurfaceBindingValid),
        @"structuralBindingValid": @(structuralBindingValid),
        @"exactStructuralBinding": @(exactStructuralBinding),
        @"allowAuthoritativeSurfaceLoss":
            @(allowAuthoritativeSurfaceLoss),
        @"authoritativeSurfaceLossAccepted":
            @(authoritativeSurfaceLossAccepted),
        @"surfaceBinding":
            MFCompactSurfaceBindingDiagnostics(surfaceBinding),
        @"objectStable": @(objectStable),
        @"hostRevealed": @(presenter.hostRevealed),
        @"contextHostRevealed": @(context.activeHostRevealed),
        @"recordTransitionInFlight": @(record.isTransitionInFlight),
        @"contextTransitionInFlight": @(context.isTransitionInFlight),
        @"sceneToken": sceneToken,
        @"handleToken": handleToken,
        @"processToken": processToken,
        @"surfaceOwner": @(context.surfaceLease.owner),
        @"surfaceTransferPhase": @(context.surfaceLease.transferPhase),
        @"registryError": registryError.localizedDescription ?: @""
    };
    if (diagnostics != NULL) {
        *diagnostics = snapshot;
    }
    if (!stable && error != NULL) {
        *error = [NSError errorWithDomain:
            MFSmallWindowSessionRegistryErrorDomain
                                     code:120
                                 userInfo:@{
            NSLocalizedDescriptionKey:
                @"Coordinator, Presenter, Registry, input owner, identity, and SurfaceLease do not form one stable floating state.",
            @"diagnostics": snapshot
        }];
    }
    return stable;
}

- (void)retireWorkspaceFullRecordToBackgroundTask:
            (MFSmallWindowSessionRecord *)record
                                             reason:(NSString *)reason {
    if (!self.routerMode || record == nil || record.isTransitionInFlight ||
        record.presentation != MFSmallWindowSessionPresentationNone ||
        !record.workspaceFullRetained) {
        return;
    }
    NSString *bundleIdentifier = record.bundleIdentifier ?: @"";
    MFSmallWindowService *worker = self.workersByBundle[bundleIdentifier];
    if (worker == nil || record.sessionContext != worker.context) {
        return;
    }
    MFSmallWindowSessionContext *context = worker.context;
    id<MFHostedSceneSession> retainedSession =
        context.workspaceFullRetainedSession ?:
        worker.retainedBackgroundTasks[bundleIdentifier] ?:
        self.retainedBackgroundTasks[bundleIdentifier];
    NSString *sessionSceneToken = MFSmallWindowObjectToken(
        [retainedSession respondsToSelector:@selector(sceneObject)] ?
            retainedSession.sceneObject : nil);
    NSString *sessionHandleToken = MFSmallWindowObjectToken(
        [retainedSession respondsToSelector:@selector(sceneHandleObject)] ?
            retainedSession.sceneHandleObject : nil);
    NSString *sessionProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    BOOL exactRetainedTask = retainedSession != nil &&
        [retainedSession.bundleIdentifier isEqualToString:bundleIdentifier] &&
        record.sceneToken.length > 0 && record.handleToken.length > 0 &&
        record.processToken.length > 0 &&
        [record.sceneToken isEqualToString:sessionSceneToken] &&
        [record.handleToken isEqualToString:sessionHandleToken] &&
        [record.processToken isEqualToString:sessionProcessToken];

    NSError *removeError = nil;
    if (![self.sessionRegistry removeRecord:record error:&removeError]) {
        NSLog(@"[MeiFlow] small-window router stage=workspace-full-retire-rejected bundle=%@ reason=%@ error=%@",
              bundleIdentifier, reason ?: @"unknown", removeError);
        return;
    }
    if (exactRetainedTask) {
        self.retainedBackgroundTasks[bundleIdentifier] = retainedSession;
    } else {
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
    }
    context.workspaceFullRetainedSession = nil;
    context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        MFSmallWindowSurfaceOwnerNone,
        MFSmallWindowUnderlayPolicyHome
    );
    context.transitionInFlight = NO;
    [worker.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
    if (self.workersByBundle[bundleIdentifier] == worker) {
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
    }
    if ([self.fullscreenTargetBundleIdentifier isEqualToString:
            bundleIdentifier]) {
        self.fullscreenTargetBundleIdentifier = nil;
    }
    NSLog(@"[MeiFlow] small-window router stage=workspace-full-retired-to-background-task bundle=%@ reason=%@ exactTaskRetained=%@",
          bundleIdentifier, reason ?: @"unknown",
          exactRetainedTask ? @"yes" : @"no");
}

- (void)reconcileWorkspaceFullRecordsForFrontmostBundleIdentifier:
            (NSString *)frontmostBundleIdentifier
                                                   resolutionState:
            (MFFrontmostApplicationResolutionState)resolutionState
                                                            reason:
            (NSString *)reason {
    if (!self.routerMode ||
        resolutionState == MFFrontmostApplicationResolutionStateUnresolved) {
        return;
    }
    for (MFSmallWindowSessionRecord *record in
            [self.sessionRegistry.records copy]) {
        if (record.presentation != MFSmallWindowSessionPresentationNone ||
            !record.workspaceFullRetained || record.isTransitionInFlight) {
            continue;
        }
        BOOL remainsBase =
            resolutionState ==
                MFFrontmostApplicationResolutionStateApplication &&
            frontmostBundleIdentifier.length > 0 &&
            [record.bundleIdentifier isEqualToString:
                frontmostBundleIdentifier];
        if (!remainsBase) {
            [self retireWorkspaceFullRecordToBackgroundTask:record
                                                     reason:reason];
        }
    }
    [self persistRootActiveSessionIndex];
}

- (void)retireWorkspaceFullRecordsExceptBundleIdentifier:
            (NSString *)bundleIdentifier
                                                     reason:
            (NSString *)reason {
    if (!self.routerMode) {
        return;
    }
    for (MFSmallWindowSessionRecord *record in
            [self.sessionRegistry.records copy]) {
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained && !record.isTransitionInFlight &&
            ![record.bundleIdentifier isEqualToString:bundleIdentifier]) {
            [self retireWorkspaceFullRecordToBackgroundTask:record
                                                     reason:reason];
        }
    }
}

- (BOOL)validateWorkspaceFullContractForWorker:
            (MFSmallWindowService *)worker
                                     diagnostics:
            (NSDictionary<NSString *, id> * _Nullable * _Nullable)diagnostics
                                           error:(NSError **)error {
    MFSmallWindowSessionContext *context = worker.context;
    NSString *bundleIdentifier = context.bundleIdentifier ?: @"";
    MFSmallWindowSessionRecord *record = context == nil ? nil :
        [self.sessionRegistry recordForBundleIdentifier:
            bundleIdentifier];
    NSError *registryError = nil;
    BOOL registryValid = record != nil &&
        [self.sessionRegistry validateStableRecord:record
              expectedPresentation:MFSmallWindowSessionPresentationNone
                             error:&registryError];
    BOOL leaseStable = context != nil &&
        MFSmallWindowSurfaceLeaseIsValid([context surfaceLeasePointer]) &&
        context.surfaceLease.owner == MFSmallWindowSurfaceOwnerWorkspaceFull &&
        context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        [context.surfaceLeaseBundleIdentifier isEqualToString:
            bundleIdentifier];
    id<MFHostedSceneSession> retainedSession =
        context.workspaceFullRetainedSession;
    id<MFHostedSceneSession> indexedSession = bundleIdentifier.length > 0 ?
        (worker.retainedBackgroundTasks[bundleIdentifier] ?:
            self.retainedBackgroundTasks[bundleIdentifier]) : nil;
    id retainedScene = [retainedSession respondsToSelector:
        @selector(sceneObject)] ? retainedSession.sceneObject : nil;
    id retainedHandle = [retainedSession respondsToSelector:
        @selector(sceneHandleObject)] ? retainedSession.sceneHandleObject : nil;
    NSString *retainedSceneToken = MFSmallWindowObjectToken(retainedScene);
    NSString *retainedHandleToken = MFSmallWindowObjectToken(retainedHandle);
    NSString *retainedProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    BOOL exactRetainedSession = retainedSession != nil &&
        retainedSession == indexedSession &&
        retainedSession.phase == MFHostedSceneSessionPhaseBackgrounded &&
        [retainedSession.bundleIdentifier isEqualToString:bundleIdentifier];
    BOOL objectStable = self.routerMode && worker != nil && context != nil &&
        record != nil && record.sessionContext == context &&
        self.workersByBundle[bundleIdentifier] == worker &&
        context.coordinator == nil && context.presenter == nil &&
        record.coordinator == nil && record.presenter == nil &&
        exactRetainedSession && !context.isTransitionInFlight &&
        !record.isTransitionInFlight;
    BOOL identityStable = record.sceneToken.length > 0 &&
        record.handleToken.length > 0 && record.processToken.length > 0 &&
        retainedScene != nil && retainedHandle != nil &&
        retainedProcessToken.length > 0 &&
        [record.sceneToken isEqualToString:retainedSceneToken] &&
        [record.handleToken isEqualToString:retainedHandleToken] &&
        [record.processToken isEqualToString:retainedProcessToken];
    NSString *frontmostBundleIdentifier = @"";
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(&frontmostBundleIdentifier, NULL);
    BOOL baseOwnerStable =
        frontmostState == MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];
    BOOL stable = registryValid && leaseStable && objectStable &&
        identityStable && baseOwnerStable;
    NSDictionary<NSString *, id> *snapshot = @{
        @"bundleIdentifier": context.bundleIdentifier ?: @"",
        @"registryValid": @(registryValid),
        @"leaseStable": @(leaseStable),
        @"objectStable": @(objectStable),
        @"identityStable": @(identityStable),
        @"baseOwnerStable": @(baseOwnerStable),
        @"frontmostResolutionState": @(frontmostState),
        @"frontmostBundleIdentifier": frontmostBundleIdentifier ?: @"",
        @"presentation": record == nil ? @"missing" :
            MFSmallWindowPresentationName(record.presentation),
        @"workspaceFullRetained": @(record.workspaceFullRetained),
        @"hasCoordinator": @(context.coordinator != nil),
        @"hasPresenter": @(context.presenter != nil),
        @"hasRetainedSession": @(retainedSession != nil),
        @"exactRetainedSession": @(exactRetainedSession),
        @"retainedSessionMatchesIndex": @(retainedSession == indexedSession),
        @"retainedSessionPhase": @(retainedSession.phase),
        @"surfaceOwner": @(context.surfaceLease.owner),
        @"surfaceTransferPhase": @(context.surfaceLease.transferPhase),
        @"sceneToken": record.sceneToken ?: @"",
        @"handleToken": record.handleToken ?: @"",
        @"processToken": record.processToken ?: @"",
        @"retainedSceneToken": retainedSceneToken,
        @"retainedHandleToken": retainedHandleToken,
        @"retainedProcessToken": retainedProcessToken,
        @"registryError": registryError.localizedDescription ?: @""
    };
    if (diagnostics != NULL) {
        *diagnostics = snapshot;
    }
    if (!stable && error != NULL) {
        *error = [NSError errorWithDomain:
            MFSmallWindowSessionRegistryErrorDomain
                                     code:121
                                 userInfo:@{
            NSLocalizedDescriptionKey:
                @"Registry retention, object lifetime, identity, and SurfaceLease do not form one stable WorkspaceFull state.",
            @"diagnostics": snapshot
        }];
    }
    return stable;
}

- (BOOL)synchronizeRecordForWorker:(MFSmallWindowService *)worker
                        presentation:(MFSmallWindowSessionPresentation)presentation {
    if (!self.routerMode || worker == nil || worker.context == nil) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context) {
        return NO;
    }
    MFSmallWindowCoordinator *coordinator =
        (MFSmallWindowCoordinator *)worker.context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    id oldCoordinator = record.coordinator;
    id oldPresenter = record.presenter;
    record.coordinator = coordinator;
    record.presenter = worker.context.presenter;
    NSString *oldSceneToken = record.sceneToken;
    NSString *oldHandleToken = record.handleToken;
    NSString *oldProcessToken = record.processToken;
    MFSmallWindowSessionPresentation oldPresentation = record.presentation;
    BOOL oldWorkspaceFullRetained = record.workspaceFullRetained;
    record.sceneToken = MFSmallWindowObjectToken(
        [session respondsToSelector:@selector(sceneObject)] ?
            session.sceneObject : nil);
    record.handleToken = MFSmallWindowObjectToken(
        [session respondsToSelector:@selector(sceneHandleObject)] ?
            session.sceneHandleObject : nil);
    NSDictionary<NSString *, id> *snapshot =
        [session respondsToSelector:@selector(diagnosticSnapshot)] ?
            session.diagnosticSnapshot : @{};
    NSDictionary<NSString *, id> *presentationReadiness =
        [snapshot[@"presentationReadiness"] isKindOfClass:NSDictionary.class] ?
            snapshot[@"presentationReadiness"] : @{};
    id processToken = snapshot[@"clientProcessToken"] ?:
        snapshot[@"processToken"] ?:
        presentationReadiness[@"clientProcessToken"];
    record.processToken = [processToken isKindOfClass:NSString.class] ?
        processToken : @"";
    NSError *registryError = nil;
    NSDictionary<NSString *, id> *contractDiagnostics = nil;
    if (![self.sessionRegistry updateRecord:record
                                presentation:presentation
                                       error:&registryError] ||
        ![self.sessionRegistry validateInvariantsWithError:&registryError] ||
        ![self validateFloatingContractForWorker:worker
                             expectedPresentation:presentation
                                  requireSettled:NO
                                      diagnostics:&contractDiagnostics
                                             error:&registryError]) {
        record.sceneToken = oldSceneToken;
        record.handleToken = oldHandleToken;
        record.processToken = oldProcessToken;
        record.presentation = oldPresentation;
        record.workspaceFullRetained = oldWorkspaceFullRetained;
        record.coordinator = oldCoordinator;
        record.presenter = oldPresenter;
        NSLog(@"[MeiFlow] small-window router stage=record-sync-failed bundle=%@ error=%@ contract=%@",
              record.bundleIdentifier, registryError,
              contractDiagnostics ?: @{});
        return NO;
    }
    return YES;
}

- (BOOL)prepareTargetForFullscreenWorker:(MFSmallWindowService *)worker
                                      error:(NSError **)error {
    if (!self.routerMode || worker == nil ||
        self.routerTransitionInFlight) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                         code:105
                                     userInfo:@{
                NSLocalizedDescriptionKey:
                    @"A global session transition is already in flight."
            }];
        }
        return NO;
    }
    MFSmallWindowSessionRecord *target =
        [self.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    MFSmallWindowCoordinator *coordinator = worker.context.coordinator;
    if (target == nil || target.sessionContext != worker.context ||
        coordinator.state != MFSmallWindowStateLightweight ||
        target.presentation != MFSmallWindowSessionPresentationLightweight ||
        target.isTransitionInFlight) {
        if (error != NULL) {
            *error = [NSError errorWithDomain:MFSmallWindowSessionRegistryErrorDomain
                                         code:106
                                     userInfo:@{NSLocalizedDescriptionKey:
                @"Fullscreen handoff requires the exact stable Lightweight record."}];
        }
        return NO;
    }
    NSDictionary<NSString *, id> *contract = nil;
    NSError *contractError = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&contract
                            error:&contractError]) {
        [worker recordReportEvent:@"fullscreen-source-contract-rejected"
                          details:@{
            @"error": contractError.localizedDescription ?: @"",
            @"contract": contract ?: @{}
        }
                         terminal:NO];
        if (error != NULL) {
            *error = contractError;
        }
        [self requestCloseWorker:worker
                          reason:@"fullscreen-source-contract-invalid"];
        return NO;
    }
    self.routerTransitionInFlight = YES;
    self.routerTransitionBundleIdentifier = target.bundleIdentifier;
    self.routerTransitionGeneration += 1;
    self.routerTransitionRequiresGeneration = NO;
    self.fullscreenTargetBundleIdentifier = target.bundleIdentifier;
    target.transitionInFlight = YES;
    worker.context.transitionInFlight = YES;
    [self reconcileKeyboardExternalizationStateForReason:
        @"fullscreen-transition-started"];
    [self.launcherController setInputSuppressedForTransition:YES];
    return YES;
}

- (void)cancelPreparedFullscreenForWorker:(MFSmallWindowService *)worker
                                    reason:(NSString *)reason {
    if (!self.routerMode || worker == nil) {
        return;
    }
    MFSmallWindowSessionRecord *target =
        [self.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    NSError *resumeError = nil;
    BOOL resumedIfNeeded = YES;
    if (worker.context.presenter.presentationMode ==
            MFFlymeWindowPresentationModeFrozenHandoff) {
        resumedIfNeeded = [worker.context.presenter
            resumeClientSurfaceWithReason:
                @"fullscreen-preparation-cancelled"
                                  error:&resumeError];
    }
    target.transitionInFlight = NO;
    worker.context.transitionInFlight = NO;
    if ([self.fullscreenTargetBundleIdentifier isEqualToString:
            worker.context.bundleIdentifier]) {
        self.fullscreenTargetBundleIdentifier = nil;
    }
    NSDictionary<NSString *, id> *contract = nil;
    NSError *contractError = nil;
    BOOL stableLightweight = resumedIfNeeded &&
        [self validateFloatingContractForWorker:worker
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&contract
                            error:&contractError];
    [worker recordReportEvent:@"fullscreen-preparation-rolled-back"
                      details:@{
        @"reason": reason ?: @"unknown",
        @"mountedPresentationPreserved": @(stableLightweight),
        @"resumedIfNeeded": @(resumedIfNeeded),
        @"resumeError": resumeError.localizedDescription ?: @"",
        @"stableLightweight": @(stableLightweight),
        @"contractError": contractError.localizedDescription ?: @"",
        @"contract": contract ?: @{},
        @"failClosed": @(!stableLightweight)
    }
                     terminal:NO];
    if (!stableLightweight) {
        [self requestCloseWorker:worker
                          reason:@"fullscreen-cancel-contract-failed"];
    }
    [self finishRouterTransitionForBundleIdentifier:
        worker.context.bundleIdentifier reason:reason];
}

- (BOOL)workerDidCommitFloatingPresentation:(MFSmallWindowService *)worker {
    if (!self.routerMode || worker == nil) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:
            worker.context.bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        self.workersByBundle[record.bundleIdentifier] != worker) {
        [worker closeActiveWindowWithReason:@"registry-context-mismatch"];
        return NO;
    }
    MFSmallWindowSessionPresentation committedPresentation =
        worker.context.pendingInitialPresentation ==
            MFSmallWindowInitialPresentationMini ?
                MFSmallWindowSessionPresentationMini :
                MFSmallWindowSessionPresentationLightweight;
    if (![self synchronizeRecordForWorker:worker
                              presentation:committedPresentation]) {
        [worker recordReportEvent:@"session-registry-floating-commit-rejected"
                          details:@{
            @"bundleIdentifier": record.bundleIdentifier,
            @"reason": @"capacity-or-identity-invariant"
        }
                         terminal:NO];
        [worker closeActiveWindowWithReason:
            @"registry-floating-commit-rejected"];
        return NO;
    }
    [self.retainedBackgroundTasks removeObjectForKey:record.bundleIdentifier];
    NSError *zOrderError = nil;
    if (committedPresentation == MFSmallWindowSessionPresentationLightweight &&
        ![worker.context.presenter bringPresentationToFrontWithError:
            &zOrderError]) {
        [worker recordReportEvent:@"new-session-z-order-focus-failed"
                          details:@{
            @"error": zOrderError.localizedDescription ?: @""
        }
                         terminal:NO];
        [worker closeActiveWindowWithReason:@"registry-focus-commit-failed"];
        return NO;
    }
    record.workspaceFullRetained = NO;
    if ([self.fullscreenTargetBundleIdentifier isEqualToString:
            record.bundleIdentifier]) {
        self.fullscreenTargetBundleIdentifier = nil;
    }
    record.transitionInFlight = NO;
    worker.context.transitionInFlight = NO;
    NSError *focusError = nil;
    if (committedPresentation == MFSmallWindowSessionPresentationLightweight &&
        ![self.sessionRegistry markRecordFocused:record
                                           atDate:[NSDate date]
                                            error:&focusError]) {
        NSLog(@"[MeiFlow] small-window router stage=focus-commit-failed bundle=%@ error=%@",
              record.bundleIdentifier, focusError);
        [worker closeActiveWindowWithReason:@"registry-focus-commit-failed"];
        return NO;
    }
    NSDictionary<NSString *, id> *stableContract = nil;
    NSError *stableContractError = nil;
    if (![self validateFloatingContractForWorker:worker
            expectedPresentation:committedPresentation
                 requireSettled:YES
                     diagnostics:&stableContract
                            error:&stableContractError]) {
        [worker recordReportEvent:@"floating-stable-contract-rejected"
                          details:@{
            @"error": stableContractError.localizedDescription ?: @"",
            @"contract": stableContract ?: @{},
            @"failClosed": @YES
        }
                         terminal:NO];
        [worker closeActiveWindowWithReason:
            @"floating-stable-contract-rejected"];
        return NO;
    }
    [worker recordReportEvent:@"floating-stable-contract-committed"
                      details:@{
        @"presentation": MFSmallWindowPresentationName(committedPresentation),
        @"contract": stableContract ?: @{}
    }
                     terminal:NO];
    NSString *conversationIdentifier =
        worker.context.pendingNotificationConversationIdentifier;
    if (committedPresentation ==
            MFSmallWindowSessionPresentationLightweight &&
        conversationIdentifier.length > 0) {
        [self attemptNotificationConversationActivationForWorker:worker
                                                     opaqueHandle:
                conversationIdentifier
                                                        generation:
                worker.context.notificationConversationActivationGeneration
                                                           attempt:0];
    }
    worker.context.workspaceFullRetainedSession = nil;
    worker.context.pendingInitialPresentation =
        MFSmallWindowInitialPresentationLightweight;
    worker.context.pendingMiniAnchorSideValid = NO;
    [self finishRouterTransitionForBundleIdentifier:record.bundleIdentifier
                                             reason:@"floating-owner-committed"];
    return YES;
}

- (void)worker:(MFSmallWindowService *)worker
    didReachTerminalEvent:(NSString *)event {
    if (!self.routerMode || worker == nil || event.length == 0) {
        return;
    }
    NSString *bundleIdentifier = worker.context.bundleIdentifier;
    MFSmallWindowSessionRecord *record =
        [self.sessionRegistry recordForBundleIdentifier:bundleIdentifier];
    if (record == nil || record.sessionContext != worker.context ||
        self.workersByBundle[bundleIdentifier] != worker) {
        BOOL mappedWorkerIsExact =
            self.workersByBundle[bundleIdentifier] == worker;
        BOOL ownsRouterTransition = self.routerTransitionInFlight &&
            [self.routerTransitionBundleIdentifier isEqualToString:
                bundleIdentifier] && mappedWorkerIsExact;
        BOOL ownsReplacementVictim = self.routerTransitionInFlight &&
            [self.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier] && mappedWorkerIsExact;
        if (ownsRouterTransition || ownsReplacementVictim) {
            if (record != nil && mappedWorkerIsExact) {
                [self.sessionRegistry removeRecord:record error:nil];
            }
            [self.workersByBundle removeObjectForKey:bundleIdentifier];
            if (ownsReplacementVictim) {
                self.pendingInteractiveReplacementBundleIdentifier = nil;
                NSString *replacementBundleIdentifier =
                    self.routerTransitionBundleIdentifier ?: @"";
                if (self.pendingOpenRequests.count > 0 &&
                    [self.pendingOpenRequests.firstObject[@"bundleIdentifier"]
                        isEqualToString:replacementBundleIdentifier]) {
                    [self.pendingOpenRequests removeObjectAtIndex:0];
                }
                [self finishRouterTransitionForBundleIdentifier:
                    replacementBundleIdentifier
                                                     reason:
                    @"replacement-victim-context-mismatch-failed-closed"];
            } else {
                [self finishRouterTransitionForBundleIdentifier:
                    bundleIdentifier
                                                     reason:
                    @"terminal-context-mismatch-failed-closed"];
            }
            return;
        }
        [self persistRootActiveSessionIndex];
        return;
    }
    BOOL keepaliveClosed = [event isEqualToString:@"closed-keepalive"] ||
        [event isEqualToString:@"closed-keepalive-owner-indeterminate"];
    BOOL presentationClosed = keepaliveClosed ||
        [event isEqualToString:@"closed"] ||
        [event isEqualToString:@"close-failed"] ||
        [event isEqualToString:
            @"closed-owner-indeterminate-failed-closed"];
    BOOL fullscreenCommitted =
        [event isEqualToString:@"fullscreen-handoff-completed"];
    BOOL indeterminateFullscreenPresentationGone = [event isEqualToString:
        @"fullscreen-handoff-indeterminate-failed-closed"] ||
        [event isEqualToString:
            @"floating-open-aborted-owner-indeterminate-failed-closed"] ||
        [event isEqualToString:@"home-underlay-owner-release-timeout"] ||
        [event isEqualToString:@"surface-owner-release-rejected"];
    BOOL replacementCloseFailed = [event isEqualToString:
        @"close-failed-presentation-retained"] &&
        [self.pendingInteractiveReplacementBundleIdentifier
            isEqualToString:bundleIdentifier];
    if (replacementCloseFailed) {
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        self.pendingInteractiveReplacementBundleIdentifier = nil;
        NSString *replacementBundleIdentifier =
            self.routerTransitionBundleIdentifier ?: @"";
        if (self.pendingOpenRequests.count > 0) {
            NSDictionary<NSString *, id> *queued =
                self.pendingOpenRequests.firstObject;
            if ([queued[@"bundleIdentifier"] isEqualToString:
                    replacementBundleIdentifier]) {
                [self.pendingOpenRequests removeObjectAtIndex:0];
            }
        }
        [worker recordReportEvent:@"interactive-replacement-aborted"
                          details:@{
            @"replacementBundleIdentifier": replacementBundleIdentifier,
            @"reason": @"victim-presentation-release-failed",
            @"victimPresentationRetained": @YES
        }
                         terminal:NO];
        [self finishRouterTransitionForBundleIdentifier:
            replacementBundleIdentifier.length > 0 ?
                replacementBundleIdentifier : bundleIdentifier
                                                 reason:
            @"interactive-replacement-close-failed"];
        return;
    }
    if ([event isEqualToString:@"close-failed-presentation-retained"]) {
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        if (self.routerTransitionInFlight &&
            [self.routerTransitionBundleIdentifier isEqualToString:
                bundleIdentifier]) {
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:event];
        } else {
            [self persistRootActiveSessionIndex];
        }
        return;
    }
    if (fullscreenCommitted) {
        NSError *error = nil;
        BOOL registryUpdated = [self.sessionRegistry updateRecord:record
            presentation:MFSmallWindowSessionPresentationNone
                   error:&error];
        if (registryUpdated) {
            record.workspaceFullRetained = YES;
        }
        record.coordinator = nil;
        record.presenter = nil;
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        // Workspace has exactly one visible Base owner.  Older fullscreen
        // records remain valid retained tasks, but they must leave the
        // presentation registry before this target can become the new Base.
        [self retireWorkspaceFullRecordsExceptBundleIdentifier:
                    bundleIdentifier
                                                     reason:
                    @"new-workspace-full-owner-committed"];
        NSDictionary<NSString *, id> *workspaceContract = nil;
        NSError *workspaceContractError = nil;
        BOOL workspaceStable = registryUpdated &&
            [self validateWorkspaceFullContractForWorker:worker
                                             diagnostics:&workspaceContract
                                                   error:&workspaceContractError];
        if (!workspaceStable) {
            NSLog(@"[MeiFlow] small-window router stage=workspace-full-contract-rejected bundle=%@ error=%@ contract=%@",
                  bundleIdentifier,
                  workspaceContractError ?: error,
                  workspaceContract ?: @{});
            [self retireWorkspaceFullRecordToBackgroundTask:record
                                                     reason:
                @"workspace-full-contract-rejected"];
            [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                     reason:
                @"workspace-full-contract-rejected"];
            return;
        }
        if ([self.fullscreenTargetBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.fullscreenTargetBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:bundleIdentifier
                                                 reason:event];
        return;
    }
    BOOL ownsPreparedFullscreen =
        [self.fullscreenTargetBundleIdentifier isEqualToString:bundleIdentifier];
    if (ownsPreparedFullscreen && !fullscreenCommitted) {
        self.fullscreenTargetBundleIdentifier = nil;
    }
    if (presentationClosed || indeterminateFullscreenPresentationGone) {
        if (keepaliveClosed || indeterminateFullscreenPresentationGone) {
            id<MFHostedSceneSession> retained =
                worker.context.workspaceFullRetainedSession ?:
                worker.retainedBackgroundTasks[bundleIdentifier];
            NSString *retainedSceneToken = MFSmallWindowObjectToken(
                [retained respondsToSelector:@selector(sceneObject)] ?
                    retained.sceneObject : nil);
            NSString *retainedHandleToken = MFSmallWindowObjectToken(
                [retained respondsToSelector:@selector(sceneHandleObject)] ?
                    retained.sceneHandleObject : nil);
            NSString *retainedProcessToken =
                MFSmallWindowSessionProcessToken(retained);
            BOOL exactRetainedTask = retained != nil &&
                [retained.bundleIdentifier isEqualToString:bundleIdentifier] &&
                record.sceneToken.length > 0 &&
                record.handleToken.length > 0 &&
                record.processToken.length > 0 &&
                [record.sceneToken isEqualToString:retainedSceneToken] &&
                [record.handleToken isEqualToString:retainedHandleToken] &&
                [record.processToken isEqualToString:retainedProcessToken];
            if (exactRetainedTask) {
                self.retainedBackgroundTasks[bundleIdentifier] = retained;
            }
        }
        NSError *removeError = nil;
        [self.sessionRegistry removeRecord:record error:&removeError];
        [self.workersByBundle removeObjectForKey:bundleIdentifier];
        worker.context.workspaceFullRetainedSession = nil;
        worker.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        [worker.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        worker.context.transitionInFlight = NO;
        if ([self.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:
            self.routerTransitionBundleIdentifier ?: bundleIdentifier
                                                 reason:event];
        return;
    }
    if (record.isTransitionInFlight) {
        record.transitionInFlight = NO;
        worker.context.transitionInFlight = NO;
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            record.workspaceFullRetained) {
            NSDictionary<NSString *, id> *workspaceContract = nil;
            NSError *workspaceContractError = nil;
            BOOL workspaceStable =
                [self validateWorkspaceFullContractForWorker:worker
                                                 diagnostics:&workspaceContract
                                                       error:&workspaceContractError];
            if (!workspaceStable) {
                NSLog(@"[MeiFlow] small-window router stage=terminal-workspace-full-contract-rejected bundle=%@ event=%@ error=%@ contract=%@",
                      bundleIdentifier, event,
                      workspaceContractError, workspaceContract ?: @{});
                [self retireWorkspaceFullRecordToBackgroundTask:record
                                                         reason:
                    @"terminal-workspace-full-contract-rejected"];
            }
            [self finishRouterTransitionForBundleIdentifier:
                self.routerTransitionBundleIdentifier ?: bundleIdentifier
                                                     reason:event];
            return;
        }
        // Failed initial opens and failed interactive replacements must not
        // leave a half-admitted record or retry a destructive transition.
        if (record.presentation == MFSmallWindowSessionPresentationNone &&
            worker.context.coordinator == nil &&
            !record.workspaceFullRetained) {
            NSError *removeError = nil;
            [self.sessionRegistry removeRecord:record error:&removeError];
            [self.workersByBundle removeObjectForKey:bundleIdentifier];
        }
        if ([self.pendingInteractiveReplacementBundleIdentifier
                isEqualToString:bundleIdentifier]) {
            self.pendingInteractiveReplacementBundleIdentifier = nil;
        }
        [self finishRouterTransitionForBundleIdentifier:
            self.routerTransitionBundleIdentifier ?: bundleIdentifier
                                                 reason:event];
        return;
    }
    [self persistRootActiveSessionIndex];
}

- (void)performOpenBundleIdentifier:(NSString *)bundleIdentifier
                         fromSource:(MFSmallWindowRequestSource)source {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self performOpenBundleIdentifier:bundleIdentifier fromSource:source];
        });
        return;
    }
    if (self.routerMode || bundleIdentifier.length == 0 ||
        ![self.context matchesBundleIdentifier:bundleIdentifier]) {
        NSLog(@"[MeiFlow] small-window worker stage=bundle-context-rejected requested=%@ context=%@",
              bundleIdentifier ?: @"", self.context.bundleIdentifier ?: @"");
        return;
    }
    if (!MFSmallWindowPreferenceBool(@"SmallWindowEnabled", YES)) {
        [self beginReportForBundleIdentifier:bundleIdentifier source:source];
        [self recordReportEvent:@"rejected-disabled" details:nil terminal:YES];
        return;
    }
    if (self.context.ownerResolutionInFlight) {
        [self recordReportEvent:@"open-owner-resolution-coalesced-or-rejected"
                        details:@{
            @"activeGeneration": @(self.context.ownerResolutionGeneration),
            @"requestedBundleIdentifier": bundleIdentifier,
            @"reason": @"single-owner-resolution-in-flight"
        }
                       terminal:NO];
        return;
    }
    if (self.context.openTransaction.isInFlight) {
        MFSmallWindowOpenBeginDisposition disposition =
            [self.context.openTransaction
                beginWithBundleIdentifier:bundleIdentifier
                  expectedSceneIdentifier:
                    self.context.openTransaction.expectedSceneIdentifier
                       expectedSceneToken:
                    self.context.openTransaction.expectedSceneToken
                      expectedHandleToken:
                    self.context.openTransaction.expectedHandleToken
               expectedClientProcessToken:
                    self.context.openTransaction.expectedClientProcessToken
                                   atDate:[NSDate date]
                                  timeout:22.0];
        [self recordReportEvent:@"open-request-coalesced-or-rejected"
                        details:@{
            @"disposition":
                MFSmallWindowOpenBeginDispositionName(disposition),
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"generationReplaced": @NO
        }
                       terminal:NO];
        return;
    }
    if (self.context.coordinator != nil &&
        self.context.coordinator.state != MFSmallWindowStateClosed) {
        // A worker never arbitrates an already-visible presentation.  Mini
        // restore, Edge restore, role exchange, and same-App focus all belong
        // to the root Registry transaction; a late direct worker call must be
        // rejected rather than mutating UIKit ahead of Registry state.
        [self recordReportEvent:@"worker-direct-active-open-rejected"
                        details:@{
            @"source": MFSmallWindowRequestSourceName(source),
            @"state": MFSmallWindowStateName(
                self.context.coordinator.state),
            @"requiresRootRouterTransaction": @YES
        }
                       terminal:NO];
        return;
    }

    [self beginReportForBundleIdentifier:bundleIdentifier source:source];
    self.context.ownerResolutionGeneration += 1;
    self.context.ownerResolutionInFlight = YES;
    self.context.ownerResolutionLastFrontmostState =
        MFFrontmostApplicationResolutionStateUnresolved;
    self.context.ownerResolutionLastFrontmostBundleIdentifier = @"";
    self.context.ownerResolutionStableFrontmostSampleCount = 0;
    [self resolveOpenOwnerForBundleIdentifier:bundleIdentifier
                                   fromSource:source
                                   generation:self.context.ownerResolutionGeneration
                                      attempt:0];
}

- (void)resolveOpenOwnerForBundleIdentifier:(NSString *)bundleIdentifier
                                  fromSource:(MFSmallWindowRequestSource)source
                                  generation:(NSUInteger)generation
                                     attempt:(NSUInteger)attempt {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self resolveOpenOwnerForBundleIdentifier:bundleIdentifier
                                           fromSource:source
                                           generation:generation
                                              attempt:attempt];
        });
        return;
    }
    if (!self.context.ownerResolutionInFlight ||
        self.context.ownerResolutionGeneration != generation) {
        return;
    }
    if (bundleIdentifier.length == 0 || self.context.coordinator != nil ||
        self.context.activeReport == nil) {
        self.context.ownerResolutionInFlight = NO;
        return;
    }

    NSString *frontmostBundleIdentifier = @"";
    NSDictionary<NSString *, id> *frontmostDetails = nil;
    MFFrontmostApplicationResolutionState frontmostState =
        MFResolveFrontmostApplication(
            &frontmostBundleIdentifier,
            &frontmostDetails
        );
    frontmostBundleIdentifier = frontmostBundleIdentifier ?: @"";

    id targetScene = nil;
    id targetHandle = nil;
    id targetClientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL uniqueIdentity = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &targetScene,
        &targetHandle,
        &targetClientProcess,
        &identity
    );
    identity = identity ?: @{};
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(targetScene) ?: @{};
    MFSmallWindowService *root = self.routerMode ? self : self.router;
    id<MFHostedSceneSession> retainedSession =
        root.retainedBackgroundTasks[bundleIdentifier];
    id retainedScene = [retainedSession respondsToSelector:
        @selector(sceneObject)] ? retainedSession.sceneObject : nil;
    id retainedHandle = [retainedSession respondsToSelector:
        @selector(sceneHandleObject)] ? retainedSession.sceneHandleObject : nil;
    NSString *retainedProcessToken =
        MFSmallWindowSessionProcessToken(retainedSession);
    NSString *targetProcessToken =
        MFSmallWindowObjectToken(targetClientProcess);
    BOOL exactRetainedBackgroundTask = retainedSession != nil &&
        [retainedSession.bundleIdentifier isEqualToString:bundleIdentifier] &&
        uniqueIdentity && retainedScene == targetScene &&
        retainedHandle == targetHandle && retainedProcessToken.length > 0 &&
        [retainedProcessToken isEqualToString:targetProcessToken];

    BOOL sameFrontmostSample =
        self.context.ownerResolutionLastFrontmostState == frontmostState &&
        [self.context.ownerResolutionLastFrontmostBundleIdentifier
            isEqualToString:frontmostBundleIdentifier];
    self.context.ownerResolutionStableFrontmostSampleCount = sameFrontmostSample ?
        self.context.ownerResolutionStableFrontmostSampleCount + 1 : 1;
    self.context.ownerResolutionLastFrontmostState = frontmostState;
    self.context.ownerResolutionLastFrontmostBundleIdentifier =
        frontmostBundleIdentifier;

    MFApplicationSceneHandlesResolutionState handlesState =
        (MFApplicationSceneHandlesResolutionState)
            [identity[@"handlesResolutionStateValue"] unsignedIntegerValue];
    BOOL noOwnerGetterException =
        ![identity[@"exceptionName"] isKindOfClass:NSString.class] ||
        [identity[@"exceptionName"] length] == 0;
    BOOL exactNilGetterSample = handlesState ==
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil &&
        [identity[@"managerContractComplete"] boolValue] &&
        [identity[@"managerGetterInvoked"] boolValue] &&
        [identity[@"managerClassMatches"] boolValue] &&
        [identity[@"handlesContractComplete"] boolValue] &&
        [identity[@"handlesGetterInvoked"] boolValue] &&
        [identity[@"handlesReturnedNil"] boolValue] &&
        noOwnerGetterException;
    BOOL frontmostResolved = frontmostState !=
        MFFrontmostApplicationResolutionStateUnresolved;
    BOOL frontmostIsTarget = frontmostState ==
            MFFrontmostApplicationResolutionStateApplication &&
        [frontmostBundleIdentifier isEqualToString:bundleIdentifier];

    NSMutableDictionary<NSString *, id> *resolutionDetails =
        [@{
            @"attempt": @(attempt),
            @"maximumRetries":
                @(MFSmallWindowMaximumOwnerResolutionRetries),
            @"frontmostResolution": frontmostDetails ?: @{},
            @"frontmostResolutionState":
                MFFrontmostApplicationResolutionStateName(frontmostState),
            @"frontmostBundleIdentifier": frontmostBundleIdentifier,
            @"frontmostStableSampleCount":
                @(self.context.ownerResolutionStableFrontmostSampleCount),
            @"targetIdentity": identity,
            @"targetLifecycle": lifecycle,
            @"handlesResolutionState":
                MFApplicationSceneHandlesResolutionStateName(handlesState),
            @"exactNilGetterSample": @(exactNilGetterSample),
            @"uniqueIdentityComplete": @(uniqueIdentity),
            @"exactRetainedBackgroundTask": @(
                exactRetainedBackgroundTask),
            @"floatingPresenterCreated": @NO,
            @"openTransactionStarted": @NO,
            @"callsSceneEntityInitializer": @NO,
            @"callsFrontBoardSceneFactory": @NO
        } mutableCopy];

    MFSmallWindowOwnerResolutionDisposition earlyDisposition =
        MFSmallWindowClassifyOwnerResolution(
            frontmostState,
            frontmostIsTarget,
            handlesState,
            exactNilGetterSample,
            attempt,
            MFSmallWindowMaximumOwnerResolutionRetries,
            self.context.ownerResolutionStableFrontmostSampleCount,
            NO,
            0,
            NO,
            NO
        );
    if (earlyDisposition ==
            MFSmallWindowOwnerResolutionDispositionRetry) {
        resolutionDetails[@"retryDelaySeconds"] =
            @(MFSmallWindowOwnerResolutionRetryInterval);
        resolutionDetails[@"reason"] =
            @"exact-owner-getter-succeeded-with-transient-nil";
        [self recordReportEvent:@"open-owner-resolution-retry-scheduled"
                        details:[resolutionDetails copy]
                       terminal:NO];
        dispatch_after(dispatch_time(
            DISPATCH_TIME_NOW,
            (int64_t)(MFSmallWindowOwnerResolutionRetryInterval *
                NSEC_PER_SEC)
        ), dispatch_get_main_queue(), ^{
            [self resolveOpenOwnerForBundleIdentifier:bundleIdentifier
                                           fromSource:source
                                           generation:generation
                                              attempt:attempt + 1];
        });
        return;
    }

    BOOL handlesEnumerable = handlesState ==
        MFApplicationSceneHandlesResolutionStateEnumerable;
    BOOL enumerationComplete = handlesEnumerable &&
        [identity[@"enumerationStarted"] boolValue] &&
        [identity[@"enumerationCompleted"] boolValue] &&
        [identity[@"handleContractFailureCount"] unsignedIntegerValue] == 0 &&
        noOwnerGetterException;
    NSUInteger targetHandleCount =
        [identity[@"targetHandleCount"] unsignedIntegerValue];
    BOOL targetSceneAuthoritativelyAbsent = enumerationComplete &&
        targetHandleCount == 0;
    BOOL lifecycleComplete = uniqueIdentity &&
        [lifecycle[@"evidenceComplete"] boolValue];
    BOOL targetSceneForeground = lifecycleComplete &&
        [lifecycle[@"foreground"] boolValue] &&
        ![lifecycle[@"backgrounded"] boolValue] &&
        [lifecycle[@"contentState"] integerValue] == 2;
    BOOL targetSceneSafelyNotForeground = lifecycleComplete &&
        [lifecycle[@"workspaceFullReleased"] boolValue];
    MFSmallWindowOwnerResolutionDisposition ownerDisposition =
        MFSmallWindowClassifyOwnerResolution(
            frontmostState,
            frontmostIsTarget,
            handlesState,
            exactNilGetterSample,
            attempt,
            MFSmallWindowMaximumOwnerResolutionRetries,
            self.context.ownerResolutionStableFrontmostSampleCount,
            enumerationComplete,
            targetHandleCount,
            targetSceneForeground,
            targetSceneSafelyNotForeground
        );
    BOOL providerResolutionPending = ownerDisposition ==
        MFSmallWindowOwnerResolutionDispositionProviderPending;
    BOOL targetFullscreenOwner = ownerDisposition ==
        MFSmallWindowOwnerResolutionDispositionWorkspaceFull &&
        !exactRetainedBackgroundTask;
    BOOL safeOrdinaryOwner =
        exactRetainedBackgroundTask ||
        ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionProviderPending ||
        ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionSceneAbsent ||
        ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionExistingNotForeground;
    resolutionDetails[@"ownerDispositionValue"] = @(ownerDisposition);

    NSString *rejectionReason = @"";
    if (!frontmostResolved) {
        rejectionReason = @"frontmost-owner-unresolved";
    } else if (handlesState ==
            MFApplicationSceneHandlesResolutionStateUnavailable) {
        rejectionReason = @"external-handles-contract-unavailable";
    } else if (handlesState ==
            MFApplicationSceneHandlesResolutionStateGetterSucceededNil &&
            !exactNilGetterSample) {
        rejectionReason = @"external-handles-nil-without-exact-contract";
    } else if (exactNilGetterSample && !providerResolutionPending) {
        rejectionReason = frontmostIsTarget ?
            @"target-frontmost-with-unresolved-scene-owner" :
            @"owner-state-did-not-stabilize-after-bounded-retry";
    } else if (handlesEnumerable && !enumerationComplete) {
        rejectionReason = @"external-handles-enumeration-incomplete";
    } else if (targetHandleCount > 1) {
        rejectionReason = @"multiple-target-scene-handles";
    } else if (ownerDisposition ==
            MFSmallWindowOwnerResolutionDispositionReject) {
        rejectionReason = @"workspace-owner-state-not-authoritative";
    }

    resolutionDetails[@"providerResolutionPending"] =
        @(providerResolutionPending);
    resolutionDetails[@"targetSceneAuthoritativelyAbsent"] =
        @(targetSceneAuthoritativelyAbsent);
    resolutionDetails[@"targetSceneForeground"] =
        @(targetSceneForeground);
    resolutionDetails[@"targetSceneSafelyNotForeground"] =
        @(targetSceneSafelyNotForeground);
    resolutionDetails[@"targetFullscreenOwner"] =
        @(targetFullscreenOwner);
    resolutionDetails[@"safeOrdinaryOwner"] = @(safeOrdinaryOwner);

    if (rejectionReason.length > 0) {
        self.context.ownerResolutionInFlight = NO;
        resolutionDetails[@"reason"] = rejectionReason;
        resolutionDetails[@"ownerDecision"] = @"fail-closed";
        [self recordReportEvent:@"open-owner-classification-rejected"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    NSString *sceneIdentifier = uniqueIdentity &&
        [identity[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            identity[@"sceneIdentifier"] : @"";
    NSString *sceneToken = uniqueIdentity ?
        MFSmallWindowObjectToken(targetScene) : @"";
    NSString *handleToken = uniqueIdentity ?
        MFSmallWindowObjectToken(targetHandle) : @"";
    NSString *clientProcessToken = uniqueIdentity ?
        MFSmallWindowObjectToken(targetClientProcess) : @"";
    MFSmallWindowOpenBeginDisposition disposition =
        [self.context.openTransaction
            beginWithBundleIdentifier:bundleIdentifier
              expectedSceneIdentifier:sceneIdentifier
                   expectedSceneToken:sceneToken
                  expectedHandleToken:handleToken
           expectedClientProcessToken:clientProcessToken
                               atDate:[NSDate date]
                              timeout:22.0];
    resolutionDetails[@"openBeginDisposition"] =
        MFSmallWindowOpenBeginDispositionName(disposition);
    if (disposition != MFSmallWindowOpenBeginDispositionStarted) {
        self.context.ownerResolutionInFlight = NO;
        resolutionDetails[@"reason"] = @"open-transaction-rejected";
        resolutionDetails[@"ownerDecision"] = @"fail-closed";
        [self recordReportEvent:@"open-transaction-rejected"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    self.context.activeRequestStartedFromTargetFullscreen = targetFullscreenOwner;
    self.context.activeRequestWorkspaceSourceBundleIdentifier =
        frontmostState == MFFrontmostApplicationResolutionStateApplication ?
            frontmostBundleIdentifier : @"";
    BOOL exactHotSceneTransfer = targetFullscreenOwner ||
        exactRetainedBackgroundTask;
    self.context.expectedDemotionScene = exactHotSceneTransfer ?
        targetScene : nil;
    self.context.expectedDemotionHandle = exactHotSceneTransfer ?
        targetHandle : nil;
    self.context.expectedDemotionClientProcess = exactHotSceneTransfer ?
        targetClientProcess : nil;

    MFSmallWindowUnderlayPolicy underlayPolicy =
        frontmostState == MFFrontmostApplicationResolutionStateHome ||
        targetFullscreenOwner || exactRetainedBackgroundTask ?
        MFSmallWindowUnderlayPolicyHome :
        MFSmallWindowUnderlayPolicyPreserveCurrentApp;
    self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
        targetFullscreenOwner ? MFSmallWindowSurfaceOwnerWorkspaceFull :
            MFSmallWindowSurfaceOwnerNone,
        underlayPolicy
    );
    self.context.surfaceLeaseBundleIdentifier = bundleIdentifier;
    self.context.surfaceLeaseGeneration += 1;
    BOOL leasePrepared = MFSmallWindowSurfaceLeaseBeginTransfer(
        [self.context surfaceLeasePointer],
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        underlayPolicy,
        self.context.surfaceLeaseGeneration
    );
    if (!leasePrepared) {
        self.context.ownerResolutionInFlight = NO;
        [self finishOpenTransactionWithFailureReason:
            @"floating-surface-lease-prepare-failed"];
        resolutionDetails[@"reason"] =
            @"floating-surface-lease-prepare-failed";
        resolutionDetails[@"surfaceLease"] =
            MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
        [self recordReportEvent:@"floating-surface-lease-prepare-failed"
                        details:[resolutionDetails copy]
                       terminal:YES];
        return;
    }

    self.context.ownerResolutionInFlight = NO;
    NSString *ownerDecision = targetFullscreenOwner ? @"workspace-full" :
        (exactRetainedBackgroundTask ? @"retained-background-exact" :
        (providerResolutionPending ?
            @"provider-owner-resolution-pending" :
            (targetSceneAuthoritativelyAbsent ? @"scene-absent" :
                @"existing-not-foreground")));
    resolutionDetails[@"ownerDecision"] = ownerDecision;
    resolutionDetails[@"ownerDecisionReason"] = targetFullscreenOwner ?
        @"same-target-workspace-owner-will-transfer-exact-scene" :
        (exactRetainedBackgroundTask ?
            @"router-retained-exact-session-will-restore-without-home-owner-poll" :
        (providerResolutionPending ?
            @"exact-owner-getter-nil-stable-provider-will-arbitrate-handle" :
            (targetSceneAuthoritativelyAbsent ?
                @"complete-enumeration-proved-no-target-handle" :
                @"unique-target-scene-is-safely-not-foreground")));
    resolutionDetails[@"openTransactionStarted"] = @YES;
    resolutionDetails[@"surfaceLease"] =
        MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier);
    [self recordReportEvent:@"open-owner-classified"
                    details:[resolutionDetails copy]
                   terminal:NO];

    if (exactRetainedBackgroundTask) {
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStatePreparingPresenter
                                    atDate:[NSDate date]];
        [self continueOpeningBundleIdentifier:bundleIdentifier
                                   fromSource:source
                              exactSceneOnly:YES];
        return;
    }

    if (targetFullscreenOwner) {
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingWorkspaceRelease
                                    atDate:[NSDate date]];
        [self beginHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier
                                               fromSource:source];
        return;
    }
    [self.context.openTransaction advanceToState:
        MFSmallWindowOpenTransactionStatePreparingPresenter
                                atDate:[NSDate date]];
    [self continueOpeningBundleIdentifier:bundleIdentifier
                               fromSource:source
                          exactSceneOnly:NO];
}

- (void)beginHomeUnderlayDemotionForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source {
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL identityComplete = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity
    );
    if (!identityComplete) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [self finishOpenTransactionWithFailureReason:
            @"fullscreen-to-small-identity-rejected"];
        [self recordReportEvent:@"fullscreen-to-small-identity-rejected"
                        details:@{
            @"identity": identity ?: @{},
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"homeRequestIssued": @NO
        }
                       terminal:YES];
        return;
    }
    self.context.expectedDemotionScene = scene;
    self.context.expectedDemotionHandle = handle;
    self.context.expectedDemotionClientProcess = clientProcess;
    self.context.homeUnderlayGeneration += 1;
    NSUInteger generation = self.context.homeUnderlayGeneration;
    [self recordReportEvent:@"fullscreen-to-small-home-underlay-prepared"
                    details:@{
        @"identity": identity ?: @{},
        @"lifecycleBeforeHome":
            MFApplicationSceneLifecycleSnapshot(scene),
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
        @"homeIsOwnerEvidence": @NO,
        @"coldCreateAllowed": @NO,
        @"processLaunchAllowed": @NO,
        @"updateSceneTransactionAllowed": @NO
    }
                   terminal:NO];

    __weak typeof(self) weakSelf = self;
    NSDictionary<NSString *, id> *homeDetails = nil;
    BOOL issued = MFReturnToHomeScreenWithCompletion(^{
        dispatch_async(dispatch_get_main_queue(), ^{
            __strong typeof(weakSelf) self = weakSelf;
            if (self == nil || self.context.homeUnderlayGeneration != generation ||
                self.context.coordinator != nil) {
                return;
            }
            [self recordReportEvent:@"home-underlay-completion-returned"
                            details:@{
                @"completionIsOwnerEvidence": @NO,
                @"frontmostBundleIdentifier":
                    MFFrontmostApplicationBundleIdentifier() ?: @""
            }
                           terminal:NO];
        });
    }, &homeDetails);
    if (issued) {
        [self recordReportEvent:@"home-underlay-request-issued"
                        details:@{
            @"home": homeDetails ?: @{},
            @"homeIsOwnerEvidence": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
        [self pollHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier
                                              fromSource:source
                                              generation:generation
                                               pollIndex:0
                                      consecutiveSamples:0];
    } else {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        self.context.homeUnderlayGeneration += 1;
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        [self finishOpenTransactionWithFailureReason:
            @"home-underlay-request-rejected"];
        [self recordReportEvent:@"home-underlay-request-rejected"
                        details:@{
            @"home": homeDetails ?: @{},
            @"homeIsOwnerEvidence": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:YES];
    }
}

- (void)pollHomeUnderlayDemotionForBundleIdentifier:
        (NSString *)bundleIdentifier
                                          fromSource:
        (MFSmallWindowRequestSource)source
                                          generation:(NSUInteger)generation
                                           pollIndex:(NSUInteger)pollIndex
                                  consecutiveSamples:
        (NSUInteger)consecutiveSamples {
    if (self.context.homeUnderlayGeneration != generation || self.context.coordinator != nil ||
        self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhasePrepared) {
        return;
    }
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier,
        &scene,
        &handle,
        &clientProcess,
        &identity
    );
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene);
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier();
    BOOL exactIdentity = unique && scene == self.context.expectedDemotionScene &&
        handle == self.context.expectedDemotionHandle &&
        clientProcess == self.context.expectedDemotionClientProcess;
    BOOL frontmostReleased = ![frontmost isEqualToString:bundleIdentifier];
    BOOL releaseCandidate = exactIdentity && frontmostReleased &&
        [lifecycle[@"workspaceFullReleased"] boolValue];
    NSUInteger nextConsecutiveSamples = releaseCandidate ?
        consecutiveSamples + 1 : 0;
    NSDictionary<NSString *, id> *sample = @{
        @"pollIndex": @(pollIndex),
        @"identity": identity ?: @{},
        @"lifecycle": lifecycle ?: @{},
        @"frontmostBundleIdentifier": frontmost ?: @"",
        @"exactIdentity": @(exactIdentity),
        @"frontmostReleased": @(frontmostReleased),
        @"releaseCandidate": @(releaseCandidate),
        @"consecutiveSamples": @(nextConsecutiveSamples),
        @"homeCompletionIsOwnerEvidence": @NO
    };
    if (pollIndex == 0 || pollIndex % 10 == 0 || releaseCandidate) {
        [self recordReportEvent:@"home-underlay-owner-release-observation"
                        details:sample
                       terminal:NO];
    }
    if (nextConsecutiveSamples >= 2) {
        BOOL released = MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        if (!released) {
            [self finishOpenTransactionWithFailureReason:
                @"surface-owner-release-rejected"];
            [self recordReportEvent:@"surface-owner-release-rejected"
                            details:@{
                @"sample": sample,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
            }
                           terminal:YES];
            return;
        }
        self.context.activeRequestWorkspaceSourceBundleIdentifier = frontmost ?: @"";
        [self recordReportEvent:@"workspace-full-owner-released-for-floating"
                        details:@{
            @"sample": sample,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"underlay": @"home",
            @"sameTaskRequired": @YES
        }
                       terminal:NO];
        [self.context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStatePreparingPresenter
                                    atDate:[NSDate date]];
        [self continueOpeningBundleIdentifier:bundleIdentifier
                                   fromSource:source
                              exactSceneOnly:YES];
        return;
    }
    if (pollIndex + 1 >= 100) {
        // A Home request may already have released the Workspace surface.  Do
        // not resurrect an unobserved WorkspaceFull owner in the model.
        MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        self.context.homeUnderlayGeneration += 1;
        [self finishOpenTransactionWithFailureReason:
            @"home-underlay-owner-release-timeout"];
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        [self restoreFullscreenAfterFloatingOpenFailureForBundleIdentifier:
            bundleIdentifier
                                                               reason:
            @"home-underlay-owner-release-timeout"
                                                           completion:
            ^(NSDictionary<NSString *,id> *result) {
            [self recordReportEvent:@"home-underlay-owner-release-timeout"
                            details:@{
                @"timeoutSeconds": @5.0,
                @"lastSample": sample,
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"floatingPresenterCreated": @NO,
                @"rollbackFullscreen": result ?: @{}
            }
                           terminal:YES];
        }];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self pollHomeUnderlayDemotionForBundleIdentifier:bundleIdentifier
                                              fromSource:source
                                              generation:generation
                                               pollIndex:pollIndex + 1
                                      consecutiveSamples:nextConsecutiveSamples];
    });
}

- (void)continueOpeningBundleIdentifier:(NSString *)bundleIdentifier
                              fromSource:(MFSmallWindowRequestSource)source
                         exactSceneOnly:(BOOL)exactSceneOnly {
    // Latch the owner-preservation policy before any precondition can fail.
    // Otherwise an exact WorkspaceFull -> floating attempt rejected at this
    // first gate would incorrectly fall into the cold/destructive abort path.
    self.context.activeOpenUsesExactExistingScene = exactSceneOnly;
    if (bundleIdentifier.length == 0 || self.context.coordinator != nil ||
        self.context.openTransaction.state !=
            MFSmallWindowOpenTransactionStatePreparingPresenter ||
        self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseSourceReleased ||
        self.context.surfaceLease.targetOwner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating) {
        NSDictionary<NSString *, id> *failureDetails = @{
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"exactSceneOnly": @(exactSceneOnly),
            @"openTransaction": [self.context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        };
        [self finishOpenTransactionWithFailureReason:
            @"floating-open-precondition-failed"];
        [self abortFloatingOpenForCoordinator:self.context.coordinator
                             bundleIdentifier:bundleIdentifier ?: @""
                                        reason:
            @"floating-open-precondition-failed"
                                       details:failureDetails
                             restoreFullscreen:
            self.context.activeOpenUsesExactExistingScene];
        return;
    }
    self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
    if (exactSceneOnly) {
        [self hideStartupCover];
        self.context.startupRepresentationMetadata = @{
            @"available": @NO,
            @"route": @"not-used-for-exact-hot-scene-transfer",
            @"reason": @"same-running-app-must-not-show-cold-launch-screen"
        };
        [self recordReportEvent:@"startup-representation-skipped-for-hot-transfer"
                        details:@{
            @"representation": self.context.startupRepresentationMetadata,
            @"homeRemainsVisibleUntilFirstClientLayer": @YES
        }
                       terminal:NO];
    } else {
        [self showStartupCoverForBundleIdentifier:bundleIdentifier];
        [self recordReportEvent:(self.context.startupCoverWindow == nil ?
             @"startup-representation-unavailable" :
             @"startup-representation-shown")
                        details:@{
            @"representation": self.context.startupRepresentationMetadata ?: @{}
        }
                       terminal:NO];
    }

    MFFlymeWindowShellPresenter *presenter = [MFFlymeWindowShellPresenter new];
    [presenter setSystemSwitcherVisuallyOccluded:
        self.router.switcherVisualOcclusionActive
                                          reason:@"presenter-created"];
    presenter.defersInitialRevealUntilClientLayer = YES;
    id<MFSceneSessionProviding> openingProvider = self.sessionProvider;
    if (exactSceneOnly) {
        MFExactExistingSceneSessionAdapter *adapter =
            [MFExactExistingSceneSessionAdapter new];
        adapter.provider = self.sessionProvider;
        adapter.expectedScene = self.context.expectedDemotionScene;
        adapter.expectedHandle = self.context.expectedDemotionHandle;
        adapter.expectedClientProcess = self.context.expectedDemotionClientProcess;
        openingProvider = adapter;
    }
    MFSmallWindowCoordinator *coordinator = [[MFSmallWindowCoordinator alloc]
        initWithSessionProvider:openingProvider presenter:presenter];
    self.context.presenter = presenter;
    self.context.coordinator = coordinator;
    self.context.activeHostRevealed = NO;
    // The launcher is a system-global entry and remains available while a
    // stable floating session exists. Backend owner transitions never suppress
    // Launcher App-intent capture; the root router queues the latest selection.
    [self.launcherController setHiddenForActiveWindow:NO];

    MFSmallWindowSessionContext *callbackContext = self.context;
    callbackContext.callbackGeneration += 1;
    NSUInteger callbackGeneration = callbackContext.callbackGeneration;
    MFSmallWindowSessionRecord *callbackRecord =
        [self.router.sessionRegistry recordForBundleIdentifier:
            callbackContext.bundleIdentifier];
    if (callbackRecord.sessionContext == callbackContext) {
        callbackRecord.operationGeneration = callbackGeneration;
    }
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowSessionContext *weakCallbackContext = callbackContext;
    __weak MFSmallWindowCoordinator *weakCallbackCoordinator = coordinator;
    presenter.minimizeRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self minimizeActiveWindow];
        }
    };
    presenter.restoreRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self.router openBundleIdentifier:context.bundleIdentifier
                                   fromSource:callbackCoordinator.activeRequest.source];
        }
    };
    presenter.restoreMinimizedRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self restoreMinimizedActiveWindow];
        }
    };
    presenter.hideAtEdgeRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self hideActiveWindowAtEdge];
        }
    };
    presenter.fullscreenRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self enterFullscreen];
        }
    };
    presenter.closeRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self.router requestCloseWorker:self reason:@"manual-control"];
        }
    };
    presenter.keyboardDismissRequestHandler = ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator =
            weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [MFBridgeTransport requestKeyboardDismissalForActiveTarget];
        }
    };
    presenter.interactionEventHandler = ^(
        NSString *event,
        NSDictionary<NSString *, id> *details
    ) {
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if ([self validateCallbackContext:context
                               generation:callbackGeneration
                              coordinator:callbackCoordinator]) {
            [self recordReportEvent:event details:details terminal:NO];
        }
    };

    MFSmallWindowRequest *request = [[MFSmallWindowRequest alloc]
        initWithRequestIdentifier:NSUUID.UUID.UUIDString
                 bundleIdentifier:bundleIdentifier
           conversationIdentifier:
            self.context.pendingNotificationConversationIdentifier
                           source:source
                        createdAt:[NSDate date]];
    [coordinator openRequest:request completion:^(UIView *hostView,
                                                  NSError *error) {
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowSessionContext *context = weakCallbackContext;
        MFSmallWindowCoordinator *callbackCoordinator = weakCallbackCoordinator;
        if (![self validateCallbackContext:context
                                generation:callbackGeneration
                               coordinator:callbackCoordinator]) {
            return;
        }
        if (error != nil || hostView == nil) {
            [self hideStartupCover];
            NSLog(@"[MeiFlow] small-window stage=open-failed source=%@ error=%@",
                  MFSmallWindowRequestSourceName(source),
                  error);
            NSMutableDictionary<NSString *, id> *details = [@{
                @"error": error.localizedDescription ?: @"",
                @"source": MFSmallWindowRequestSourceName(source)
            } mutableCopy];
            [details addEntriesFromDictionary:
                MFSmallWindowErrorDiagnostics(error)];
            [self abortFloatingOpenForCoordinator:callbackCoordinator
                                 bundleIdentifier:bundleIdentifier
                                            reason:@"scene-session-open-failed"
                                           details:[details copy]
                                 restoreFullscreen:exactSceneOnly];
            return;
        }
        NSLog(@"[MeiFlow] small-window stage=host-staged source=%@ host=%@",
              MFSmallWindowRequestSourceName(source),
              NSStringFromClass(hostView.class));
        [self reconcileStartupCoverForBundleIdentifier:bundleIdentifier
                                        nativeHostSize:hostView.bounds.size
                                             presenter:context.presenter];
        if (context.pendingInitialPresentation ==
                MFSmallWindowInitialPresentationMini) {
            BOOL anchorLeft = context.pendingMiniAnchorSideValid &&
                context.pendingMiniAnchorSide == MFSmallWindowMiniAnchorSideLeft;
            [context.presenter setNextMiniAnchorOnLeft:anchorLeft];
            NSError *initialMiniError = nil;
            if (![callbackCoordinator minimizeWithError:&initialMiniError]) {
                [self abortFloatingOpenForCoordinator:callbackCoordinator
                                     bundleIdentifier:bundleIdentifier
                                                reason:@"initial-mini-transition-failed"
                                               details:@{
                    @"error": initialMiniError.localizedDescription ?: @"",
                    @"anchorSide": anchorLeft ? @"left" : @"right"
                }
                                     restoreFullscreen:exactSceneOnly];
                return;
            }
            [self recordReportEvent:@"initial-mini-staged"
                            details:@{@"anchorSide": anchorLeft ? @"left" : @"right"}
                           terminal:NO];
        }
        [context.openTransaction advanceToState:
            MFSmallWindowOpenTransactionStateWaitingSurface
                                atDate:[NSDate date]];
        [[MFSmallWindowTaskBridge sharedBridge]
            beginProtectingSession:callbackCoordinator.activeSession];
        [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
        [self.router.retainedBackgroundTasks removeObjectForKey:
            bundleIdentifier];
        [self recordReportEvent:@"host-staged-waiting-first-layer"
                        details:@{
            @"hostClass": NSStringFromClass(hostView.class),
            @"source": MFSmallWindowRequestSourceName(source),
            @"exactExistingSceneOnly": @(exactSceneOnly),
            @"taskProtectionStartedAfterPresenterAttach": @YES,
            @"openTransaction": [context.openTransaction
                diagnosticSnapshotAtDate:[NSDate date]],
            @"session": MFSmallWindowSessionDiagnostics(
                callbackCoordinator.activeSession
            )
        }
                       terminal:NO];
        context.surfaceReadinessGeneration += 1;
        NSUInteger generation = context.surfaceReadinessGeneration;
        [self recordReportEvent:@"client-surface-wait-started"
                        details:@{
            @"bundleIdentifier": bundleIdentifier,
            @"representation": context.startupRepresentationMetadata ?: @{},
            @"shell": [context.presenter diagnosticSnapshot]
        }
                       terminal:NO];
        context.surfaceTimelineGeneration += 1;
        NSUInteger timelineGeneration = context.surfaceTimelineGeneration;
        [self sampleSurfaceTimelineForCoordinator:callbackCoordinator
                                         presenter:context.presenter
                                  bundleIdentifier:bundleIdentifier
                                        generation:timelineGeneration
                                       sampleIndex:0];
        [self waitForSurfaceForCoordinator:callbackCoordinator
                          bundleIdentifier:bundleIdentifier
                                generation:generation
                                 pollIndex:0];
    }];
}

- (BOOL)validateCallbackContext:(MFSmallWindowSessionContext *)context
                     generation:(NSUInteger)generation
                    coordinator:(MFSmallWindowCoordinator *)coordinator {
    if (self == nil || self.routerMode || context == nil ||
        self.context != context ||
        ![context matchesBundleIdentifier:context.bundleIdentifier] ||
        context.callbackGeneration != generation ||
        context.coordinator != coordinator) {
        return NO;
    }
    MFSmallWindowSessionRecord *record =
        [self.router.sessionRegistry recordForBundleIdentifier:
            context.bundleIdentifier];
    NSString *activeBundleIdentifier = coordinator.activeRequest.bundleIdentifier;
    return record != nil && record.sessionContext == context &&
        record.operationGeneration == generation &&
        (activeBundleIdentifier.length == 0 ||
         [activeBundleIdentifier isEqualToString:context.bundleIdentifier]) &&
        self.router.workersByBundle[context.bundleIdentifier] == self;
}

- (void)minimizeActiveWindow {
    if (self.context.coordinator.state != MFSmallWindowStateLightweight) {
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self.router validateFloatingContractForWorker:self
            expectedPresentation:MFSmallWindowSessionPresentationLightweight
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [self recordReportEvent:@"minimize-source-contract-rejected"
                        details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                       terminal:NO];
        [self.router requestCloseWorker:self
                                 reason:@"minimize-source-contract-invalid"];
        return;
    }
    MFSmallWindowSessionRecord *interactiveRecord =
        [self.router.sessionRegistry recordForBundleIdentifier:
            self.context.bundleIdentifier];
    MFSmallWindowSessionRecord *mountedRecord =
        self.router.sessionRegistry.mountedRecord;
    if (mountedRecord != nil && mountedRecord != interactiveRecord) {
        if (self.router.routerTransitionInFlight) {
            [self recordReportEvent:@"minimize-role-exchange-rejected"
                            details:@{@"reason": @"global-transition-in-flight"}
                           terminal:NO];
            return;
        }
        self.router.routerTransitionInFlight = YES;
        self.router.routerTransitionBundleIdentifier =
            self.context.bundleIdentifier;
        self.router.routerTransitionGeneration += 1;
        self.router.routerTransitionRequiresGeneration = NO;
        [self.router reconcileKeyboardExternalizationStateForReason:
            @"minimize-role-exchange-started"];
        [self.router.launcherController setInputSuppressedForTransition:YES];
        NSError *exchangeError = nil;
        BOOL exchanged = [self.router
            exchangeInteractiveRecord:interactiveRecord
                     withMountedRecord:mountedRecord
          preserveInteractivePendingAnchor:YES
                                  error:&exchangeError];
        [self recordReportEvent:(exchanged ? @"minimize-role-exchanged" :
            @"minimize-role-exchange-failed")
                        details:@{
            @"mountedBundleIdentifier": mountedRecord.bundleIdentifier ?: @"",
            @"error": exchangeError.localizedDescription ?: @""
        }
                       terminal:NO];
        [self.router finishRouterTransitionForBundleIdentifier:
            self.context.bundleIdentifier reason:(exchanged ?
                @"minimize-role-exchanged" : @"minimize-role-exchange-failed")];
        return;
    }
    NSError *error = nil;
    if (![self.context.coordinator minimizeWithError:&error]) {
        NSLog(@"[MeiFlow] small-window action=minimize-failed error=%@", error);
        [self recordReportEvent:@"minimize-failed"
                        details:@{@"error": error.localizedDescription ?: @""}
                       terminal:NO];
    } else {
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = [self.router synchronizeRecordForWorker:self
                presentation:MFSmallWindowSessionPresentationMini] &&
            [self.router validateFloatingContractForWorker:self
                expectedPresentation:MFSmallWindowSessionPresentationMini
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (targetStable) {
            [self recordReportEvent:@"minimized" details:nil terminal:NO];
        } else {
            NSError *rollbackError = nil;
            BOOL presenterRolledBack = [self.context.coordinator
                restoreLightweightWithError:&rollbackError];
            BOOL rolledBack = presenterRolledBack &&
                [self.router synchronizeRecordForWorker:self
                    presentation:
                        MFSmallWindowSessionPresentationLightweight] &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:
                        MFSmallWindowSessionPresentationLightweight
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&rollbackError];
            [self recordReportEvent:@"minimize-registry-sync-rolled-back"
                            details:@{
                @"rolledBack": @(rolledBack),
                @"presenterRolledBack": @(presenterRolledBack),
                @"rollbackError": rollbackError.localizedDescription ?: @"",
                @"targetError": targetContractError.localizedDescription ?: @"",
                @"targetContract": targetContract ?: @{}
            }
                           terminal:NO];
            if (!rolledBack) {
                [self.router requestCloseWorker:self
                                         reason:
                    @"registry-presentation-sync-failed"];
            }
        }
    }
}

- (void)restoreMinimizedActiveWindow {
    if (self.context.coordinator.state != MFSmallWindowStateEdgeHidden) {
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self.router validateFloatingContractForWorker:self
            expectedPresentation:MFSmallWindowSessionPresentationEdgeHidden
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [self recordReportEvent:@"edge-restore-source-contract-rejected"
                        details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                       terminal:NO];
        [self.router requestCloseWorker:self
                                 reason:@"edge-restore-source-contract-invalid"];
        return;
    }
    NSError *error = nil;
    if (![self.context.coordinator restoreMinimizedWithError:&error]) {
        NSLog(@"[MeiFlow] small-window action=restore-minimized-failed error=%@",
              error);
        [self recordReportEvent:@"restore-minimized-failed"
                        details:@{@"error": error.localizedDescription ?: @""}
                       terminal:NO];
    } else {
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = [self.router synchronizeRecordForWorker:self
                presentation:MFSmallWindowSessionPresentationMini] &&
            [self.router validateFloatingContractForWorker:self
                expectedPresentation:MFSmallWindowSessionPresentationMini
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (targetStable) {
            [self recordReportEvent:@"restored-to-minimized"
                            details:nil
                           terminal:NO];
        } else {
            NSError *rollbackError = nil;
            BOOL presenterRolledBack = [self.context.coordinator
                hideAtEdgeWithError:&rollbackError];
            BOOL rolledBack = presenterRolledBack &&
                [self.router synchronizeRecordForWorker:self
                    presentation:
                        MFSmallWindowSessionPresentationEdgeHidden] &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:
                        MFSmallWindowSessionPresentationEdgeHidden
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&rollbackError];
            [self recordReportEvent:
                @"edge-restore-registry-sync-rolled-back"
                            details:@{
                @"rolledBack": @(rolledBack),
                @"presenterRolledBack": @(presenterRolledBack),
                @"rollbackError": rollbackError.localizedDescription ?: @"",
                @"targetError": targetContractError.localizedDescription ?: @"",
                @"targetContract": targetContract ?: @{}
            }
                           terminal:NO];
            if (!rolledBack) {
                [self.router requestCloseWorker:self
                                         reason:
                    @"registry-presentation-sync-failed"];
            }
        }
    }
}

- (void)hideActiveWindowAtEdge {
    if (self.context.coordinator.state != MFSmallWindowStateMini) {
        return;
    }
    NSDictionary<NSString *, id> *sourceContract = nil;
    NSError *sourceContractError = nil;
    if (![self.router validateFloatingContractForWorker:self
            expectedPresentation:MFSmallWindowSessionPresentationMini
                 requireSettled:YES
                     diagnostics:&sourceContract
                            error:&sourceContractError]) {
        [self recordReportEvent:@"edge-hide-source-contract-rejected"
                        details:@{
            @"error": sourceContractError.localizedDescription ?: @"",
            @"contract": sourceContract ?: @{}
        }
                       terminal:NO];
        [self.router requestCloseWorker:self
                                 reason:@"edge-hide-source-contract-invalid"];
        return;
    }
    NSError *error = nil;
    if (![self.context.coordinator hideAtEdgeWithError:&error]) {
        NSLog(@"[MeiFlow] small-window action=edge-hide-failed error=%@", error);
        [self recordReportEvent:@"edge-hide-failed"
                        details:@{@"error": error.localizedDescription ?: @""}
                       terminal:NO];
    } else {
        NSDictionary<NSString *, id> *targetContract = nil;
        NSError *targetContractError = nil;
        BOOL targetStable = [self.router synchronizeRecordForWorker:self
                presentation:MFSmallWindowSessionPresentationEdgeHidden] &&
            [self.router validateFloatingContractForWorker:self
                expectedPresentation:
                    MFSmallWindowSessionPresentationEdgeHidden
                     requireSettled:YES
                         diagnostics:&targetContract
                                error:&targetContractError];
        if (targetStable) {
            [self recordReportEvent:@"edge-hidden" details:nil terminal:NO];
        } else {
            NSError *rollbackError = nil;
            BOOL presenterRolledBack = [self.context.coordinator
                restoreMinimizedWithError:&rollbackError];
            BOOL rolledBack = presenterRolledBack &&
                [self.router synchronizeRecordForWorker:self
                    presentation:MFSmallWindowSessionPresentationMini] &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:MFSmallWindowSessionPresentationMini
                         requireSettled:YES
                             diagnostics:NULL
                                    error:&rollbackError];
            [self recordReportEvent:@"edge-hide-registry-sync-rolled-back"
                            details:@{
                @"rolledBack": @(rolledBack),
                @"presenterRolledBack": @(presenterRolledBack),
                @"rollbackError": rollbackError.localizedDescription ?: @"",
                @"targetError": targetContractError.localizedDescription ?: @"",
                @"targetContract": targetContract ?: @{}
            }
                           terminal:NO];
            if (!rolledBack) {
                [self.router requestCloseWorker:self
                                         reason:
                    @"registry-presentation-sync-failed"];
            }
        }
    }
}

- (void)enterFullscreen {
    MFSmallWindowState presentationState = self.context.coordinator.state;
    BOOL floatingPresentationState =
        presentationState == MFSmallWindowStateLightweight;
    if (!floatingPresentationState ||
        !MFSystemWorkspaceOpenContractAvailable() ||
        self.context.activeWorkspaceHandoff != nil ||
        self.context.surfaceLease.owner !=
            MFSmallWindowSurfaceOwnerMeiFlowFloating ||
        self.context.surfaceLease.transferPhase !=
            MFSmallWindowSurfaceTransferPhaseIdle) {
        NSLog(@"[MeiFlow] small-window action=fullscreen-skip state=%lu contract=%@",
              (unsigned long)self.context.coordinator.state,
              MFSystemWorkspaceOpenContractAvailable() ? @"available" : @"unavailable");
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"surface-lease-or-workspace-precondition-failed",
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"workspaceContract": @(
                MFSystemWorkspaceOpenContractAvailable())
        }
                       terminal:NO];
        return;
    }
    MFSmallWindowCoordinator *coordinator = self.context.coordinator;
    id<MFHostedSceneSession> session = coordinator.activeSession;
    NSString *bundleIdentifier = coordinator.activeRequest.bundleIdentifier;
    id scene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id handle = [session respondsToSelector:@selector(sceneHandleObject)] ?
        session.sceneHandleObject : nil;
    NSString *sceneIdentifier =
        [session respondsToSelector:@selector(sceneIdentifierValue)] ?
            session.sceneIdentifierValue : @"";
    if (session == nil || bundleIdentifier.length == 0 || scene == nil ||
        handle == nil || sceneIdentifier.length == 0) {
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"missing-authoritative-session-identity",
            @"bundleIdentifier": bundleIdentifier ?: @"",
            @"sceneIdentifier": sceneIdentifier ?: @"",
            @"hasScene": @(scene != nil),
            @"hasHandle": @(handle != nil)
        }
                       terminal:NO];
        return;
    }

    NSError *targetPreparationError = nil;
    if (![self.router prepareTargetForFullscreenWorker:self
                                                   error:&targetPreparationError]) {
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"target-fullscreen-precondition-failed",
            @"error": targetPreparationError.localizedDescription ?: @""
        }
                       terminal:NO];
        return;
    }

    self.context.surfaceLeaseGeneration += 1;
    BOOL leasePrepared = MFSmallWindowSurfaceLeaseBeginTransfer(
        [self.context surfaceLeasePointer],
        MFSmallWindowSurfaceOwnerWorkspaceFull,
        // Once B becomes the only fullscreen foreground task, Flyme's next
        // full -> floating demotion exposes Home rather than resurrecting A.
        MFSmallWindowUnderlayPolicyHome,
        self.context.surfaceLeaseGeneration
    );
    if (!leasePrepared) {
        [self recordReportEvent:@"fullscreen-surface-lease-prepare-failed"
                        details:@{
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
        [self.router cancelPreparedFullscreenForWorker:self
                                                reason:@"fullscreen-lease-prepare-failed"];
        return;
    }

    NSError *freezeError = nil;
    BOOL frozen = [self.context.presenter
        freezeClientSurfaceWithReason:@"small-to-full-owner-handoff"
                                error:&freezeError];
    if (!frozen) {
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [self recordReportEvent:@"fullscreen-handoff-rejected"
                        details:@{
            @"reason": @"last-live-frame-freeze-failed",
            @"error": freezeError.localizedDescription ?: @"",
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
        [self.router cancelPreparedFullscreenForWorker:self
                                                reason:@"fullscreen-target-freeze-failed"];
        return;
    }

    self.context.workspaceHandoffGeneration += 1;
    NSUInteger generation = self.context.workspaceHandoffGeneration;
    MFWorkspaceHandoffTransaction *transaction =
        [[MFWorkspaceHandoffTransaction alloc]
            initWithGeneration:generation
                     direction:
                MFWorkspaceHandoffDirectionSmallWindowToFullscreen
         sourceBundleIdentifier:
            self.context.activeRequestWorkspaceSourceBundleIdentifier ?: @""
         targetBundleIdentifier:bundleIdentifier
         expectedSceneIdentifier:sceneIdentifier
                   expectedScene:scene
                  expectedHandle:handle];
    self.context.activeWorkspaceHandoff = transaction;
    [self recordReportEvent:@"fullscreen-handoff-prepared"
                    details:@{
        @"handoff": [transaction diagnosticSnapshot],
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
        @"openRunsOffSpringBoardMainThread": @YES,
        @"lastLiveFrameFrozenUntilWorkspaceAdoption": @YES
    }
                   terminal:NO];

    // Keep the Flyme shell at its original frame and fully interactive while
    // SpringBoard adopts the same Scene.  Preparing a full-screen overlay
    // before owner adoption was the deterministic multi-second touch blocker.
    // The task bridge protection is suspended for this generation so its
    // background-pruning hooks cannot fight the Workspace's own adoption
    // transaction. The LS call is made off SpringBoard's main thread; calling
    // it synchronously on main caused the measured ~10 second self-block.
    [[MFSmallWindowTaskBridge sharedBridge]
        stopProtectingSession:session];
    [self recordReportEvent:@"handoff-task-protection-suspended"
                    details:@{
        @"handoff": [transaction diagnosticSnapshot],
        @"reason": @"allow-system-workspace-owner-transition"
    }
                   terminal:NO];
    [transaction markRequestIssued];
    self.context.workspaceOpenGeneration += 1;
    NSUInteger openGeneration = self.context.workspaceOpenGeneration;
    self.context.workspaceOpenMethodReturned = NO;
    self.context.workspaceOpenReportedSuccess = NO;
    self.context.workspaceOpenExceptionName = @"";
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.context.workspaceOpenQueue, ^{
        @autoreleasepool {
            NSDate *startedAt = [NSDate date];
            __block BOOL reportedReturnValue = NO;
            __block NSException *handoffException = nil;
            @try {
                reportedReturnValue = MFOpenApplicationWithSystemWorkspace(
                    bundleIdentifier
                );
            } @catch (NSException *exception) {
                handoffException = exception;
            }
            NSTimeInterval duration = -[startedAt timeIntervalSinceNow];
            dispatch_async(dispatch_get_main_queue(), ^{
                __strong typeof(weakSelf) self = weakSelf;
                if (self == nil ||
                    self.context.workspaceOpenGeneration != openGeneration ||
                    self.context.activeWorkspaceHandoff != transaction) {
                    return;
                }
                self.context.workspaceOpenMethodReturned = YES;
                self.context.workspaceOpenReportedSuccess = reportedReturnValue;
                self.context.workspaceOpenExceptionName =
                    handoffException.name ?: @"";
                [transaction markRequestMethodReturned];
                NSDictionary<NSString *, id> *handoff =
                    [transaction diagnosticSnapshot];
                [self recordReportEvent:(handoffException == nil ?
                    @"fullscreen-open-method-returned" :
                    @"fullscreen-owner-handoff-exception")
                                details:@{
                    @"handoff": handoff,
                    @"handoffOrder":
                        @"observe-workspace-owner-commit-then-irrevocably-clean-floating",
                    @"openCallRanOnSpringBoardMainThread": @NO,
                    @"openCallDurationSeconds": @(duration),
                    @"reportedReturnValue": @(reportedReturnValue),
                    @"methodReturnIsCompletion": @NO,
                    @"exceptionName": handoffException.name ?: @"",
                    @"exceptionReason": handoffException.reason ?: @""
                }
                               terminal:NO];
                // A synchronous method return is not an owner-completion
                // signal. Route/front-display callbacks may arrive later, so
                // only the generation-bound 15 second observer may decide
                // whether retaining Floating is still safe.
            });
        }
    });
    [self pollFullscreenOwnerAdoptionForCoordinator:coordinator
                                       transaction:transaction
                                          pollIndex:0];
}

- (void)pollFullscreenOwnerAdoptionForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                      transaction:
        (MFWorkspaceHandoffTransaction *)transaction
                                         pollIndex:(NSUInteger)pollIndex {
    if (self.context.coordinator != coordinator ||
        self.context.activeWorkspaceHandoff != transaction ||
        transaction.generation != self.context.workspaceHandoffGeneration) {
        return;
    }
    BOOL adopted = [transaction consumeCurrentOwnershipObservation];
    if (adopted) {
        BOOL released = MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        BOOL committed = released && MFSmallWindowSurfaceLeaseCommitTarget(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        if (!committed) {
            // The external owner observation is authoritative for this
            // generation.  Repair the diagnostic model toward WorkspaceFull;
            // never reactivate the already-obsolete floating owner.
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerWorkspaceFull,
                MFSmallWindowUnderlayPolicyHome
            );
        }
        [self recordReportEvent:@"workspace-full-surface-owner-committed"
                        details:@{
            @"handoff": [transaction diagnosticSnapshot],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
            @"modelCommitRequiredRepair": @(!committed),
            @"floatingCleanupMayNotRollback": @YES
        }
                       terminal:NO];
        id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(id<MFHostedSceneSession> preservedSession,
                                                                NSError *cleanupError) {
            if (self.context.coordinator != coordinator ||
                self.context.activeWorkspaceHandoff != transaction) {
                return;
            }
            [transaction markShellDetached];
            [transaction markCompleted];
            BOOL sameSessionRetained = preservedSession != nil &&
                preservedSession == expectedSession &&
                [preservedSession.bundleIdentifier isEqualToString:
                    self.context.bundleIdentifier];
            if (sameSessionRetained) {
                self.retainedBackgroundTasks[
                    preservedSession.bundleIdentifier] = preservedSession;
            }
            self.context.workspaceFullRetainedSession =
                sameSessionRetained ? preservedSession : nil;
            self.context.activeWorkspaceHandoff = nil;
            self.context.coordinator = nil;
            self.context.presenter = nil;
            self.context.activeOpenUsesExactExistingScene = NO;
            [self recordReportEvent:(sameSessionRetained ?
                @"fullscreen-handoff-completed" :
                @"fullscreen-handoff-indeterminate-failed-closed")
                            details:@{
                @"handoff": [transaction diagnosticSnapshot],
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"sameSessionRetained": @(sameSessionRetained),
                @"expectedSessionToken":
                    MFSmallWindowObjectToken(expectedSession),
                @"preservedSessionToken":
                    MFSmallWindowObjectToken(preservedSession),
                @"cleanupError": cleanupError.localizedDescription ?: @"",
                @"cleanupErrorDidNotReactivateFloating": @YES,
                @"shellDetached": @YES,
                @"taskProtectionRestored": @NO,
                @"failClosed": @(!sameSessionRetained)
            }
                           terminal:YES];
        }];
        return;
    }
    if (pollIndex == 0 || pollIndex % 10 == 0) {
        [self recordReportEvent:@"fullscreen-owner-observation"
                        details:[transaction diagnosticSnapshot]
                       terminal:NO];
    }
    if (pollIndex + 1 >= 300) {
        NSDictionary<NSString *, id> *handoff =
            [transaction diagnosticSnapshot];
        id<MFHostedSceneSession> expectedSession = coordinator.activeSession;
        [transaction markRolledBackWithReason:
            @"owner-adoption-indeterminate-fail-closed"];
        MFSmallWindowSurfaceLeaseReleaseSource(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        MFSmallWindowSurfaceLeaseCancelTransfer(
            [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        [coordinator closeAfterWorkspaceCommitWithCompletion:^(id<MFHostedSceneSession> preservedSession,
                                                                NSError *cleanupError) {
            if (self.context.coordinator != coordinator) {
                return;
            }
            BOOL sameSessionRetained = preservedSession != nil &&
                preservedSession == expectedSession &&
                [preservedSession.bundleIdentifier isEqualToString:
                    self.context.bundleIdentifier];
            if (sameSessionRetained) {
                self.retainedBackgroundTasks[
                    preservedSession.bundleIdentifier] = preservedSession;
            }
            self.context.workspaceFullRetainedSession = nil;
            self.context.activeWorkspaceHandoff = nil;
            self.context.coordinator = nil;
            self.context.presenter = nil;
            [self recordReportEvent:
                @"fullscreen-handoff-indeterminate-failed-closed"
                            details:@{
                @"timeoutSeconds": @15.0,
                @"handoff": handoff,
                @"workspaceOpenMethodReturned": @(
                    self.context.workspaceOpenMethodReturned),
                @"workspaceOpenReportedSuccess": @(
                    self.context.workspaceOpenReportedSuccess),
                @"workspaceOpenExceptionName":
                    self.context.workspaceOpenExceptionName ?: @"",
                @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                    [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier),
                @"cleanupError": cleanupError.localizedDescription ?: @"",
                @"sameSessionRetained": @(sameSessionRetained),
                @"expectedSessionToken":
                    MFSmallWindowObjectToken(expectedSession),
                @"preservedSessionToken":
                    MFSmallWindowObjectToken(preservedSession),
                @"floatingPresenterReactivateAttempted": @NO,
                @"taskProtectionRestored": @NO
            }
                           terminal:YES];
        }];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self pollFullscreenOwnerAdoptionForCoordinator:coordinator
                                           transaction:transaction
                                              pollIndex:pollIndex + 1];
    });
}

- (BOOL)parkManualCloseForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                  reason:(NSString *)reason {
    if (coordinator == nil || self.context.coordinator != coordinator ||
        coordinator.manualCloseParked || coordinator.activeSession == nil ||
        coordinator.activeRequest == nil) {
        return NO;
    }
    NSError *parkError = nil;
    if (![coordinator parkForManualCloseWithError:&parkError]) {
        [self recordReportEvent:@"manual-close-park-rejected"
                        details:@{
            @"reason": reason ?: @"unknown",
            @"error": parkError.localizedDescription ?: @"",
            @"coordinatorState": MFSmallWindowStateName(coordinator.state),
            @"sceneMutation": @NO
        }
                       terminal:NO];
        return NO;
    }
    self.manualCloseParkGeneration += 1;
    NSUInteger generation = self.manualCloseParkGeneration;
    self.manualCloseParkedAt = [NSDate date];
    id<MFHostedSceneSession> session = coordinator.activeSession;
    [self recordReportEvent:@"manual-close-parked"
                    details:@{
        @"reason": reason ?: @"unknown",
        @"bundleIdentifier": self.context.bundleIdentifier ?: @"",
        @"graceSeconds": @(MFManualCloseParkGraceSeconds),
        @"parkGeneration": @(generation),
        @"sceneToken": MFSmallWindowObjectToken(
            [session respondsToSelector:@selector(sceneObject)] ?
                session.sceneObject : nil),
        @"handleToken": MFSmallWindowObjectToken(
            [session respondsToSelector:@selector(sceneHandleObject)] ?
                session.sceneHandleObject : nil),
        @"processToken": MFSmallWindowSessionProcessToken(session),
        @"presenterInvalidated": @NO,
        @"hostDetached": @NO,
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier),
        @"sceneMutation": @NO
    }
                   terminal:NO];
    __weak typeof(self) weakSelf = self;
    __weak MFSmallWindowCoordinator *weakCoordinator = coordinator;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFManualCloseParkGraceSeconds * NSEC_PER_SEC)),
        dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        MFSmallWindowCoordinator *liveCoordinator = weakCoordinator;
        if (self == nil || liveCoordinator == nil ||
            self.manualCloseParkGeneration != generation ||
            self.context.coordinator != liveCoordinator ||
            !liveCoordinator.manualCloseParked) {
            return;
        }
        [self recordReportEvent:@"manual-close-grace-expired"
                        details:@{
            @"bundleIdentifier": self.context.bundleIdentifier ?: @"",
            @"graceSeconds": @(MFManualCloseParkGraceSeconds),
            @"parkGeneration": @(generation),
            @"hardCloseFallback": @YES
        }
                       terminal:NO];
        [self commitParkedManualCloseForReason:
            @"manual-close-grace-expired"];
    });
    return YES;
}

- (void)commitParkedManualCloseForReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self commitParkedManualCloseForReason:reason];
        });
        return;
    }
    MFSmallWindowCoordinator *coordinator = self.context.coordinator;
    if (coordinator == nil || !coordinator.manualCloseParked) {
        return;
    }
    self.manualCloseParkGeneration += 1;
    self.manualCloseParkedAt = nil;
    [self recordReportEvent:@"manual-close-hard-close-committed"
                    details:@{
        @"reason": reason ?: @"unknown",
        @"bundleIdentifier": self.context.bundleIdentifier ?: @"",
        @"sameSceneRestoreWindowClosed": @YES
    }
                   terminal:NO];
    [self closeActiveWindowWithReason:
        reason.length > 0 ? reason : @"manual-close-hard-close"];
}

- (void)beginKeepAliveCloseForCoordinator:
        (MFSmallWindowCoordinator *)coordinator
                                  session:
        (id<MFHostedSceneSession>)session
                                   reason:(NSString *)reason {
    if (self.context.coordinator != coordinator || session == nil ||
        coordinator.activeSession != session) {
        return;
    }
    NSString *bundleIdentifier = session.bundleIdentifier ?: @"";
    MFSmallWindowState originPresentationState = coordinator.state;
    id expectedScene = [session respondsToSelector:@selector(sceneObject)] ?
        session.sceneObject : nil;
    id expectedHandle =
        [session respondsToSelector:@selector(sceneHandleObject)] ?
            session.sceneHandleObject : nil;
    NSString *expectedProcessToken =
        MFSmallWindowSessionProcessToken(session);
    BOOL supersededByLauncher = [reason isEqualToString:
        @"manual-close-superseded-by-launcher"];
    self.keepAliveCloseInFlight = YES;
    self.keepAliveCloseSupersededByLauncher = supersededByLauncher;
    self.context.closeOwnerGeneration += 1;
    NSUInteger generation = self.context.closeOwnerGeneration;
    NSDictionary<NSString *, id> *switcherSnapshot =
        [[MFSmallWindowTaskBridge sharedBridge]
            persistSwitcherTaskForSession:session
                                     reason:@"close-before-presenter-release"
                                     policy:
                MFSmallWindowTaskPersistencePolicySnapshotOnly];
    [[MFSmallWindowTaskBridge sharedBridge]
        stopProtectingSession:session];
    [self recordReportEvent:@"close-owner-transition-started"
                    details:@{
        @"reason": reason ?: @"unknown",
        @"bundleIdentifier": bundleIdentifier,
        @"originPresentationState":
            MFSmallWindowStateName(originPresentationState),
        @"underlayRoute": @"preserve-current-workspace",
        @"snapshot": switcherSnapshot ?: @{},
        @"snapshotPolicy": @"snapshot-only",
        @"snapshotIsOwnerEvidence": @NO,
        @"taskProtectionStoppedBeforePresenterRelease": @YES,
        @"clientSurfaceFrozen": @NO,
        @"presenterReleasePrecedesOwnerObservation": @YES,
        @"switcherOrderMutationAllowed": @NO
    }
                   terminal:NO];
    [coordinator closePreservingApplicationTaskWithCompletion:^(
        id<MFHostedSceneSession> preservedSession,
        NSError *releaseError
    ) {
        if (self.context.closeOwnerGeneration != generation ||
            self.context.coordinator != coordinator) {
            return;
        }
        if (releaseError != nil) {
            [self recordReportEvent:@"close-floating-presenter-release-failed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"error": releaseError.localizedDescription ?: @"",
                @"originState":
                    MFSmallWindowStateName(originPresentationState),
                @"snapshot": switcherSnapshot ?: @{},
                @"fullscreenFallbackAllowed": @NO
            }
                           terminal:NO];
            MFSmallWindowSessionRecord *record =
                [self.router.sessionRegistry recordForBundleIdentifier:
                    bundleIdentifier];
            // The outside-dismiss control is intentionally hidden while the
            // close owns input.  A keep-alive rollback must rebuild every
            // Lightweight interaction region before it can be called stable.
            [self.context.presenter reconcileInteractionOwnership];
            MFSmallWindowSessionPresentation expectedPresentation =
                MFSmallWindowPresentationForCoordinatorState(
                    originPresentationState);
            BOOL originalRecordTransition = record.isTransitionInFlight;
            BOOL originalContextTransition =
                self.context.isTransitionInFlight;
            if (record != nil && record.sessionContext == self.context) {
                record.transitionInFlight = NO;
                self.context.transitionInFlight = NO;
            }
            NSDictionary<NSString *, id> *retainedContract = nil;
            NSError *retainedContractError = nil;
            BOOL presentationStillStable =
                expectedPresentation !=
                    MFSmallWindowSessionPresentationNone &&
                [self.router validateFloatingContractForWorker:self
                    expectedPresentation:expectedPresentation
                         requireSettled:YES
                             diagnostics:&retainedContract
                                    error:&retainedContractError];
            if (presentationStillStable) {
                self.keepAliveCloseInFlight = NO;
                self.keepAliveCloseSupersededByLauncher = NO;
                [[MFSmallWindowTaskBridge sharedBridge]
                    beginProtectingSession:session];
                self.context.closeOwnerGeneration += 1;
                [self recordReportEvent:
                    @"close-failed-presentation-retained"
                                details:@{
                    @"reason": reason ?: @"unknown",
                    @"error": releaseError.localizedDescription ?: @"",
                    @"originState":
                        MFSmallWindowStateName(originPresentationState),
                    @"sameSessionRetained": @YES,
                    @"taskProtectionRestored": @YES,
                    @"contract": retainedContract ?: @{},
                    @"fullscreenFallbackAllowed": @NO
                }
                               terminal:NO];
                // This failure ends only the router close transaction; the
                // exact live presentation remains valid and its report stays
                // open for a later retry.
                [self.router worker:self didReachTerminalEvent:
                    @"close-failed-presentation-retained"];
                return;
            }

            record.transitionInFlight = originalRecordTransition;
            self.context.transitionInFlight = originalContextTransition;
            [self recordReportEvent:
                @"close-failed-presentation-invalid-fail-closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"error": releaseError.localizedDescription ?: @"",
                @"originState":
                    MFSmallWindowStateName(originPresentationState),
                @"contractError":
                    retainedContractError.localizedDescription ?: @"",
                @"contract": retainedContract ?: @{},
                @"taskProtectionRestored": @NO,
                @"failClosed": @YES
            }
                           terminal:NO];
            self.context.closeOwnerGeneration += 1;
            [coordinator closeWithCompletion:^(NSError *cleanupError) {
                if (self.context.coordinator != coordinator) {
                    return;
                }
                self.context.coordinator = nil;
                self.context.presenter = nil;
                self.context.activeHostRevealed = NO;
                self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                    MFSmallWindowSurfaceOwnerNone,
                    MFSmallWindowUnderlayPolicyHome
                );
                self.keepAliveCloseInFlight = NO;
                self.keepAliveCloseSupersededByLauncher = NO;
                [self recordReportEvent:
                    @"closed-owner-indeterminate-failed-closed"
                                details:@{
                    @"reason": reason ?: @"unknown",
                    @"releaseError":
                        releaseError.localizedDescription ?: @"",
                    @"cleanupError":
                        cleanupError.localizedDescription ?: @"",
                    @"presentationWasInvalid": @YES,
                    @"applicationTaskRetentionClaimed": @NO,
                    @"failClosed": @YES
                }
                               terminal:YES];
            }];
            return;
        }

        if (preservedSession != session) {
            self.context.coordinator = nil;
            self.context.presenter = nil;
            self.context.activeHostRevealed = NO;
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerNone,
                MFSmallWindowUnderlayPolicyHome
            );
            self.keepAliveCloseInFlight = NO;
            self.keepAliveCloseSupersededByLauncher = NO;
            [self recordReportEvent:
                @"closed-owner-indeterminate-failed-closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"expectedSessionToken": MFSmallWindowObjectToken(session),
                @"preservedSessionToken":
                    MFSmallWindowObjectToken(preservedSession),
                @"sameSessionRetained": @NO,
                @"applicationTaskRetentionClaimed": @NO,
                @"failClosed": @YES
            }
                           terminal:YES];
            return;
        }

        id<MFHostedSceneSession> retainedSession = session;
        self.context.coordinator = nil;
        self.context.presenter = nil;
        self.context.activeHostRevealed = NO;
        [self recordReportEvent:@"close-floating-presenter-released"
                        details:@{
            @"reason": reason ?: @"unknown",
            @"bundleIdentifier": bundleIdentifier,
            @"sameSessionRetained": @(retainedSession == session),
            @"snapshot": switcherSnapshot ?: @{},
            @"ownerObservationStartsAfterPresenterRelease": @YES
        }
                       terminal:NO];

        if (self.keepAliveCloseSupersededByLauncher) {
            [self finishLauncherSupersededKeepAliveCloseForSession:
                retainedSession
                                                   bundleIdentifier:
                bundleIdentifier
                                           switcherSnapshot:
                switcherSnapshot ?: @{}
                                                      reason:reason];
            return;
        }

        [self pollKeepAliveCloseForSession:retainedSession
                         bundleIdentifier:bundleIdentifier
                               generation:generation
                            expectedScene:expectedScene
                           expectedHandle:expectedHandle
                     expectedProcessToken:expectedProcessToken
                                pollIndex:0
                       consecutiveSamples:0
                         switcherSnapshot:switcherSnapshot ?: @{}
                                   reason:reason];
    }];
}

- (void)finishLauncherSupersededKeepAliveCloseForSession:
            (id<MFHostedSceneSession>)session
                                                bundleIdentifier:
            (NSString *)bundleIdentifier
                                        switcherSnapshot:
            (NSDictionary<NSString *, id> *)switcherSnapshot
                                                   reason:
            (NSString *)reason {
    if (!self.keepAliveCloseInFlight || session == nil ||
        self.context.coordinator != nil) {
        return;
    }
    if (bundleIdentifier.length > 0) {
        self.retainedBackgroundTasks[bundleIdentifier] = session;
    }
    self.context.surfaceLeaseGeneration += 1;
    BOOL surfaceClosed = MFSmallWindowSurfaceLeaseClose(
        [self.context surfaceLeasePointer],
        MFSmallWindowSurfaceOwnerMeiFlowFloating,
        self.context.surfaceLeaseGeneration
    );
    BOOL surfaceModelRepaired = NO;
    if (!surfaceClosed) {
        self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        surfaceModelRepaired = YES;
    }
    self.context.activeOpenUsesExactExistingScene = NO;
    self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
    self.context.closeOwnerGeneration += 1;
    self.keepAliveCloseInFlight = NO;
    self.keepAliveCloseSupersededByLauncher = NO;
    [self recordReportEvent:@"closed-keepalive"
                    details:@{
        @"reason": reason ?: @"unknown",
        @"bundleIdentifier": bundleIdentifier ?: @"",
        @"snapshot": switcherSnapshot ?: @{},
        @"ownerRetained": @YES,
        @"presenterReleasedBeforeRouterUnlock": @YES,
        @"sceneBackgroundAuthoritativelyObserved": @NO,
        @"ownerObservationBlockingRouter": @NO,
        @"supersededByLauncher": @YES,
        @"surfaceClosed": @(surfaceClosed),
        @"surfaceModelRepaired": @(surfaceModelRepaired),
        @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
            [self.context surfaceLeasePointer],
            self.context.surfaceLeaseBundleIdentifier)
    }
                   terminal:YES];
}

- (void)pollKeepAliveCloseForSession:
        (id<MFHostedSceneSession>)session
                         bundleIdentifier:(NSString *)bundleIdentifier
                               generation:(NSUInteger)generation
                            expectedScene:(id)expectedScene
                           expectedHandle:(id)expectedHandle
                     expectedProcessToken:(NSString *)expectedProcessToken
                                pollIndex:(NSUInteger)pollIndex
                       consecutiveSamples:(NSUInteger)consecutiveSamples
                         switcherSnapshot:
        (NSDictionary<NSString *, id> *)switcherSnapshot
                                   reason:(NSString *)reason {
    if (self.context.closeOwnerGeneration != generation || self.context.coordinator != nil) {
        return;
    }
    if (self.keepAliveCloseSupersededByLauncher) {
        [self finishLauncherSupersededKeepAliveCloseForSession:session
                                             bundleIdentifier:bundleIdentifier
                                             switcherSnapshot:
            switcherSnapshot ?: @{}
                                                        reason:reason];
        return;
    }
    id scene = nil;
    id handle = nil;
    id clientProcess = nil;
    NSDictionary<NSString *, id> *identity = nil;
    BOOL unique = MFResolveUniqueApplicationSceneIdentity(
        bundleIdentifier, &scene, &handle, &clientProcess, &identity);
    NSDictionary<NSString *, id> *lifecycle =
        MFApplicationSceneLifecycleSnapshot(scene);
    NSString *frontmost = MFFrontmostApplicationBundleIdentifier();
    NSString *observedProcessToken =
        MFSmallWindowObjectToken(clientProcess);
    BOOL exactIdentity = unique && scene == expectedScene &&
        handle == expectedHandle && expectedProcessToken.length > 0 &&
        [observedProcessToken isEqualToString:expectedProcessToken];
    BOOL releaseCandidate = exactIdentity &&
        [lifecycle[@"workspaceFullReleased"] boolValue];
    NSUInteger nextConsecutive = releaseCandidate ?
        consecutiveSamples + 1 : 0;
    NSDictionary<NSString *, id> *sample = @{
        @"pollIndex": @(pollIndex),
        @"identity": identity ?: @{},
        @"lifecycle": lifecycle ?: @{},
        @"frontmostBundleIdentifier": frontmost ?: @"",
        @"exactIdentity": @(exactIdentity),
        @"expectedProcessToken": expectedProcessToken ?: @"",
        @"observedProcessToken": observedProcessToken ?: @"",
        @"releaseCandidate": @(releaseCandidate),
        @"consecutiveSamples": @(nextConsecutive)
    };
    if (pollIndex == 0 || pollIndex % 10 == 0 || releaseCandidate) {
        [self recordReportEvent:@"close-owner-release-observation"
                        details:sample
                       terminal:NO];
    }
    if (nextConsecutive >= 2) {
        if (bundleIdentifier.length > 0) {
            self.retainedBackgroundTasks[bundleIdentifier] = session;
        }
        self.context.surfaceLeaseGeneration += 1;
        BOOL surfaceClosed = MFSmallWindowSurfaceLeaseClose(
            [self.context surfaceLeasePointer],
            MFSmallWindowSurfaceOwnerMeiFlowFloating,
            self.context.surfaceLeaseGeneration
        );
        BOOL surfaceModelRepaired = NO;
        if (!surfaceClosed) {
            self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
                MFSmallWindowSurfaceOwnerNone,
                MFSmallWindowUnderlayPolicyHome
            );
            surfaceModelRepaired = YES;
        }
        self.context.activeOpenUsesExactExistingScene = NO;
        self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        self.context.closeOwnerGeneration += 1;
        self.keepAliveCloseInFlight = NO;
        self.keepAliveCloseSupersededByLauncher = NO;
        [self recordReportEvent:@"closed-keepalive"
                        details:@{
            @"reason": reason ?: @"unknown",
            @"bundleIdentifier": bundleIdentifier,
            @"snapshot": switcherSnapshot ?: @{},
            @"switcherOrderMutationAllowed": @NO,
            @"presenterReleasedBeforeOwnerObservation": @YES,
            @"sceneBackgroundAuthoritativelyObserved": @YES,
            @"ownerEvidence": sample,
            @"ownerRetained": @YES,
            @"surfaceClosed": @(surfaceClosed),
            @"surfaceModelRepaired": @(surfaceModelRepaired),
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:YES];
        return;
    }
    if (pollIndex + 1 >= 100) {
        if (bundleIdentifier.length > 0) {
            self.retainedBackgroundTasks[bundleIdentifier] = session;
        }
        self.context.surfaceLease = MFSmallWindowSurfaceLeaseMake(
            MFSmallWindowSurfaceOwnerNone,
            MFSmallWindowUnderlayPolicyHome
        );
        self.context.activeOpenUsesExactExistingScene = NO;
        self.context.workspaceRouteReacquiredDuringFloatingOpen = NO;
        self.context.closeOwnerGeneration += 1;
        self.keepAliveCloseInFlight = NO;
        self.keepAliveCloseSupersededByLauncher = NO;
        [self recordReportEvent:@"closed-keepalive-owner-indeterminate"
                        details:@{
            @"reason": reason ?: @"unknown",
            @"bundleIdentifier": bundleIdentifier,
            @"timeoutSeconds": @5.0,
            @"lastSample": sample,
            @"snapshot": switcherSnapshot ?: @{},
            @"exactSessionRetained": @YES,
            @"floatingPresenterPresent": @NO,
            @"fullscreenFallbackAllowed": @NO,
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:YES];
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(0.05 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [self pollKeepAliveCloseForSession:session
                              bundleIdentifier:bundleIdentifier
                                    generation:generation
                                 expectedScene:expectedScene
                                expectedHandle:expectedHandle
                          expectedProcessToken:expectedProcessToken
                                     pollIndex:pollIndex + 1
                            consecutiveSamples:nextConsecutive
                              switcherSnapshot:switcherSnapshot
                                        reason:reason];
    });
}

- (void)closeActiveWindow {
    [self closeActiveWindowWithReason:@"external-request"];
}

- (void)closeActiveWindowWithReason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self closeActiveWindowWithReason:reason];
        });
        return;
    }
    if (self.routerMode) {
        NSArray<MFSmallWindowSessionRecord *> *records =
            self.sessionRegistry.records;
        if (records.count == 0) {
            return;
        }
        BOOL closesAll =
            [reason isEqualToString:@"preference-disabled"];
        if (!closesAll) {
            MFSmallWindowSessionRecord *focused =
                self.sessionRegistry.focusedRecord ?: records.lastObject;
            records = focused == nil ? @[] : @[focused];
        }
        for (MFSmallWindowSessionRecord *record in records) {
            [self.pendingCloseRequests addObject:@{
                @"bundleIdentifier": record.bundleIdentifier,
                @"reason": reason ?: @"external-request"
            }];
        }
        if (!self.routerTransitionInFlight) {
            [self beginNextPendingRouterClose];
        }
        return;
    }
    [self hideStartupCover];
    self.context.ownerResolutionGeneration += 1;
    self.context.ownerResolutionInFlight = NO;
    self.context.surfaceReadinessGeneration += 1;
    MFSmallWindowCoordinator *coordinator = self.context.coordinator;
    if (coordinator == nil) {
        self.context.activeHostRevealed = NO;
        self.context.homeUnderlayGeneration += 1;
        if (self.context.surfaceLease.transferPhase ==
                MFSmallWindowSurfaceTransferPhasePrepared) {
            MFSmallWindowSurfaceLeaseReleaseSource(
                [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        }
        if (self.context.surfaceLease.transferPhase !=
                MFSmallWindowSurfaceTransferPhaseIdle) {
            MFSmallWindowSurfaceLeaseCancelTransfer(
                [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        }
        self.context.expectedDemotionScene = nil;
        self.context.expectedDemotionHandle = nil;
        self.context.expectedDemotionClientProcess = nil;
        if (self.context.openTransaction.isInFlight) {
            [self.context.openTransaction markCancelledWithReason:
                @"close-requested-without-active-coordinator"
                                                atDate:[NSDate date]];
        }
        if (self.context.activeReport != nil) {
            [self recordReportEvent:@"closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"closePath": @"without-active-coordinator"
            }
                           terminal:YES];
        } else {
            if (self.context.openTransaction.isTerminal) {
                [self.context.openTransaction resetToIdle];
            }
            [self.launcherController setHiddenForActiveWindow:NO];
            [self.router worker:self didReachTerminalEvent:@"closed"];
        }
        return;
    }
    if (self.context.activeWorkspaceHandoff != nil) {
        MFWorkspaceHandoffTransaction *transaction =
            self.context.activeWorkspaceHandoff;
        [transaction markRolledBackWithReason:
            @"small-window-close-requested"];
        self.context.activeWorkspaceHandoff = nil;
        self.context.workspaceHandoffGeneration += 1;
        if (self.context.surfaceLease.transferPhase !=
                MFSmallWindowSurfaceTransferPhaseIdle) {
            MFSmallWindowSurfaceLeaseCancelTransfer(
                [self.context surfaceLeasePointer], self.context.surfaceLease.generation);
        }
        [self recordReportEvent:@"workspace-handoff-cancelled-for-close"
                        details:@{
            @"handoff": [transaction diagnosticSnapshot],
            @"surfaceLease": MFSmallWindowSurfaceLeaseSnapshot(
                [self.context surfaceLeasePointer], self.context.surfaceLeaseBundleIdentifier)
        }
                       terminal:NO];
    }
    if (coordinator.state == MFSmallWindowStateClosing) {
        return;
    }
    if (coordinator.state == MFSmallWindowStateClosed) {
        self.context.coordinator = nil;
        self.context.presenter = nil;
        self.context.activeHostRevealed = NO;
        if (self.context.activeReport != nil) {
            [self recordReportEvent:@"closed"
                            details:@{
                @"reason": reason ?: @"unknown",
                @"closePath": @"coordinator-already-closed"
            }
                           terminal:YES];
        } else {
            if (self.context.openTransaction.isTerminal) {
                [self.context.openTransaction resetToIdle];
            }
            [self.launcherController setHiddenForActiveWindow:NO];
            [self.router worker:self didReachTerminalEvent:@"closed"];
        }
        return;
    }
    [self recordReportEvent:@"closing"
                    details:@{@"reason": reason ?: @"unknown"}
                   terminal:NO];
    BOOL manualCloseParkRequested =
        [reason isEqualToString:@"manual-control"];
    BOOL floatingPresentationState =
        coordinator.state == MFSmallWindowStateLightweight ||
        coordinator.state == MFSmallWindowStateMini ||
        coordinator.state == MFSmallWindowStateEdgeHidden;
    // Closing a valid floating owner always means "remove the presentation,
    // retain the App task" regardless of which internal invariant requested
    // fail-close.  A destructive Scene close is allowed only when the owner
    // lease itself is already unknown/non-floating, because only then can the
    // keep-alive contract no longer be proven.
    BOOL keepApplicationTask =
        floatingPresentationState &&
        coordinator.activeSession != nil &&
        MFSmallWindowSurfaceLeaseIsValid(
            [self.context surfaceLeasePointer]) &&
        self.context.surfaceLease.transferPhase ==
            MFSmallWindowSurfaceTransferPhaseIdle &&
        self.context.surfaceLease.owner ==
            MFSmallWindowSurfaceOwnerMeiFlowFloating;
    if (keepApplicationTask && manualCloseParkRequested &&
        !coordinator.manualCloseParked &&
        [self parkManualCloseForCoordinator:coordinator reason:reason]) {
        return;
    }
    if (keepApplicationTask) {
        id<MFHostedSceneSession> session = coordinator.activeSession;
        [self beginKeepAliveCloseForCoordinator:coordinator
                                        session:session
                                         reason:reason];
        return;
    }
    [[MFSmallWindowTaskBridge sharedBridge]
        stopProtectingSession:coordinator.activeSession];
    [coordinator closeWithCompletion:^(NSError *error) {
        if (self.context.coordinator != coordinator) {
            return;
        }
        NSLog(@"[MeiFlow] small-window stage=closed error=%@", error);
        BOOL surfaceClosed = NO;
        if (error == nil) {
            if (self.context.surfaceLease.transferPhase !=
                    MFSmallWindowSurfaceTransferPhaseIdle) {
                surfaceClosed = MFSmallWindowSurfaceLeaseCancelTransfer(
                    [self.context surfaceLeasePointer],
                    self.context.surfaceLease.generation
                );
            } else {
                self.context.surfaceLeaseGeneration += 1;
                surfaceClosed = MFSmallWindowSurfaceLeaseClose(
                    [self.context surfaceLeasePointer],
                    MFSmallWindowSurfaceOwnerMeiFlowFloating,
                    self.context.surfaceLeaseGeneration
                );
            }
        }
        [self recordReportEvent:(error == nil ? @"closed" : @"close-failed")
                        details:@{@"reason": reason ?: @"unknown",
                                  @"error": error.localizedDescription ?: @"",
                                  @"surfaceClosed": @(surfaceClosed),
                                  @"surfaceLease":
                                      MFSmallWindowSurfaceLeaseSnapshot(
                                          [self.context surfaceLeasePointer],
                                          self.context.surfaceLeaseBundleIdentifier)}
                       terminal:YES];
        self.context.coordinator = nil;
        self.context.presenter = nil;
        self.context.activeHostRevealed = NO;
    }];
}

@end
