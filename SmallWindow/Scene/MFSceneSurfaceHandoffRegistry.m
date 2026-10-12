#import "MFSceneSurfaceHandoffRegistry.h"

#import "MFSceneSurfaceColdCandidate.h"
#import "MFSceneSurfaceHandoff.h"
#include <math.h>

static NSErrorDomain const MFSceneSurfaceHandoffRegistryErrorDomain =
    @"com.xcode.meiflow.scene-surface-handoff-registry";

@protocol MFSceneSurfaceRegistrySceneProviding <NSObject>
@property (nonatomic, strong, readonly) id scene;
@end

static BOOL MFSceneSurfaceColdAspectMatchesSize(NSInteger aspectValue,
                                                CGSize size) {
    if (!isfinite(size.width) || !isfinite(size.height) ||
        size.width <= 0.0 || size.height <= 0.0 ||
        fabs(size.width - size.height) <= 0.5) {
        return NO;
    }
    if (aspectValue == 1) {
        return size.height > size.width;
    }
    if (aspectValue == 2) {
        return size.width > size.height;
    }
    return NO;
}

@interface MFSceneSurfaceHandoffWaiter : NSObject
@property (nonatomic, strong) id scene;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, copy) MFSceneSurfaceHandoffClaimCompletion completion;
@property (nonatomic, copy) MFSceneSurfacePresentationPreparation preparation;
@property (nonatomic, strong) id preparedPresenter;
@property (nonatomic, strong) MFSceneSurfaceHandoff *preparedHandoff;
@property (nonatomic, assign) BOOL preparingPresentation;
@property (nonatomic, assign) BOOL activationReturned;
@end
@implementation MFSceneSurfaceHandoffWaiter
@end

typedef NS_ENUM(NSUInteger, MFSceneSurfaceHandoffReservationMode) {
    MFSceneSurfaceHandoffReservationModeExactScene = 0,
    MFSceneSurfaceHandoffReservationModeColdBundle
};

@interface MFSceneSurfaceHandoffReservation : NSObject
@property (nonatomic, assign) MFSceneSurfaceHandoffReservationMode mode;
@property (nonatomic, strong, nullable) id scene;
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong, nullable) MFSceneSurfaceHandoff *handoff;
@property (nonatomic, copy, nullable)
    MFSceneSurfaceHandoffSourceOfferHandler sourceOfferHandler;
@property (nonatomic, copy, nullable)
    MFSceneSurfaceColdCandidateHandler coldCandidateHandler;
@property (nonatomic, copy, nullable) dispatch_block_t activation;
@property (nonatomic, assign) BOOL sourceOffered;
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) NSUInteger openGeneration;
@property (nonatomic, assign) NSInteger targetAspectValue;
@property (nonatomic, strong, nullable) NSDate *createdAt;
@property (nonatomic, strong, nullable) id candidateScene;
@property (nonatomic, assign) BOOL identityBound;
@end
@implementation MFSceneSurfaceHandoffReservation
@end

@interface MFSceneSurfaceHandoffRegistry ()
@property (nonatomic, strong) NSMutableArray<MFSceneSurfaceHandoff *>
    *handoffs;
@property (nonatomic, strong) NSMutableArray<MFSceneSurfaceHandoffWaiter *>
    *waiters;
@property (nonatomic, strong)
    NSMutableArray<MFSceneSurfaceHandoffReservation *> *reservations;
@end

@implementation MFSceneSurfaceHandoffRegistry

- (instancetype)init {
    self = [super init];
    if (self != nil) {
        _handoffs = [NSMutableArray array];
        _waiters = [NSMutableArray array];
        _reservations = [NSMutableArray array];
    }
    return self;
}

+ (instancetype)sharedRegistry {
    static MFSceneSurfaceHandoffRegistry *registry;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        registry = [MFSceneSurfaceHandoffRegistry new];
    });
    return registry;
}

- (NSString *)pendingColdReservationBundleIdentifier {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.mode ==
                MFSceneSurfaceHandoffReservationModeColdBundle &&
            !reservation.sourceOffered && !reservation.identityBound &&
            reservation.bundleIdentifier.length > 0) {
            return reservation.bundleIdentifier;
        }
    }
    return nil;
}

- (NSInteger)pendingColdReservationTargetAspectValue {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.mode ==
                MFSceneSurfaceHandoffReservationModeColdBundle &&
            !reservation.sourceOffered && !reservation.identityBound) {
            return reservation.targetAspectValue;
        }
    }
    return 0;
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
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.scene == scene ||
            (reservation.mode ==
                 MFSceneSurfaceHandoffReservationModeColdBundle &&
             reservation.sourceOffered &&
             reservation.candidateScene == scene)) {
            return YES;
        }
    }
    return NO;
}

- (NSString *)reserveHandoffForScene:(id)scene
                               timeout:(NSTimeInterval)timeout
                    sourceOfferHandler:
        (MFSceneSurfaceHandoffSourceOfferHandler)sourceOfferHandler {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (scene == nil || [self hasPendingClaimForScene:scene]) {
        return nil;
    }
    MFSceneSurfaceHandoffReservation *reservation =
        [MFSceneSurfaceHandoffReservation new];
    reservation.mode = MFSceneSurfaceHandoffReservationModeExactScene;
    reservation.scene = scene;
    reservation.identifier = NSUUID.UUID.UUIDString;
    reservation.sourceOfferHandler = sourceOfferHandler;
    [self.reservations addObject:reservation];
    NSTimeInterval boundedTimeout = MIN(MAX(timeout, 0.5), 10.0);
    NSLog(@"[MeiFlow] small-window handoff stage=reservation-armed-v181 scene=%p reservation=%@ timeout=%.3f waiterCount=%lu reservationCount=%lu businessMutation=0",
          (__bridge void *)scene,
          reservation.identifier,
          boundedTimeout,
          (unsigned long)self.waiters.count,
          (unsigned long)self.reservations.count);
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(boundedTimeout * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        NSUInteger index = [self.reservations
            indexOfObjectIdenticalTo:reservation];
        if (index == NSNotFound) {
            return;
        }
        [self.reservations removeObjectAtIndex:index];
        MFSceneSurfaceHandoff *reservedHandoff = reservation.handoff;
        if (reservedHandoff != nil && !reservedHandoff.claimed) {
            [self.handoffs removeObjectIdenticalTo:reservedHandoff];
            [reservedHandoff closeWithReason:@"reservation-expired-v181"
                                  completion:^(__unused NSError *error) {}];
        }
        NSLog(@"[MeiFlow] small-window handoff stage=reservation-expired-v181 scene=%p reservation=%@ waiterCount=%lu reservationCount=%lu businessMutation=0",
              (__bridge void *)scene,
              reservation.identifier,
              (unsigned long)self.waiters.count,
              (unsigned long)self.reservations.count);
    });
    return reservation.identifier;
}

- (NSString *)reserveColdHandoffForBundleIdentifier:
        (NSString *)bundleIdentifier
                                           openGeneration:
        (NSUInteger)openGeneration
                                         targetAspectValue:
        (NSInteger)targetAspectValue
                                                   timeout:
        (NSTimeInterval)timeout
                                          candidateHandler:
        (MFSceneSurfaceColdCandidateHandler)candidateHandler {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    BOOL aspectResolved = targetAspectValue == 1 || targetAspectValue == 2;
    if (bundleIdentifier.length == 0 || openGeneration == 0 ||
        !aspectResolved || candidateHandler == nil) {
        return nil;
    }
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.mode ==
                MFSceneSurfaceHandoffReservationModeColdBundle) {
            return nil;
        }
    }

    MFSceneSurfaceHandoffReservation *reservation =
        [MFSceneSurfaceHandoffReservation new];
    reservation.mode = MFSceneSurfaceHandoffReservationModeColdBundle;
    reservation.identifier = NSUUID.UUID.UUIDString;
    reservation.bundleIdentifier = [bundleIdentifier copy];
    reservation.openGeneration = openGeneration;
    reservation.targetAspectValue = targetAspectValue;
    reservation.createdAt = [NSDate date];
    reservation.coldCandidateHandler = candidateHandler;
    [self.reservations addObject:reservation];

    NSTimeInterval boundedTimeout = MIN(MAX(timeout, 0.5), 10.0);
    NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-reservation-armed-v185 bundle=%@ generation=%lu reservation=%@ targetAspect=%ld timeout=%.3f waiterCount=%lu reservationCount=%lu businessMutation=0",
          reservation.bundleIdentifier,
          (unsigned long)reservation.openGeneration,
          reservation.identifier,
          (long)reservation.targetAspectValue,
          boundedTimeout,
          (unsigned long)self.waiters.count,
          (unsigned long)self.reservations.count);
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(boundedTimeout * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        NSUInteger index = [self.reservations
            indexOfObjectIdenticalTo:reservation];
        if (index == NSNotFound) {
            return;
        }
        [self.reservations removeObjectAtIndex:index];
        reservation.coldCandidateHandler = nil;
        reservation.sourceOfferHandler = nil;
        reservation.activation = nil;
        MFSceneSurfaceHandoff *reservedHandoff = reservation.handoff;
        if (reservedHandoff != nil && !reservedHandoff.claimed) {
            [self.handoffs removeObjectIdenticalTo:reservedHandoff];
            [reservedHandoff closeWithReason:
                @"cold-bootstrap-reservation-expired-v185"
                                  completion:^(__unused NSError *error) {}];
        }
        NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-timeout-v185 bundle=%@ generation=%lu reservation=%@ candidateOffered=%d identityBound=%d waiterCount=%lu reservationCount=%lu businessMutation=bounded-reservation-cleanup",
              reservation.bundleIdentifier ?: @"",
              (unsigned long)reservation.openGeneration,
              reservation.identifier ?: @"",
              reservation.sourceOffered,
              reservation.identityBound,
              (unsigned long)self.waiters.count,
              (unsigned long)self.reservations.count);
    });
    return reservation.identifier;
}

- (BOOL)offerAssignmentSourceForColdScene:(id)scene
                         bundleIdentifier:(NSString *)bundleIdentifier
                         nativeSourceSize:(CGSize)nativeSourceSize
                               activation:(dispatch_block_t)activation {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (scene == nil || bundleIdentifier.length == 0 || activation == nil) {
        return NO;
    }
    MFSceneSurfaceHandoffReservation *matched = nil;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.mode ==
                MFSceneSurfaceHandoffReservationModeColdBundle &&
            !reservation.sourceOffered && !reservation.identityBound &&
            reservation.handoff == nil &&
            [reservation.bundleIdentifier isEqualToString:
                bundleIdentifier] &&
            MFSceneSurfaceColdAspectMatchesSize(
                reservation.targetAspectValue, nativeSourceSize)) {
            matched = reservation;
            break;
        }
    }
    if (matched == nil) {
        return NO;
    }

    matched.sourceOffered = YES;
    matched.candidateScene = scene;
    matched.activation = activation;
    MFSceneSurfaceColdCandidateHandler handler =
        matched.coldCandidateHandler;
    MFSceneSurfaceColdCandidate *candidate =
        [[MFSceneSurfaceColdCandidate alloc]
            initWithReservationIdentifier:matched.identifier
                         bundleIdentifier:matched.bundleIdentifier
                           openGeneration:matched.openGeneration
                                    scene:scene
                         nativeSourceSize:nativeSourceSize];
    NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-candidate-offered-v185 bundle=%@ generation=%lu reservation=%@ scene=%p nativeSourceWidth=%.3f nativeSourceHeight=%.3f activationDeferredUntilWaiter=1 identityBound=0 businessMutation=0",
          matched.bundleIdentifier,
          (unsigned long)matched.openGeneration,
          matched.identifier,
          (__bridge void *)scene,
          nativeSourceSize.width,
          nativeSourceSize.height);
    if (handler != nil) {
        dispatch_async(dispatch_get_main_queue(), ^{
            handler(candidate);
        });
    }
    return YES;
}

- (BOOL)bindColdReservationIdentifier:(NSString *)identifier
                                scene:(id)scene
                     bundleIdentifier:(NSString *)bundleIdentifier
                       openGeneration:(NSUInteger)openGeneration {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (identifier.length == 0 || scene == nil ||
        bundleIdentifier.length == 0 || openGeneration == 0) {
        return NO;
    }
    MFSceneSurfaceHandoffReservation *matched = nil;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.mode ==
                MFSceneSurfaceHandoffReservationModeColdBundle &&
            [reservation.identifier isEqualToString:identifier]) {
            matched = reservation;
            break;
        }
    }
    BOOL exact = matched != nil && matched.sourceOffered &&
        !matched.identityBound && matched.candidateScene == scene &&
        [matched.bundleIdentifier isEqualToString:bundleIdentifier] &&
        matched.openGeneration == openGeneration;
    if (!exact) {
        return NO;
    }
    matched.scene = scene;
    matched.identityBound = YES;
    matched.coldCandidateHandler = nil;
    NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-exact-identity-bound-v185 bundle=%@ generation=%lu reservation=%@ scene=%p sourceOffered=1 activationDeferredUntilWaiter=1 businessMutation=reservation-key-promoted-to-exact-scene",
          matched.bundleIdentifier,
          (unsigned long)matched.openGeneration,
          matched.identifier,
          (__bridge void *)scene);
    return YES;
}

- (BOOL)offerAssignmentSourceForReservedScene:(id)scene
                                    activation:(dispatch_block_t)activation {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (scene == nil || activation == nil) {
        return NO;
    }
    MFSceneSurfaceHandoffReservation *matched = nil;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.scene == scene && !reservation.sourceOffered &&
            reservation.handoff == nil) {
            matched = reservation;
            break;
        }
    }
    if (matched == nil) {
        return NO;
    }
    matched.sourceOffered = YES;
    matched.activation = activation;
    MFSceneSurfaceHandoffSourceOfferHandler handler =
        matched.sourceOfferHandler;
    NSLog(@"[MeiFlow] small-window handoff stage=assignment-source-offered-v182 scene=%p reservation=%@ sourceOffered=1 activationDeferredUntilWaiter=1 waiterCount=%lu reservationCount=%lu businessMutation=0",
          (__bridge void *)scene,
          matched.identifier,
          (unsigned long)self.waiters.count,
          (unsigned long)self.reservations.count);
    if (handler != nil) {
        NSString *identifier = matched.identifier;
        dispatch_async(dispatch_get_main_queue(), ^{
            handler(identifier);
        });
    }
    return YES;
}

- (void)cancelReservationIdentifier:(NSString *)identifier
                              reason:(NSString *)reason {
    if (!NSThread.isMainThread) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self cancelReservationIdentifier:identifier reason:reason];
        });
        return;
    }
    if (identifier.length == 0) {
        return;
    }
    MFSceneSurfaceHandoffReservation *matched = nil;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if ([reservation.identifier isEqualToString:identifier]) {
            matched = reservation;
            break;
        }
    }
    if (matched == nil) {
        return;
    }
    [self.reservations removeObjectIdenticalTo:matched];
    BOOL coldReservation = matched.mode ==
        MFSceneSurfaceHandoffReservationModeColdBundle;
    matched.sourceOfferHandler = nil;
    matched.coldCandidateHandler = nil;
    matched.activation = nil;
    MFSceneSurfaceHandoff *reservedHandoff = matched.handoff;
    if (reservedHandoff != nil && !reservedHandoff.claimed) {
        [self.handoffs removeObjectIdenticalTo:reservedHandoff];
        [reservedHandoff closeWithReason:
            [NSString stringWithFormat:@"reservation-cancelled-v181:%@",
                                       reason ?: @""]
                              completion:^(__unused NSError *error) {}];
    }
    NSLog(@"[MeiFlow] small-window handoff stage=reservation-cancelled-v181 scene=%p reservation=%@ reason=%@ waiterCount=%lu reservationCount=%lu businessMutation=0",
          (__bridge void *)(matched.scene ?: matched.candidateScene),
          identifier,
          reason ?: @"",
          (unsigned long)self.waiters.count,
          (unsigned long)self.reservations.count);
    if (coldReservation) {
        NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-cancelled-v185 bundle=%@ generation=%lu reservation=%@ reason=%@ candidateOffered=%d identityBound=%d businessMutation=bounded-reservation-cleanup",
              matched.bundleIdentifier ?: @"",
              (unsigned long)matched.openGeneration,
              identifier,
              reason ?: @"",
              matched.sourceOffered,
              matched.identityBound);
    }
}

- (BOOL)publishHandoff:(MFSceneSurfaceHandoff *)handoff {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    if (handoff == nil || handoff.closed || handoff.claimed) {
        return NO;
    }
    id scene = [(id<MFSceneSurfaceRegistrySceneProviding>)
        handoff.presentationLease scene];
    for (MFSceneSurfaceHandoff *existing in self.handoffs) {
        if (!existing.closed &&
            [(id<MFSceneSurfaceRegistrySceneProviding>)
                existing.presentationLease scene] == scene) {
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
    if (matchedWaiter.preparedHandoff != nil) return NO;
    if (matchedWaiter != nil && [handoff claimForScene:scene]) {
        if (matchedWaiter.preparedPresenter != nil) {
            // The native setter is on the activate stack. Deliver the consumer
            // only once activate returns, not from inside that setter.
            matchedWaiter.preparedHandoff = handoff;
            if (matchedWaiter.activationReturned) {
                id presenter = matchedWaiter.preparedPresenter;
                dispatch_async(dispatch_get_main_queue(), ^{
                    [self finishPreparedActivationForScene:scene presenter:presenter succeeded:YES];
                });
            }
            return YES;
        }
        [self.waiters removeObjectIdenticalTo:matchedWaiter];
        matchedWaiter.completion(handoff, nil);
        return YES;
    }
    MFSceneSurfaceHandoffReservation *matchedReservation = nil;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.scene == scene) {
            matchedReservation = reservation;
            break;
        }
    }
    if (matchedReservation != nil) {
        matchedReservation.handoff = handoff;
        NSLog(@"[MeiFlow] small-window handoff stage=reservation-published-v181 scene=%p reservation=%@ handoff=%@ claimed=0 storedForExactProvider=1 businessMutation=0",
              (__bridge void *)scene,
              matchedReservation.identifier,
              handoff.identifier ?: @"");
    }
    [self.handoffs addObject:handoff];
    return YES;
}

- (void)claimHandoffForScene:(id)scene
                     timeout:(NSTimeInterval)timeout
                  completion:(MFSceneSurfaceHandoffClaimCompletion)completion {
    [self claimHandoffForScene:scene timeout:timeout preparePresentation:nil completion:completion];
}

- (void)claimHandoffForScene:(id)scene
                     timeout:(NSTimeInterval)timeout
         preparePresentation:(MFSceneSurfacePresentationPreparation)preparation
                  completion:(MFSceneSurfaceHandoffClaimCompletion)completion {
    NSAssert(NSThread.isMainThread,
             @"Scene Surface handoffs are main-thread serialized.");
    for (MFSceneSurfaceHandoff *handoff in [self.handoffs copy]) {
        if ([(id<MFSceneSurfaceRegistrySceneProviding>)
                handoff.presentationLease scene] == scene &&
            [handoff claimForScene:scene]) {
            [self.handoffs removeObjectIdenticalTo:handoff];
            MFSceneSurfaceHandoffReservation *matchedReservation = nil;
            for (MFSceneSurfaceHandoffReservation *reservation in
                    self.reservations) {
                if (reservation.scene == scene) {
                    matchedReservation = reservation;
                    break;
                }
            }
            if (matchedReservation != nil) {
                [self.reservations
                    removeObjectIdenticalTo:matchedReservation];
                NSLog(@"[MeiFlow] small-window handoff stage=reservation-consumed-published-v181 scene=%p reservation=%@ handoff=%@ businessMutation=0",
                      (__bridge void *)scene,
                      matchedReservation.identifier,
                      handoff.identifier ?: @"");
            }
            completion(handoff, nil);
            return;
        }
    }
    MFSceneSurfaceHandoffReservation *matchedReservation = nil;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.scene == scene) {
            matchedReservation = reservation;
            break;
        }
    }
    dispatch_block_t activation = nil;
    BOOL sourceOffered = NO;
    BOOL coldPromotion = NO;
    NSString *promotedReservationIdentifier = @"";
    if (matchedReservation != nil) {
        activation = matchedReservation.activation;
        sourceOffered = matchedReservation.sourceOffered;
        coldPromotion = matchedReservation.mode ==
            MFSceneSurfaceHandoffReservationModeColdBundle;
        promotedReservationIdentifier =
            matchedReservation.identifier ?: @"";
        [self.reservations removeObjectIdenticalTo:matchedReservation];
        matchedReservation.activation = nil;
        matchedReservation.sourceOfferHandler = nil;
        matchedReservation.coldCandidateHandler = nil;
    }
    MFSceneSurfaceHandoffWaiter *waiter = [MFSceneSurfaceHandoffWaiter new];
    waiter.scene = scene;
    waiter.identifier = NSUUID.UUID.UUIDString;
    waiter.completion = completion;
    waiter.preparation = preparation;
    [self.waiters addObject:waiter];
    if (matchedReservation != nil) {
        NSLog(@"[MeiFlow] small-window handoff stage=reservation-promoted-to-waiter-v182 scene=%p reservation=%@ waiterCountAfter=%lu sourceOffered=%d assignmentActivationScheduled=%d businessMutation=0",
              (__bridge void *)scene,
              promotedReservationIdentifier,
              (unsigned long)self.waiters.count,
              sourceOffered,
              activation != nil);
        if (coldPromotion) {
            NSLog(@"[MeiFlow] small-window handoff stage=cold-bootstrap-reservation-promoted-v185 scene=%p reservation=%@ waiterCountAfter=%lu sourceOffered=%d identityBound=1 activationScheduled=%d businessMutation=exact-provider-waiter-before-owner-activation",
                  (__bridge void *)scene,
                  promotedReservationIdentifier,
                  (unsigned long)self.waiters.count,
                  sourceOffered,
                  activation != nil);
        }
        if (activation != nil) {
            dispatch_async(dispatch_get_main_queue(), activation);
        }
    }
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
        [waiter.preparedHandoff closeWithReason:@"prepared-receiver-timeout-v353" completion:^(__unused NSError *error) {}];
        NSError *error = [NSError errorWithDomain:
            MFSceneSurfaceHandoffRegistryErrorDomain
            code:1
            userInfo:@{NSLocalizedDescriptionKey:
                @"The exact Scene handoff was not published before timeout."}];
        waiter.completion(nil, error);
    });
}

- (BOOL)preparePresentationForScene:(id)scene presenter:(id)presenter view:(UIView *)view {
    NSAssert(NSThread.isMainThread, @"Receiver preparation is main-thread serialized.");
    MFSceneSurfaceHandoffWaiter *match = nil;
    for (MFSceneSurfaceHandoffWaiter *waiter in self.waiters) {
        if (waiter.scene != scene) continue;
        if (match != nil) return NO;
        match = waiter;
    }
    // Reservations and legacy consumers retain their existing activation path.
    if (match.preparation == nil) return YES;
    if (match.preparingPresentation || match.preparedPresenter != nil || !presenter || !view) return NO;
    match.preparingPresentation = YES;
    BOOL mounted = NO;
    @try { mounted = match.preparation(presenter, view); }
    @catch (__unused NSException *exception) { mounted = NO; }
    match.preparingPresentation = NO;
    if (![self.waiters containsObject:match]) return NO;
    if (mounted) {
        match.preparedPresenter = presenter;
        return YES;
    }
    [self.waiters removeObjectIdenticalTo:match];
    match.completion(nil, [NSError errorWithDomain:MFSceneSurfaceHandoffRegistryErrorDomain code:3
        userInfo:@{NSLocalizedDescriptionKey:@"The exact inactive presentation could not be mounted before activation."}]);
    return NO;
}

- (void)finishPreparedActivationForScene:(id)scene presenter:(id)presenter succeeded:(BOOL)succeeded {
    NSAssert(NSThread.isMainThread, @"Receiver activation is main-thread serialized.");
    for (MFSceneSurfaceHandoffWaiter *waiter in self.waiters.copy) {
        if (waiter.scene != scene || waiter.preparedPresenter != presenter) continue;
        waiter.activationReturned = YES;
        // Some native owners assign after activate returns. The receiving view
        // is already mounted; retain the existing bounded waiter, not a second
        // activation, and deliver outside the later setter's stack.
        if (succeeded && waiter.preparedHandoff == nil) return;
        [self.waiters removeObjectIdenticalTo:waiter];
        MFSceneSurfaceHandoff *handoff = waiter.preparedHandoff;
        waiter.preparation = nil;
        waiter.preparedHandoff = nil;
        waiter.preparedPresenter = nil;
        if (succeeded && handoff != nil && handoff.claimed && !handoff.closed) {
            waiter.completion(handoff, nil);
        } else {
            [handoff closeWithReason:@"prepared-activation-failed-v353" completion:^(__unused NSError *error) {}];
            waiter.completion(nil, [NSError errorWithDomain:MFSceneSurfaceHandoffRegistryErrorDomain code:4
                userInfo:@{NSLocalizedDescriptionKey:@"Prepared activation did not publish an exact live handoff."}]);
        }
        return;
    }
}

- (BOOL)failPendingClaimForScene:(id)scene reason:(NSString *)reason {
    NSAssert(NSThread.isMainThread, @"Scene Surface handoffs are main-thread serialized.");
    MFSceneSurfaceHandoffWaiter *match = nil;
    for (MFSceneSurfaceHandoffWaiter *waiter in self.waiters) {
        if (waiter.scene != scene) continue;
        if (match != nil) return NO;
        match = waiter;
    }
    if (match == nil || match.preparingPresentation ||
        match.preparedPresenter != nil || match.preparedHandoff != nil) {
        return NO;
    }
    [self.waiters removeObjectIdenticalTo:match];
    NSLog(@"[MeiFlow] small-window handoff stage=claim-failed-fast-v355 scene=%p reason=%@ waiterCountAfter=%lu",
          (__bridge void *)scene, reason ?: @"", (unsigned long)self.waiters.count);
    match.completion(nil, [NSError errorWithDomain:MFSceneSurfaceHandoffRegistryErrorDomain code:5
        userInfo:@{NSLocalizedDescriptionKey:
            @"The exact Scene source cannot be verified, so no handoff will be published.",
            @"reason": reason ?: @""}]);
    return YES;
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
    NSUInteger coldReservationCount = 0;
    NSUInteger coldIdentityBoundCount = 0;
    for (MFSceneSurfaceHandoffReservation *reservation in
            self.reservations) {
        if (reservation.mode ==
                MFSceneSurfaceHandoffReservationModeColdBundle) {
            coldReservationCount += 1;
            if (reservation.identityBound) {
                coldIdentityBoundCount += 1;
            }
        }
    }
    return @{
        @"publishedCount": @(self.handoffs.count),
        @"waiterCount": @(self.waiters.count),
        @"reservationCount": @(self.reservations.count),
        @"coldReservationCount": @(coldReservationCount),
        @"coldIdentityBoundCount": @(coldIdentityBoundCount),
        @"pendingColdBundleIdentifier":
            self.pendingColdReservationBundleIdentifier ?: @"",
        @"handoffs": [self.handoffs valueForKey:@"diagnosticSnapshot"] ?: @[]
    };
}

@end
