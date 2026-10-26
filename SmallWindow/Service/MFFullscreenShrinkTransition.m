#import "MFFullscreenShrinkTransition.h"

#import "MFFullscreenShrinkGestureRecognizer.h"
#import "MFFullscreenShrinkTakeover.h"
#import "MFSceneOwnerHandoffController.h"
#import "MFSmallWindowInteractiveShrink.h"
#import "MFSmallWindowTransitionGeometry.h"
#import "MFOpenTimeline.h"
#import "../../Runtime/MFVerboseLogging.h"
#import <QuartzCore/QuartzCore.h>
#import <UIKit/UIKit.h>

void MFFullscreenShrinkFixedFingerSample(
    MFFullscreenShrinkGestureRecognizer *gesture,
    CGPoint *fingerOut,
    CGPoint *velocityOut
) {
    id<UICoordinateSpace> display = UIScreen.mainScreen.coordinateSpace;
    id<UICoordinateSpace> fixed = UIScreen.mainScreen.fixedCoordinateSpace;
    CGPoint finger = [display convertPoint:gesture.displayPoint toCoordinateSpace:fixed];
    CGPoint origin = [display convertPoint:CGPointZero toCoordinateSpace:fixed];
    CGPoint tip = [display convertPoint:gesture.displayVelocity toCoordinateSpace:fixed];
    if (fingerOut != NULL) *fingerOut = finger;
    if (velocityOut != NULL) *velocityOut = CGPointMake(tip.x - origin.x, tip.y - origin.y);
}

@implementation MFFullscreenShrinkTransition

- (void)sampleCandidateForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {
    NSString *bundleIdentifier = gesture.latchedBundleIdentifier;
    if (bundleIdentifier.length == 0) return;
    UIView *sourceView = [[MFSceneOwnerHandoffController sharedController]
        systemPresentationViewForBundleIdentifier:bundleIdentifier scene:NULL];
    [[MFFullscreenShrinkTakeover sharedTakeover] sampleSourceCardView:sourceView];
}

- (void)handleProgressForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture {
    BOOL sameIntent = self.lastRecognizer == gesture &&
        self.lastIntentSequence == gesture.intentSequence;
    if (!sameIntent && self.interaction != nil) {
        [self.interaction publishProgress:self.interaction.progress ended:NO cancelled:YES];
        self.interaction = nil;
    }
    BOOL begin = gesture.intentCommitted && gesture.latchedBundleIdentifier.length > 0 &&
        (gesture.state == UIGestureRecognizerStateBegan || gesture.state == UIGestureRecognizerStateChanged ||
         gesture.state == UIGestureRecognizerStateEnded) && self.interaction == nil && !sameIntent;
    if (begin) {
        // UIKit may coalesce Began/Ended in one input turn. The existing
        // root router owns environmental deferral; do not drop its intent here.
        self.lastRecognizer = gesture;
        self.lastIntentSequence = gesture.intentSequence;
        // The takeover already captured the system card for this intent.
        MFSmallWindowInteractiveShrink *interaction = [[MFFullscreenShrinkTakeover sharedTakeover]
            interactionForRecognizer:gesture intentSequence:gesture.intentSequence] ?:
            [MFSmallWindowInteractiveShrink new];
        interaction.bundleIdentifier = gesture.latchedBundleIdentifier;
        CGFloat travel = MAX(1.0, gesture.displayStartPoint.y -
            CGRectGetHeight(gesture.displayBounds) * 0.22);
        interaction.progress = MFSmallWindowInteractiveTrackingProgress(
            -gesture.displayTranslation.y, travel);
        interaction.releaseVelocity = -gesture.displayVelocity.y / travel;
        self.interaction = interaction;
        [self.delegate fullscreenShrinkTransition:self
             beginShrinkOfBundleIdentifier:interaction.bundleIdentifier
                          toMiniAnchorSide:gesture.targetSide == MFFullscreenShrinkTargetSideLeft
                ? MFSmallWindowMiniAnchorSideLeft : MFSmallWindowMiniAnchorSideRight];
    }
    MFSmallWindowInteractiveShrink *interaction = self.interaction;
    if (![interaction.bundleIdentifier isEqualToString:gesture.latchedBundleIdentifier]) return;
    CGFloat travel = MAX(1.0, gesture.displayStartPoint.y -
        CGRectGetHeight(gesture.displayBounds) * 0.22);
    CGFloat interactiveProgress = MFSmallWindowInteractiveTrackingProgress(
        -gesture.displayTranslation.y,
        travel);
    interaction.releaseVelocity = -gesture.displayVelocity.y / travel;
    BOOL ended = gesture.state == UIGestureRecognizerStateEnded;
    BOOL cancelled = gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateFailed;
    if (interaction.grabActive) {
        CGPoint finger = CGPointZero, velocity = CGPointZero;
        MFFullscreenShrinkFixedFingerSample(gesture, &finger, &velocity);
        [interaction updateGrabWithFixedFingerPoint:finger fixedVelocity:velocity];
        if (ended || cancelled) {
            [interaction releaseGrabWithFixedVelocity:velocity];
            MFOpenTimelineMark(@"live-release");
        }
        MFVerboseLog(@"[MeiFlow] shrink-trace stage=touch t=%.3f state=%ld finger=(%.1f,%.1f) v=(%.0f,%.0f) travel=%.1f",
              CACurrentMediaTime(), (long)gesture.state, finger.x, finger.y, velocity.x, velocity.y,
              -gesture.displayTranslation.y);
        [[MFFullscreenShrinkTakeover sharedTakeover] refreshReplica];
    }
    [interaction publishProgress:interactiveProgress
        ended:ended
        cancelled:cancelled];
    if (interaction.ended || interaction.cancelled) self.interaction = nil;
}

@end
