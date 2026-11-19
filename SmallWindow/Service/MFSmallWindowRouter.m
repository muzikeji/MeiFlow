#import "MFSmallWindowRouter.h"
#import "MFSmallWindowLockRecoveryController.h"
#import "MFSmallWindowBundleSession.h"

#import "MFSmallWindowWorker.h"
#import "MFSmallWindowAdmissionController.h"
#import "MFFullscreenShrinkTransition.h"

// Delegate notifications implement MFSmallWindowRouterWorkerDelegate and
// remain main-thread-only, matching the existing Service transaction owner.

NS_ASSUME_NONNULL_BEGIN

@interface MFSmallWindowRouter ()
@property (nonatomic, strong, readonly) NSMutableDictionary<NSString *, id> *retainedBackgroundTasks;
@end

@implementation MFSmallWindowRouter

- (instancetype)initWithMaximumFloatingSessionCount:(NSUInteger)maximumCount {
    self = [super init];
    if (self != nil) {
        _workersByBundle = [NSMutableDictionary dictionary];
        _fullscreenShrinkTransition = [MFFullscreenShrinkTransition new];
        _sessionRegistry = [[MFSmallWindowSessionRegistry alloc]
            initWithMaximumFloatingSessionCount:maximumCount];
        _retainedBackgroundTasks = [NSMutableDictionary dictionary];
    }
    return self;
}

- (MFSmallWindowWorker * _Nullable)workerForBundleIdentifier:(NSString *)bundleIdentifier {
    if (bundleIdentifier.length == 0) return nil;
    MFSmallWindowWorker *worker = self.workersByBundle[bundleIdentifier];
    return [worker matchesBundleIdentifier:bundleIdentifier] ? worker : nil;
}

- (MFSmallWindowBundleSession * _Nullable)bundleSessionForBundleIdentifier:(NSString *)bundleIdentifier {
    MFSmallWindowWorker *worker =
        [self workerForBundleIdentifier:bundleIdentifier];
    return worker.bundleSession;
}

- (NSArray<MFSmallWindowBundleSession *> *)bundleSessionsSnapshot {
    NSMutableArray<MFSmallWindowBundleSession *> *facades = [NSMutableArray array];
    for (MFSmallWindowWorker *worker in self.workersByBundle.allValues) {
        MFSmallWindowBundleSession *facade = worker.bundleSession;
        if (facade != nil) [facades addObject:facade];
    }
    return [facades copy];
}

- (NSArray<NSString *> *)bundleSessionBundleIdentifiersSnapshot {
    NSMutableArray<NSString *> *bundleIdentifiers = [NSMutableArray array];
    for (MFSmallWindowWorker *worker in self.workersByBundle.allValues) {
        if (worker.bundleSession != nil && worker.bundleIdentifier.length > 0) {
            [bundleIdentifiers addObject:worker.bundleIdentifier];
        }
    }
    [bundleIdentifiers sortUsingSelector:@selector(compare:)];
    return [bundleIdentifiers copy];
}

- (BOOL)detachWorkerForBundleIdentifier:(NSString *)bundleIdentifier {
    MFSmallWindowWorker *worker = [self workerForBundleIdentifier:bundleIdentifier];
    return worker != nil && [self detachWorker:worker];
}

- (BOOL)detachWorker:(MFSmallWindowWorker *)worker {
    if (worker == nil || ![NSThread isMainThread]) return NO;
    NSString *bundleIdentifier = worker.bundleIdentifier;
    if (self.workersByBundle[bundleIdentifier] != worker) return NO;
    [self.workersByBundle removeObjectForKey:bundleIdentifier];
    // Cleanup slices often remove the canonical entry and then synchronously
    // emit a terminal report through the Service façade. Keep the pair alive
    // until this main-loop turn completes, then break the intentional cycle.
    MFSmallWindowBundleSession *facade = worker.bundleSession;
    __weak MFSmallWindowRouter *weakSelf = self;
    dispatch_async(dispatch_get_main_queue(), ^{
        MFSmallWindowRouter *strongSelf = weakSelf;
        if (strongSelf != nil &&
            strongSelf.workersByBundle[bundleIdentifier] == worker) {
            return;
        }
        if (worker.bundleSession == facade) {
            [worker bindBundleSession:nil];
        }
    });
    return YES;
}

- (BOOL)registerWorker:(MFSmallWindowWorker *)worker {
    if (worker == nil || worker.bundleIdentifier.length == 0 ||
        ![NSThread isMainThread]) return NO;
    NSString *bundleIdentifier = worker.bundleIdentifier;
    MFSmallWindowWorker *existing = self.workersByBundle[bundleIdentifier];
    if (existing != nil && existing != worker) return NO;
    BOOL newlyRegistered = existing == nil;
    self.workersByBundle[bundleIdentifier] = worker;
    if (newlyRegistered && [self.delegate respondsToSelector:
             @selector(router:workerDidBecomeReady:)]) {
        [self.delegate router:self workerDidBecomeReady:worker];
    }
    return YES;
}

- (BOOL)unregisterWorker:(MFSmallWindowWorker *)worker {
    if (worker == nil || ![NSThread isMainThread]) return NO;
    NSString *bundleIdentifier = worker.bundleIdentifier;
    if (self.workersByBundle[bundleIdentifier] != worker) return NO;
    [self detachWorker:worker];
    [worker invalidateForReason:@"router-unregistered"];
    if ([self.delegate respondsToSelector:
             @selector(router:workerDidInvalidate:generation:)]) {
        [self.delegate router:self
            workerDidInvalidate:worker
                    generation:worker.callbackGeneration];
    }
    return YES;
}

- (void)invalidateAllWorkersForReason:(NSString *)reason {
    if (![NSThread isMainThread]) return;
    NSArray<MFSmallWindowWorker *> *workers = self.workersByBundle.allValues.copy;
    [self.workersByBundle removeAllObjects];
    __weak MFSmallWindowRouter *weakSelf = self;
    for (MFSmallWindowWorker *worker in workers) {
        [worker invalidateForReason:reason ?: @"router-invalidated"];
        MFSmallWindowBundleSession *facade = worker.bundleSession;
        dispatch_async(dispatch_get_main_queue(), ^{
            MFSmallWindowRouter *strongSelf = weakSelf;
            if (strongSelf != nil &&
                strongSelf.workersByBundle[worker.bundleIdentifier] == worker) {
                return;
            }
            if (worker.bundleSession == facade) {
                [worker bindBundleSession:nil];
            }
        });
        if ([self.delegate respondsToSelector:
                 @selector(router:workerDidInvalidate:generation:)]) {
            [self.delegate router:self
                workerDidInvalidate:worker
                        generation:worker.callbackGeneration];
        }
    }
}

- (nullable id)retainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier {
    return self.retainedBackgroundTasks[bundleIdentifier];
}

- (void)setRetainedBackgroundTask:(nullable id)task forBundleIdentifier:(NSString *)bundleIdentifier {
    self.retainedBackgroundTasks[bundleIdentifier] = task;
}

- (void)removeRetainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier {
    [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
}

- (BOOL)removeRetainedBackgroundTask:(nullable id)task forBundleIdentifier:(NSString *)bundleIdentifier {
    if (task == nil || self.retainedBackgroundTasks[bundleIdentifier] != task) return NO;
    [self.retainedBackgroundTasks removeObjectForKey:bundleIdentifier];
    return YES;
}

- (void)removeRetainedBackgroundTasksForBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers {
    [self.retainedBackgroundTasks removeObjectsForKeys:bundleIdentifiers];
}

- (void)enumerateRetainedBackgroundTasksUsingBlock:
    (void (NS_NOESCAPE ^)(NSString *bundleIdentifier, id task, BOOL *stop))block {
    [self.retainedBackgroundTasks enumerateKeysAndObjectsUsingBlock:block];
}

- (NSUInteger)retainedBackgroundTaskCount {
    return self.retainedBackgroundTasks.count;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"workerCount": @(self.workersByBundle.count),
        @"workerBundleIdentifiers":
            [[self.workersByBundle.allKeys sortedArrayUsingSelector:
                @selector(compare:)] copy],
        @"pendingOpenCount": @(self.admissionController.pendingOpenRequests.count),
        @"pendingCloseCount": @(self.admissionController.pendingCloseRequests.count),
        @"pendingLauncherIntentGeneration":
            @(self.admissionController.pendingLauncherIntentGeneration),
        @"transitionInFlight": @(self.admissionController.transitionInFlight),
        @"transitionGeneration": @(self.admissionController.transitionGeneration)
    } mutableCopy];
    snapshot[@"sessionRegistry"] = [self.sessionRegistry diagnosticSnapshot];
    return [snapshot copy];
}

@end

NS_ASSUME_NONNULL_END
