#import "MFHomeGestureContinuation.h"
#import "../../Runtime/MFPrivateABI.h"

#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

#if __has_include(<substrate.h>)
#import <substrate.h>
#else
#endif

// SBHomeGestureFinalDestination (21B91 NSStringFromSBHomeGestureFinalDestination):
// 0 CurrentLayoutState, 1 PreviousLayoutState, 2 NextLayoutState,
// 3 AppSwitcher, 4 HomeScreen.
static unsigned long const MFHomeGestureFinalDestinationHomeScreen = 4;
// An armed continuation that no gesture end consumes must not linger.
static CFTimeInterval const MFHomeGestureContinuationArmLifetime = 2.0;

// Returns the modifier response for the gesture end.
typedef id (*MFHomeGestureEndImplementation)(id, SEL, id);
typedef unsigned long (*MFHomeGestureDestinationImplementation)(id, SEL);
typedef BOOL (*MFHomeGestureBoolImplementation)(id, SEL);
typedef BOOL (*MFHomeGestureMultitaskingImplementation)(id, SEL, CGPoint, CGPoint);

static MFHomeGestureEndImplementation MFOriginalGestureEnd;
static MFHomeGestureDestinationImplementation MFOriginalFinalDestination;
static MFHomeGestureBoolImplementation MFOriginalPausedForFlyIn;
static MFHomeGestureMultitaskingImplementation MFOriginalInMultitasking;

static BOOL MFContinuationInstalled;
static BOOL MFContinuationAvailable;
static NSString *MFContinuationUnavailableReason = @"not-installed";
static BOOL MFContinuationArmed;
static CFTimeInterval MFContinuationArmedAt;
static NSString *MFContinuationBundle;
static BOOL MFContinuationForcingEnd;
static NSString *MFContinuationLastBundle;
static CFTimeInterval MFContinuationLastContinuedAt;
static NSUInteger MFContinuationArmCount, MFContinuationContinuedCount,
    MFContinuationFlyInSuppressedCount, MFContinuationMultitaskingSuppressedCount;

static BOOL MFContinuationArmedNow(void) {
    if (!MFContinuationArmed) return NO;
    if (CACurrentMediaTime() - MFContinuationArmedAt > MFHomeGestureContinuationArmLifetime) {
        MFContinuationArmed = NO;
        NSLog(@"[MeiFlow] home-gesture-continuation stage=expired-v358 bundle=%@",
              MFContinuationBundle ?: @"");
        return NO;
    }
    return YES;
}

static id MFHookedGestureEnd(id self, SEL _cmd, id event) {
    SEL isCanceled = NSSelectorFromString(@"isCanceled");
    SEL setCanceled = NSSelectorFromString(@"setCanceled:");
    if (!NSThread.isMainThread || !MFContinuationArmedNow() ||
        ![event respondsToSelector:isCanceled] || ![event respondsToSelector:setCanceled]) {
        return MFOriginalGestureEnd(self, _cmd, event);
    }
    BOOL wasCanceled = ((BOOL (*)(id, SEL))objc_msgSend)(event, isCanceled);
    // The shrink owns the App now; SpringBoard keeps the motion it was already
    // drawing and lands Home.
    if (wasCanceled) ((void (*)(id, SEL, BOOL))objc_msgSend)(event, setCanceled, NO);
    MFContinuationArmed = NO;
    MFContinuationForcingEnd = YES;
    id response = MFOriginalGestureEnd(self, _cmd, event);
    MFContinuationForcingEnd = NO;
    MFContinuationContinuedCount += 1;
    MFContinuationLastBundle = MFContinuationBundle;
    MFContinuationLastContinuedAt = CACurrentMediaTime();
    NSLog(@"[MeiFlow] home-gesture-continuation stage=continued-home-v358 bundle=%@ wasCanceled=%d armedForMs=%.0f",
          MFContinuationBundle ?: @"", wasCanceled,
          (MFContinuationLastContinuedAt - MFContinuationArmedAt) * 1000.0);
    return response;
}

static unsigned long MFHookedFinalDestination(id self, SEL _cmd) {
    if (MFContinuationForcingEnd) return MFHomeGestureFinalDestinationHomeScreen;
    return MFOriginalFinalDestination(self, _cmd);
}

static BOOL MFHookedPausedForFlyIn(id self, SEL _cmd) {
    if (MFContinuationArmedNow()) {
        MFContinuationFlyInSuppressedCount += 1;
        return NO;
    }
    return MFOriginalPausedForFlyIn(self, _cmd);
}

static BOOL MFHookedInMultitasking(id self, SEL _cmd, CGPoint location, CGPoint translation) {
    if (MFContinuationArmedNow()) {
        MFContinuationMultitaskingSuppressedCount += 1;
        return NO;
    }
    return MFOriginalInMultitasking(self, _cmd, location, translation);
}

static Method MFContinuationMethod(Class cls, NSString *selector, NSArray<NSString *> *types,
                                   NSMutableArray<NSString *> *mismatches) {
    Method method = cls == Nil ? NULL : class_getInstanceMethod(cls, NSSelectorFromString(selector));
    const char *encoding = method == NULL ? NULL : method_getTypeEncoding(method);
    NSString *actual = encoding == NULL ? @"missing" : @(encoding);
    if ([types containsObject:actual]) return method;
    [mismatches addObject:[NSString stringWithFormat:@"%@=%@", selector, actual]];
    return NULL;
}

@implementation MFHomeGestureContinuation

+ (BOOL)isAvailable {
    if (!NSThread.isMainThread) return MFContinuationAvailable;
    if (MFContinuationInstalled) return MFContinuationAvailable;
    MFContinuationInstalled = YES;
    Class modifier = NSClassFromString(@"SBHomeGestureSwitcherModifier");
    Class destination = NSClassFromString(@"SBHomeGestureFinalDestinationSwitcherModifier");
    Class event = NSClassFromString(@"SBGestureSwitcherModifierEvent");
    NSMutableArray<NSString *> *mismatches = [NSMutableArray array];
    Method gestureEnd = MFContinuationMethod(modifier, @"_updateForGestureDidEndWithEvent:",
        @[@"@24@0:8@16"], mismatches);
    Method finalDestination = MFContinuationMethod(destination, @"currentFinalDestination",
        @[@"Q16@0:8", @"q16@0:8"], mismatches);
    Method pausedForFlyIn = MFContinuationMethod(modifier, @"_hasPausedEnoughForFlyIn",
        @[@"B16@0:8"], mismatches);
    Method inMultitasking = MFContinuationMethod(modifier, @"_inMultitaskingForLocation:translation:",
        @[@"B48@0:8{CGPoint=dd}16{CGPoint=dd}32"], mismatches);
    Method isCanceled = MFContinuationMethod(event, @"isCanceled", @[@"B16@0:8"], mismatches);
    Method setCanceled = MFContinuationMethod(event, @"setCanceled:", @[@"v20@0:8B16"], mismatches);
    if (gestureEnd == NULL || finalDestination == NULL || pausedForFlyIn == NULL ||
        inMultitasking == NULL || isCanceled == NULL || setCanceled == NULL) {
        MFContinuationUnavailableReason = [mismatches componentsJoinedByString:@","];
        NSLog(@"[MeiFlow] home-gesture-continuation stage=unavailable-v358 mismatches=%@",
              MFContinuationUnavailableReason);
        return NO;
    }
    IMP original = NULL;
    MFPrivateABIInstallHook(@"home-gesture-continuation", modifier, NSSelectorFromString(@"_updateForGestureDidEndWithEvent:"), (IMP)MFHookedGestureEnd, &original);
    MFOriginalGestureEnd = (MFHomeGestureEndImplementation)original;
    original = NULL;
    MFPrivateABIInstallHook(@"home-gesture-continuation", destination, NSSelectorFromString(@"currentFinalDestination"), (IMP)MFHookedFinalDestination, &original);
    MFOriginalFinalDestination = (MFHomeGestureDestinationImplementation)original;
    original = NULL;
    MFPrivateABIInstallHook(@"home-gesture-continuation", modifier, NSSelectorFromString(@"_hasPausedEnoughForFlyIn"), (IMP)MFHookedPausedForFlyIn, &original);
    MFOriginalPausedForFlyIn = (MFHomeGestureBoolImplementation)original;
    original = NULL;
    MFPrivateABIInstallHook(@"home-gesture-continuation", modifier, NSSelectorFromString(@"_inMultitaskingForLocation:translation:"),
                    (IMP)MFHookedInMultitasking, &original);
    MFOriginalInMultitasking = (MFHomeGestureMultitaskingImplementation)original;
    MFContinuationAvailable = MFOriginalGestureEnd != NULL && MFOriginalFinalDestination != NULL &&
        MFOriginalPausedForFlyIn != NULL && MFOriginalInMultitasking != NULL;
    MFContinuationUnavailableReason = MFContinuationAvailable ? @"" : @"hook-install-failed";
    NSLog(@"[MeiFlow] home-gesture-continuation stage=installed-v358 available=%d",
          MFContinuationAvailable);
    return MFContinuationAvailable;
}

+ (BOOL)armForBundleIdentifier:(NSString *)bundleIdentifier {
    if (!NSThread.isMainThread || bundleIdentifier.length == 0 || ![self isAvailable]) return NO;
    MFContinuationArmed = YES;
    MFContinuationArmedAt = CACurrentMediaTime();
    MFContinuationBundle = [bundleIdentifier copy];
    MFContinuationArmCount += 1;
    return YES;
}

+ (void)disarmWithReason:(NSString *)reason {
    if (!MFContinuationArmed) return;
    MFContinuationArmed = NO;
    NSLog(@"[MeiFlow] home-gesture-continuation stage=disarmed-v358 bundle=%@ reason=%@",
          MFContinuationBundle ?: @"", reason ?: @"");
}

+ (BOOL)isArmed {
    return MFContinuationArmedNow();
}

+ (BOOL)continuedToHomeForBundleIdentifier:(NSString *)bundleIdentifier
                                    within:(NSTimeInterval)interval {
    if (bundleIdentifier.length == 0) return NO;
    // The live hand-over releases the gesture on the next main-queue turn;
    // the pipeline asks in between.
    if (MFContinuationArmedNow() && [MFContinuationBundle isEqualToString:bundleIdentifier]) return YES;
    return [MFContinuationLastBundle isEqualToString:bundleIdentifier] &&
        MFContinuationLastContinuedAt > 0 &&
        CACurrentMediaTime() - MFContinuationLastContinuedAt <= interval;
}

+ (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"available": @(MFContinuationAvailable),
        @"unavailableReason": MFContinuationUnavailableReason ?: @"",
        @"armed": @(MFContinuationArmed),
        @"armCount": @(MFContinuationArmCount),
        @"continuedCount": @(MFContinuationContinuedCount),
        @"flyInSuppressedCount": @(MFContinuationFlyInSuppressedCount),
        @"multitaskingSuppressedCount": @(MFContinuationMultitaskingSuppressedCount)
    };
}

@end
