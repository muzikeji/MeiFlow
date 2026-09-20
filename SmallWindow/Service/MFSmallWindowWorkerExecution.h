#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@class MFSmallWindowWorker;
@class MFSmallWindowSessionContext;
@class MFSmallWindowCoordinator;
@class MFSmallWindowShellPresenter;

/// Failure dimensions for a bundle-local callback admission.  This contract
/// deliberately stops at Context/Coordinator/Worker identity; Router/session
/// registry admission remains a cross-bundle concern owned by Service/Router.
typedef NS_OPTIONS(NSUInteger, MFSmallWindowWorkerExecutionIdentityFailure) {
    MFSmallWindowWorkerExecutionIdentityFailureNone = 0,
    MFSmallWindowWorkerExecutionIdentityFailureInvalidated = 1 << 0,
    MFSmallWindowWorkerExecutionIdentityFailureContextMismatch = 1 << 1,
    MFSmallWindowWorkerExecutionIdentityFailureBundleMismatch = 1 << 2,
    MFSmallWindowWorkerExecutionIdentityFailureGenerationMismatch = 1 << 3,
    MFSmallWindowWorkerExecutionIdentityFailureCoordinatorMismatch = 1 << 4,
};

/// Immutable observation of the local Worker contract.  It is intentionally
/// independent from Router's registry and does not decide whether a Scene
/// record is still globally admissible.
@interface MFSmallWindowWorkerExecutionIdentityResult : NSObject

@property (nonatomic, assign, readonly, getter=isValid) BOOL valid;
@property (nonatomic, assign, readonly)
    MFSmallWindowWorkerExecutionIdentityFailure failureMask;
@property (nonatomic, assign, readonly, getter=isWorkerInvalidated)
    BOOL workerInvalidated;
@property (nonatomic, assign, readonly) BOOL contextMatches;
@property (nonatomic, assign, readonly) BOOL bundleMatches;
@property (nonatomic, assign, readonly) BOOL generationMatches;
@property (nonatomic, assign, readonly) BOOL coordinatorMatches;
@property (nonatomic, copy, readonly) NSString *workerBundleIdentifier;
@property (nonatomic, copy, readonly) NSString *contextBundleIdentifier;
@property (nonatomic, assign, readonly) NSUInteger expectedGeneration;
@property (nonatomic, assign, readonly) NSUInteger workerGeneration;
@property (nonatomic, assign, readonly) NSUInteger contextGeneration;

@end

/// Handler used by the Worker to cross the bundle-local → root reporting
/// boundary.  The handler is installed by the Service façade and is weakly
/// captured there; the Worker never imports or calls Service directly.
typedef void (^MFSmallWindowWorkerExecutionReportEventHandler)(
    NSString *event,
    NSDictionary<NSString *, id> * _Nullable details,
    BOOL terminal
);

/// Execution owner for one Worker.  It contains only operations that mutate
/// that Worker's Context/Coordinator/Presenter or emit a typed report command.
/// No Router queue, registry, or cross-bundle decision belongs here.
@interface MFSmallWindowWorkerExecution : NSObject

@property (nonatomic, weak, readonly) MFSmallWindowWorker *worker;
@property (nonatomic, copy, nullable)
    MFSmallWindowWorkerExecutionReportEventHandler reportEventHandler;

- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithWorker:(MFSmallWindowWorker *)worker
    NS_DESIGNATED_INITIALIZER;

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

- (void)invalidateForReason:(nullable NSString *)reason;

@end

NS_ASSUME_NONNULL_END
