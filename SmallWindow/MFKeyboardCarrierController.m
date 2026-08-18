#import "MFKeyboardCarrierController.h"

#include <math.h>
#include <stdint.h>
#import <notify.h>
#import <objc/runtime.h>

#import "Barrage/MFBridgeTransport.h"
#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInteractionGeometry.h"

static CGFloat const MFKeyboardCarrierWindowLevel = 45.0;
static CGFloat const MFKeyboardCarrierMinimumScale =
    MF_SMALL_WINDOW_LIGHTWEIGHT_MINIMUM_SCALE;
static CGFloat const MFKeyboardCarrierMaximumScale = 1.0;
static NSUInteger const MFKeyboardCarrierMaximumReacquireAttempts = 3;
static NSTimeInterval const MFKeyboardCarrierFallbackReacquireDelay = 0.35;
static NSTimeInterval const MFKeyboardCarrierReclaimStabilityInterval = 3.0;
static CGFloat const MFKeyboardCarrierCornerRadius = 18.0;
static NSString * const MFKeyboardCarrierGeometryValidPreference =
    @"KeyboardCarrierGeometry.Global.Valid";
static NSString * const MFKeyboardCarrierCenterXRatioPreference =
    @"KeyboardCarrierGeometry.Global.CenterXRatio";
static NSString * const MFKeyboardCarrierCenterYRatioPreference =
    @"KeyboardCarrierGeometry.Global.CenterYRatio";
static NSString * const MFKeyboardCarrierScalePreference =
    @"KeyboardCarrierGeometry.Global.Scale";
static NSString * const MFKeyboardCarrierWindowAccessibilityIdentifier =
    @"com.xcode.meiflow.keyboard-carrier";
static NSString * const MFKeyboardCarrierLockStateNotification =
    @"com.apple.springboard.lockstate";

static NSString *MFKeyboardCarrierObjectToken(id object) {
    return object == nil ? @"" :
        [NSString stringWithFormat:@"%p", (__bridge void *)object];
}

static CGFloat MFKeyboardCarrierClamp(CGFloat value,
                                      CGFloat minimum,
                                      CGFloat maximum) {
    return MIN(MAX(value, minimum), maximum);
}

static BOOL MFKeyboardCarrierRectApproximatelyEqual(CGRect lhs, CGRect rhs) {
    return fabs(lhs.origin.x - rhs.origin.x) < 0.25 &&
        fabs(lhs.origin.y - rhs.origin.y) < 0.25 &&
        fabs(lhs.size.width - rhs.size.width) < 0.25 &&
        fabs(lhs.size.height - rhs.size.height) < 0.25;
}

static CGRect MFKeyboardCarrierCGRect(
    MFSmallWindowInteractionRect rect
) {
    return CGRectMake((CGFloat)rect.x,
                      (CGFloat)rect.y,
                      (CGFloat)rect.width,
                      (CGFloat)rect.height);
}

static MFSmallWindowInteractionRect MFKeyboardCarrierInteractionRect(
    CGRect rect
) {
    return (MFSmallWindowInteractionRect){
        rect.origin.x,
        rect.origin.y,
        rect.size.width,
        rect.size.height
    };
}

typedef struct {
    CGRect reportedKeyboardFrame;
    CGRect rawSourceKeyboardFrame;
    CGRect sourceKeyboardFrame;
    CGRect targetFrame;
    CGRect nativeKeyboardFrame;
    CGFloat hostFitScale;
} MFKeyboardCarrierResolvedGeometry;

static BOOL MFKeyboardCarrierPointInRect(
    CGPoint point,
    MFSmallWindowInteractionRect rect
) {
    return CGRectContainsPoint(MFKeyboardCarrierCGRect(rect), point);
}

static BOOL MFKeyboardCarrierStateAndFrameMatch(
    NSDictionary<NSString *, id> *state,
    NSDictionary<NSString *, id> *frame
) {
    if (![state[@"active"] boolValue] ||
        ![frame[@"visible"] boolValue]) {
        return NO;
    }
    NSString *bundleIdentifier =
        [state[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? state[@"bundleIdentifier"] : @"";
    NSString *sceneIdentifier =
        [state[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? state[@"sceneIdentifier"] : @"";
    NSNumber *generation = [state[@"generation"] isKindOfClass:NSNumber.class]
        ? state[@"generation"] : nil;
    return bundleIdentifier.length > 0 && sceneIdentifier.length > 0 &&
        generation != nil &&
        [frame[@"bundleIdentifier"] isEqualToString:bundleIdentifier] &&
        [frame[@"sceneIdentifier"] isEqualToString:sceneIdentifier] &&
        [frame[@"generation"] isEqualToNumber:generation];
}

static CGRect MFKeyboardCarrierFrameFromDictionary(
    NSDictionary<NSString *, id> *dictionary
) {
    return CGRectMake([dictionary[@"x"] doubleValue],
                      [dictionary[@"y"] doubleValue],
                      [dictionary[@"width"] doubleValue],
                      [dictionary[@"height"] doubleValue]);
}

static BOOL MFKeyboardCarrierSuperviewUsesHostConstraints(UIView *superview,
                                                           UIView *hostView) {
    if (superview == nil || hostView == nil) {
        return NO;
    }
    for (NSLayoutConstraint *constraint in superview.constraints) {
        if (constraint.firstItem == hostView ||
            constraint.secondItem == hostView) {
            return YES;
        }
    }
    return NO;
}

@interface MFKeyboardCarrierSystemPanGestureRecognizer : UIGestureRecognizer
    <UIGestureRecognizerDelegate>

@property (nonatomic, weak) MFKeyboardCarrierController *carrierController;
@property (nonatomic, assign) CGPoint displayStartPoint;
@property (nonatomic, assign) CGPoint displayPoint;
@property (nonatomic, assign) CGPoint displayTranslation;
@property (nonatomic, assign) BOOL trackingPriorityRegion;
@property (nonatomic, assign) NSUInteger acceptedTouchCount;
@property (nonatomic, assign) NSUInteger rejectedTouchCount;
@property (nonatomic, copy) NSString *lastTouchWindowClass;
@property (nonatomic, copy) NSString *lastCoordinateRoute;

- (instancetype)initWithCarrierController:
    (MFKeyboardCarrierController *)carrierController;
- (NSDictionary<NSString *, id> *)diagnosticSnapshot;

@end

@implementation MFKeyboardCarrierSystemPanGestureRecognizer

- (instancetype)initWithCarrierController:
        (MFKeyboardCarrierController *)carrierController {
    self = [super initWithTarget:nil action:NULL];
    if (self == nil) {
        return nil;
    }
    _carrierController = carrierController;
    _lastTouchWindowClass = @"";
    _lastCoordinateRoute = @"not-observed";
    self.delegate = self;
    self.cancelsTouchesInView = YES;
    self.delaysTouchesBegan = NO;
    self.delaysTouchesEnded = NO;
    return self;
}

- (CGPoint)screenPointForTouch:(UITouch *)touch {
    UIWindow *window = touch.window;
    self.lastTouchWindowClass = window == nil ? @"" :
        NSStringFromClass(window.class);
    if (window == nil) {
        self.lastCoordinateRoute = @"touch-window-missing";
        return CGPointMake(NAN, NAN);
    }
    CGPoint point = [touch locationInView:window];
    UIScreen *screen = window.screen ?: UIScreen.mainScreen;
    @try {
        point = [window convertPoint:point
                   toCoordinateSpace:screen.coordinateSpace];
        self.lastCoordinateRoute =
            @"touch-window-to-physical-screen-coordinate-space";
    } @catch (__unused NSException *exception) {
        self.lastCoordinateRoute = @"coordinate-conversion-failed";
        return CGPointMake(NAN, NAN);
    }
    return point;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != self || touch == nil ||
        self.trackingPriorityRegion || self.carrierController == nil) {
        return NO;
    }
    CGPoint point = [self screenPointForTouch:touch];
    BOOL finitePoint = isfinite(point.x) && isfinite(point.y);
    BOOL ownsPoint = finitePoint &&
        [self.carrierController
            ownsPriorityInteractionAtScreenPoint:point];
    if (!ownsPoint) {
        self.rejectedTouchCount += 1;
        return NO;
    }
    self.displayStartPoint = point;
    self.displayPoint = point;
    self.displayTranslation = CGPointZero;
    self.trackingPriorityRegion = YES;
    self.acceptedTouchCount += 1;
    NSLog(@"[MeiFlow] keyboard-carrier stage=system-top-touch-latched point=%@ windowClass=%@ coordinateRoute=%@",
          NSStringFromCGPoint(point),
          self.lastTouchWindowClass,
          self.lastCoordinateRoute);
    return YES;
}

- (void)updateForTouch:(UITouch *)touch {
    if (touch == nil || !self.trackingPriorityRegion) {
        return;
    }
    CGPoint point = [self screenPointForTouch:touch];
    if (!isfinite(point.x) || !isfinite(point.y)) {
        return;
    }
    self.displayPoint = point;
    self.displayTranslation = CGPointMake(
        point.x - self.displayStartPoint.x,
        point.y - self.displayStartPoint.y
    );
}

- (void)notifyCarrierForState:(UIGestureRecognizerState)state {
    [self.carrierController handleSystemTopDragState:state
                                         translation:
        self.displayTranslation];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (!self.trackingPriorityRegion) {
        self.state = UIGestureRecognizerStateFailed;
        return;
    }
    self.state = UIGestureRecognizerStateBegan;
    [self notifyCarrierForState:self.state];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (!self.trackingPriorityRegion) {
        return;
    }
    self.state = UIGestureRecognizerStateChanged;
    [self notifyCarrierForState:self.state];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (!self.trackingPriorityRegion) {
        self.state = UIGestureRecognizerStateFailed;
        return;
    }
    self.state = UIGestureRecognizerStateEnded;
    [self notifyCarrierForState:self.state];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
                withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (self.trackingPriorityRegion) {
        self.state = UIGestureRecognizerStateCancelled;
        [self notifyCarrierForState:self.state];
    } else {
        self.state = UIGestureRecognizerStateFailed;
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldRecognizeSimultaneouslyWithGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    (void)gestureRecognizer;
    return NO;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldRequireFailureOfGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    (void)gestureRecognizer;
    return NO;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldBeRequiredToFailByGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    (void)gestureRecognizer;
    return NO;
}

- (BOOL)canBePreventedByGestureRecognizer:
        (UIGestureRecognizer *)preventingGestureRecognizer {
    if (self.trackingPriorityRegion) {
        return NO;
    }
    return [super canBePreventedByGestureRecognizer:
        preventingGestureRecognizer];
}

- (BOOL)canPreventGestureRecognizer:
        (UIGestureRecognizer *)preventedGestureRecognizer {
    if (self.trackingPriorityRegion) {
        return YES;
    }
    return [super canPreventGestureRecognizer:preventedGestureRecognizer];
}

- (void)reset {
    [super reset];
    self.trackingPriorityRegion = NO;
    self.displayStartPoint = CGPointZero;
    self.displayPoint = CGPointZero;
    self.displayTranslation = CGPointZero;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"trackingPriorityRegion": @(self.trackingPriorityRegion),
        @"acceptedTouchCount": @(self.acceptedTouchCount),
        @"rejectedTouchCount": @(self.rejectedTouchCount),
        @"lastTouchWindowClass": self.lastTouchWindowClass ?: @"",
        @"lastCoordinateRoute": self.lastCoordinateRoute ?: @"",
        @"displayStartPoint": NSStringFromCGPoint(self.displayStartPoint),
        @"displayPoint": NSStringFromCGPoint(self.displayPoint),
        @"displayTranslation": NSStringFromCGPoint(
            self.displayTranslation)
    };
}

@end

@interface MFKeyboardCarrierWindow : UIWindow

@property (nonatomic, assign) CGRect interactiveKeyboardFrame;
@property (nonatomic, weak, nullable) UIView *keyboardHostView;
@property (nonatomic, assign) MFSmallWindowInteractionRegions
    interactionRegions;

@end

@implementation MFKeyboardCarrierWindow

- (BOOL)canBecomeKeyWindow {
    return NO;
}

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    BOOL insideKeyboard = !CGRectIsEmpty(self.interactiveKeyboardFrame) &&
        CGRectContainsPoint(CGRectInset(self.interactiveKeyboardFrame,
                                       -0.5,
                                       -0.5),
                            point);
    MFSmallWindowInteractionRegions regions = self.interactionRegions;
    BOOL insideResizeChrome =
        MFKeyboardCarrierPointInRect(
            point, regions.bottomLeftResizeVertical) ||
        MFKeyboardCarrierPointInRect(
            point, regions.bottomLeftResizeHorizontal) ||
        MFKeyboardCarrierPointInRect(
            point, regions.bottomRightResizeVertical) ||
        MFKeyboardCarrierPointInRect(
            point, regions.bottomRightResizeHorizontal);
    if (self.hidden || self.alpha <= 0.01 ||
        (!insideKeyboard && !insideResizeChrome)) {
        return nil;
    }
    UIView *hitView = [super hitTest:point withEvent:event];
    UIView *backgroundView = self.rootViewController.view;
    if (hitView == nil || hitView == self || hitView == backgroundView) {
        return insideResizeChrome ? backgroundView : nil;
    }
    return hitView;
}

@end


@interface MFKeyboardCarrierRootController : UIViewController
@end

@implementation MFKeyboardCarrierRootController
@end


@interface MFKeyboardCarrierController () <UIGestureRecognizerDelegate>

@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL reconcileScheduled;
@property (nonatomic, assign) BOOL hierarchyMutationInProgress;
@property (nonatomic, assign) BOOL switcherVisuallyOccluded;
@property (nonatomic, assign) BOOL systemLocked;
@property (nonatomic, assign) int lockStateNotifyToken;
@property (nonatomic, assign) NSUInteger reconcileSequence;
@property (nonatomic, assign) NSUInteger diagnosticLogCount;
@property (nonatomic, assign) NSUInteger systemReclaimReacquireSequence;
@property (nonatomic, assign) NSUInteger consecutiveSystemReclaimCount;
@property (nonatomic, copy) NSString *pendingReason;

@property (nonatomic, copy) NSDictionary<NSString *, id>
    *externalizationState;
@property (nonatomic, copy) NSDictionary<NSString *, id> *keyboardFrameState;
@property (nonatomic, weak, nullable) UIView *candidateHostView;
@property (nonatomic, weak, nullable) UIView *pendingSystemReclaimedHostView;
@property (nonatomic, weak, nullable) UIWindowScene
    *pendingSystemReclaimedWindowScene;

@property (nonatomic, strong, nullable) MFKeyboardCarrierWindow *carrierWindow;
@property (nonatomic, strong, nullable) MFKeyboardCarrierRootController
    *carrierRootController;
@property (nonatomic, strong, nullable) UIView *carrierViewportView;
@property (nonatomic, strong, nullable) UIView *mountedHostView;
@property (nonatomic, strong, nullable) UIView *originalSuperview;
@property (nonatomic, strong, nullable) UIWindow *originalWindow;
@property (nonatomic, assign) NSUInteger originalSubviewIndex;
@property (nonatomic, assign) CGRect originalBounds;
@property (nonatomic, assign) CGPoint originalCenter;
@property (nonatomic, assign) CGAffineTransform originalTransform;
@property (nonatomic, assign) UIViewAutoresizing originalAutoresizingMask;
@property (nonatomic, assign) BOOL originalTranslatesAutoresizingMask;
@property (nonatomic, assign) CGFloat hostFitScale;
@property (nonatomic, assign) CGRect mountedNativeKeyboardFrame;
@property (nonatomic, assign) CGRect mountedReportedKeyboardFrame;
@property (nonatomic, copy) NSString *mountedBundleIdentifier;
@property (nonatomic, copy) NSString *mountedSceneIdentifier;
@property (nonatomic, assign) unsigned long long mountedGeneration;
@property (nonatomic, assign) CGFloat currentScale;
@property (nonatomic, assign) BOOL carrierGeometryUserAdjusted;
@property (nonatomic, assign) CGFloat resizeStartScale;
@property (nonatomic, assign) CGPoint dragStartCenter;
@property (nonatomic, assign) CGPoint resizeStartCenter;
@property (nonatomic, assign) CGPoint resizeAnchor;
@property (nonatomic, assign) CGSize resizeBaseVisualSize;
@property (nonatomic, strong, nullable) UIView *topInteractionView;
@property (nonatomic, strong, nullable) UIView
    *bottomLeftResizeVerticalView;
@property (nonatomic, strong, nullable) UIView
    *bottomLeftResizeHorizontalView;
@property (nonatomic, strong, nullable) UIView
    *bottomRightResizeVerticalView;
@property (nonatomic, strong, nullable) UIView
    *bottomRightResizeHorizontalView;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer
    *bottomLeftResizeGesture;
@property (nonatomic, strong, nullable) UIPanGestureRecognizer
    *bottomRightResizeGesture;
@property (nonatomic, strong) MFKeyboardCarrierSystemPanGestureRecognizer
    *systemTopDragGesture;
@property (nonatomic, copy) NSDictionary<NSString *, id>
    *systemTopDragRegistrationDetails;
@property (nonatomic, assign) BOOL systemTopDragRegistered;

- (void)applyPersistedCarrierGeometryToViewport:(UIView *)viewportView;
- (void)persistCarrierGeometry;
- (void)applyCarrierTopDragState:(UIGestureRecognizerState)state
                     translation:(CGPoint)translation
                      inputRoute:(NSString *)inputRoute;
- (BOOL)ensureSystemTopDragRegistration;

@end

@implementation MFKeyboardCarrierController

+ (instancetype)sharedController {
    static MFKeyboardCarrierController *controller;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        controller = [MFKeyboardCarrierController new];
        controller.lockStateNotifyToken = -1;
        controller.pendingReason = @"";
        controller.externalizationState = @{};
        controller.keyboardFrameState = @{};
        controller.mountedBundleIdentifier = @"";
        controller.mountedSceneIdentifier = @"";
        controller.systemTopDragRegistrationDetails = @{};
        controller.systemTopDragGesture =
            [[MFKeyboardCarrierSystemPanGestureRecognizer alloc]
                initWithCarrierController:controller];
        controller.systemTopDragGesture.enabled = NO;
    });
    return controller;
}

- (void)start {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self start];
        });
        return;
    }
    if (self.started) {
        return;
    }
    self.started = YES;

    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center addObserver:self
               selector:@selector(handleExternalizationStateNotification:)
                   name:MFBridgeKeyboardExternalizationStateDidChangeNotification
                 object:MFBridgeTransport.class];
    [center addObserver:self
               selector:@selector(handleKeyboardFrameNotification:)
                   name:MFBridgeKeyboardFrameDidChangeNotification
                 object:MFBridgeTransport.class];

    __weak typeof(self) weakSelf = self;
    int token = -1;
    uint32_t lockStatus = notify_register_dispatch(
        MFKeyboardCarrierLockStateNotification.UTF8String,
        &token,
        dispatch_get_main_queue(),
        ^(int deliveredToken) {
            [weakSelf refreshLockStateForToken:deliveredToken
                                        reason:@"lock-state-notification"];
        }
    );
    self.lockStateNotifyToken = lockStatus == NOTIFY_STATUS_OK ? token : -1;
    if (self.lockStateNotifyToken >= 0) {
        [self refreshLockStateForToken:self.lockStateNotifyToken
                                reason:@"lock-state-initial"];
    } else {
        self.systemLocked = YES;
    }
    NSLog(@"[MeiFlow] keyboard-carrier stage=started windowLevel=%.2f lockRegistrationStatus=%u lockTokenAvailable=%d systemTopDragRegistered=%d systemTopDragDetails=%@",
          MFKeyboardCarrierWindowLevel,
          lockStatus,
          self.lockStateNotifyToken >= 0,
          self.systemTopDragRegistered,
          self.systemTopDragRegistrationDetails);
}

- (BOOL)ensureSystemTopDragRegistration {
    if (self.systemTopDragRegistered) {
        return YES;
    }
    NSDictionary<NSString *, id> *systemGestureDetails = nil;
    self.systemTopDragRegistered = MFRegisterSystemGlobalGestureRecognizer(
        self.systemTopDragGesture, &systemGestureDetails
    );
    self.systemTopDragRegistrationDetails = systemGestureDetails ?: @{};
    self.systemTopDragGesture.enabled = self.systemTopDragRegistered;
    NSLog(@"[MeiFlow] keyboard-carrier stage=system-top-registration registered=%d details=%@",
          self.systemTopDragRegistered,
          self.systemTopDragRegistrationDetails);
    return self.systemTopDragRegistered;
}

- (void)invalidateSystemReclaimedHostReacquire {
    self.systemReclaimReacquireSequence += 1;
    self.pendingSystemReclaimedHostView = nil;
    self.pendingSystemReclaimedWindowScene = nil;
}

- (void)scheduleSystemReclaimStabilityResetForHost:(UIView *)hostView {
    __weak typeof(self) weakSelf = self;
    __weak UIView *weakHostView = hostView;
    dispatch_after(dispatch_time(
                       DISPATCH_TIME_NOW,
                       (int64_t)(MFKeyboardCarrierReclaimStabilityInterval *
                                 NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        UIView *strongHostView = weakHostView;
        if (strongSelf.mountedHostView == strongHostView &&
            strongHostView.superview == strongSelf.carrierViewportView) {
            strongSelf.consecutiveSystemReclaimCount = 0;
        }
    });
}

- (void)scheduleSystemReclaimedHostReacquireAttempt:(NSUInteger)attempt
                                            sequence:(NSUInteger)sequence {
    if (attempt >= MFKeyboardCarrierMaximumReacquireAttempts) {
        return;
    }
    NSTimeInterval delay = attempt == 0 ? 0.0 :
        MFKeyboardCarrierFallbackReacquireDelay *
            (NSTimeInterval)(1UL << (attempt - 1));
    NSString *mode = attempt == 0 ?
        @"immediate-next-main" : @"bounded-backoff";
    __weak typeof(self) weakSelf = self;
    __weak UIView *weakHostView = self.pendingSystemReclaimedHostView;
    __weak UIWindowScene *weakWindowScene =
        self.pendingSystemReclaimedWindowScene;
    void (^attemptBlock)(void) = ^{
        typeof(self) strongSelf = weakSelf;
        UIView *hostView = weakHostView;
        UIWindowScene *expectedWindowScene = weakWindowScene;
        if (strongSelf == nil ||
            sequence != strongSelf.systemReclaimReacquireSequence) {
            return;
        }
        if (strongSelf.mountedHostView != nil) {
            [strongSelf invalidateSystemReclaimedHostReacquire];
            return;
        }

        CGRect screenKeyboardFrame = CGRectZero;
        NSString *eligibilityReason = nil;
        BOOL eligible = [strongSelf
            currentContractEligibleWithFrame:&screenKeyboardFrame
                                       reason:&eligibilityReason];
        UIWindow *candidateWindow = nil;
        UIWindowScene *candidateWindowScene = nil;
        NSString *mountabilityReason = nil;
        BOOL mountable = eligible && hostView != nil &&
            expectedWindowScene != nil &&
            [strongSelf candidateHostIsMountable:hostView
                                   originalWindow:&candidateWindow
                                      windowScene:&candidateWindowScene
                                           reason:&mountabilityReason] &&
            candidateWindowScene == expectedWindowScene;
        CGRect candidateKeyboardFrame = mountable
            ? [strongSelf keyboardFrame:screenKeyboardFrame
                       inCarrierWindow:candidateWindow]
            : CGRectZero;
        BOOL frameReady = mountable &&
            MFKeyboardCarrierFrameIsPresentationReady(
                MFKeyboardCarrierInteractionRect(candidateWindow.bounds),
                MFKeyboardCarrierInteractionRect(candidateKeyboardFrame)
            );
        if (frameReady) {
            strongSelf.pendingSystemReclaimedHostView = nil;
            strongSelf.pendingSystemReclaimedWindowScene = nil;
            strongSelf.candidateHostView = hostView;
            [strongSelf scheduleReconcileForReason:
                @"system-reclaimed-reacquire"];
            NSLog(@"[MeiFlow] keyboard-carrier stage=reacquire-scheduled attempt=%lu mode=%@ delayMs=%.0f host=%@ scene=%@ reason=system-reclaimed-reacquire",
                  (unsigned long)(attempt + 1),
                  mode,
                  delay * 1000.0,
                  MFKeyboardCarrierObjectToken(hostView),
                  MFKeyboardCarrierObjectToken(expectedWindowScene));
            return;
        }

        if (!eligible || hostView == nil || expectedWindowScene == nil) {
            [strongSelf invalidateSystemReclaimedHostReacquire];
            return;
        }
        if (attempt + 1 < MFKeyboardCarrierMaximumReacquireAttempts) {
            [strongSelf scheduleSystemReclaimedHostReacquireAttempt:
                attempt + 1 sequence:sequence];
            return;
        }
        NSLog(@"[MeiFlow] keyboard-carrier stage=reacquire-exhausted host=%@ scene=%@ eligibility=%@ mountability=%@ frameReady=%d attempts=%lu",
              MFKeyboardCarrierObjectToken(hostView),
              MFKeyboardCarrierObjectToken(expectedWindowScene),
              eligibilityReason ?: @"eligible",
              mountabilityReason ?: @"unknown",
              frameReady,
              (unsigned long)MFKeyboardCarrierMaximumReacquireAttempts);
        [strongSelf invalidateSystemReclaimedHostReacquire];
    };
    if (attempt == 0) {
        dispatch_async(dispatch_get_main_queue(), attemptBlock);
    } else {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                     (int64_t)(delay * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), attemptBlock);
    }
}

- (void)scheduleSystemReclaimedHostReacquire:(UIView *)hostView
                                  windowScene:(UIWindowScene *)windowScene {
    [self invalidateSystemReclaimedHostReacquire];
    if (hostView == nil || windowScene == nil) {
        return;
    }
    self.pendingSystemReclaimedHostView = hostView;
    self.pendingSystemReclaimedWindowScene = windowScene;
    NSUInteger sequence = self.systemReclaimReacquireSequence;
    [self scheduleSystemReclaimedHostReacquireAttempt:0 sequence:sequence];
}

- (void)registerKeyboardLayerHostViewCandidate:(UIView *)hostView {
    if (![NSThread isMainThread]) {
        __weak UIView *weakHostView = hostView;
        dispatch_async(dispatch_get_main_queue(), ^{
            UIView *strongHostView = weakHostView;
            if (strongHostView != nil) {
                [self registerKeyboardLayerHostViewCandidate:strongHostView];
            }
        });
        return;
    }
    if (hostView == nil ||
        (self.mountedHostView == nil &&
         hostView == self.pendingSystemReclaimedHostView) ||
        (self.hierarchyMutationInProgress && hostView == self.mountedHostView)) {
        return;
    }
    if (self.mountedHostView != nil && hostView != self.mountedHostView) {
        return;
    }
    self.candidateHostView = hostView;
    [self scheduleReconcileForReason:@"host-layout-finished"];
}

- (void)setSystemSwitcherVisuallyOccluded:(BOOL)occluded
                                    reason:(NSString *)reason {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self setSystemSwitcherVisuallyOccluded:occluded reason:reason];
        });
        return;
    }
    if (self.switcherVisuallyOccluded == occluded) {
        return;
    }
    self.switcherVisuallyOccluded = occluded;
    if (occluded) {
        [self invalidateSystemReclaimedHostReacquire];
        self.consecutiveSystemReclaimCount = 0;
        self.keyboardFrameState = @{};
        self.candidateHostView = nil;
    }
    [self scheduleReconcileForReason:[NSString stringWithFormat:
        @"switcher:%@", reason ?: @""]];
}

- (void)handleExternalizationStateNotification:(NSNotification *)notification {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleExternalizationStateNotification:notification];
        });
        return;
    }
    NSDictionary<NSString *, id> *state = notification.userInfo;
    if (![state isKindOfClass:NSDictionary.class]) {
        return;
    }
    NSDictionary<NSString *, id> *previous = self.externalizationState;
    BOOL sameIdentity =
        [previous[@"bundleIdentifier"] isEqual:state[@"bundleIdentifier"]] &&
        [previous[@"sceneIdentifier"] isEqual:state[@"sceneIdentifier"]] &&
        [previous[@"generation"] isEqual:state[@"generation"]];
    self.externalizationState = [state copy];
    if (!sameIdentity || ![state[@"active"] boolValue]) {
        [self invalidateSystemReclaimedHostReacquire];
        self.consecutiveSystemReclaimCount = 0;
    }
    if (!sameIdentity) {
        self.keyboardFrameState = @{};
        self.candidateHostView = nil;
    }
    [self scheduleReconcileForReason:@"externalization-state"];
}

- (void)handleKeyboardFrameNotification:(NSNotification *)notification {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self handleKeyboardFrameNotification:notification];
        });
        return;
    }
    NSDictionary<NSString *, id> *frame = notification.userInfo;
    if (![frame isKindOfClass:NSDictionary.class] ||
        !MFKeyboardCarrierStateAndFrameMatch(self.externalizationState,
                                             frame)) {
        [self invalidateSystemReclaimedHostReacquire];
        self.consecutiveSystemReclaimCount = 0;
        self.keyboardFrameState = @{};
        [self scheduleReconcileForReason:@"keyboard-frame-mismatch"];
        return;
    }
    self.keyboardFrameState = [frame copy];
    [self scheduleReconcileForReason:[frame[@"visible"] boolValue]
        ? @"keyboard-frame-visible" : @"keyboard-frame-hidden"];
}

- (void)refreshLockStateForToken:(int)token reason:(NSString *)reason {
    uint64_t rawState = UINT64_MAX;
    uint32_t status = token < 0 ? UINT32_MAX :
        notify_get_state(token, &rawState);
    BOOL locked = status != NOTIFY_STATUS_OK || rawState != 0;
    if (self.systemLocked == locked) {
        return;
    }
    self.systemLocked = locked;
    if (locked) {
        [self invalidateSystemReclaimedHostReacquire];
        self.consecutiveSystemReclaimCount = 0;
        self.keyboardFrameState = @{};
        self.candidateHostView = nil;
    }
    [self scheduleReconcileForReason:[NSString stringWithFormat:
        @"lock:%@", reason ?: @""]];
    NSLog(@"[MeiFlow] keyboard-carrier stage=lock-state status=%u rawState=%llu locked=%d",
          status,
          (unsigned long long)rawState,
          locked);
}

- (void)scheduleReconcileForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Keyboard carrier reconciliation must be scheduled on main.");
    self.pendingReason = reason ?: @"unspecified";
    self.reconcileSequence += 1;
    if (self.reconcileScheduled) {
        return;
    }
    self.reconcileScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self.reconcileScheduled = NO;
        NSString *capturedReason = self.pendingReason ?: @"unspecified";
        [self reconcileForReason:capturedReason];
    });
}

- (BOOL)currentContractEligibleWithFrame:(CGRect *)frameOut
                                  reason:(NSString **)reasonOut {
    NSDictionary<NSString *, id> *state = self.externalizationState;
    NSDictionary<NSString *, id> *frame = self.keyboardFrameState;
    NSString *reason = nil;
    if (self.systemLocked) {
        reason = @"system-locked";
    } else if (self.switcherVisuallyOccluded) {
        reason = @"switcher-occluded";
    } else if (!MFKeyboardCarrierStateAndFrameMatch(state, frame)) {
        reason = @"state-frame-not-exact";
    }
    CGRect keyboardFrame = MFKeyboardCarrierFrameFromDictionary(frame);
    if (reason == nil &&
        (CGRectIsEmpty(keyboardFrame) || keyboardFrame.size.width < 1.0 ||
         keyboardFrame.size.height < 1.0)) {
        reason = @"keyboard-frame-empty";
    }
    if (frameOut != NULL) {
        *frameOut = keyboardFrame;
    }
    if (reasonOut != NULL) {
        *reasonOut = reason ?: @"eligible";
    }
    return reason == nil;
}

- (BOOL)candidateHostIsMountable:(UIView *)hostView
                  originalWindow:(UIWindow **)originalWindowOut
                     windowScene:(UIWindowScene **)windowSceneOut
                          reason:(NSString **)reasonOut {
    UIWindow *window = hostView.window;
    UIWindowScene *windowScene = window.windowScene;
    NSString *reason = nil;
    if (hostView == nil || hostView.superview == nil) {
        reason = @"host-detached";
    } else if (window == nil || windowScene == nil) {
        reason = @"host-scene-unavailable";
    } else if (window.hidden || window.alpha <= 0.01 || hostView.hidden ||
               hostView.alpha <= 0.01 || !hostView.userInteractionEnabled) {
        reason = @"host-not-interactive";
    } else if (CGRectIsEmpty(windowScene.coordinateSpace.bounds)) {
        reason = @"host-scene-bounds-empty";
    } else if (MFKeyboardCarrierSuperviewUsesHostConstraints(hostView.superview,
                                                              hostView)) {
        reason = @"host-superview-constraints-present";
    } else if (!hostView.translatesAutoresizingMaskIntoConstraints) {
        reason = @"host-autolayout-owned";
    }
    if (originalWindowOut != NULL) {
        *originalWindowOut = window;
    }
    if (windowSceneOut != NULL) {
        *windowSceneOut = windowScene;
    }
    if (reasonOut != NULL) {
        *reasonOut = reason ?: @"mountable";
    }
    return reason == nil;
}

- (CGRect)keyboardFrame:(CGRect)screenFrame
        inCarrierWindow:(UIWindow *)window {
    UIScreen *screen = window.screen ?: UIScreen.mainScreen;
    CGRect localFrame = [window convertRect:screenFrame
                        fromCoordinateSpace:screen.coordinateSpace];
    return CGRectIntersection(window.bounds, localFrame);
}

- (BOOL)resolveGeometryForScreenKeyboardFrame:(CGRect)screenKeyboardFrame
                                carrierWindow:(UIWindow *)carrierWindow
                                 sourceWindow:(UIWindow *)sourceWindow
                                   hostBounds:(CGRect)hostBounds
                                     geometry:(MFKeyboardCarrierResolvedGeometry *)geometryOut {
    if (carrierWindow == nil || sourceWindow == nil ||
        CGRectIsEmpty(hostBounds)) {
        return NO;
    }
    CGRect reportedKeyboardFrame =
        [self keyboardFrame:screenKeyboardFrame
            inCarrierWindow:carrierWindow];
    CGRect rawSourceKeyboardFrame =
        [self keyboardFrame:screenKeyboardFrame
            inCarrierWindow:sourceWindow];
    CGRect windowBounds = carrierWindow.bounds;
    MFSmallWindowInteractionRect target =
        MFKeyboardCarrierDefaultVisualFrame(
            MFKeyboardCarrierInteractionRect(windowBounds),
            MFKeyboardCarrierInteractionRect(reportedKeyboardFrame)
        );
    MFSmallWindowInteractionRect normalizedSourceKeyboard =
        MFKeyboardCarrierNormalizedSourceFrame(
            MFKeyboardCarrierInteractionRect(sourceWindow.bounds),
            MFKeyboardCarrierInteractionRect(rawSourceKeyboardFrame)
        );
    CGRect sourceKeyboardFrame =
        MFKeyboardCarrierCGRect(normalizedSourceKeyboard);
    MFSmallWindowInteractionRect nativeKeyboard =
        MFKeyboardCarrierNativeKeyboardFrame(
            MFKeyboardCarrierInteractionRect(sourceWindow.bounds),
            MFKeyboardCarrierInteractionRect(sourceKeyboardFrame),
            MFKeyboardCarrierInteractionRect(hostBounds)
        );
    CGRect targetFrame = MFKeyboardCarrierCGRect(target);
    CGRect nativeKeyboardFrame = MFKeyboardCarrierCGRect(nativeKeyboard);
    CGFloat hostFitScale = CGRectGetWidth(nativeKeyboardFrame) > 0.0
        ? CGRectGetWidth(targetFrame) / CGRectGetWidth(nativeKeyboardFrame)
        : 1.0;
    if (CGRectIsEmpty(reportedKeyboardFrame) || CGRectIsEmpty(targetFrame) ||
        CGRectIsEmpty(nativeKeyboardFrame) || !isfinite(hostFitScale) ||
        hostFitScale <= 0.0) {
        return NO;
    }
    if (geometryOut != NULL) {
        *geometryOut = (MFKeyboardCarrierResolvedGeometry){
            reportedKeyboardFrame,
            rawSourceKeyboardFrame,
            sourceKeyboardFrame,
            targetFrame,
            nativeKeyboardFrame,
            hostFitScale
        };
    }
    return YES;
}

- (BOOL)rebaseMountedGeometryForScreenKeyboardFrame:
            (CGRect)screenKeyboardFrame
                                                reason:(NSString *)reason {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    UIView *viewportView = self.carrierViewportView;
    UIView *hostView = self.mountedHostView;
    UIWindow *sourceWindow = self.originalWindow;
    if (window == nil || viewportView == nil || hostView == nil ||
        sourceWindow == nil || hostView.superview != viewportView) {
        return NO;
    }
    MFKeyboardCarrierResolvedGeometry geometry = {0};
    if (![self resolveGeometryForScreenKeyboardFrame:screenKeyboardFrame
                                       carrierWindow:window
                                        sourceWindow:sourceWindow
                                          hostBounds:self.originalBounds
                                            geometry:&geometry]) {
        return NO;
    }
    if (!MFKeyboardCarrierFrameIsPresentationReady(
            MFKeyboardCarrierInteractionRect(window.bounds),
            MFKeyboardCarrierInteractionRect(
                geometry.reportedKeyboardFrame))) {
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-carrier stage=keyboard-frame-transient action=keep-mounted frame=%@ reason=%@ sequence=%lu",
                  NSStringFromCGRect(geometry.reportedKeyboardFrame),
                  reason ?: @"reconcile",
                  (unsigned long)self.reconcileSequence);
        }
        return NO;
    }

    BOOL geometryChanged =
        !MFKeyboardCarrierRectApproximatelyEqual(
            self.mountedReportedKeyboardFrame,
            geometry.reportedKeyboardFrame) ||
        !MFKeyboardCarrierRectApproximatelyEqual(
            self.mountedNativeKeyboardFrame,
            geometry.nativeKeyboardFrame) ||
        fabs(self.hostFitScale - geometry.hostFitScale) >= 0.0001;
    if (geometryChanged) {
        CGPoint preservedCenter = viewportView.center;
        self.mountedReportedKeyboardFrame =
            geometry.reportedKeyboardFrame;
        self.mountedNativeKeyboardFrame = geometry.nativeKeyboardFrame;
        self.hostFitScale = geometry.hostFitScale;
        if (!self.carrierGeometryUserAdjusted) {
            viewportView.transform = CGAffineTransformIdentity;
            viewportView.frame = geometry.targetFrame;
            viewportView.transform =
                [self viewportTransformForScale:self.currentScale];
        } else {
            CGRect viewportBounds = viewportView.bounds;
            viewportBounds.size = geometry.targetFrame.size;
            viewportView.bounds = viewportBounds;
            viewportView.center = preservedCenter;
            viewportView.transform =
                [self viewportTransformForScale:self.currentScale];
            viewportView.center = [self clampedCarrierViewportCenter];
            [self persistCarrierGeometry];
        }
        NSLog(@"[MeiFlow] keyboard-carrier stage=frame-rebased reason=%@ reportedFrame=%@ targetFrame=%@ nativeKeyboardFrame=%@ hostFitScale=%.4f userAdjusted=%d sequence=%lu",
              reason ?: @"reconcile",
              NSStringFromCGRect(geometry.reportedKeyboardFrame),
              NSStringFromCGRect(geometry.targetFrame),
              NSStringFromCGRect(geometry.nativeKeyboardFrame),
              geometry.hostFitScale,
              self.carrierGeometryUserAdjusted,
              (unsigned long)self.reconcileSequence);
    }
    [self alignMountedHostInViewport];
    [self updateCarrierInteractionGeometry];
    return YES;
}

- (CGAffineTransform)viewportTransformForScale:(CGFloat)scale {
    return CGAffineTransformMakeScale(scale, scale);
}

- (void)applyPersistedCarrierGeometryToViewport:(UIView *)viewportView {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    if (viewportView == nil || window == nil) {
        return;
    }
    BOOL valid = MFSmallWindowPreferenceBool(
        MFKeyboardCarrierGeometryValidPreference, NO);
    self.currentScale = valid ? MFKeyboardCarrierClamp(
        MFSmallWindowPreferenceCGFloat(
            MFKeyboardCarrierScalePreference, 1.0),
        MFKeyboardCarrierMinimumScale,
        MFKeyboardCarrierMaximumScale) : 1.0;
    self.carrierGeometryUserAdjusted = valid;
    viewportView.transform = [self viewportTransformForScale:self.currentScale];
    if (!valid) {
        return;
    }
    CGRect bounds = window.bounds;
    CGFloat xRatio = MFKeyboardCarrierClamp(MFSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierCenterXRatioPreference, 0.5), 0.0, 1.0);
    CGFloat yRatio = MFKeyboardCarrierClamp(MFSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierCenterYRatioPreference, 0.5), 0.0, 1.0);
    viewportView.center = CGPointMake(
        CGRectGetMinX(bounds) + CGRectGetWidth(bounds) * xRatio,
        CGRectGetMinY(bounds) + CGRectGetHeight(bounds) * yRatio);
    viewportView.center = [self clampedCarrierViewportCenter];
}

- (void)persistCarrierGeometry {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    UIView *viewportView = self.carrierViewportView;
    if (window == nil || viewportView == nil || CGRectIsEmpty(window.bounds)) {
        return;
    }
    CGRect bounds = window.bounds;
    CGFloat xRatio = (viewportView.center.x - CGRectGetMinX(bounds)) /
        CGRectGetWidth(bounds);
    CGFloat yRatio = (viewportView.center.y - CGRectGetMinY(bounds)) /
        CGRectGetHeight(bounds);
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierCenterXRatioPreference,
        MFKeyboardCarrierClamp(xRatio, 0.0, 1.0));
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierCenterYRatioPreference,
        MFKeyboardCarrierClamp(yRatio, 0.0, 1.0));
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierScalePreference,
        MFKeyboardCarrierClamp(self.currentScale,
                               MFKeyboardCarrierMinimumScale,
                               MFKeyboardCarrierMaximumScale));
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryValidPreference, 1.0);
    NSLog(@"[MeiFlow] keyboard-carrier stage=geometry-persisted scope=global center=%@ scale=%.3f",
          NSStringFromCGPoint(viewportView.center),
          self.currentScale);
}

- (void)updateCarrierInteractionGeometry {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    UIView *viewportView = self.carrierViewportView;
    UIView *hostView = self.mountedHostView;
    if (window == nil || viewportView == nil || hostView == nil ||
        hostView.superview != viewportView) {
        return;
    }
    CGRect visualFrame = [viewportView convertRect:viewportView.bounds
                                            toView:window];
    if (CGRectIsEmpty(visualFrame) || CGRectIsNull(visualFrame) ||
        CGRectIsInfinite(visualFrame)) {
        window.interactiveKeyboardFrame = CGRectZero;
        window.interactionRegions = (MFSmallWindowInteractionRegions){0};
        return;
    }
    CGRect bounds = window.bounds;
    MFSmallWindowInteractionRegions regions =
        MFSmallWindowInteractionRegionsForVisualFrame(
            (MFSmallWindowInteractionRect){
                visualFrame.origin.x,
                visualFrame.origin.y,
                visualFrame.size.width,
                visualFrame.size.height
            },
            (MFSmallWindowInteractionRect){
                bounds.origin.x,
                bounds.origin.y,
                bounds.size.width,
                bounds.size.height
            },
            self.currentScale
        );
    window.keyboardHostView = hostView;
    window.interactiveKeyboardFrame = CGRectIntersection(bounds, visualFrame);
    window.interactionRegions = regions;

    self.topInteractionView.frame =
        MFKeyboardCarrierCGRect(regions.top);
    self.bottomLeftResizeVerticalView.frame =
        MFKeyboardCarrierCGRect(regions.bottomLeftResizeVertical);
    self.bottomLeftResizeHorizontalView.frame =
        MFKeyboardCarrierCGRect(regions.bottomLeftResizeHorizontal);
    self.bottomRightResizeVerticalView.frame =
        MFKeyboardCarrierCGRect(regions.bottomRightResizeVertical);
    self.bottomRightResizeHorizontalView.frame =
        MFKeyboardCarrierCGRect(regions.bottomRightResizeHorizontal);
    self.topInteractionView.layer.cornerRadius = 7.0 * self.currentScale;
    self.bottomLeftResizeVerticalView.layer.cornerRadius =
        CGRectGetWidth(self.bottomLeftResizeVerticalView.bounds) * 0.5;
    self.bottomLeftResizeHorizontalView.layer.cornerRadius =
        CGRectGetHeight(self.bottomLeftResizeHorizontalView.bounds) * 0.5;
    self.bottomRightResizeVerticalView.layer.cornerRadius =
        CGRectGetWidth(self.bottomRightResizeVerticalView.bounds) * 0.5;
    self.bottomRightResizeHorizontalView.layer.cornerRadius =
        CGRectGetHeight(self.bottomRightResizeHorizontalView.bounds) * 0.5;
}

- (BOOL)ownsPriorityInteractionAtScreenPoint:(CGPoint)screenPoint {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    if (window == nil || window.hidden || window.alpha <= 0.01 ||
        self.mountedHostView == nil ||
        self.mountedHostView.superview != self.carrierViewportView) {
        return NO;
    }
    UIScreen *screen = window.screen ?: UIScreen.mainScreen;
    CGPoint localPoint = [window convertPoint:screenPoint
                           fromCoordinateSpace:screen.coordinateSpace];
    return MFKeyboardCarrierPointInRect(
        localPoint, window.interactionRegions.top
    );
}

- (void)alignMountedHostInViewport {
    UIView *hostView = self.mountedHostView;
    UIView *viewportView = self.carrierViewportView;
    CGRect nativeFrame = self.mountedNativeKeyboardFrame;
    CGFloat fitScale = self.hostFitScale;
    if (hostView == nil || viewportView == nil ||
        hostView.superview != viewportView || CGRectIsEmpty(nativeFrame) ||
        !isfinite(fitScale) || fitScale <= 0.0) {
        return;
    }

    hostView.translatesAutoresizingMaskIntoConstraints = YES;
    hostView.autoresizingMask = UIViewAutoresizingNone;
    if (!CGRectEqualToRect(hostView.bounds, self.originalBounds)) {
        hostView.bounds = self.originalBounds;
    }
    CGAffineTransform carrierTransform =
        CGAffineTransformMakeScale(fitScale, fitScale);
    if (!CGAffineTransformEqualToTransform(hostView.transform,
                                           carrierTransform)) {
        hostView.transform = carrierTransform;
    }
    CGPoint desiredCenter = CGPointMake(
        CGRectGetMinX(viewportView.bounds) +
            (CGRectGetMidX(hostView.bounds) - CGRectGetMinX(nativeFrame)) *
                fitScale,
        CGRectGetMinY(viewportView.bounds) +
            (CGRectGetMidY(hostView.bounds) - CGRectGetMinY(nativeFrame)) *
                fitScale
    );
    if (fabs(hostView.center.x - desiredCenter.x) >= 0.25 ||
        fabs(hostView.center.y - desiredCenter.y) >= 0.25) {
        hostView.center = desiredCenter;
    }
}

- (UIView *)newTransparentInteractionGuide {
    UIView *view = [UIView new];
    view.backgroundColor = UIColor.clearColor;
    view.opaque = NO;
    view.layer.cornerCurve = kCACornerCurveContinuous;
    view.layer.borderWidth = 0.0;
    view.userInteractionEnabled = NO;
    return view;
}

- (void)installCarrierInteractionChrome {
    UIView *rootView = self.carrierRootController.view;
    if (rootView == nil) {
        return;
    }
    self.topInteractionView = [self newTransparentInteractionGuide];
    self.bottomLeftResizeVerticalView =
        [self newTransparentInteractionGuide];
    self.bottomLeftResizeHorizontalView =
        [self newTransparentInteractionGuide];
    self.bottomRightResizeVerticalView =
        [self newTransparentInteractionGuide];
    self.bottomRightResizeHorizontalView =
        [self newTransparentInteractionGuide];
    for (UIView *guide in @[
            self.topInteractionView,
            self.bottomLeftResizeVerticalView,
            self.bottomLeftResizeHorizontalView,
            self.bottomRightResizeVerticalView,
            self.bottomRightResizeHorizontalView
        ]) {
        [rootView addSubview:guide];
    }

    UIPanGestureRecognizer *bottomLeftResize = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleCarrierCornerResize:)];
    UIPanGestureRecognizer *bottomRightResize = [[UIPanGestureRecognizer alloc]
        initWithTarget:self action:@selector(handleCarrierCornerResize:)];
    for (UIPanGestureRecognizer *gesture in @[
            bottomLeftResize,
            bottomRightResize
        ]) {
        gesture.delegate = self;
        gesture.cancelsTouchesInView = YES;
        [rootView addGestureRecognizer:gesture];
    }
    self.bottomLeftResizeGesture = bottomLeftResize;
    self.bottomRightResizeGesture = bottomRightResize;
}

- (void)teardownCarrierInteractionChrome {
    UIView *rootView = self.carrierRootController.view;
    if (self.bottomLeftResizeGesture.view == rootView) {
        [rootView removeGestureRecognizer:self.bottomLeftResizeGesture];
    }
    if (self.bottomRightResizeGesture.view == rootView) {
        [rootView removeGestureRecognizer:self.bottomRightResizeGesture];
    }
    [self.topInteractionView removeFromSuperview];
    [self.bottomLeftResizeVerticalView removeFromSuperview];
    [self.bottomLeftResizeHorizontalView removeFromSuperview];
    [self.bottomRightResizeVerticalView removeFromSuperview];
    [self.bottomRightResizeHorizontalView removeFromSuperview];
    self.topInteractionView = nil;
    self.bottomLeftResizeVerticalView = nil;
    self.bottomLeftResizeHorizontalView = nil;
    self.bottomRightResizeVerticalView = nil;
    self.bottomRightResizeHorizontalView = nil;
    self.bottomLeftResizeGesture = nil;
    self.bottomRightResizeGesture = nil;
}

- (CGPoint)clampedCarrierViewportCenter {
    UIView *viewportView = self.carrierViewportView;
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    if (viewportView == nil || window == nil) {
        return CGPointZero;
    }
    CGRect visualFrame = [viewportView convertRect:viewportView.bounds
                                            toView:window];
    CGRect bounds = window.bounds;
    CGFloat deltaX = 0.0;
    CGFloat deltaY = 0.0;
    if (CGRectGetWidth(visualFrame) <= CGRectGetWidth(bounds)) {
        if (CGRectGetMinX(visualFrame) < CGRectGetMinX(bounds)) {
            deltaX = CGRectGetMinX(bounds) - CGRectGetMinX(visualFrame);
        } else if (CGRectGetMaxX(visualFrame) > CGRectGetMaxX(bounds)) {
            deltaX = CGRectGetMaxX(bounds) - CGRectGetMaxX(visualFrame);
        }
    } else {
        deltaX = CGRectGetMidX(bounds) - CGRectGetMidX(visualFrame);
    }
    if (CGRectGetHeight(visualFrame) <= CGRectGetHeight(bounds)) {
        if (CGRectGetMinY(visualFrame) < CGRectGetMinY(bounds)) {
            deltaY = CGRectGetMinY(bounds) - CGRectGetMinY(visualFrame);
        } else if (CGRectGetMaxY(visualFrame) > CGRectGetMaxY(bounds)) {
            deltaY = CGRectGetMaxY(bounds) - CGRectGetMaxY(visualFrame);
        }
    } else {
        deltaY = CGRectGetMidY(bounds) - CGRectGetMidY(visualFrame);
    }
    return CGPointMake(viewportView.center.x + deltaX,
                       viewportView.center.y + deltaY);
}

- (void)handleSystemTopDragState:(UIGestureRecognizerState)state
                      translation:(CGPoint)translation {
    [self applyCarrierTopDragState:state
                       translation:translation
                        inputRoute:@"system-display-keyboard-top"];
}

- (void)applyCarrierTopDragState:(UIGestureRecognizerState)state
                     translation:(CGPoint)translation
                      inputRoute:(NSString *)inputRoute {
    UIView *viewportView = self.carrierViewportView;
    if (self.mountedHostView == nil || viewportView == nil) {
        return;
    }
    if (state == UIGestureRecognizerStateBegan) {
        self.dragStartCenter = viewportView.center;
        NSLog(@"[MeiFlow] keyboard-carrier stage=top-drag-began inputRoute=%@ center=%@",
              inputRoute ?: @"unknown",
              NSStringFromCGPoint(viewportView.center));
        return;
    }
    if (state == UIGestureRecognizerStateChanged) {
        self.carrierGeometryUserAdjusted = YES;
        viewportView.center = CGPointMake(
            self.dragStartCenter.x + translation.x,
            self.dragStartCenter.y + translation.y
        );
        [self updateCarrierInteractionGeometry];
        return;
    }
    if (state == UIGestureRecognizerStateCancelled) {
        viewportView.center = self.dragStartCenter;
    } else if (state == UIGestureRecognizerStateEnded) {
        viewportView.center = [self clampedCarrierViewportCenter];
        [self persistCarrierGeometry];
        NSLog(@"[MeiFlow] keyboard-carrier stage=top-drag-ended inputRoute=%@ center=%@ scale=%.3f appShellMoved=0",
              inputRoute ?: @"unknown",
              NSStringFromCGPoint(viewportView.center),
              self.currentScale);
    } else {
        return;
    }
    [self updateCarrierInteractionGeometry];
}

- (void)handleCarrierCornerResize:(UIPanGestureRecognizer *)gesture {
    UIView *viewportView = self.carrierViewportView;
    BOOL fromLeft = gesture == self.bottomLeftResizeGesture;
    if (self.mountedHostView == nil || viewportView == nil ||
        (!fromLeft && gesture != self.bottomRightResizeGesture)) {
        return;
    }
    CGPoint translation = [gesture translationInView:self.carrierWindow];
    if (gesture.state == UIGestureRecognizerStateBegan) {
        CGRect visualFrame = [viewportView convertRect:viewportView.bounds
                                                toView:self.carrierWindow];
        self.resizeStartScale = self.currentScale;
        self.resizeStartCenter = viewportView.center;
        self.resizeBaseVisualSize = CGSizeMake(
            CGRectGetWidth(visualFrame) / MAX(self.currentScale, 0.01),
            CGRectGetHeight(visualFrame) / MAX(self.currentScale, 0.01)
        );
        self.resizeAnchor = CGPointMake(
            fromLeft ? CGRectGetMaxX(visualFrame) : CGRectGetMinX(visualFrame),
            CGRectGetMinY(visualFrame)
        );
        return;
    }
    if (gesture.state == UIGestureRecognizerStateChanged) {
        self.carrierGeometryUserAdjusted = YES;
        CGFloat scale = (CGFloat)MFSmallWindowScaleForDiagonalResize(
            fromLeft,
            (MFSmallWindowInteractionPoint){translation.x, translation.y},
            self.resizeBaseVisualSize.width,
            self.resizeBaseVisualSize.height,
            self.resizeStartScale,
            MFKeyboardCarrierMinimumScale,
            MFKeyboardCarrierMaximumScale
        );
        self.currentScale = scale;
        viewportView.transform = [self viewportTransformForScale:scale];
        CGRect visualFrame = [viewportView convertRect:viewportView.bounds
                                                toView:self.carrierWindow];
        viewportView.center = CGPointMake(
            self.resizeAnchor.x +
                (fromLeft ? -CGRectGetWidth(visualFrame) * 0.5
                          : CGRectGetWidth(visualFrame) * 0.5),
            self.resizeAnchor.y + CGRectGetHeight(visualFrame) * 0.5
        );
        [self updateCarrierInteractionGeometry];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        self.currentScale = self.resizeStartScale;
        viewportView.transform =
            [self viewportTransformForScale:self.currentScale];
        viewportView.center = self.resizeStartCenter;
    } else if (gesture.state == UIGestureRecognizerStateEnded) {
        viewportView.center = [self clampedCarrierViewportCenter];
        [self persistCarrierGeometry];
        NSLog(@"[MeiFlow] keyboard-carrier stage=corner-resize-ended side=%@ center=%@ scale=%.3f appShellMoved=0",
              fromLeft ? @"left" : @"right",
              NSStringFromCGPoint(viewportView.center),
              self.currentScale);
    }
    [self updateCarrierInteractionGeometry];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    return self.mountedHostView != nil && self.carrierViewportView != nil &&
        (gestureRecognizer == self.bottomLeftResizeGesture ||
         gestureRecognizer == self.bottomRightResizeGesture);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldReceiveTouch:(UITouch *)touch {
    if (self.carrierWindow == nil || self.mountedHostView == nil) {
        return NO;
    }
    CGPoint point = [touch locationInView:self.carrierWindow];
    MFSmallWindowInteractionRegions regions =
        self.carrierWindow.interactionRegions;
    if (gestureRecognizer == self.bottomLeftResizeGesture) {
        return MFKeyboardCarrierPointInRect(
                   point, regions.bottomLeftResizeVertical) ||
            MFKeyboardCarrierPointInRect(
                point, regions.bottomLeftResizeHorizontal);
    }
    if (gestureRecognizer == self.bottomRightResizeGesture) {
        return MFKeyboardCarrierPointInRect(
                   point, regions.bottomRightResizeVertical) ||
            MFKeyboardCarrierPointInRect(
                point, regions.bottomRightResizeHorizontal);
    }
    return NO;
}

- (BOOL)gestureRecognizer:(__unused UIGestureRecognizer *)gestureRecognizer
        shouldRecognizeSimultaneouslyWithGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

- (void)reconcileForReason:(NSString *)reason {
    NSAssert(NSThread.isMainThread,
             @"Keyboard carrier reconciliation must run on main.");
    [self ensureSystemTopDragRegistration];
    CGRect screenKeyboardFrame = CGRectZero;
    NSString *eligibilityReason = nil;
    if (![self currentContractEligibleWithFrame:&screenKeyboardFrame
                                         reason:&eligibilityReason]) {
        [self restoreMountedHostForReason:[NSString stringWithFormat:
            @"%@:%@", reason ?: @"reconcile", eligibilityReason ?: @""]];
        return;
    }

    if (self.mountedHostView != nil) {
        NSDictionary<NSString *, id> *state = self.externalizationState;
        BOOL exactMountedIdentity =
            [self.mountedBundleIdentifier isEqualToString:
                state[@"bundleIdentifier"]] &&
            [self.mountedSceneIdentifier isEqualToString:
                state[@"sceneIdentifier"]] &&
            self.mountedGeneration ==
                [state[@"generation"] unsignedLongLongValue];
        if (!exactMountedIdentity) {
            [self restoreMountedHostForReason:@"mounted-identity-changed"];
            return;
        }
        if (self.mountedHostView.superview != self.carrierViewportView) {
            UIView *reclaimedHostView = self.mountedHostView;
            UIWindowScene *reclaimedWindowScene =
                self.carrierWindow.windowScene;
            [self restoreMountedHostForReason:@"system-reclaimed-host"];
            self.consecutiveSystemReclaimCount += 1;
            if (self.consecutiveSystemReclaimCount <=
                MFKeyboardCarrierMaximumReacquireAttempts) {
                [self scheduleSystemReclaimedHostReacquire:
                    reclaimedHostView windowScene:reclaimedWindowScene];
            } else {
                [self invalidateSystemReclaimedHostReacquire];
                NSLog(@"[MeiFlow] keyboard-carrier stage=reacquire-suppressed reason=consecutive-system-reclaim-limit count=%lu host=%@ scene=%@",
                      (unsigned long)self.consecutiveSystemReclaimCount,
                      MFKeyboardCarrierObjectToken(reclaimedHostView),
                      MFKeyboardCarrierObjectToken(reclaimedWindowScene));
            }
            return;
        }
        UIWindowScene *carrierScene = self.carrierWindow.windowScene;
        if (self.carrierWindow == nil || carrierScene == nil) {
            [self restoreMountedHostForReason:@"carrier-scene-lost"];
            return;
        }
        CGRect currentSceneBounds = carrierScene.coordinateSpace.bounds;
        if (!CGRectIsEmpty(currentSceneBounds) &&
            !MFKeyboardCarrierRectApproximatelyEqual(self.carrierWindow.frame,
                                                       currentSceneBounds)) {
            self.carrierWindow.frame = currentSceneBounds;
        }
        if (![self rebaseMountedGeometryForScreenKeyboardFrame:
                screenKeyboardFrame reason:reason]) {
            [self alignMountedHostInViewport];
            [self updateCarrierInteractionGeometry];
        }
        return;
    }

    UIView *hostView = self.candidateHostView;
    UIWindow *originalWindow = nil;
    UIWindowScene *windowScene = nil;
    NSString *mountabilityReason = nil;
    if (![self candidateHostIsMountable:hostView
                         originalWindow:&originalWindow
                            windowScene:&windowScene
                                 reason:&mountabilityReason]) {
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-carrier stage=mount-deferred reason=%@ host=%@ sequence=%lu",
                  mountabilityReason ?: @"unknown",
                  MFKeyboardCarrierObjectToken(hostView),
                  (unsigned long)self.reconcileSequence);
        }
        return;
    }

    UIView *originalSuperview = hostView.superview;
    NSUInteger originalIndex = [originalSuperview.subviews indexOfObjectIdenticalTo:
        hostView];
    CGRect sceneBounds = windowScene.coordinateSpace.bounds;
    CGRect candidateKeyboardFrame =
        [self keyboardFrame:screenKeyboardFrame
            inCarrierWindow:originalWindow];
    if (!MFKeyboardCarrierFrameIsPresentationReady(
            MFKeyboardCarrierInteractionRect(originalWindow.bounds),
            MFKeyboardCarrierInteractionRect(candidateKeyboardFrame))) {
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-carrier stage=keyboard-frame-transient action=defer-mount frame=%@ host=%@ sequence=%lu",
                  NSStringFromCGRect(candidateKeyboardFrame),
                  MFKeyboardCarrierObjectToken(hostView),
                  (unsigned long)self.reconcileSequence);
        }
        return;
    }
    MFKeyboardCarrierWindow *window = [[MFKeyboardCarrierWindow alloc]
        initWithWindowScene:windowScene];
    window.frame = sceneBounds;
    window.backgroundColor = UIColor.clearColor;
    window.opaque = NO;
    window.userInteractionEnabled = YES;
    window.windowLevel = MFKeyboardCarrierWindowLevel;
    window.accessibilityIdentifier =
        MFKeyboardCarrierWindowAccessibilityIdentifier;
    MFKeyboardCarrierRootController *rootController =
        [MFKeyboardCarrierRootController new];
    rootController.view.backgroundColor = UIColor.clearColor;
    rootController.view.opaque = NO;
    rootController.view.userInteractionEnabled = YES;
    window.rootViewController = rootController;
    window.hidden = NO;

    MFKeyboardCarrierResolvedGeometry geometry = {0};
    BOOL geometryResolved =
        [self resolveGeometryForScreenKeyboardFrame:screenKeyboardFrame
                                      carrierWindow:window
                                       sourceWindow:originalWindow
                                         hostBounds:hostView.bounds
                                           geometry:&geometry];
    CGRect keyboardFrameInHost = [hostView
        convertRect:geometry.sourceKeyboardFrame
                                               fromView:originalWindow];
    CGRect sourceHostFrame = [hostView convertRect:hostView.bounds
                                            toView:originalWindow];
    if (!geometryResolved) {
        window.hidden = YES;
        window.rootViewController = nil;
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            NSLog(@"[MeiFlow] keyboard-carrier stage=mount-deferred reason=target-frame-invalid reportedFrame=%@ targetFrame=%@ sourceKeyboardFrame=%@ keyboardFrameInHost=%@ sourceHostFrame=%@ sequence=%lu",
                  NSStringFromCGRect(geometry.reportedKeyboardFrame),
                  NSStringFromCGRect(geometry.targetFrame),
                  NSStringFromCGRect(geometry.sourceKeyboardFrame),
                  NSStringFromCGRect(keyboardFrameInHost),
                  NSStringFromCGRect(sourceHostFrame),
                  (unsigned long)self.reconcileSequence);
        }
        return;
    }
    UIView *viewportView = [[UIView alloc]
        initWithFrame:geometry.targetFrame];
    viewportView.backgroundColor = UIColor.clearColor;
    viewportView.opaque = NO;
    viewportView.layer.cornerRadius = MFKeyboardCarrierCornerRadius;
    viewportView.layer.cornerCurve = kCACornerCurveContinuous;
    viewportView.clipsToBounds = YES;
    viewportView.userInteractionEnabled = YES;
    self.originalSuperview = originalSuperview;
    self.originalWindow = originalWindow;
    self.originalSubviewIndex = originalIndex == NSNotFound
        ? originalSuperview.subviews.count : originalIndex;
    self.originalBounds = hostView.bounds;
    self.originalCenter = hostView.center;
    self.originalTransform = hostView.transform;
    self.originalAutoresizingMask = hostView.autoresizingMask;
    self.originalTranslatesAutoresizingMask =
        hostView.translatesAutoresizingMaskIntoConstraints;
    self.hostFitScale = geometry.hostFitScale;
    self.mountedNativeKeyboardFrame = geometry.nativeKeyboardFrame;
    self.mountedReportedKeyboardFrame = geometry.reportedKeyboardFrame;
    self.carrierWindow = window;
    self.carrierRootController = rootController;
    self.carrierViewportView = viewportView;
    self.mountedHostView = hostView;
    self.mountedBundleIdentifier =
        [self.externalizationState[@"bundleIdentifier"] copy] ?: @"";
    self.mountedSceneIdentifier =
        [self.externalizationState[@"sceneIdentifier"] copy] ?: @"";
    self.mountedGeneration =
        [self.externalizationState[@"generation"] unsignedLongLongValue];
    self.currentScale = 1.0;
    self.carrierGeometryUserAdjusted = NO;
    [self invalidateSystemReclaimedHostReacquire];

    self.hierarchyMutationInProgress = YES;
    hostView.translatesAutoresizingMaskIntoConstraints = YES;
    hostView.autoresizingMask = UIViewAutoresizingNone;
    [rootController.view addSubview:viewportView];
    [self applyPersistedCarrierGeometryToViewport:viewportView];
    [viewportView addSubview:hostView];
    [self alignMountedHostInViewport];
    window.keyboardHostView = hostView;
    [self installCarrierInteractionChrome];
    [self updateCarrierInteractionGeometry];
    self.hierarchyMutationInProgress = NO;
    [self scheduleSystemReclaimStabilityResetForHost:hostView];

    NSLog(@"[MeiFlow] keyboard-carrier stage=mounted bundle=%@ scene=%@ generation=%llu host=%@ originalSuperview=%@ originalWindow=%@ keyboardWindowScene=%@ sceneBounds=%@ reportedFrame=%@ targetFrame=%@ rawSourceKeyboardFrame=%@ normalizedSourceKeyboardFrame=%@ keyboardFrameInHost=%@ nativeKeyboardFrame=%@ sourceHostFrame=%@ discardedOriginalTransform=%@ hostFitScale=%.4f hostBounds=%@ hostCenter=%@ interactiveFrame=%@ windowLevel=%.2f globalGeometryRestored=%d currentScale=%.3f appShellMoved=0 inlineLayoutMutation=0",
          self.mountedBundleIdentifier,
          self.mountedSceneIdentifier,
          self.mountedGeneration,
          MFKeyboardCarrierObjectToken(hostView),
          MFKeyboardCarrierObjectToken(originalSuperview),
          MFKeyboardCarrierObjectToken(originalWindow),
          MFKeyboardCarrierObjectToken(windowScene),
          NSStringFromCGRect(sceneBounds),
          NSStringFromCGRect(geometry.reportedKeyboardFrame),
          NSStringFromCGRect(geometry.targetFrame),
          NSStringFromCGRect(geometry.rawSourceKeyboardFrame),
          NSStringFromCGRect(geometry.sourceKeyboardFrame),
          NSStringFromCGRect(keyboardFrameInHost),
          NSStringFromCGRect(geometry.nativeKeyboardFrame),
          NSStringFromCGRect(sourceHostFrame),
          NSStringFromCGAffineTransform(self.originalTransform),
          geometry.hostFitScale,
          NSStringFromCGRect(hostView.bounds),
          NSStringFromCGPoint(hostView.center),
          NSStringFromCGRect(window.interactiveKeyboardFrame),
          window.windowLevel,
          self.carrierGeometryUserAdjusted,
          self.currentScale);
}

- (void)restoreMountedHostForReason:(NSString *)reason {
    UIView *hostView = self.mountedHostView;
    if (hostView == nil) {
        [self teardownCarrierInteractionChrome];
        [self.carrierViewportView removeFromSuperview];
        self.carrierWindow.hidden = YES;
        self.carrierWindow.rootViewController = nil;
        self.carrierWindow = nil;
        self.carrierRootController = nil;
        self.carrierViewportView = nil;
        self.hostFitScale = 1.0;
        self.mountedNativeKeyboardFrame = CGRectZero;
        self.mountedReportedKeyboardFrame = CGRectZero;
        self.currentScale = 1.0;
        self.carrierGeometryUserAdjusted = NO;
        return;
    }
    UIView *viewportView = self.carrierViewportView;
    UIView *originalSuperview = self.originalSuperview;
    BOOL hierarchyStillOwned = hostView.superview == viewportView;
    BOOL restored = NO;
    self.hierarchyMutationInProgress = YES;
    if (hierarchyStillOwned && originalSuperview != nil) {
        NSUInteger insertionIndex = MIN(self.originalSubviewIndex,
                                        originalSuperview.subviews.count);
        [originalSuperview insertSubview:hostView atIndex:insertionIndex];
        hostView.transform = self.originalTransform;
        hostView.bounds = self.originalBounds;
        hostView.center = self.originalCenter;
        hostView.autoresizingMask = self.originalAutoresizingMask;
        hostView.translatesAutoresizingMaskIntoConstraints =
            self.originalTranslatesAutoresizingMask;
        restored = YES;
    }
    self.hierarchyMutationInProgress = NO;

    [self teardownCarrierInteractionChrome];
    [viewportView removeFromSuperview];
    self.carrierWindow.keyboardHostView = nil;
    self.carrierWindow.interactiveKeyboardFrame = CGRectZero;
    self.carrierWindow.interactionRegions =
        (MFSmallWindowInteractionRegions){0};
    self.carrierWindow.hidden = YES;
    self.carrierWindow.rootViewController = nil;
    NSLog(@"[MeiFlow] keyboard-carrier stage=restored reason=%@ host=%@ hierarchyStillOwned=%d restored=%d bundle=%@ scene=%@ generation=%llu appShellMoved=0",
          reason ?: @"unspecified",
          MFKeyboardCarrierObjectToken(hostView),
          hierarchyStillOwned,
          restored,
          self.mountedBundleIdentifier,
          self.mountedSceneIdentifier,
          self.mountedGeneration);

    self.carrierWindow = nil;
    self.carrierRootController = nil;
    self.carrierViewportView = nil;
    self.mountedHostView = nil;
    self.originalSuperview = nil;
    self.originalWindow = nil;
    self.originalSubviewIndex = 0;
    self.mountedBundleIdentifier = @"";
    self.mountedSceneIdentifier = @"";
    self.mountedGeneration = 0;
    self.candidateHostView = nil;
    self.hostFitScale = 1.0;
    self.mountedNativeKeyboardFrame = CGRectZero;
    self.mountedReportedKeyboardFrame = CGRectZero;
    self.currentScale = 1.0;
    self.carrierGeometryUserAdjusted = NO;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    if (![NSThread isMainThread]) {
        return @{
            @"available": @NO,
            @"reason": @"must-query-on-main"
        };
    }
    CGRect acceptedFrame = MFKeyboardCarrierFrameFromDictionary(
        self.keyboardFrameState);
    return @{
        @"available": @(self.started),
        @"stateActive": @([self.externalizationState[@"active"] boolValue]),
        @"frameVisible": @([self.keyboardFrameState[@"visible"] boolValue]),
        @"bundleIdentifier":
            self.externalizationState[@"bundleIdentifier"] ?: @"",
        @"sceneIdentifier":
            self.externalizationState[@"sceneIdentifier"] ?: @"",
        @"generation": self.externalizationState[@"generation"] ?: @0,
        @"acceptedFrame": NSStringFromCGRect(acceptedFrame),
        @"switcherVisuallyOccluded": @(self.switcherVisuallyOccluded),
        @"systemLocked": @(self.systemLocked),
        @"candidateHost": MFKeyboardCarrierObjectToken(self.candidateHostView),
        @"mountedHost": MFKeyboardCarrierObjectToken(self.mountedHostView),
        @"carrierWindow": MFKeyboardCarrierObjectToken(self.carrierWindow),
        @"carrierWindowScene":
            MFKeyboardCarrierObjectToken(self.carrierWindow.windowScene),
        @"carrierViewportFrame": self.carrierViewportView == nil ? @"" :
            NSStringFromCGRect([self.carrierViewportView
                convertRect:self.carrierViewportView.bounds
                    toView:self.carrierWindow]),
        @"hostFitScale": @(self.hostFitScale),
        @"interactiveFrame": NSStringFromCGRect(
            self.carrierWindow.interactiveKeyboardFrame),
        @"interactionScale": @(self.currentScale),
        @"geometryStorageScope": @"global",
        @"geometryPreferenceValid": @(
            MFSmallWindowPreferenceBool(
                MFKeyboardCarrierGeometryValidPreference, NO)),
        @"topInteractionFrame": self.topInteractionView == nil ? @"" :
            NSStringFromCGRect(self.topInteractionView.frame),
        @"topInteractionOwner": @"_UISystemGestureManager-main-display",
        @"systemTopDragRegistered": @(self.systemTopDragRegistered),
        @"systemTopDragRegistration":
            self.systemTopDragRegistrationDetails ?: @{},
        @"systemTopDrag":
            [self.systemTopDragGesture diagnosticSnapshot] ?: @{},
        @"bottomLeftResizeInteractionFrame":
            self.bottomLeftResizeVerticalView == nil ? @"" :
            NSStringFromCGRect(CGRectUnion(
                self.bottomLeftResizeVerticalView.frame,
                self.bottomLeftResizeHorizontalView.frame)),
        @"bottomRightResizeInteractionFrame":
            self.bottomRightResizeVerticalView == nil ? @"" :
            NSStringFromCGRect(CGRectUnion(
                self.bottomRightResizeVerticalView.frame,
                self.bottomRightResizeHorizontalView.frame)),
        @"keyboardTopMoveEnabled": @(self.mountedHostView != nil),
        @"keyboardCornerResizeEnabled": @(self.mountedHostView != nil),
        @"windowLevel": self.carrierWindow == nil ? @0 :
            @(self.carrierWindow.windowLevel),
        @"appShellMoved": @NO,
        @"inlineLayoutMutation": @NO
    };
}

@end
