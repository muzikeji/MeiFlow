#import <Foundation/Foundation.h>
#import <CoreGraphics/CoreGraphics.h>
#import "MFSmallWindowSessionContext.h"

NS_ASSUME_NONNULL_BEGIN

@class MFFullscreenShrinkGestureRecognizer;
@class MFFullscreenShrinkTransition;
@class MFSmallWindowInteractiveShrink;

@protocol MFFullscreenShrinkTransitionDelegate <NSObject>
/// The finger committed a Full -> Mini shrink of this bundle: admit it as an
/// open from the fullscreen-shrink source (the root Router slice decides).
- (void)fullscreenShrinkTransition:(MFFullscreenShrinkTransition *)transition
      beginShrinkOfBundleIdentifier:(NSString *)bundleIdentifier
                   toMiniAnchorSide:(MFSmallWindowMiniAnchorSide)side;
@end

// The Full -> Mini transition (audit D9, 2026-10-26): one object the root
// Router owns. It holds the interaction in flight (the finger path model the
// presenter renders), remembers which recognizer intent began it, samples the
// system card for the takeover before the intent commits, and drives the
// interaction from the gesture's progress. Beginning the shrink itself is the
// delegate's (the root service's) business.
@interface MFFullscreenShrinkTransition : NSObject
@property (nonatomic, weak, nullable) id<MFFullscreenShrinkTransitionDelegate> delegate;
/// The interaction in flight; nil once it ended or was cancelled.
@property (nonatomic, strong, nullable) MFSmallWindowInteractiveShrink *interaction;
@property (nonatomic, weak, nullable) MFFullscreenShrinkGestureRecognizer *lastRecognizer;
@property (nonatomic, assign) NSUInteger lastIntentSequence;
/// Capture the system card of the latched bundle for the takeover.
- (void)sampleCandidateForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture;
/// One gesture callback: begin the interaction on a committed intent, then
/// publish its progress, grab and release; clears `interaction` at the end.
- (void)handleProgressForGesture:(MFFullscreenShrinkGestureRecognizer *)gesture;
@end

/// The shrink gesture samples in display space; poses live in the fixed space.
void MFFullscreenShrinkFixedFingerSample(MFFullscreenShrinkGestureRecognizer *gesture,
                                         CGPoint * _Nullable fingerOut,
                                         CGPoint * _Nullable velocityOut);

NS_ASSUME_NONNULL_END
