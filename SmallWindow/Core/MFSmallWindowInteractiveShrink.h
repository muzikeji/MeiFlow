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
// captured system card. Like the Lightweight -> Mini drag, the card is on a
// path from the captured pose to the Mini pose: the finger's travel along the
// path, over the path length, is its progress; center and width interpolate
// linearly, and the card rests at Mini once the finger has travelled the
// path. After release it glides with the finger's velocity until the live
// window springs it into place.
//
// The model is drawn by trajectories the render server plays, so the card
// keeps moving while SpringBoard's main thread is busy. Each plan starts from
// where the card is drawn, at the speed it is drawn, and joins the finger
// model within a short blend; the record of the latest plan says where the
// card is at any time. The takeover replica and the live window are two
// renderers of the same record, so their hand-over cannot move the card.
typedef struct {
    CGPoint center;
    CGFloat width;
    double rotation;
} MFInteractiveShrinkCardSample;
extern CFTimeInterval const MFInteractiveShrinkPlanDuration;
extern NSUInteger const MFInteractiveShrinkPlanSteps;

@property (nonatomic, assign, readonly) BOOL grabActive;
@property (nonatomic, assign, readonly) BOOL grabReleased;
@property (nonatomic, weak, readonly, nullable) UIView *grabSourceView;
// Center, visible width and rotation of a system card in fixed space, from
// its drawn (presentation) geometry.
+ (BOOL)measureSourceView:(UIView *)view
                   center:(nullable CGPoint *)centerOut
                    width:(nullable CGFloat *)widthOut
                 rotation:(nullable double *)rotationOut
                  failure:(NSString * _Nullable __autoreleasing * _Nullable)failureOut;
- (BOOL)beginGrabWithSourceView:(UIView *)sourceView
                fixedFingerPoint:(CGPoint)finger
                    upwardTravel:(CGFloat)travel
                       fullWidth:(CGFloat)fullWidth;
// How the system card was moving when it was captured: the first plan
// continues that motion before it joins the finger.
- (void)setSourceVelocity:(CGPoint)velocity widthRate:(CGFloat)widthRate;
@property (nonatomic, assign, readonly) CGPoint sourceVelocity;
// The path's end: the Mini card in fixed space (center, visible width and
// rotation). `axisLength` is the display's extent along the gesture, which
// bounds the path length. The first target fixes the gesture's frame (the
// path's direction and length, so the finger keeps meaning the same thing
// when the display rotates underneath it); a later, exact target from the
// live window only moves the end.
- (void)setPathTargetCenter:(CGPoint)center width:(CGFloat)width rotation:(double)rotation
                 axisLength:(CGFloat)axisLength;
- (void)setPathTargetCenter:(CGPoint)center width:(CGFloat)width axisLength:(CGFloat)axisLength;
@property (nonatomic, assign, readonly) BOOL pathValid;
@property (nonatomic, assign, readonly) CGFloat pathDistance;
@property (nonatomic, assign, readonly) CGPoint pathDirection;
- (double)pathProgressForFinger:(CGPoint)finger;
- (void)updateGrabWithFixedFingerPoint:(CGPoint)finger
                          upwardTravel:(CGFloat)travel
                         fixedVelocity:(CGPoint)velocity;
// `travel` and `travelRate` are accepted for compatibility; the path model
// needs only the finger and its velocity.
- (void)updateGrabWithFixedFingerPoint:(CGPoint)finger
                          upwardTravel:(CGFloat)travel
                         fixedVelocity:(CGPoint)velocity
                            travelRate:(CGFloat)travelRate;
- (void)releaseGrabWithFixedVelocity:(CGPoint)velocity;
- (void)endGrab;
// Replaces the record with a plan that starts at `time`, as the renderers
// should play it (samples MFInteractiveShrinkPlanDuration long, pinned to
// `time`). nil when no grab is active.
- (nullable NSArray<NSValue *> *)planTrajectoryAtTime:(CFTimeInterval)time;
@property (nonatomic, copy, readonly, nullable) NSArray<NSValue *> *currentTrajectory;
@property (nonatomic, assign, readonly) CFTimeInterval trajectoryAnchor;
- (BOOL)trajectoryCoversTime:(CFTimeInterval)time;
// Where the card is drawn at `time` by the latest plan; before any plan, the
// captured card.
- (BOOL)drawnCardAtTime:(CFTimeInterval)time
                 center:(nullable CGPoint *)centerOut
                  width:(nullable CGFloat *)widthOut
               rotation:(nullable double *)rotationOut
               velocity:(nullable CGPoint *)velocityOut;
- (BOOL)drawnCardAtTime:(CFTimeInterval)time
                 center:(nullable CGPoint *)centerOut
                  width:(nullable CGFloat *)widthOut
               velocity:(nullable CGPoint *)velocityOut;
- (CGPoint)grabCenterAtTime:(CFTimeInterval)time;
- (CGFloat)grabWidthAtTime:(CFTimeInterval)time;
- (double)grabRotationAtTime:(CFTimeInterval)time;
- (CGPoint)grabVelocityAtTime:(CFTimeInterval)time;

// The visual takeover hid the cancelled system card, so nothing behind the
// moving card can spring back into view before the Home underlay is ready.
@property (nonatomic, assign) BOOL systemCardHidden;
// Called once, in the same transaction in which the live window becomes the
// visible card.
@property (nonatomic, copy, nullable) void (^liveHandoverHandler)(void);
- (void)performLiveHandover;
@end
NS_ASSUME_NONNULL_END
