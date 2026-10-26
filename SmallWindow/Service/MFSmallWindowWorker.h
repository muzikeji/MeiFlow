#import <Foundation/Foundation.h>

#import "MFSmallWindowSessionContext.h"

NS_ASSUME_NONNULL_BEGIN

@class MFIOS17SceneSessionProvider;
@class MFSmallWindowCoordinator;
@class MFSmallWindowRouter;
@class MFSmallWindowShellPresenter;
@class MFSmallWindowSessionRecord;
@class MFSmallWindowWorkerExecution;
@class MFSmallWindowWorkerExecutionIdentityResult;
@class MFSmallWindowBundleSession;

// MFSmallWindowRouterWorkerDelegate is the sole typed callback boundary back
// to the cross-bundle MFSmallWindowRouter.

/// Bundle-local owner.  A Worker is created for exactly one bundle and can
/// never be rebound.  UIKit and Scene mutation remain in the existing
/// Coordinator/Presenter implementations; Worker only composes those
/// objects and provides identity/generation guards for callbacks.
@interface MFSmallWindowWorker : NSObject

@property (nonatomic, copy, readonly) NSString *bundleIdentifier;
@property (nonatomic, weak, readonly, nullable) MFSmallWindowRouter *router;
@property (nonatomic, strong, readonly) MFSmallWindowSessionContext *context;
@property (nonatomic, strong, nullable) MFSmallWindowCoordinator *coordinator;
@property (nonatomic, strong, nullable) MFSmallWindowShellPresenter *presenter;
/// Bundle-local command/identity boundary. Router queues and registry state
/// remain outside this object; Service uses this API instead of mutating the
/// Context's Presenter directly.
@property (nonatomic, strong, readonly)
    MFSmallWindowWorkerExecution *execution;
@property (nonatomic, strong, readonly) MFIOS17SceneSessionProvider *sessionProvider;
@property (nonatomic, assign, readonly) NSUInteger callbackGeneration;
@property (nonatomic, assign, getter=isInvalidated) BOOL invalidated;
/// The Service object is only a compatibility façade for this bundle-local
/// Worker.  It is retained here so the Router can derive a façade lookup from
/// its canonical typed Worker registry without maintaining a second map.
/// Router detaches this reference when the Worker leaves the registry.
/// The bundle session this worker executes for (audit D1): the per-bundle
/// MFSmallWindowService subclass instance the Router created with this worker.
@property (nonatomic, strong, readonly, nullable) MFSmallWindowBundleSession *bundleSession;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                  router:(nullable MFSmallWindowRouter *)router
    NS_DESIGNATED_INITIALIZER;

- (BOOL)matchesBundleIdentifier:(NSString *)bundleIdentifier;
- (NSUInteger)advanceCallbackGeneration;
- (BOOL)acceptCallbackForBundleIdentifier:(NSString *)bundleIdentifier
                               generation:(NSUInteger)generation;
/// Structured local identity contract. Root registry membership remains a
/// Router concern; this method checks only Worker/Context/Coordinator identity
/// and callback generation.
- (MFSmallWindowWorkerExecutionIdentityResult *)
    validateCurrentIdentityForContext:(nullable MFSmallWindowSessionContext *)context
                          coordinator:(nullable MFSmallWindowCoordinator *)coordinator
                           generation:(NSUInteger)generation;
- (BOOL)replacePresenter:(nullable MFSmallWindowShellPresenter *)presenter
               inContext:(nullable MFSmallWindowSessionContext *)context
                  reason:(nullable NSString *)reason;
- (void)recordReportEvent:(NSString *)event
                  details:(nullable NSDictionary<NSString *, id> *)details
                  terminal:(BOOL)terminal;

/// Binds/unbinds the legacy Service façade to this Worker.  The Router never
/// inspects the façade's concrete class; it only uses this identity-bound
/// object when a legacy `.inc` slice asks for a façade lookup.
- (void)bindBundleSession:(nullable MFSmallWindowBundleSession *)session;

/// Value-only diagnostic contract for Worker-owned state. UIKit/private
/// objects are represented only by presence flags and stable identifiers.
- (NSDictionary<NSString *, id> *)stateContractSnapshot;

- (void)invalidateForReason:(NSString *)reason;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
