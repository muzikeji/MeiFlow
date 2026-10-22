#import "MFSmallWindowWorkerExecution.h"

#import "MFSmallWindowWorker.h"
#import "MFSmallWindowSessionContext.h"
#import "MFSmallWindowCoordinator.h"
#import "MFSmallWindowShellPresenter.h"
#import "QuickReply/Shared/MFQuickReplyPlatform.h"
#import "QuickReply/SpringBoard/MFQuickSessionDockCoordinator.h"

@interface MFSmallWindowWorkerExecutionIdentityResult ()
@property (nonatomic, assign, readwrite, getter=isValid) BOOL valid;
@property (nonatomic, assign, readwrite)
    MFSmallWindowWorkerExecutionIdentityFailure failureMask;
@property (nonatomic, assign, readwrite, getter=isWorkerInvalidated)
    BOOL workerInvalidated;
@property (nonatomic, assign, readwrite) BOOL contextMatches;
@property (nonatomic, assign, readwrite) BOOL bundleMatches;
@property (nonatomic, assign, readwrite) BOOL generationMatches;
@property (nonatomic, assign, readwrite) BOOL coordinatorMatches;
@property (nonatomic, copy, readwrite) NSString *workerBundleIdentifier;
@property (nonatomic, copy, readwrite) NSString *contextBundleIdentifier;
@property (nonatomic, assign, readwrite) NSUInteger expectedGeneration;
@property (nonatomic, assign, readwrite) NSUInteger workerGeneration;
@property (nonatomic, assign, readwrite) NSUInteger contextGeneration;
@end

@implementation MFSmallWindowWorkerExecutionIdentityResult
@end

@interface MFSmallWindowWorkerExecution ()
@property (nonatomic, weak, readwrite) MFSmallWindowWorker *worker;
@end

@implementation MFSmallWindowWorkerExecution

- (instancetype)initWithWorker:(MFSmallWindowWorker *)worker {
    NSParameterAssert(worker != nil);
    self = [super init];
    if (self != nil) {
        _worker = worker;
    }
    return self;
}

- (MFSmallWindowWorkerExecutionIdentityResult *)
    validateCurrentIdentityForContext:(MFSmallWindowSessionContext *)context
                          coordinator:(MFSmallWindowCoordinator *)coordinator
                           generation:(NSUInteger)generation {
    MFSmallWindowWorkerExecutionIdentityResult *result =
        [MFSmallWindowWorkerExecutionIdentityResult new];
    MFSmallWindowWorker *worker = self.worker;
    MFSmallWindowSessionContext *currentContext = worker.context;
    result.workerBundleIdentifier = worker.bundleIdentifier ?: @"";
    result.contextBundleIdentifier = context.bundleIdentifier ?: @"";
    result.expectedGeneration = generation;
    result.workerGeneration = worker.callbackGeneration;
    result.contextGeneration = context.callbackGeneration;
    result.workerInvalidated = worker.isInvalidated;
    result.contextMatches = worker != nil && currentContext == context;
    result.bundleMatches = worker != nil && context.bundleIdentifier.length > 0 &&
        [worker.bundleIdentifier isEqualToString:context.bundleIdentifier] &&
        [worker matchesBundleIdentifier:context.bundleIdentifier];
    result.generationMatches = worker != nil &&
        worker.callbackGeneration == generation &&
        context.callbackGeneration == generation;
    result.coordinatorMatches = worker != nil &&
        currentContext.coordinator == coordinator;

    MFSmallWindowWorkerExecutionIdentityFailure mask =
        MFSmallWindowWorkerExecutionIdentityFailureNone;
    if (result.workerInvalidated) {
        mask |= MFSmallWindowWorkerExecutionIdentityFailureInvalidated;
    }
    if (!result.contextMatches) {
        mask |= MFSmallWindowWorkerExecutionIdentityFailureContextMismatch;
    }
    if (!result.bundleMatches) {
        mask |= MFSmallWindowWorkerExecutionIdentityFailureBundleMismatch;
    }
    if (!result.generationMatches) {
        mask |= MFSmallWindowWorkerExecutionIdentityFailureGenerationMismatch;
    }
    if (!result.coordinatorMatches) {
        mask |= MFSmallWindowWorkerExecutionIdentityFailureCoordinatorMismatch;
    }
    result.failureMask = mask;
    result.valid = mask == MFSmallWindowWorkerExecutionIdentityFailureNone;
    return result;
}

- (BOOL)replacePresenter:(MFSmallWindowShellPresenter *)presenter
               inContext:(MFSmallWindowSessionContext *)context
                  reason:(NSString *)reason {
    (void)reason;
    NSAssert([NSThread isMainThread],
             @"Worker presenter binding is main-thread-owned");
    MFSmallWindowWorker *worker = self.worker;
    if (worker == nil || worker.isInvalidated || context == nil ||
        worker.context != context ||
        ![worker matchesBundleIdentifier:context.bundleIdentifier]) {
        return NO;
    }
    if (context.presenter == presenter) {
        return YES;
    }

    MFSmallWindowShellPresenter *previous = context.presenter;
    BOOL ownsDock = MFQuickReplyPlatformFromBundleIdentifier(
        context.bundleIdentifier) != MFQuickReplyPlatformUnknown;
    MFQuickSessionDockCoordinator *dock = ownsDock ?
        [MFQuickSessionDockCoordinator coordinatorForBundleIdentifier:
            context.bundleIdentifier] : nil;
    if (ownsDock) {
        [dock start];
        if (previous != nil) {
            [dock detachPresenterIfCurrent:previous];
        }
    }
    worker.presenter = presenter;
    if (ownsDock && presenter != nil) {
        [dock attachPresenter:presenter];
    }
    return YES;
}

- (void)recordReportEvent:(NSString *)event
                  details:(NSDictionary<NSString *, id> *)details
                 terminal:(BOOL)terminal {
    if (event.length == 0) {
        return;
    }
    MFSmallWindowWorkerExecutionReportEventHandler handler =
        self.reportEventHandler;
    if (handler != nil) {
        handler(event, [details copy], terminal);
    }
}

- (void)invalidateForReason:(NSString *)reason {
    [self.worker invalidateForReason:reason ?: @"worker-execution-invalidated"];
}

@end
