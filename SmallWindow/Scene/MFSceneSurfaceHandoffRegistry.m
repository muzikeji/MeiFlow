#import "MFSceneSurfaceHandoffRegistry.h"

#import "MFScenePresentationLease.h"
#import "MFSceneSurfaceHandoff.h"

static NSErrorDomain const MFSceneSurfaceHandoffRegistryErrorDomain =
    @"com.xcode.meiflow.scene-surface-handoff-registry";

@interface MFSceneSurfaceHandoffWaiter : NSObject
@property (nonatomic, strong) id scene;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) MFSceneSurfaceHandoffClaimCompletion completion;
@end
@implementation MFSceneSurfaceHandoffWaiter
@end

@interface MFSceneSurfaceHandoffRegistry ()
@property (nonatomic, strong) NSMutableArray<MFSceneSurfaceHandoff *>
    *handoffs;
@property (nonatomic, strong) NSMutableArray<MFSceneSurfaceHandoffWaiter *>
    *waiters;
@end

@implementation MFSceneSurfaceHandoffRegistry

+ (instancetype)sharedRegistry {
    static MFSceneSurfaceHandoffRegistry *registry;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        registry = [MFSceneSurfaceHandoffRegistry new];
        registry.handoffs = [NSMutableArray array];
        registry.waiters = [NSMutableArray array];
    });
    return registry;
}

- (BOOL)hasPendingClaimForScene:(id)scene {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (scene == nil) {
        return NO;
    }
    for (MFSceneSurfaceHandoffWaiter *waiter in self.waiters) {
        if (waiter.scene == scene) {
            return YES;
        }
    }
    return NO;
}

- (BOOL)publishHandoff:(MFSceneSurfaceHandoff *)handoff {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (handoff == nil || handoff.closed || handoff.claimed) {
        return NO;
    }
    id scene = handoff.presentationLease.scene;
    for (MFSceneSurfaceHandoff *existing in self.handoffs) {
        if (!existing.closed && existing.presentationLease.scene == scene) {
            return NO;
        }
    }
    MFSceneSurfaceHandoffWaiter *matchedWaiter = nil;
    for (MFSceneSurfaceHandoffWaiter *waiter in self.waiters) {
        if (waiter.scene == scene) {
            matchedWaiter = waiter;
            break;
        }
    }
    if (matchedWaiter != nil && [handoff claimForScene:scene]) {
        [self.waiters removeObjectIdenticalTo:matchedWaiter];
        matchedWaiter.completion(handoff, nil);
        return YES;
    }
    [self.handoffs addObject:handoff];
    return YES;
}

- (void)claimHandoffForScene:(id)scene
                     timeout:(NSTimeInterval)timeout
                  completion:(MFSceneSurfaceHandoffClaimCompletion)completion {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    for (MFSceneSurfaceHandoff *handoff in [self.handoffs copy]) {
        if (handoff.presentationLease.scene == scene &&
            [handoff claimForScene:scene]) {
            [self.handoffs removeObjectIdenticalTo:handoff];
            completion(handoff, nil);
            return;
        }
    }
    MFSceneSurfaceHandoffWaiter *waiter = [MFSceneSurfaceHandoffWaiter new];
    waiter.scene = scene;
    waiter.identifier = NSUUID.UUID.UUIDString;
    waiter.completion = completion;
    [self.waiters addObject:waiter];
    NSTimeInterval boundedTimeout = MIN(MAX(timeout, 0.1), 3.0);
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(boundedTimeout * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        NSUInteger index = [self.waiters indexOfObjectIdenticalTo:waiter];
        if (index == NSNotFound) {
            return;
        }
        [self.waiters removeObjectAtIndex:index];
        NSError *error = [NSError errorWithDomain:
            MFSceneSurfaceHandoffRegistryErrorDomain
            code:1
            userInfo:@{NSLocalizedDescriptionKey:
                @"The exact Scene handoff was not published before timeout."}];
        waiter.completion(nil, error);
    });
}

- (void)discardHandoff:(MFSceneSurfaceHandoff *)handoff
                 reason:(NSString *)reason {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self discardHandoff:handoff reason:reason];
        });
        return;
    }
    if (handoff == nil || handoff.claimed) {
        return;
    }
    [self.handoffs removeObjectIdenticalTo:handoff];
    [handoff closeWithReason:reason completion:^(__unused NSError *error) {}];
}

- (NSDictionary<NSString *,id> *)diagnosticSnapshot {
    return @{
        @"publishedCount": @(self.handoffs.count),
        @"waiterCount": @(self.waiters.count),
        @"handoffs": [self.handoffs valueForKey:@"diagnosticSnapshot"] ?: @[]
    };
}

@end
