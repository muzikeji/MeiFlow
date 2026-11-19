#import "MFKeyboardCarrierController.h"
#import "../../Runtime/MFConstants.h"
#import "MFSmallWindowPresentationGeometry.h"

#include <math.h>
#include <stdint.h>
#import <objc/runtime.h>

#import "Runtime/MFKeyboardStateBridge.h"
#import "Runtime/MFVerboseLogging.h"
#import "MFSmallWindowEnvironment.h"
#import "../../Runtime/MFSystemLockState.h"
#import "MFSmallWindowInteractionGeometry.h"
#import "MFSmallWindowDisplayCoordinateMapper.h"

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
// The stored height is the carrier's bottom edge. A keyboard under an
// accessory view comes as a taller set with a clear band on top (Douyin's
// comment field: 40 pt); placed by its centre, its keys sat lower than the
// same keyboard without the band.
static NSString * const MFKeyboardCarrierBottomYRatioPreference =
    @"KeyboardCarrierGeometry.Global.BottomYRatio";
static NSString * const MFKeyboardCarrierScalePreference =
    @"KeyboardCarrierGeometry.Global.Scale";
static NSString * const MFKeyboardCarrierWindowAccessibilityIdentifier =
    @"com.xcode.meiflow.keyboard-carrier";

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

static CGRect MFKeyboardCarrierReferenceBounds(NSDictionary *frame, CGRect legacyBounds) {
    if ([frame[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"])
        return CGRectMake(0,0,[frame[@"referenceWidth"] doubleValue],[frame[@"referenceHeight"] doubleValue]);
    return legacyBounds;
}
static NSString *MFKeyboardCarrierGeometryKey(NSString *key, CGRect display) {
    return display.size.width>display.size.height ? [key stringByReplacingOccurrencesOfString:@".Global." withString:@".Landscape."] : key;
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
    MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=system-top-touch-latched point=%@ windowClass=%@ coordinateRoute=%@",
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
- (UIInterfaceOrientationMask)supportedInterfaceOrientations {
    return UIInterfaceOrientationMaskPortrait;
}
- (BOOL)shouldAutorotate {
    return NO;
}
// 463 (B35): the carrier window never rotates with UIKit, like the launcher
// window (458) and the shell overlay (461): the viewport is placed through the
// display-basis geometry (viewportTransformForScale:, the physical-point
// helpers), so a flip re-bases it without any window animation.
@end


@interface MFKeyboardCarrierController () <UIGestureRecognizerDelegate>

@property (nonatomic, assign) BOOL started;
@property (nonatomic, assign) BOOL reconcileScheduled;
@property (nonatomic, assign) BOOL hierarchyMutationInProgress;
@property (nonatomic, assign) BOOL switcherVisuallyOccluded;
@property (nonatomic, assign) BOOL systemLocked;
@property (nonatomic, assign) NSUInteger reconcileSequence;
@property (nonatomic, assign) NSUInteger diagnosticLogCount;
// bundle|generation of the keyboard state whose stale window was already collapsed.
@property (nonatomic, copy) NSString *selfHealDismissalKey;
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
@property (nonatomic, assign) CGRect mountedDisplayBounds;
@property (nonatomic, assign) CGAffineTransform mountedDisplayTransform;
@property (nonatomic, copy) NSString *mountedBundleIdentifier;
@property (nonatomic, copy) NSString *mountedSceneIdentifier;
@property (nonatomic, assign) unsigned long long mountedGeneration;
@property (nonatomic, assign) CGFloat currentScale;
@property (nonatomic, assign) BOOL carrierGeometryUserAdjusted;
@property (nonatomic, weak) UIView *activeTopDragViewport;
@property (nonatomic, weak) UIPanGestureRecognizer *activeResizeGesture;
@property (nonatomic, assign) BOOL dragStartUserAdjusted;
@property (nonatomic, assign) BOOL resizeStartUserAdjusted;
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
- (CGFloat)carrierBottomYRatioForViewport:(UIView *)viewportView;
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
                   name:MFKeyboardExternalizationStateDidChangeNotification
                 object:nil];
    [center addObserver:self
               selector:@selector(handleKeyboardFrameNotification:)
                   name:MFKeyboardFrameDidChangeNotification
                 object:nil];

    // The dylib's one lock-state observer (audit R28); the carrier reads the
    // raw state through its token and fails closed without one.
    uint32_t lockStatus = MFSystemLockStateStartObserving();
    [center addObserver:self
               selector:@selector(handleSystemLockStateNotification:)
                   name:MFSystemLockStateDidChangeNotification
                 object:nil];
    if (MFSystemLockStateTokenAvailable()) {
        [self refreshLockStateForReason:@"lock-state-initial"];
    } else {
        self.systemLocked = YES;
    }
    NSLog(@"[MeiFlow] keyboard-carrier stage=started windowLevel=%.2f lockRegistrationStatus=%u lockTokenAvailable=%d systemTopDragRegistered=%d systemTopDragDetails=%@",
          MFKeyboardCarrierWindowLevel,
          lockStatus,
          MFSystemLockStateTokenAvailable(),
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
    __weak UIView *weakViewport = self.carrierViewportView;
    dispatch_after(dispatch_time(
                       DISPATCH_TIME_NOW,
                       (int64_t)(MFKeyboardCarrierReclaimStabilityInterval *
                                 NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        typeof(self) strongSelf = weakSelf;
        UIView *strongHostView = weakHostView;
        UIView *viewport = weakViewport;
        if (strongHostView != nil && viewport != nil &&
            strongSelf.carrierViewportView == viewport &&
            strongSelf.mountedHostView == strongHostView &&
            strongHostView.superview == viewport) {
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
            MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=reacquire-scheduled attempt=%lu mode=%@ delayMs=%.0f host=%@ scene=%@ reason=system-reclaimed-reacquire",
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
        [self invalidateCarrierManipulation];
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
    BOOL sameWindow =
        [previous[@"bundleIdentifier"] isEqual:state[@"bundleIdentifier"]] &&
        [previous[@"sceneIdentifier"] isEqual:state[@"sceneIdentifier"]];
    BOOL sameIdentity = sameWindow &&
        [previous[@"generation"] isEqual:state[@"generation"]];
    self.externalizationState = [state copy];
    if (!sameIdentity || ![state[@"active"] boolValue]) {
        [self invalidateCarrierManipulation];
        [self invalidateSystemReclaimedHostReacquire];
        self.consecutiveSystemReclaimCount = 0;
    }
    if (!sameIdentity) {
        // A frame belongs to one generation; the App republishes it (B28).
        self.keyboardFrameState = @{};
    }
    if (!sameWindow) {
        // B28 (445): the same window under a new generation keeps the host the
        // layout hooks already handed over; UIKit lays out nothing for a
        // keyboard that just stayed up, so forgetting it here left the
        // republished frame without a host and the self-heal collapsed the
        // keyboard (device, 2026-10-20).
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
        [self invalidateCarrierManipulation];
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

- (void)handleSystemLockStateNotification:(NSNotification *)notification {
    (void)notification;
    [self refreshLockStateForReason:@"lock-state-notification"];
}

- (void)refreshLockStateForReason:(NSString *)reason {
    uint64_t rawState = UINT64_MAX;
    uint32_t status = MFSystemLockStateReadRawState(&rawState);
    BOOL locked = status != NOTIFY_STATUS_OK || rawState != 0;
    if (self.systemLocked == locked) {
        return;
    }
    self.systemLocked = locked;
    if (locked) {
        [self invalidateCarrierManipulation];
        [self invalidateSystemReclaimedHostReacquire];
        self.consecutiveSystemReclaimCount = 0;
        self.keyboardFrameState = @{};
        self.candidateHostView = nil;
    }
    [self scheduleReconcileForReason:[NSString stringWithFormat:
        @"lock:%@", reason ?: @""]];
    MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=lock-state status=%u rawState=%llu locked=%d",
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
    if (!carrierWindow || !sourceWindow || CGRectIsEmpty(hostBounds)) return NO;
    BOOL qualified=[self.keyboardFrameState[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"];
    CGRect reference=MFKeyboardCarrierReferenceBounds(self.keyboardFrameState,sourceWindow.bounds);
    CGRect sourceFrame=qualified ? screenKeyboardFrame : [self keyboardFrame:screenKeyboardFrame inCarrierWindow:sourceWindow];
    CGRect reported=qualified ? sourceFrame : [self keyboardFrame:screenKeyboardFrame inCarrierWindow:carrierWindow];
    CGRect normalized=reference.size.width<reference.size.height ?
        MFKeyboardCarrierCGRect(MFKeyboardCarrierNormalizedSourceFrame(MFKeyboardCarrierInteractionRect(reference),MFKeyboardCarrierInteractionRect(sourceFrame))) : CGRectIntersection(reference,sourceFrame);
    CGRect native=MFKeyboardCarrierCGRect(MFKeyboardCarrierNativeKeyboardFrame(
        MFKeyboardCarrierInteractionRect(reference),MFKeyboardCarrierInteractionRect(normalized),MFKeyboardCarrierInteractionRect(hostBounds)));
    CGRect display=carrierWindow.screen.coordinateSpace.bounds;
    CGRect target=MFKeyboardCarrierCGRect(MFKeyboardCarrierVisualFrameForReference(
        MFKeyboardCarrierInteractionRect(display),MFKeyboardCarrierInteractionRect(reference),MFKeyboardCarrierInteractionRect(normalized)));
    CGFloat fit=native.size.width>0 ? target.size.width/native.size.width : 0;
    if (CGRectIsEmpty(reported)||CGRectIsEmpty(native)||CGRectIsEmpty(target)||!isfinite(fit)||fit<=0) return NO;
    if (self.diagnosticLogCount<80) {
        self.diagnosticLogCount++;
        MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=reference-geometry-v295 qualified=%d reference=%@ sourceWindow=%@ host=%@ native=%@ physicalTarget=%@ fit=%.4f",
            qualified,NSStringFromCGRect(reference),NSStringFromCGRect(sourceWindow.bounds),NSStringFromCGRect(hostBounds),
            NSStringFromCGRect(native),NSStringFromCGRect(target),fit);
    }
    if (geometryOut) *geometryOut=(MFKeyboardCarrierResolvedGeometry){reported,sourceFrame,normalized,target,native,fit};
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
            MFKeyboardCarrierInteractionRect(MFKeyboardCarrierReferenceBounds(self.keyboardFrameState,window.bounds)),
            MFKeyboardCarrierInteractionRect(
                geometry.reportedKeyboardFrame))) {
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=keyboard-frame-transient action=keep-mounted frame=%@ reason=%@ sequence=%lu",
                  NSStringFromCGRect(geometry.reportedKeyboardFrame),
                  reason ?: @"reconcile",
                  (unsigned long)self.reconcileSequence);
        }
        return NO;
    }

    CGRect displayBounds = window.screen.coordinateSpace.bounds;
    CGAffineTransform displayTransform = [self viewportTransformForScale:1.0];
    BOOL displayChanged = !CGRectEqualToRect(self.mountedDisplayBounds, displayBounds) ||
        !CGAffineTransformEqualToTransform(self.mountedDisplayTransform, displayTransform);
    BOOL geometryChanged = displayChanged ||
        !MFKeyboardCarrierRectApproximatelyEqual(
            self.mountedReportedKeyboardFrame,
            geometry.reportedKeyboardFrame) ||
        !MFKeyboardCarrierRectApproximatelyEqual(
            self.mountedNativeKeyboardFrame,
            geometry.nativeKeyboardFrame) ||
        fabs(self.hostFitScale - geometry.hostFitScale) >= 0.0001;
    if (geometryChanged) {
        // A new native/display geometry owns its pose. Old touch deltas and
        // cancellation endpoints were captured in the previous geometry.
        [self invalidateCarrierManipulation];
        CGPoint preservedCenter = viewportView.center;
        self.mountedDisplayBounds = displayBounds;
        self.mountedDisplayTransform = displayTransform;
        if (displayChanged) self.carrierGeometryUserAdjusted = NO;
        self.mountedReportedKeyboardFrame =
            geometry.reportedKeyboardFrame;
        self.mountedNativeKeyboardFrame = geometry.nativeKeyboardFrame;
        self.hostFitScale = geometry.hostFitScale;
        if (!self.carrierGeometryUserAdjusted) {
            viewportView.bounds = (CGRect){CGPointZero,geometry.targetFrame.size};
            viewportView.center=MFSmallWindowViewPointForPhysicalPoint(window.rootViewController.view,
                CGPointMake(CGRectGetMidX(geometry.targetFrame),CGRectGetMidY(geometry.targetFrame)));
            viewportView.transform =
                [self viewportTransformForScale:self.currentScale];
        } else {
            CGRect viewportBounds = viewportView.bounds;
            // The keyboard is anchored at its bottom edge: a set that grows
            // or shrinks (an accessory band, another layout) does so upwards.
            CGPoint physicalCenter = MFSmallWindowPhysicalPointForView(
                window.rootViewController.view, preservedCenter);
            physicalCenter.y += (CGRectGetHeight(viewportBounds) -
                geometry.targetFrame.size.height) * self.currentScale * 0.5;
            viewportBounds.size = geometry.targetFrame.size;
            viewportView.bounds = viewportBounds;
            viewportView.center = MFSmallWindowViewPointForPhysicalPoint(
                window.rootViewController.view, physicalCenter);
            viewportView.transform =
                [self viewportTransformForScale:self.currentScale];
            viewportView.center = [self clampedCarrierViewportCenter];
            [self persistCarrierGeometry];
        }
        if (displayChanged) [self applyPersistedCarrierGeometryToViewport:viewportView];
        MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=frame-rebased reason=%@ reportedFrame=%@ targetFrame=%@ nativeKeyboardFrame=%@ hostFitScale=%.4f userAdjusted=%d sequence=%lu",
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
    CGAffineTransform basis=CGAffineTransformIdentity;
    MFSmallWindowResolveDisplayTransformForView(self.carrierRootController.view,self.carrierWindow.screen,&basis,NULL);
    return CGAffineTransformScale(basis,scale,scale);
}

- (void)applyPersistedCarrierGeometryToViewport:(UIView *)viewportView {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    if (viewportView == nil || window == nil) {
        return;
    }
    BOOL valid = MFSmallWindowPreferenceBool(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierGeometryValidPreference,window.screen.coordinateSpace.bounds), NO);
    self.currentScale = valid ? MFKeyboardCarrierClamp(
        MFSmallWindowPreferenceCGFloat(
            MFKeyboardCarrierGeometryKey(MFKeyboardCarrierScalePreference,window.screen.coordinateSpace.bounds), 1.0),
        MFKeyboardCarrierMinimumScale,
        MFKeyboardCarrierMaximumScale) : 1.0;
    self.carrierGeometryUserAdjusted = valid;
    viewportView.transform = [self viewportTransformForScale:self.currentScale];
    if (!valid) {
        return;
    }
    CGRect bounds = window.screen.coordinateSpace.bounds;
    CGFloat xRatio = MFKeyboardCarrierClamp(MFSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierCenterXRatioPreference,window.screen.coordinateSpace.bounds), 0.5), 0.0, 1.0);
    CGFloat yRatio = MFKeyboardCarrierClamp(MFSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierCenterYRatioPreference,window.screen.coordinateSpace.bounds), 0.5), 0.0, 1.0);
    CGFloat centerY = CGRectGetMinY(bounds)+CGRectGetHeight(bounds)*yRatio;
    NSString *bottomKey = MFKeyboardCarrierGeometryKey(MFKeyboardCarrierBottomYRatioPreference,bounds);
    CGFloat bottomRatio = MFSmallWindowPreferenceCGFloat(bottomKey, -1.0);
    BOOL bottomStored = bottomRatio >= 0.0 && bottomRatio <= 1.0;
    if (bottomStored) {
        centerY = CGRectGetMinY(bounds)+CGRectGetHeight(bounds)*bottomRatio-
            CGRectGetHeight(viewportView.bounds)*self.currentScale*0.5;
    }
    viewportView.center = MFSmallWindowViewPointForPhysicalPoint(window.rootViewController.view,CGPointMake(
        CGRectGetMinX(bounds)+CGRectGetWidth(bounds)*xRatio,centerY));
    viewportView.center = [self clampedCarrierViewportCenter];
    if (!bottomStored) {
        // A place stored before the bottom edge was: the first keyboard shown
        // defines the edge every other one follows.
        MFSetSmallWindowPreferenceCGFloat(bottomKey, [self carrierBottomYRatioForViewport:viewportView]);
    }
}

- (CGFloat)carrierBottomYRatioForViewport:(UIView *)viewportView {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    CGRect bounds = window.screen.coordinateSpace.bounds;
    CGPoint physicalCenter=MFSmallWindowPhysicalPointForView(window.rootViewController.view,viewportView.center);
    CGFloat bottom = physicalCenter.y+CGRectGetHeight(viewportView.bounds)*self.currentScale*0.5;
    return MFKeyboardCarrierClamp((bottom-CGRectGetMinY(bounds))/CGRectGetHeight(bounds), 0.0, 1.0);
}

- (void)persistCarrierGeometry {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    UIView *viewportView = self.carrierViewportView;
    if (window == nil || viewportView == nil || CGRectIsEmpty(window.bounds)) {
        return;
    }
    CGRect bounds = window.screen.coordinateSpace.bounds;
    CGPoint physicalCenter=MFSmallWindowPhysicalPointForView(window.rootViewController.view,viewportView.center);
    CGFloat xRatio = (physicalCenter.x - CGRectGetMinX(bounds)) /
        CGRectGetWidth(bounds);
    CGFloat yRatio = (physicalCenter.y - CGRectGetMinY(bounds)) /
        CGRectGetHeight(bounds);
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierCenterXRatioPreference,window.screen.coordinateSpace.bounds),
        MFKeyboardCarrierClamp(xRatio, 0.0, 1.0));
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierCenterYRatioPreference,window.screen.coordinateSpace.bounds),
        MFKeyboardCarrierClamp(yRatio, 0.0, 1.0));
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierBottomYRatioPreference,window.screen.coordinateSpace.bounds),
        [self carrierBottomYRatioForViewport:viewportView]);
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierScalePreference,window.screen.coordinateSpace.bounds),
        MFKeyboardCarrierClamp(self.currentScale,
                               MFKeyboardCarrierMinimumScale,
                               MFKeyboardCarrierMaximumScale));
    MFSetSmallWindowPreferenceCGFloat(
        MFKeyboardCarrierGeometryKey(MFKeyboardCarrierGeometryValidPreference,window.screen.coordinateSpace.bounds), 1.0);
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
    CGRect visualFrame = MFSmallWindowPhysicalRectForView(viewportView,viewportView.bounds);
    if (CGRectIsEmpty(visualFrame) || CGRectIsNull(visualFrame) ||
        CGRectIsInfinite(visualFrame)) {
        window.interactiveKeyboardFrame = CGRectZero;
        window.interactionRegions = (MFSmallWindowInteractionRegions){0};
        return;
    }
    CGRect bounds = window.screen.coordinateSpace.bounds;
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
    // Window hit-testing stores window-local rectangles, after physical bands
    // are resolved. Do not reinterpret their x/y after a display rotation.
    MFSmallWindowInteractionRect *rects[] = {
        &regions.top, &regions.bottom, &regions.bottomLeftResize, &regions.bottomRightResize,
        &regions.bottomLeftResizeVertical, &regions.bottomLeftResizeHorizontal,
        &regions.bottomRightResizeVertical, &regions.bottomRightResizeHorizontal
    };
    for (NSUInteger i = 0; i < sizeof(rects) / sizeof(rects[0]); i++) {
        CGRect local = [window convertRect:MFKeyboardCarrierCGRect(*rects[i])
                      fromCoordinateSpace:window.screen.coordinateSpace];
        *rects[i] = MFKeyboardCarrierInteractionRect(local);
    }
    window.keyboardHostView = hostView;
    window.interactiveKeyboardFrame = [window convertRect:CGRectIntersection(bounds,visualFrame) fromCoordinateSpace:window.screen.coordinateSpace];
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

- (BOOL)ownsKeyboardInteractionAtPoint:(CGPoint)point
                    inCoordinateSpace:(id<UICoordinateSpace>)coordinateSpace {
    MFKeyboardCarrierWindow *window = self.carrierWindow;
    UIView *viewport = self.carrierViewportView;
    UIView *host = self.mountedHostView;
    if (coordinateSpace == nil || !isfinite(point.x) || !isfinite(point.y) ||
        window == nil || window.hidden || window.alpha <= 0.01 ||
        !window.userInteractionEnabled || viewport == nil || host == nil ||
        host.superview != viewport || viewport.hidden || host.hidden ||
        viewport.alpha <= 0.01 || host.alpha <= 0.01 ||
        !viewport.userInteractionEnabled || !host.userInteractionEnabled) {
        return NO;
    }
    CGPoint localPoint;
    @try {
        localPoint = [window convertPoint:point
                     fromCoordinateSpace:coordinateSpace];
    } @catch (__unused NSException *exception) {
        return NO;
    }
    if (!isfinite(localPoint.x) || !isfinite(localPoint.y)) return NO;

    // Use the same current geometry as the carrier's own hit-test and resize
    // admission. It is updated when the keyboard moves, resizes or rebases.
    CGRect body = window.interactiveKeyboardFrame;
    BOOL insideBody = !CGRectIsEmpty(body) && !CGRectIsNull(body) &&
        !CGRectIsInfinite(body) &&
        CGRectContainsPoint(CGRectInset(body, -0.5, -0.5), localPoint);
    MFSmallWindowInteractionRegions regions = window.interactionRegions;
    return insideBody ||
        MFKeyboardCarrierPointInRect(localPoint, regions.top) ||
        MFKeyboardCarrierPointInRect(localPoint, regions.bottomLeftResizeVertical) ||
        MFKeyboardCarrierPointInRect(localPoint, regions.bottomLeftResizeHorizontal) ||
        MFKeyboardCarrierPointInRect(localPoint, regions.bottomRightResizeVertical) ||
        MFKeyboardCarrierPointInRect(localPoint, regions.bottomRightResizeHorizontal);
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

- (void)invalidateCarrierManipulation {
    self.activeTopDragViewport = nil;
    self.activeResizeGesture = nil;
}

- (void)teardownCarrierInteractionChrome {
    [self invalidateCarrierManipulation];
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
    CGRect visualFrame = MFSmallWindowPhysicalRectForView(viewportView,viewportView.bounds);
    CGRect bounds = window.screen.coordinateSpace.bounds;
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
    CGPoint center=MFSmallWindowPhysicalPointForView(window.rootViewController.view,viewportView.center);
    return MFSmallWindowViewPointForPhysicalPoint(window.rootViewController.view,CGPointMake(center.x+deltaX,center.y+deltaY));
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
    if (self.mountedHostView == nil || viewportView == nil ||
        self.mountedHostView.superview != viewportView) {
        self.activeTopDragViewport = nil;
        return;
    }
    if (state == UIGestureRecognizerStateBegan) {
        self.activeTopDragViewport = viewportView;
        self.dragStartUserAdjusted = self.carrierGeometryUserAdjusted;
        self.dragStartCenter = MFSmallWindowPhysicalPointForView(self.carrierRootController.view,viewportView.center);
        MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=top-drag-began inputRoute=%@ center=%@",
              inputRoute ?: @"unknown",
              NSStringFromCGPoint(viewportView.center));
        return;
    }
    if (self.activeTopDragViewport != viewportView) {
        self.activeTopDragViewport = nil;
        return;
    }
    if (state == UIGestureRecognizerStateChanged) {
        self.carrierGeometryUserAdjusted = YES;
        viewportView.center = MFSmallWindowViewPointForPhysicalPoint(self.carrierRootController.view,
            CGPointMake(self.dragStartCenter.x+translation.x,self.dragStartCenter.y+translation.y));
        [self updateCarrierInteractionGeometry];
        return;
    }
    if (state == UIGestureRecognizerStateCancelled) {
        viewportView.center = MFSmallWindowViewPointForPhysicalPoint(self.carrierRootController.view,self.dragStartCenter);
        self.carrierGeometryUserAdjusted = self.dragStartUserAdjusted;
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
    self.activeTopDragViewport = nil;
    [self updateCarrierInteractionGeometry];
}

- (void)handleCarrierCornerResize:(UIPanGestureRecognizer *)gesture {
    UIView *viewportView = self.carrierViewportView;
    BOOL fromLeft = gesture == self.bottomLeftResizeGesture;
    if (self.mountedHostView == nil || viewportView == nil ||
        self.mountedHostView.superview != viewportView ||
        (!fromLeft && gesture != self.bottomRightResizeGesture)) {
        return;
    }
    CGPoint translation = MFSmallWindowPhysicalVectorForView(self.carrierWindow,[gesture translationInView:self.carrierWindow]);
    if (gesture.state == UIGestureRecognizerStateBegan) {
        self.activeResizeGesture = gesture;
        self.resizeStartUserAdjusted = self.carrierGeometryUserAdjusted;
        CGRect visualFrame = MFSmallWindowPhysicalRectForView(viewportView,viewportView.bounds);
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
    if (self.activeResizeGesture != gesture) {
        self.activeResizeGesture = nil;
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
        CGRect visualFrame = MFSmallWindowPhysicalRectForView(viewportView,viewportView.bounds);
        viewportView.center = MFSmallWindowViewPointForPhysicalPoint(self.carrierRootController.view,
            CGPointMake(self.resizeAnchor.x+(fromLeft ? -CGRectGetWidth(visualFrame)*0.5 : CGRectGetWidth(visualFrame)*0.5),
                self.resizeAnchor.y+CGRectGetHeight(visualFrame)*0.5));
        [self updateCarrierInteractionGeometry];
        return;
    }
    if (gesture.state == UIGestureRecognizerStateCancelled) {
        self.carrierGeometryUserAdjusted = self.resizeStartUserAdjusted;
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
    if (gesture.state == UIGestureRecognizerStateCancelled ||
        gesture.state == UIGestureRecognizerStateEnded) self.activeResizeGesture = nil;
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
        // 463: the window keeps its fixed frame; the viewport follows the
        // display through the re-base below.
        if (![self rebaseMountedGeometryForScreenKeyboardFrame:
                screenKeyboardFrame reason:reason]) {
            [self alignMountedHostInViewport];
            [self updateCarrierInteractionGeometry];
            [self dismissMountedKeyboardIfDisplayMappingStale:reason];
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
            MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=mount-deferred reason=%@ host=%@ sequence=%lu",
                  mountabilityReason ?: @"unknown",
                  MFKeyboardCarrierObjectToken(hostView),
                  (unsigned long)self.reconcileSequence);
        }
        // The App reports a visible keyboard but UIKit never created a layer host
        // for this presentation: the keyboard window predates the hand-over (a
        // shrink with the keyboard up, device 395). Collapse it once; the next
        // focus adds a fresh layer, and with it a host this carrier can mount.
        if ([mountabilityReason isEqualToString:@"host-detached"] &&
            [self.keyboardFrameState[@"visible"] boolValue]) {
            NSString *key = [NSString stringWithFormat:@"%@|%@",
                self.keyboardFrameState[@"bundleIdentifier"] ?: @"",
                self.keyboardFrameState[@"generation"] ?: @0];
            if (![key isEqualToString:self.selfHealDismissalKey]) {
                self.selfHealDismissalKey = key;
                [MFKeyboardStateBridge requestDismissalForActiveTarget];
                NSLog(@"[MeiFlow] keyboard-carrier stage=self-heal-dismiss reason=keyboard-visible-without-host generation=%@",
                      self.keyboardFrameState[@"generation"] ?: @0);
            }
        }
        return;
    }

    UIView *originalSuperview = hostView.superview;
    NSUInteger originalIndex = [originalSuperview.subviews indexOfObjectIdenticalTo:
        hostView];
    // 463 (B35): built in the screen's fixed coordinate space; SpringBoard's
    // main scene coordinate space lagged the display on the device.
    CGRect carrierFixedBounds = windowScene.screen.fixedCoordinateSpace.bounds;
    if (CGRectIsEmpty(carrierFixedBounds)) {
        carrierFixedBounds = windowScene.coordinateSpace.bounds;
    }
    CGRect sourceReference=MFKeyboardCarrierReferenceBounds(self.keyboardFrameState,originalWindow.bounds);
    BOOL sourceQualified=[self.keyboardFrameState[@"frameCoordinateSpace"] isEqual:@"client-keyboard-reference-v1"];
    CGRect candidateKeyboardFrame=sourceQualified ? screenKeyboardFrame : [self keyboardFrame:screenKeyboardFrame inCarrierWindow:originalWindow];
    if (!MFKeyboardCarrierFrameIsPresentationReady(
            MFKeyboardCarrierInteractionRect(sourceReference),
            MFKeyboardCarrierInteractionRect(candidateKeyboardFrame))) {
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=keyboard-frame-transient action=defer-mount frame=%@ host=%@ sequence=%lu",
                  NSStringFromCGRect(candidateKeyboardFrame),
                  MFKeyboardCarrierObjectToken(hostView),
                  (unsigned long)self.reconcileSequence);
        }
        return;
    }
    MFKeyboardCarrierWindow *window = [[MFKeyboardCarrierWindow alloc]
        initWithWindowScene:windowScene];
    window.frame = carrierFixedBounds;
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
    CGRect keyboardFrameInHost = geometry.nativeKeyboardFrame;
    CGRect sourceHostFrame = [hostView convertRect:hostView.bounds
                                            toView:originalWindow];
    if (!geometryResolved) {
        window.hidden = YES;
        window.rootViewController = nil;
        if (self.diagnosticLogCount < 64) {
            self.diagnosticLogCount += 1;
            MFVerboseLog(@"[MeiFlow] keyboard-carrier stage=mount-deferred reason=target-frame-invalid reportedFrame=%@ targetFrame=%@ sourceKeyboardFrame=%@ keyboardFrameInHost=%@ sourceHostFrame=%@ sequence=%lu",
                  NSStringFromCGRect(geometry.reportedKeyboardFrame),
                  NSStringFromCGRect(geometry.targetFrame),
                  NSStringFromCGRect(geometry.sourceKeyboardFrame),
                  NSStringFromCGRect(keyboardFrameInHost),
                  NSStringFromCGRect(sourceHostFrame),
                  (unsigned long)self.reconcileSequence);
        }
        return;
    }
    UIView *viewportView = [[UIView alloc] initWithFrame:(CGRect){CGPointZero,geometry.targetFrame.size}];
    viewportView.center=MFSmallWindowViewPointForPhysicalPoint(rootController.view,
        CGPointMake(CGRectGetMidX(geometry.targetFrame),CGRectGetMidY(geometry.targetFrame)));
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
    self.mountedDisplayBounds = window.screen.coordinateSpace.bounds;
    self.mountedDisplayTransform = [self viewportTransformForScale:1.0];
    [viewportView addSubview:hostView];
    [self alignMountedHostInViewport];
    window.keyboardHostView = hostView;
    [self installCarrierInteractionChrome];
    [self updateCarrierInteractionGeometry];
    self.hierarchyMutationInProgress = NO;
    [self scheduleSystemReclaimStabilityResetForHost:hostView];

    NSLog(@"[MeiFlow] keyboard-carrier stage=mounted bundle=%@ scene=%@ generation=%llu host=%@ originalSuperview=%@ originalWindow=%@ keyboardWindowScene=%@ carrierFixedBounds=%@ reportedFrame=%@ targetFrame=%@ rawSourceKeyboardFrame=%@ normalizedSourceKeyboardFrame=%@ keyboardFrameInHost=%@ nativeKeyboardFrame=%@ sourceHostFrame=%@ discardedOriginalTransform=%@ hostFitScale=%.4f hostBounds=%@ hostCenter=%@ interactiveFrame=%@ windowLevel=%.2f globalGeometryRestored=%d currentScale=%.3f appShellMoved=0 inlineLayoutMutation=0",
          self.mountedBundleIdentifier,
          self.mountedSceneIdentifier,
          self.mountedGeneration,
          MFKeyboardCarrierObjectToken(hostView),
          MFKeyboardCarrierObjectToken(originalSuperview),
          MFKeyboardCarrierObjectToken(originalWindow),
          MFKeyboardCarrierObjectToken(windowScene),
          NSStringFromCGRect(carrierFixedBounds),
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

// 463 (B35): a display orientation change under a shell. A mounted keyboard
// is re-based through the regular reconcile (rebaseMountedGeometry… detects
// the changed display basis and re-places the viewport); nothing is scheduled
// when no keyboard is mounted.
- (BOOL)handleDisplayChangeForReason:(NSString *)reason {
    if (self.mountedHostView == nil) {
        return NO;
    }
    [self scheduleReconcileForReason:[NSString stringWithFormat:@"display-change:%@", reason ?: @""]];
    return YES;
}
// 463 (B35): the fallback. When a reconcile could not re-base a mounted
// keyboard (transient frame, unresolved geometry) and the display basis has
// moved on since the mount, the keyboard would sit at the wrong physical
// place: it is dismissed through the App-side command (462's rule) and the
// user summons it again by hand.
- (BOOL)dismissMountedKeyboardIfDisplayMappingStale:(NSString *)reason {
    if (self.mountedHostView == nil) {
        return NO;
    }
    CGAffineTransform current = [self viewportTransformForScale:1.0];
    CGAffineTransform mounted = self.mountedDisplayTransform;
    if (MFSmallWindowRotationBasisAgrees(current.a, current.b, current.c, current.d,
                                         mounted.a, mounted.b, mounted.c, mounted.d)) {
        return NO;
    }
    [MFKeyboardStateBridge requestDismissalForActiveTarget];
    NSLog(@"[MeiFlow] keyboard-carrier stage=display-mapping-stale-dismiss reason=%@ bundle=%@ generation=%llu mounted=%@ current=%@",
          reason ?: @"", self.mountedBundleIdentifier ?: @"", self.mountedGeneration,
          NSStringFromCGAffineTransform(mounted), NSStringFromCGAffineTransform(current));
    return YES;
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
    // B28 (445): a host handed back to its keyboard window is the next mount's
    // candidate (weak); a host UIKit reclaimed is left to UIKit.
    self.candidateHostView = restored ? hostView : nil;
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
