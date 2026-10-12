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
@property (nonatomic, copy, nullable) void (^updateHandler)(void);
- (BOOL)captureSourceView:(UIView *)view;
- (void)publishProgress:(CGFloat)progress ended:(BOOL)ended cancelled:(BOOL)cancelled;
@end
NS_ASSUME_NONNULL_END
