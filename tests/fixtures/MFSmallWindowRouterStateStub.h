// Test fixture (2026-10-21 audit D19, step 1).
//
// Production slices reach every piece of root state through
// `self.routingComponent.<name>` (the MFSmallWindowRouter) and look workers up
// on the Router (`bundleSessionForBundleIdentifier:` and friends). A fixture
// keeps its own MFSmallWindowService stub with its own typed properties and
// adds, right after that stub's @interface, one line (`admissionController`
// answers the same stub: audit D14 step 2 moved the admission state there):
//
//     MF_ROUTER_STATE_STUB(MFSmallWindowService)
//
// The macro declares a category on the stub so the sliced production text
// compiles against it: `routingComponent` is the stub itself when its
// `routerMode` is YES (or when it has no such property), otherwise its
// `router`; the Router's lookup methods are implemented over the stub's own
// `workersByBundle` dictionary (bundle -> Service façade); the four fields the
// Router names differently from the old Service accessors
// (`transitionInFlight`, `transitionGeneration`, `transitionBundleIdentifier`,
// `transitionRequiresGeneration`) alias the stub's `routerTransition*`
// properties. Everything goes through KVC so a fixture only has to declare
// what the slice it compiles actually touches.
#import <Foundation/Foundation.h>

static inline BOOL MFRouterStubResponds(id object, NSString *key) {
    return object != nil && [object respondsToSelector:NSSelectorFromString(key)];
}

static inline id MFRouterStubValue(id object, NSString *key) {
    return MFRouterStubResponds(object, key) ? [object valueForKey:key] : nil;
}

static inline NSMutableDictionary *MFRouterStubWorkers(id object) {
    id workers = MFRouterStubValue(object, @"workersByBundle");
    return [workers isKindOfClass:NSMutableDictionary.class] ? workers : nil;
}

// The retained background tasks (the Router command interface, second step,
// 2026-10-27): the commands run over the stub's own `retainedBackgroundTasks`.
static inline NSMutableDictionary *MFRouterStubRetained(id object) {
    id tasks = MFRouterStubValue(object, @"retainedBackgroundTasks");
    return [tasks isKindOfClass:NSMutableDictionary.class] ? tasks : nil;
}

#define MF_ROUTER_STATE_STUB(ClassName) \
@interface ClassName (MFRouterStateStub) \
- (ClassName *)rootService; \
- (BOOL)isRootService; \
- (ClassName *)admissionController; \
- (ClassName *)lockRecovery; \
- (ClassName *)switcherOcclusion; \
- (ClassName *)fullscreenShrinkTransition; \
@property (nonatomic, assign) BOOL transitionInFlight; \
@property (nonatomic, assign) NSUInteger transitionGeneration; \
@property (nonatomic, copy) NSString *transitionBundleIdentifier; \
@property (nonatomic, assign) BOOL transitionRequiresGeneration; \
- (ClassName *)routingComponent; \
- (id)bundleSessionForBundleIdentifier:(NSString *)bundleIdentifier; \
- (NSArray *)bundleSessionsSnapshot; \
- (NSArray<NSString *> *)bundleSessionBundleIdentifiersSnapshot; \
- (BOOL)detachWorkerForBundleIdentifier:(NSString *)bundleIdentifier; \
- (BOOL)registerWorker:(id)worker; \
- (id)workerForBundleIdentifier:(NSString *)bundleIdentifier; \
- (id)retainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier; \
- (void)setRetainedBackgroundTask:(id)task forBundleIdentifier:(NSString *)bundleIdentifier; \
- (void)removeRetainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier; \
- (BOOL)removeRetainedBackgroundTask:(id)task forBundleIdentifier:(NSString *)bundleIdentifier; \
- (void)removeRetainedBackgroundTasksForBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers; \
- (void)enumerateRetainedBackgroundTasksUsingBlock:(void (NS_NOESCAPE ^)(NSString *bundleIdentifier, id task, BOOL *stop))block; \
- (NSUInteger)retainedBackgroundTaskCount; \
@end \
@implementation ClassName (MFRouterStateStub) \
- (ClassName *)rootService { return [self routingComponent]; } \
- (BOOL)isRootService { \
    if (!MFRouterStubResponds(self, @"routerMode")) return YES; \
    return [MFRouterStubValue(self, @"routerMode") boolValue]; \
} \
- (ClassName *)admissionController { return [self routingComponent]; } \
- (ClassName *)lockRecovery { return [self routingComponent]; } \
- (ClassName *)switcherOcclusion { return [self routingComponent]; } \
- (ClassName *)fullscreenShrinkTransition { return [self routingComponent]; } \
- (ClassName *)routingComponent { \
    if (!MFRouterStubResponds(self, @"routerMode")) return self; \
    if ([MFRouterStubValue(self, @"routerMode") boolValue]) return self; \
    return MFRouterStubValue(self, @"router"); \
} \
- (BOOL)transitionInFlight { return [MFRouterStubValue(self, @"routerTransitionInFlight") boolValue]; } \
- (void)setTransitionInFlight:(BOOL)value { [self setValue:@(value) forKey:@"routerTransitionInFlight"]; } \
- (NSUInteger)transitionGeneration { return [MFRouterStubValue(self, @"routerTransitionGeneration") unsignedIntegerValue]; } \
- (void)setTransitionGeneration:(NSUInteger)value { [self setValue:@(value) forKey:@"routerTransitionGeneration"]; } \
- (NSString *)transitionBundleIdentifier { return MFRouterStubValue(self, @"routerTransitionBundleIdentifier"); } \
- (void)setTransitionBundleIdentifier:(NSString *)value { [self setValue:value forKey:@"routerTransitionBundleIdentifier"]; } \
- (BOOL)transitionRequiresGeneration { return [MFRouterStubValue(self, @"routerTransitionRequiresGeneration") boolValue]; } \
- (void)setTransitionRequiresGeneration:(BOOL)value { [self setValue:@(value) forKey:@"routerTransitionRequiresGeneration"]; } \
- (id)bundleSessionForBundleIdentifier:(NSString *)bundleIdentifier { \
    return bundleIdentifier.length == 0 ? nil : MFRouterStubWorkers(self)[bundleIdentifier]; \
} \
- (NSArray *)bundleSessionsSnapshot { return [MFRouterStubWorkers(self).allValues copy] ?: @[]; } \
- (NSArray<NSString *> *)bundleSessionBundleIdentifiersSnapshot { \
    return [MFRouterStubWorkers(self).allKeys sortedArrayUsingSelector:@selector(compare:)] ?: @[]; \
} \
- (BOOL)detachWorkerForBundleIdentifier:(NSString *)bundleIdentifier { \
    NSMutableDictionary *workers = MFRouterStubWorkers(self); \
    if (bundleIdentifier.length == 0 || workers[bundleIdentifier] == nil) return NO; \
    [workers removeObjectForKey:bundleIdentifier]; \
    return YES; \
} \
- (BOOL)registerWorker:(id)worker { \
    id facade = MFRouterStubValue(worker, @"bundleSession"); \
    NSString *bundle = MFRouterStubValue(worker, @"bundleIdentifier"); \
    NSMutableDictionary *workers = MFRouterStubWorkers(self); \
    if (facade == nil || bundle.length == 0 || workers == nil) return NO; \
    workers[bundle] = facade; \
    return YES; \
} \
- (id)workerForBundleIdentifier:(NSString *)bundleIdentifier { \
    return MFRouterStubValue([self bundleSessionForBundleIdentifier:bundleIdentifier], @"workerComponent"); \
} \
- (id)retainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier { return MFRouterStubRetained(self)[bundleIdentifier]; } \
- (void)setRetainedBackgroundTask:(id)task forBundleIdentifier:(NSString *)bundleIdentifier { MFRouterStubRetained(self)[bundleIdentifier] = task; } \
- (void)removeRetainedBackgroundTaskForBundleIdentifier:(NSString *)bundleIdentifier { [MFRouterStubRetained(self) removeObjectForKey:bundleIdentifier]; } \
- (BOOL)removeRetainedBackgroundTask:(id)task forBundleIdentifier:(NSString *)bundleIdentifier { \
    if (task == nil || MFRouterStubRetained(self)[bundleIdentifier] != task) return NO; \
    [MFRouterStubRetained(self) removeObjectForKey:bundleIdentifier]; \
    return YES; \
} \
- (void)removeRetainedBackgroundTasksForBundleIdentifiers:(NSArray<NSString *> *)bundleIdentifiers { [MFRouterStubRetained(self) removeObjectsForKeys:bundleIdentifiers]; } \
- (void)enumerateRetainedBackgroundTasksUsingBlock:(void (NS_NOESCAPE ^)(NSString *bundleIdentifier, id task, BOOL *stop))block { [MFRouterStubRetained(self) enumerateKeysAndObjectsUsingBlock:block]; } \
- (NSUInteger)retainedBackgroundTaskCount { return MFRouterStubRetained(self).count; } \
@end
