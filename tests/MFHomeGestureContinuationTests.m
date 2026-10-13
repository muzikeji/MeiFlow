// Actual MFHomeGestureContinuation hooks against SpringBoard-shaped doubles
// with the exact 21B91 selectors and type encodings.
#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import <QuartzCore/QuartzCore.h>
#import <objc/runtime.h>
#include <assert.h>
#import "SmallWindow/Interaction/MFHomeGestureContinuation.m"

void MSHookMessageEx(Class cls, SEL selector, IMP hook, IMP *old) {
    Method method = class_getInstanceMethod(cls, selector);
    IMP previous = method_setImplementation(method, hook);
    if (old) *old = previous;
}

@interface SBGestureSwitcherModifierEvent : NSObject
@property (nonatomic, getter=isCanceled) BOOL canceled;
@end
@implementation SBGestureSwitcherModifierEvent @end

@interface SBHomeGestureFinalDestinationSwitcherModifier : NSObject
- (unsigned long)currentFinalDestination;
@end
@implementation SBHomeGestureFinalDestinationSwitcherModifier
- (unsigned long)currentFinalDestination { return 0; }
@end

@interface SBHomeGestureSwitcherModifier : NSObject
@property SBHomeGestureFinalDestinationSwitcherModifier *finalDestinationModifier;
@property unsigned long response;
@property BOOL sawCanceled;
- (id)_updateForGestureDidEndWithEvent:(SBGestureSwitcherModifierEvent *)event;
- (BOOL)_hasPausedEnoughForFlyIn;
- (BOOL)_inMultitaskingForLocation:(CGPoint)location translation:(CGPoint)translation;
@end
@implementation SBHomeGestureSwitcherModifier
// Mirrors 21B91: the destination comes from the child modifier, and a
// cancelled gesture stays in the current layout (0).
- (id)_updateForGestureDidEndWithEvent:(SBGestureSwitcherModifierEvent *)event {
    unsigned long destination = [self.finalDestinationModifier currentFinalDestination];
    self.sawCanceled = event.isCanceled;
    self.response = event.isCanceled ? 0 : destination;
    return @(self.response);
}
- (BOOL)_hasPausedEnoughForFlyIn { return YES; }
- (BOOL)_inMultitaskingForLocation:(CGPoint)location translation:(CGPoint)translation {
    (void)location;(void)translation;return YES;
}
@end

static SBHomeGestureSwitcherModifier *Modifier(void) {
    SBHomeGestureSwitcherModifier *modifier = [SBHomeGestureSwitcherModifier new];
    modifier.finalDestinationModifier = [SBHomeGestureFinalDestinationSwitcherModifier new];
    return modifier;
}

int main(void) { @autoreleasepool {
    assert([MFHomeGestureContinuation isAvailable]);
    SBHomeGestureSwitcherModifier *modifier = Modifier();
    SBGestureSwitcherModifierEvent *event = [SBGestureSwitcherModifierEvent new];

    // Unarmed: SpringBoard's own behaviour is untouched.
    event.canceled = YES;[modifier _updateForGestureDidEndWithEvent:event];
    assert(modifier.response == 0 && modifier.sawCanceled);
    assert([modifier _hasPausedEnoughForFlyIn] && [modifier _inMultitaskingForLocation:CGPointZero translation:CGPointZero]);
    assert([[SBHomeGestureFinalDestinationSwitcherModifier new] currentFinalDestination] == 0);

    // Armed: no App Switcher fly-in, and the shrink's cancellation lands Home.
    assert(![MFHomeGestureContinuation continuedToHomeForBundleIdentifier:@"app" within:1]);
    assert([MFHomeGestureContinuation armForBundleIdentifier:@"app"] && [MFHomeGestureContinuation isArmed]);
    assert([MFHomeGestureContinuation continuedToHomeForBundleIdentifier:@"app" within:1] &&
           "an armed gesture already owns Home: no second, non-animated Home request");
    assert(![MFHomeGestureContinuation continuedToHomeForBundleIdentifier:@"other" within:1]);
    assert(![modifier _hasPausedEnoughForFlyIn] && ![modifier _inMultitaskingForLocation:CGPointZero translation:CGPointZero]);
    event.canceled = YES;id response = [modifier _updateForGestureDidEndWithEvent:event];
    assert(modifier.response == 4 && !modifier.sawCanceled && "a continued gesture finishes as HomeScreen");
    assert([response isEqual:@4] && "SpringBoard's response object is returned");
    assert(![MFHomeGestureContinuation isArmed] && "one gesture end consumes the continuation");
    assert([MFHomeGestureContinuation continuedToHomeForBundleIdentifier:@"app" within:1]);
    assert(![MFHomeGestureContinuation continuedToHomeForBundleIdentifier:@"other" within:1]);
    assert([[SBHomeGestureFinalDestinationSwitcherModifier new] currentFinalDestination] == 0 &&
           "the destination is forced only inside the continued end");

    // The next gesture is SpringBoard's again.
    SBHomeGestureSwitcherModifier *next = Modifier();
    event.canceled = YES;[next _updateForGestureDidEndWithEvent:event];
    assert(next.response == 0 && next.sawCanceled);

    // A takeover cancelled before its hand-over disarms: the App springs back.
    assert([MFHomeGestureContinuation armForBundleIdentifier:@"app"]);
    [MFHomeGestureContinuation disarmWithReason:@"test"];
    assert(![MFHomeGestureContinuation continuedToHomeForBundleIdentifier:@"app" within:0]);
    SBHomeGestureSwitcherModifier *rollback = Modifier();
    event.canceled = YES;[rollback _updateForGestureDidEndWithEvent:event];
    assert(rollback.response == 0 && [rollback _hasPausedEnoughForFlyIn]);

    // A finger lifted before the hand-over ends the gesture normally: Home.
    assert([MFHomeGestureContinuation armForBundleIdentifier:@"app"]);
    SBHomeGestureSwitcherModifier *lifted = Modifier();
    event.canceled = NO;[lifted _updateForGestureDidEndWithEvent:event];
    assert(lifted.response == 4);
    NSDictionary *snapshot = [MFHomeGestureContinuation diagnosticSnapshot];
    assert([snapshot[@"continuedCount"] unsignedIntegerValue] == 2 && [snapshot[@"armCount"] unsignedIntegerValue] == 3);
    puts("MFHomeGestureContinuationTests passed: exact ABI hooks, unarmed passthrough, cancelled shrink lands Home, no fly-in while armed, one-shot, disarm rollback, early lift");
}}
