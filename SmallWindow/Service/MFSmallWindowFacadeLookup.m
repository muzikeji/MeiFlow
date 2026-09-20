#import "MFSmallWindowFacadeLookup.h"

#import "MFSmallWindowRouter.h"
#import "MFSmallWindowService.h"
#import "MFSmallWindowWorker.h"

@interface MFSmallWindowService (MFSmallWindowFacadeLookupPrivate)
@property (nonatomic, strong, readonly, nullable)
    MFSmallWindowWorker *workerComponent;
@end

@interface MFSmallWindowFacadeLookup () {
    __weak MFSmallWindowRouter *_router;
}
@end

@implementation MFSmallWindowFacadeLookup

- (instancetype)initWithCapacity:(NSUInteger)numItems {
    (void)numItems;
    return [self initWithRouter:nil];
}

- (instancetype)initWithCoder:(NSCoder *)coder {
    (void)coder;
    return [self initWithRouter:nil];
}

- (instancetype)initWithRouter:(MFSmallWindowRouter * _Nullable)router {
    self = [super init];
    if (self != nil) _router = router;
    return self;
}

- (NSUInteger)count {
    return _router.serviceFacadeBundleIdentifiersSnapshot.count;
}

- (id)objectForKey:(id)key {
    if (![key isKindOfClass:NSString.class]) return nil;
    return [_router serviceFacadeForBundleIdentifier:key];
}

- (NSEnumerator *)keyEnumerator {
    return _router.serviceFacadeBundleIdentifiersSnapshot.objectEnumerator;
}

- (void)setObject:(id)object forKey:(id)key {
    if (![key isKindOfClass:NSString.class] ||
        ![object isKindOfClass:MFSmallWindowService.class]) return;
    MFSmallWindowService *facade = object;
    MFSmallWindowWorker *worker = facade.workerComponent;
    if (worker == nil ||
        ![worker.bundleIdentifier isEqualToString:(NSString *)key]) return;
    [worker bindServiceFacade:facade];
    [_router registerWorker:worker];
}

- (void)removeObjectForKey:(id)key {
    if (![key isKindOfClass:NSString.class]) return;
    MFSmallWindowWorker *worker =
        [_router workerForBundleIdentifier:(NSString *)key];
    if (worker != nil) [_router detachWorker:worker];
}

- (void)removeAllObjects {
    NSArray<MFSmallWindowWorker *> *workers =
        [_router.workersByBundle.allValues copy];
    for (MFSmallWindowWorker *worker in workers) {
        [_router detachWorker:worker];
    }
}

- (NSArray *)allValues {
    return _router.serviceFacadeWorkersSnapshot;
}

- (NSArray *)allKeys {
    return _router.serviceFacadeBundleIdentifiersSnapshot;
}

@end
