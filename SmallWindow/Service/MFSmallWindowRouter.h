#import <Foundation/Foundation.h>

#import "MFSmallWindowSessionRegistry.h"

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowRouter;
@class MFSmallWindowAdmissionController;
@class MFSmallWindowWorker;
@class MFSmallWindowLauncherController;
@class MFSmallWindowReportStore;
@class MFSmallWindowRequestOutcome;
@class MFSmallWindowInteractiveShrink;
@class MFFullscreenShrinkGestureRecognizer;
@class MFSmallWindowSessionRecord;
@class MFSmallWindowSessionContext;
@class MFSmallWindowCoordinator;
@protocol MFHostedSceneSession;
@class UIWindow;

/// The only callback surface a bundle worker may use to report lifecycle
/// changes to the cross-bundle owner.  The worker never reaches into Service
/// or another worker directly; callers bind the callback to the immutable
/// bundle identity and current operation generation.
@protocol MFSmallWindowRouterWorkerDelegate <NSObject>
@optional
- (void)router:(MFSmallWindowRouter *)router
    workerDidBecomeReady:(MFSmallWindowWorker *)worker;
- (void)router:(MFSmallWindowRouter *)router
    workerDidInvalidate:(MFSmallWindowWorker *)worker
            generation:(NSUInteger)generation;
@end

/// Root ownership boundary for SmallWindow.
///
/// This class deliberately contains no UIKit mutation and no App-specific
/// private ABI.  It owns the typed worker registry and the shared admission
/// registry.  Router transaction queues are introduced here so subsequent
/// slices can move the existing Service queues without copying their state.
@interface MFSmallWindowRouter : NSObject
/// The root admission controller (audit D14): the Router slice as an object.
@property (nonatomic, strong, nullable) MFSmallWindowAdmissionController *admissionController;

@property (nonatomic, weak, nullable) id<MFSmallWindowRouterWorkerDelegate> delegate;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, strong, nullable) MFSmallWindowLauncherController *launcherController;
@property (nonatomic, strong, nullable) MFSmallWindowReportStore *reportStore;
@property (nonatomic, strong, readonly)
    // Sole canonical bundle registry. Service façade lookups are derived from
    // Worker.serviceFacade and are never stored beside this map.
    NSMutableDictionary<NSString *, MFSmallWindowWorker *> *workersByBundle;
@property (nonatomic, strong, readonly)
    MFSmallWindowSessionRegistry *sessionRegistry;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pendingRoleRequest;
@property (nonatomic, assign) BOOL pendingFloatingIntentDrainScheduled;
@property (nonatomic, assign) BOOL keepAliveCloseInFlight;
@property (nonatomic, assign) BOOL keepAliveCloseSupersededByLauncher;
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, id> *> *pendingOpenRequests;
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, NSString *> *> *pendingCloseRequests;
@property (nonatomic, strong, readonly)
    NSMutableDictionary<NSString *, id> *retainedBackgroundTasks;
// Launcher interaction events are emitted by the global launcher and are
// consumed by the next admitted bundle.  They are root queue state, never a
// per-bundle Worker queue.
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, id> *> *pendingLauncherInteractionEvents;
@property (nonatomic, copy, nullable) NSDictionary<NSString *, id> *pendingLauncherIntent;
@property (nonatomic, assign) NSUInteger pendingLauncherIntentGeneration;
@property (nonatomic, assign) BOOL pendingLauncherIntentDrainScheduled;
@property (nonatomic, copy, nullable)
    NSString *pendingInteractiveReplacementBundleIdentifier;
@property (nonatomic, copy, nullable) NSString *fullscreenTargetBundleIdentifier;
@property (nonatomic, copy, nullable) NSString *pendingInitialMiniBundleIdentifier;
@property (nonatomic, assign) NSInteger pendingInitialMiniAnchorSide;
@property (nonatomic, copy, nullable) NSString *pendingOpeningDemotedBundleIdentifier;
@property (nonatomic, assign) BOOL transitionInFlight;
@property (nonatomic, assign) NSUInteger transitionGeneration;
@property (nonatomic, copy, nullable) NSString *transitionBundleIdentifier;
@property (nonatomic, assign) BOOL transitionRequiresGeneration;
@property (nonatomic, assign) BOOL rootActiveSessionIndexPersistScheduled;
@property (nonatomic, assign) NSUInteger rootActiveSessionIndexPersistGeneration;
@property (nonatomic, strong, nullable) MFSmallWindowRequestOutcome *activeNotificationOutcome;
@property (nonatomic, copy, nullable) NSString *routerTransitionNotificationRequestIdentifier;
@property (nonatomic, copy, nullable) void (^notificationOutcomeHandler)(NSDictionary<NSString *, id> *snapshot);
@property (nonatomic, assign) unsigned long long keyboardExternalizationGeneration;
@property (nonatomic, copy) NSString *keyboardExternalizationFingerprint;
@property (nonatomic, strong, nullable) MFSmallWindowInteractiveShrink *interactiveShrink;
@property (nonatomic, weak, nullable) MFFullscreenShrinkGestureRecognizer *lastFullscreenShrinkRecognizer;
@property (nonatomic, assign) NSUInteger lastFullscreenShrinkIntentSequence;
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
@property (nonatomic, strong, readonly) NSMutableArray *pendingLockStateRecoveryWitnesses;
@property (nonatomic, weak, nullable) MFSmallWindowSessionRecord *lockStateRecoveryWitnessRecord;
@property (nonatomic, weak, nullable)
    MFSmallWindowWorker *lockStateRecoveryWitnessWorker;
@property (nonatomic, weak, nullable) MFSmallWindowSessionContext *lockStateRecoveryWitnessContext;
@property (nonatomic, weak, nullable) MFSmallWindowCoordinator *lockStateRecoveryWitnessCoordinator;
@property (nonatomic, strong, nullable) id<MFHostedSceneSession> lockStateRecoveryWitnessSession;
@property (nonatomic, assign) NSUInteger lockStateRecoveryWitnessRecordGeneration;
@property (nonatomic, assign) NSUInteger lockStateRecoveryWitnessCallbackGeneration;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessRecordIdentifier;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessSessionIdentifier;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessSceneToken;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessHandleToken;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessProcessToken;
@property (nonatomic, copy) NSString *lockStateRecoveryWitnessRole;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithMaximumFloatingSessionCount:(NSUInteger)maximumCount
    NS_DESIGNATED_INITIALIZER;

- (nullable MFSmallWindowWorker *)workerForBundleIdentifier:
    (NSString *)bundleIdentifier;

/// Resolves the compatibility Service façade from the canonical typed Worker
/// registry.  This is a derived lookup; Router never stores a second
/// bundle→façade dictionary.
- (nullable id)serviceFacadeForBundleIdentifier:(NSString *)bundleIdentifier;
- (NSArray<id> *)serviceFacadeWorkersSnapshot;
- (NSArray<NSString *> *)serviceFacadeBundleIdentifiersSnapshot;

/// Removes the Worker registered for `bundleIdentifier` (see detachWorker:);
/// NO when none is registered.
- (BOOL)detachWorkerForBundleIdentifier:(NSString *)bundleIdentifier;

/// Removes a Worker from the canonical registry without changing its local
/// Context state.  This is used by legacy close/cleanup slices that already
/// perform invalidation and must not receive a second callback.  The bound
/// façade is detached as part of the removal, breaking the temporary
/// Worker↔Service compatibility cycle.
- (BOOL)detachWorker:(MFSmallWindowWorker *)worker;
- (BOOL)registerWorker:(MFSmallWindowWorker *)worker;
- (BOOL)unregisterWorker:(MFSmallWindowWorker *)worker;
- (void)invalidateAllWorkersForReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
