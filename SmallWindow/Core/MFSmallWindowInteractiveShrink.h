#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN
// One Full -> floating move, with optional gesture progress. It outlives
// UIKit's recognizer reset while the native Scene handoff is preparing.
// Programmatic moves start ended and settle after the same readiness gates.
@interface MFSmallWindowInteractiveShrink : NSObject
@property (nonatomic, copy) NSString *bundleIdentifier;
@property (nonatomic, assign) CGFloat progress;
@property (nonatomic, assign) CGFloat releaseVelocity;
@property (nonatomic, assign) CGFloat sourceProgress;
@property (nonatomic, assign) BOOL ended;
@property (nonatomic, assign) BOOL cancelled;
@property (nonatomic, assign) BOOL sourceCaptured;
@property (nonatomic, copy, readonly) NSString *captureFailureReason;
@property (nonatomic, assign, readonly) BOOL underlayReady;
- (void)markUnderlayReady;
@property (nonatomic, assign) CGPoint sourceCenter;
@property (nonatomic, assign) CGFloat sourceWidth;
@property (nonatomic, assign) CGFloat sourceRotation;
// Visible corner radius of the captured system card, in points (0: unknown).
@property (nonatomic, assign) CGFloat sourceCornerRadius;
@property (nonatomic, copy, nullable) void (^updateHandler)(void);
- (BOOL)captureSourceView:(UIView *)view;
- (void)publishProgress:(CGFloat)progress ended:(BOOL)ended cancelled:(BOOL)cancelled;

// Grab model in fixed display coordinates, started at intent commit from the
// captured system card. While the finger is down the card keeps its relation
// to the finger and keeps shrinking at the rate the system card had; after
// release it glides with the finger's velocity until the live window springs
// it into place. One model drives both the takeover replica and the live
// window, so their hand-over cannot move the card.
@property (nonatomic, assign, readonly) BOOL grabActive;
@property (nonatomic, assign, readonly) BOOL grabReleased;
@property (nonatomic, weak, readonly, nullable) UIView *grabSourceView;
- (BOOL)beginGrabWithSourceView:(UIView *)sourceView
                fixedFingerPoint:(CGPoint)finger
                    upwardTravel:(CGFloat)travel
                       fullWidth:(CGFloat)fullWidth;
- (void)updateGrabWithFixedFingerPoint:(CGPoint)finger
                          upwardTravel:(CGFloat)travel
                         fixedVelocity:(CGPoint)velocity;
- (void)releaseGrabWithFixedVelocity:(CGPoint)velocity;
- (void)endGrab;
- (CGPoint)grabCenterAtTime:(CFTimeInterval)time;
- (CGFloat)grabWidthAtTime:(CFTimeInterval)time;
- (CGPoint)grabVelocityAtTime:(CFTimeInterval)time;

// The visual takeover hid the cancelled system card, so nothing behind the
// moving card can spring back into view before the Home underlay is ready.
@property (nonatomic, assign) BOOL systemCardHidden;
// Called once, in the same transaction in which the live window becomes the
// visible card.
@property (nonatomic, copy, nullable) void (^liveHandoverHandler)(void);
- (void)performLiveHandover;
// Called once, just before the live window reads its first pose: the
// takeover reports where its replica is actually drawn.
@property (nonatomic, copy, nullable) void (^liveHandoverPrepareHandler)(void);
- (void)prepareLiveHandover;
// The drawn replica may lead or trail the finger (it glides while
// SpringBoard's main thread is busy). The live window starts exactly there and
// this offset fades so the card settles back onto the finger.
- (void)beginHandoverOffsetFromCenter:(CGPoint)drawnCenter width:(CGFloat)drawnWidth;
@end
NS_ASSUME_NONNULL_END
