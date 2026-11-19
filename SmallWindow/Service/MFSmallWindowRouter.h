#import <Foundation/Foundation.h>

#import "MFSmallWindowSessionRegistry.h"

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowRouter;
@class MFSmallWindowAdmissionController;
@class MFSmallWindowLockRecoveryController;
@class MFSmallWindowSwitcherOcclusionController;
@class MFSmallWindowReportingController;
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
/// transition* / activeNotification*), reached as `admissionController.<name>`;
/// since 2026-10-27 (the Router command interface, second step) also the
/// keep-alive close flags, the launcher interaction queue, the fullscreen
/// target and the notification outcome handler.
@property (nonatomic, strong, nullable) MFSmallWindowAdmissionController *admissionController;
/// The root lock-state recovery controller (audit D19 follow-up, 2026-10-26): the
/// LockRecovery slice and its witness state as an object, reached as `lockRecovery.<name>`.
@property (nonatomic, strong, nullable) MFSmallWindowLockRecoveryController *lockRecovery;
/// The AppSwitcher visual occlusion (the Router command interface, second step,
/// 2026-10-27): the Switcher window evidence and the suppression it arms, as an
/// object, reached as `switcherOcclusion.<name>`.
@property (nonatomic, strong, nullable) MFSmallWindowSwitcherOcclusionController *switcherOcclusion;
/// The root's reporting (the Router command interface, third step, 2026-10-27):
/// the root Reporting slice as an object, with the persistence debounce and the
/// keyboard externalization fingerprint; reached as `reporting.<name>`.
@property (nonatomic, strong, nullable) MFSmallWindowReportingController *reporting;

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
/// The Full -> Mini transition in flight (audit D9): interaction, recognizer
/// intent, candidate sampling and progress; its delegate is the root service.
@property (nonatomic, strong, readonly) MFFullscreenShrinkTransition *fullscreenShrinkTransition;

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

/// The retained background tasks, one per bundle (the application task a
/// closed window keeps alive). The Router command interface, second step
/// (2026-10-27): the dictionary is the Router's own; these commands keep its
/// exact semantics -- a nil task removes the entry, as the subscript did.
/// removeRetainedBackgroundTaskForBundleIdentifier: clears whatever is retained
/// (the fail-closed cleanups); removeRetainedBackgroundTask:forBundleIdentifier:
/// removes only that instance, so a cleanup that finishes late cannot take a
/// task retained after it looked (2026-09-23 audit A05).
- (nullable id)retainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier;
- (void)setRetainedBackgroundTask:(nullable id)task forBundleIdentifier:(NSString *)bundleIdentifier;
- (void)removeRetainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier;
- (BOOL)removeRetainedBackgroundTask:(nullable id)task forBundleIdentifier:(NSString *)bundleIdentifier;
- (void)removeRetainedBackgroundTasksForBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers;
- (void)enumerateRetainedBackgroundTasksUsingBlock:
    (void (NS_NOESCAPE ^)(NSString *bundleIdentifier, id task, BOOL *stop))block;
- (NSUInteger)retainedBackgroundTaskCount;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
