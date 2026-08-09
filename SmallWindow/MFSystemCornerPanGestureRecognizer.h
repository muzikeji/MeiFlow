#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, MFSystemCornerPanSide) {
    MFSystemCornerPanSideNone = 0,
    MFSystemCornerPanSideLeft = -1,
    MFSystemCornerPanSideRight = 1
};

typedef BOOL (^MFSystemCornerPanEligibilityHandler)(void);
typedef void (^MFSystemCornerPanInteractionHandler)(
    NSString *event,
    NSDictionary<NSString *, id> *details
);

// Compatibility fallback for callers that request a fixed radius. MeiFlow's
// production launcher passes zero and uses the device-relative Flyme geometry.
FOUNDATION_EXPORT CGFloat const MFSystemCornerPanReferenceRadius;
FOUNDATION_EXPORT CGFloat MFFlymeCornerTriggerRadiusForBounds(CGRect bounds);

// A SpringBoard-owned, system-registered recognizer modeled on TrollOpen's
// proven global-input contract.  It latches the side and display-space start
// point at touch-down before UIKit begins recognizer competition.
@interface MFSystemCornerPanGestureRecognizer
    : UIPanGestureRecognizer <UIGestureRecognizerDelegate>

@property (nonatomic, assign, readonly) MFSystemCornerPanSide latchedSide;
@property (nonatomic, assign, readonly) CGPoint displayStartPoint;
@property (nonatomic, assign, readonly) CGPoint displayPoint;
@property (nonatomic, assign, readonly) CGPoint displayTranslation;
@property (nonatomic, assign, readonly) CGRect displayBounds;
// Zero means adaptive. `effectiveTriggerRadius` is the radius used for the
// current/most-recent touch and is the value exposed in diagnostics.
@property (nonatomic, assign, readonly) CGFloat triggerRadius;
@property (nonatomic, assign, readonly) CGFloat effectiveTriggerRadius;
@property (nonatomic, assign, readonly) BOOL trackingGestureActive;
@property (nonatomic, assign, readonly) BOOL invalidatedByWatchdog;
@property (nonatomic, copy, nullable) MFSystemCornerPanEligibilityHandler
    eligibilityHandler;
@property (nonatomic, copy, nullable) MFSystemCornerPanInteractionHandler
    interactionEventHandler;

- (instancetype)initWithTarget:(nullable id)target
                         action:(nullable SEL)action
                  triggerRadius:(CGFloat)triggerRadius
    NS_DESIGNATED_INITIALIZER;
- (instancetype)initWithTarget:(nullable id)target
                         action:(nullable SEL)action;
- (instancetype)init NS_UNAVAILABLE;
- (instancetype)initWithCoder:(NSCoder *)coder NS_UNAVAILABLE;

- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

NS_ASSUME_NONNULL_END
