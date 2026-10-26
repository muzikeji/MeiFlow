#import <Foundation/Foundation.h>

#import "MFSmallWindowSessionRegistry.h"

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowRouter;
@class MFSmallWindowAdmissionController;
@class MFSmallWindowLockRecoveryController;
@class MFFullscreenShrinkTransition;
@class MFSmallWindowWorker;
@class MFSmallWindowBundleSession;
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
/// The root admission controller (audit D14): the Router slice as an object;
/// since the second step it also owns the admission state (pending* /
/// transition* / activeNotification*), reached as `admissionController.<name>`.
@property (nonatomic, strong, nullable) MFSmallWindowAdmissionController *admissionController;
/// The root lock-state recovery controller (audit D19 follow-up, 2026-10-26): the
/// LockRecovery slice and its witness state as an object, reached as `lockRecovery.<name>`.
@property (nonatomic, strong, nullable) MFSmallWindowLockRecoveryController *lockRecovery;

@property (nonatomic, weak, nullable) id<MFSmallWindowRouterWorkerDelegate> delegate;
@property (nonatomic, assign) BOOL started;
@property (nonatomic, strong, nullable) MFSmallWindowLauncherController *launcherController;
@property (nonatomic, strong, nullable) MFSmallWindowReportStore *reportStore;
@property (nonatomic, strong, readonly)
    // Sole canonical bundle registry. Bundle-session lookups are derived from
    // Worker.bundleSession and are never stored beside this map.
    NSMutableDictionary<NSString *, MFSmallWindowWorker *> *workersByBundle;
@property (nonatomic, strong, readonly)
    MFSmallWindowSessionRegistry *sessionRegistry;
@property (nonatomic, assign) BOOL keepAliveCloseInFlight;
@property (nonatomic, assign) BOOL keepAliveCloseSupersededByLauncher;
@property (nonatomic, strong, readonly)
    NSMutableDictionary<NSString *, id> *retainedBackgroundTasks;
// Launcher interaction events are emitted by the global launcher and are
// consumed by the next admitted bundle.  They are root queue state, never a
// per-bundle Worker queue.
@property (nonatomic, strong, readonly)
    NSMutableArray<NSDictionary<NSString *, id> *> *pendingLauncherInteractionEvents;
@property (nonatomic, copy, nullable) NSString *fullscreenTargetBundleIdentifier;
@property (nonatomic, assign) BOOL rootActiveSessionIndexPersistScheduled;
@property (nonatomic, assign) NSUInteger rootActiveSessionIndexPersistGeneration;
@property (nonatomic, copy, nullable) void (^notificationOutcomeHandler)(NSDictionary<NSString *, id> *snapshot);
@property (nonatomic, assign) unsigned long long keyboardExternalizationGeneration;
@property (nonatomic, copy) NSString *keyboardExternalizationFingerprint;
/// The Full -> Mini transition in flight (audit D9): interaction, recognizer
/// intent, candidate sampling and progress; its delegate is the root service.
@property (nonatomic, strong, readonly) MFFullscreenShrinkTransition *fullscreenShrinkTransition;
@property (nonatomic, weak, nullable) UIWindow *visibleSwitcherWindow;
@property (nonatomic, assign) BOOL switcherVisualOcclusionActive;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithMaximumFloatingSessionCount:(NSUInteger)maximumCount
    NS_DESIGNATED_INITIALIZER;

- (nullable MFSmallWindowWorker *)workerForBundleIdentifier:
    (NSString *)bundleIdentifier;

/// Resolves a bundle's session from the canonical typed Worker registry
/// (audit D1). This is a derived lookup; Router never stores a second
/// bundle→session dictionary.
- (nullable MFSmallWindowBundleSession *)bundleSessionForBundleIdentifier:(NSString *)bundleIdentifier;
- (NSArray<MFSmallWindowBundleSession *> *)bundleSessionsSnapshot;
- (NSArray<NSString *> *)bundleSessionBundleIdentifiersSnapshot;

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
