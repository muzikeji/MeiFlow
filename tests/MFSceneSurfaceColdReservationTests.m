#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>

#import "../SmallWindow/Scene/MFSceneSurfaceColdCandidate.h"
#import "../SmallWindow/Scene/MFSceneSurfaceHandoffRegistry.h"

static void MFRunMainLoopUntil(BOOL (^condition)(void),
                               NSTimeInterval timeout) {
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:timeout];
    while (!condition() && deadline.timeIntervalSinceNow > 0.0) {
        [[NSRunLoop mainRunLoop]
            runMode:NSDefaultRunLoopMode
            beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
    }
}

static MFSceneSurfaceHandoffRegistry *MFFreshRegistry(void) {
    NSCAssert(NSThread.isMainThread, @"Registry tests must run on main");
    return [MFSceneSurfaceHandoffRegistry new];
}

static void MFTestColdReservationPromotion(void) {
    MFSceneSurfaceHandoffRegistry *registry = MFFreshRegistry();
    NSObject *scene = [NSObject new];
    NSObject *wrongScene = [NSObject new];
    __block MFSceneSurfaceColdCandidate *received = nil;
    __block NSUInteger activationCount = 0;

    NSString *reservation = [registry
        reserveColdHandoffForBundleIdentifier:@"app.cold"
                               openGeneration:7
                             targetAspectValue:2
                                      timeout:1.0
                             candidateHandler:
        ^(MFSceneSurfaceColdCandidate *candidate) {
            received = candidate;
        }];
    NSCAssert(reservation.length > 0, @"cold reservation must arm");
    NSCAssert([registry.pendingColdReservationBundleIdentifier
        isEqualToString:@"app.cold"], @"pending bundle must be exact");
    NSCAssert(registry.pendingColdReservationTargetAspectValue == 2,
              @"Owner admission must read the reserved target aspect");
    NSCAssert([registry
        reserveColdHandoffForBundleIdentifier:@"app.second"
                               openGeneration:8
                             targetAspectValue:2
                                      timeout:1.0
                             candidateHandler:
        ^(__unused MFSceneSurfaceColdCandidate *candidate) {}] == nil,
        @"only one global cold reservation may be active");

    NSCAssert(![registry offerAssignmentSourceForColdScene:scene
        bundleIdentifier:@"app.wrong"
        nativeSourceSize:CGSizeMake(852.0, 393.0)
        activation:^{}], @"wrong bundle must not consume reservation");
    NSCAssert(![registry offerAssignmentSourceForColdScene:scene
        bundleIdentifier:@"app.cold"
        nativeSourceSize:CGSizeMake(393.0, 852.0)
        activation:^{}], @"wrong native aspect must not consume reservation");

    NSCAssert([registry offerAssignmentSourceForColdScene:scene
        bundleIdentifier:@"app.cold"
        nativeSourceSize:CGSizeMake(852.0, 393.0)
        activation:^{
            activationCount += 1;
        }], @"matching candidate must be accepted");
    NSCAssert([registry hasPendingClaimForScene:scene],
              @"candidate must immediately satisfy exact-consumer gate");
    NSCAssert(registry.pendingColdReservationBundleIdentifier == nil,
              @"offered reservation must not invite another Owner candidate");
    NSCAssert(registry.pendingColdReservationTargetAspectValue == 0,
              @"offered reservation must stop advertising candidate aspect");

    MFRunMainLoopUntil(^BOOL{
        return received != nil;
    }, 0.25);
    NSCAssert(received != nil, @"candidate handler must run asynchronously");
    NSCAssert([received.reservationIdentifier isEqualToString:reservation],
              @"candidate must preserve reservation identity");
    NSCAssert([received.bundleIdentifier isEqualToString:@"app.cold"],
              @"candidate must preserve bundle identity");
    NSCAssert(received.openGeneration == 7,
              @"candidate must preserve open generation");
    NSCAssert(received.scene == scene,
              @"candidate must preserve exact Scene pointer");
    NSCAssert(CGSizeEqualToSize(
        received.nativeSourceSize, CGSizeMake(852.0, 393.0)),
        @"candidate must preserve native source size");

    NSCAssert(![registry offerAssignmentSourceForColdScene:scene
        bundleIdentifier:@"app.cold"
        nativeSourceSize:CGSizeMake(852.0, 393.0)
        activation:^{}], @"a candidate can be offered only once");
    NSCAssert(![registry bindColdReservationIdentifier:reservation
        scene:wrongScene
        bundleIdentifier:@"app.cold"
        openGeneration:7], @"bind Scene must equal candidate Scene");
    NSCAssert(![registry bindColdReservationIdentifier:reservation
        scene:scene
        bundleIdentifier:@"app.cold"
        openGeneration:8], @"bind generation must remain exact");
    NSCAssert([registry bindColdReservationIdentifier:reservation
        scene:scene
        bundleIdentifier:@"app.cold"
        openGeneration:7], @"one exact bind must succeed");
    NSCAssert(![registry bindColdReservationIdentifier:reservation
        scene:scene
        bundleIdentifier:@"app.cold"
        openGeneration:7], @"second bind must fail even with same identity");

    __block BOOL claimTimedOut = NO;
    [registry claimHandoffForScene:scene
                          timeout:0.2
                       completion:^(__unused MFSceneSurfaceHandoff *handoff,
                                    NSError *error) {
        claimTimedOut = error != nil;
    }];
    NSCAssert(activationCount == 0,
              @"activation must not run in the claim call stack");
    NSDictionary<NSString *, id> *snapshot = registry.diagnosticSnapshot;
    NSCAssert([snapshot[@"waiterCount"] unsignedIntegerValue] == 1,
              @"waiter must exist before deferred activation");
    MFRunMainLoopUntil(^BOOL{
        return activationCount == 1;
    }, 0.25);
    NSCAssert(activationCount == 1,
              @"deferred activation must execute exactly once");
    NSCAssert(!claimTimedOut,
              @"claim timeout must not precede activation observation");
}

static void MFTestCancellationAndExpiry(void) {
    MFSceneSurfaceHandoffRegistry *cancelRegistry = MFFreshRegistry();
    NSString *cancelReservation = [cancelRegistry
        reserveColdHandoffForBundleIdentifier:@"app.cancel"
                               openGeneration:1
                             targetAspectValue:1
                                      timeout:1.0
                             candidateHandler:
        ^(__unused MFSceneSurfaceColdCandidate *candidate) {}];
    NSCAssert(cancelReservation.length > 0, @"cancel fixture must arm");
    [cancelRegistry cancelReservationIdentifier:cancelReservation
                                         reason:@"test-cancel"];
    NSCAssert(cancelRegistry.pendingColdReservationBundleIdentifier == nil,
              @"cancel must release pending bundle");
    NSCAssert([cancelRegistry.diagnosticSnapshot[@"reservationCount"]
        unsignedIntegerValue] == 0,
        @"cancel must remove reservation");

    MFSceneSurfaceHandoffRegistry *expiryRegistry = MFFreshRegistry();
    __block BOOL candidateDelivered = NO;
    NSString *expiryReservation = [expiryRegistry
        reserveColdHandoffForBundleIdentifier:@"app.expire"
                               openGeneration:2
                             targetAspectValue:2
                                      timeout:0.5
                             candidateHandler:
        ^(__unused MFSceneSurfaceColdCandidate *candidate) {
            candidateDelivered = YES;
        }];
    NSCAssert(expiryReservation.length > 0, @"expiry fixture must arm");
    MFRunMainLoopUntil(^BOOL{
        return [expiryRegistry.diagnosticSnapshot[@"reservationCount"]
            unsignedIntegerValue] == 0;
    }, 0.75);
    NSCAssert([expiryRegistry.diagnosticSnapshot[@"reservationCount"]
        unsignedIntegerValue] == 0,
        @"bounded timeout must remove unoffered reservation");
    NSCAssert(!candidateDelivered,
              @"expiry must not fabricate a candidate callback");
}

int main(void) {
    @autoreleasepool {
        MFTestColdReservationPromotion();
        MFTestCancellationAndExpiry();
    }
    puts("MFSceneSurfaceColdReservationTests passed");
    return 0;
}
