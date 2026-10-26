#import "MFSmallWindowWorker.h"
#import "MFSmallWindowBundleSession.h"
#import "Runtime/MFLiveObjects.h"

#import "MFIOS17SceneSessionProvider.h"
#import "MFSmallWindowCoordinator.h"
#import "MFSmallWindowOpenTransaction.h"
#import "MFSmallWindowRouter.h"
#import "MFSmallWindowShellPresenter.h"
#import "MFSmallWindowWorkerExecution.h"

// This implementation is intentionally coupled only through the typed
// MFSmallWindowRouterWorkerDelegate contract; it never reaches into Service.

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowWorker ()
@property (nonatomic, copy, readwrite) NSString *bundleIdentifier;
@property (nonatomic, weak, readwrite, nullable) MFSmallWindowRouter *router;
@property (nonatomic, strong, readwrite) MFSmallWindowSessionContext *context;
@property (nonatomic, strong, readwrite)
    MFSmallWindowWorkerExecution *execution;
@property (nonatomic, strong, readwrite) MFIOS17SceneSessionProvider *sessionProvider;
@property (nonatomic, assign, readwrite) NSUInteger callbackGeneration;
@property (nonatomic, strong, readwrite, nullable) MFSmallWindowBundleSession *bundleSession;
@end

@implementation MFSmallWindowWorker
MF_LIVE_OBJECTS_TRACK(MFSmallWindowWorker)

- (instancetype)initWithBundleIdentifier:(NSString *)bundleIdentifier
                                  router:(MFSmallWindowRouter * _Nullable)router {
    NSString *normalized = [bundleIdentifier
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (normalized.length == 0 || ![normalized isEqualToString:bundleIdentifier]) {
        return nil;
    }
    self = [super init];
    if (self != nil) {
        _bundleIdentifier = [normalized copy];
        _router = router;
        _sessionProvider = [MFIOS17SceneSessionProvider new];
        _context = [[MFSmallWindowSessionContext alloc]
            initWithBundleIdentifier:_bundleIdentifier
                      openTransaction:[MFSmallWindowOpenTransaction new]];
        _execution = [[MFSmallWindowWorkerExecution alloc]
            initWithWorker:self];
        // Context is the compatibility generation source used by the legacy
        // Service slices.  Start from the same value so the first advance is
        // accepted by both the Worker contract and existing callbacks.
        _callbackGeneration = _context.callbackGeneration;
    }
    return self;
}

- (void)setCoordinator:(MFSmallWindowCoordinator * _Nullable)coordinator {
    self.context.coordinator = coordinator;
}

- (MFSmallWindowCoordinator * _Nullable)coordinator {
    return self.context.coordinator;
}

- (void)setPresenter:(MFSmallWindowShellPresenter * _Nullable)presenter {
    self.context.presenter = presenter;
}

- (MFSmallWindowShellPresenter * _Nullable)presenter {
    return self.context.presenter;
}

- (BOOL)matchesBundleIdentifier:(NSString *)bundleIdentifier {
    return bundleIdentifier.length > 0 &&
        [self.bundleIdentifier isEqualToString:bundleIdentifier] &&
        [self.context matchesBundleIdentifier:bundleIdentifier];
}

- (NSUInteger)advanceCallbackGeneration {
    NSAssert([NSThread isMainThread],
             @"SmallWindow worker generations are main-thread-owned");
    self.callbackGeneration += 1;
    self.context.callbackGeneration += 1;
    return self.callbackGeneration;
}

- (BOOL)acceptCallbackForBundleIdentifier:(NSString *)bundleIdentifier
                               generation:(NSUInteger)generation {
    return !self.invalidated &&
        [self matchesBundleIdentifier:bundleIdentifier] &&
        generation == self.callbackGeneration &&
        generation == self.context.callbackGeneration;
}

- (MFSmallWindowWorkerExecutionIdentityResult *)
    validateCurrentIdentityForContext:(MFSmallWindowSessionContext * _Nullable)context
                          coordinator:(MFSmallWindowCoordinator * _Nullable)coordinator
                           generation:(NSUInteger)generation {
    return [self.execution validateCurrentIdentityForContext:context
                                                 coordinator:coordinator
                                                  generation:generation];
}

- (BOOL)replacePresenter:(MFSmallWindowShellPresenter * _Nullable)presenter
               inContext:(MFSmallWindowSessionContext * _Nullable)context
                  reason:(NSString * _Nullable)reason {
    return [self.execution replacePresenter:presenter
                                  inContext:context
                                     reason:reason];
}

- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> * _Nullable)details
                 terminal:(BOOL)terminal {
    [self.execution recordReportEvent:event
                               details:details
                              terminal:terminal];
}

- (void)bindBundleSession:(MFSmallWindowBundleSession * _Nullable)facade {
    NSAssert([NSThread isMainThread],
             @"SmallWindow Worker façade binding is main-thread-owned");
    self.bundleSession = facade;
}

- (NSDictionary<NSString *, id> *)stateContractSnapshot {
    return @{
        @"bundleIdentifier": self.bundleIdentifier ?: @"",
        @"contextIdentifier": self.context.contextIdentifier ?: @"",
        @"callbackGeneration": @(self.callbackGeneration),
        @"contextCallbackGeneration": @(self.context.callbackGeneration),
        @"invalidated": @(self.invalidated),
        @"sceneDestructionInvalidated":
            @(self.context.sceneDestructionInvalidated),
        @"hasCoordinator": @(self.context.coordinator != nil),
        @"hasPresenter": @(self.context.presenter != nil),
        @"transitionInFlight": @(self.context.isTransitionInFlight)
    };
}

- (void)invalidateForReason:(NSString *)reason {
    if (self.invalidated) return;
    self.invalidated = YES;
    [self advanceCallbackGeneration];
    self.context.sceneDestructionInvalidated = YES;
    [self.context cancelPendingWorkspaceRestorationWithReason:
            reason ?: @"worker-invalidated"];
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"bundleIdentifier": self.bundleIdentifier ?: @"",
        @"contextIdentifier": self.context.contextIdentifier ?: @"",
        @"callbackGeneration": @(self.callbackGeneration),
        @"contextCallbackGeneration": @(self.context.callbackGeneration),
        @"invalidated": @(self.invalidated),
        @"hasCoordinator": @(self.context.coordinator != nil),
        @"hasPresenter": @(self.context.presenter != nil),
        @"routerRetainedBackgroundTaskCount":
            @(self.router.retainedBackgroundTasks.count)
    };
}

@end

NS_ASSUME_NONNULL_END
