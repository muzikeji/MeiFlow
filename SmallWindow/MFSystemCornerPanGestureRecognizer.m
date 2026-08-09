#import "MFSystemCornerPanGestureRecognizer.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <string.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInteractionGeometry.h"

CGFloat const MFSystemCornerPanReferenceRadius = 68.0;
static NSTimeInterval const MFSystemCornerPanAssertionSoftWatchdogSeconds = 2.5;
static NSTimeInterval const MFSystemCornerPanAssertionHardWatchdogSeconds = 12.0;

CGFloat MFFlymeCornerTriggerRadiusForBounds(CGRect bounds) {
    CGFloat shortSide = MIN(CGRectGetWidth(bounds), CGRectGetHeight(bounds));
    if (shortSide <= 0.0) {
        return MFSystemCornerPanReferenceRadius;
    }
    // Flyme exposes a compact physical-corner affordance rather than a fixed
    // screen-percentage rectangle. Scale modestly with the device short side
    // while retaining a usable phone-sized floor and ceiling.
    return MIN(MAX(shortSide * 0.18, 64.0), 84.0);
}

static NSString *MFSystemCornerMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFSystemCornerObjectGetter(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == '@';
}

static BOOL MFSystemCornerTwoObjectObjectMethod(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 4 &&
        signature.methodReturnType[0] == '@' &&
        [signature getArgumentTypeAtIndex:2][0] == '@' &&
        [signature getArgumentTypeAtIndex:3][0] == '@';
}

static BOOL MFSystemCornerVoidNoArgumentMethod(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == 'v';
}

@interface MFSystemCornerPanGestureRecognizer ()

@property (nonatomic, assign, readwrite) MFSystemCornerPanSide latchedSide;
@property (nonatomic, assign, readwrite) CGPoint displayStartPoint;
@property (nonatomic, assign, readwrite) CGPoint displayPoint;
@property (nonatomic, assign, readwrite) CGPoint displayTranslation;
@property (nonatomic, assign, readwrite) CGRect displayBounds;
@property (nonatomic, assign, readwrite) CGFloat triggerRadius;
@property (nonatomic, assign, readwrite) CGFloat effectiveTriggerRadius;
@property (nonatomic, assign, readwrite) BOOL trackingGestureActive;
@property (nonatomic, assign, readwrite) BOOL invalidatedByWatchdog;
@property (nonatomic, strong, nullable) id systemGestureDisableAssertion;
@property (nonatomic, copy) NSString *touchWindowClass;
@property (nonatomic, copy) NSString *touchWindowBounds;
@property (nonatomic, copy) NSString *touchWindowSceneClass;
@property (nonatomic, copy) NSString *coordinateConversionRoute;
@property (nonatomic, copy) NSString *assertionRoute;
@property (nonatomic, copy) NSString *assertionExceptionName;
@property (nonatomic, copy) NSString *managerGetterTypes;
@property (nonatomic, copy) NSString *assertionAcquireTypes;
@property (nonatomic, copy) NSString *assertionInvalidateTypes;
@property (nonatomic, assign) NSUInteger acceptedTouchCount;
@property (nonatomic, assign) NSUInteger preventedCompetitorCount;
@property (nonatomic, assign) NSUInteger refusedPreventionCount;
@property (nonatomic, assign) NSUInteger assertionGeneration;
@property (nonatomic, assign) NSUInteger deferredWatchdogCount;
@property (nonatomic, assign) NSUInteger watchdogInvalidationCount;
@property (nonatomic, copy) NSString *lockCheckRoute;

@end

@implementation MFSystemCornerPanGestureRecognizer

- (instancetype)initWithTarget:(id)target action:(SEL)action {
    return [self initWithTarget:target
                        action:action
                 triggerRadius:MFSystemCornerPanReferenceRadius];
}

- (instancetype)initWithTarget:(id)target
                         action:(SEL)action
                  triggerRadius:(CGFloat)triggerRadius {
    self = [super initWithTarget:target action:action];
    if (self == nil) {
        return nil;
    }
    _triggerRadius = MAX(triggerRadius, 0.0);
    _effectiveTriggerRadius = triggerRadius > 0.0
        ? triggerRadius : MFSystemCornerPanReferenceRadius;
    _latchedSide = MFSystemCornerPanSideNone;
    _displayStartPoint = CGPointZero;
    _displayPoint = CGPointZero;
    _displayTranslation = CGPointZero;
    _displayBounds = CGRectZero;
    _touchWindowClass = @"";
    _touchWindowBounds = @"";
    _touchWindowSceneClass = @"";
    _coordinateConversionRoute = @"unavailable";
    _assertionRoute = @"not-requested";
    _assertionExceptionName = @"";
    _managerGetterTypes = @"";
    _assertionAcquireTypes = @"";
    _assertionInvalidateTypes = @"";
    _lockCheckRoute = @"not-checked";
    self.delegate = self;
    self.minimumNumberOfTouches = 1;
    self.maximumNumberOfTouches = 1;
    self.cancelsTouchesInView = YES;
    self.delaysTouchesBegan = NO;
    self.delaysTouchesEnded = NO;
    return self;
}

- (CGRect)currentMainDisplayBounds {
    UIWindowScene *scene = MFMainSpringBoardWindowScene();
    CGRect bounds = scene == nil ? UIScreen.mainScreen.bounds :
        scene.coordinateSpace.bounds;
    if (CGRectIsEmpty(bounds)) {
        bounds = UIScreen.mainScreen.bounds;
    }
    return CGRectMake(0.0, 0.0,
                      CGRectGetWidth(bounds), CGRectGetHeight(bounds));
}

- (CGPoint)displayPointForTouch:(UITouch *)touch {
    UIWindow *window = touch.window;
    CGPoint point = [touch locationInView:window];
    self.touchWindowClass = window == nil ? @"" :
        NSStringFromClass(window.class);
    self.touchWindowBounds = window == nil ? @"" :
        NSStringFromCGRect(window.bounds);
    self.touchWindowSceneClass = window.windowScene == nil ? @"" :
        NSStringFromClass(window.windowScene.class);
    UIWindowScene *mainScene = MFMainSpringBoardWindowScene();
    if (window != nil && mainScene != nil) {
        @try {
            point = [mainScene.coordinateSpace
                convertPoint:point
                fromCoordinateSpace:window];
            self.coordinateConversionRoute =
                @"touch-window-to-main-display-coordinate-space";
        } @catch (NSException *exception) {
            self.coordinateConversionRoute =
                @"touch-window-local-fallback-after-conversion-exception";
            self.assertionExceptionName = exception.name ?: @"";
        }
    } else {
        self.coordinateConversionRoute = @"touch-window-local-fallback";
    }
    return point;
}

- (void)updateDisplayPointForTouch:(UITouch *)touch {
    if (touch == nil || !self.trackingGestureActive) {
        return;
    }
    CGPoint point = [self displayPointForTouch:touch];
    self.displayPoint = point;
    self.displayTranslation = CGPointMake(
        point.x - self.displayStartPoint.x,
        point.y - self.displayStartPoint.y
    );
}

- (void)emitEvent:(NSString *)event
           details:(NSDictionary<NSString *, id> *)details {
    MFSystemCornerPanInteractionHandler handler =
        self.interactionEventHandler;
    if (handler != nil && event.length > 0) {
        handler(event, details ?: @{});
    }
}

- (BOOL)hasLiveTouchContact {
    UIGestureRecognizerState state = self.state;
    return self.trackingGestureActive &&
        self.numberOfTouches > 0 &&
        (state == UIGestureRecognizerStatePossible ||
         state == UIGestureRecognizerStateBegan ||
         state == UIGestureRecognizerStateChanged);
}

- (void)forceInvalidateAssertionForWatchdogReason:(NSString *)reason
                                    timeoutSeconds:(NSTimeInterval)timeout {
    self.assertionRoute = @"watchdog-forced-invalidate";
    self.invalidatedByWatchdog = YES;
    self.watchdogInvalidationCount += 1;
    [self invalidateSystemGestureDisableAssertion];
    [self emitEvent:@"global-gesture-assertion-watchdog"
             details:@{
        @"timeoutSeconds": @(timeout),
        @"reason": reason ?: @"assertion-lease-expired",
        @"recognizerState": @(self.state),
        @"trackingGestureActive": @(self.trackingGestureActive)
    }];

    // Publicly toggling enabled forces UIKit through its cancellation/reset
    // path, so the launcher receives a terminal action and removes its menu.
    self.enabled = NO;
    self.enabled = YES;
    self.trackingGestureActive = NO;
    self.latchedSide = MFSystemCornerPanSideNone;
}

- (void)scheduleAssertionWatchdogForAssertion:(id)assertion
                                    generation:(NSUInteger)generation
                                         delay:(NSTimeInterval)delay
                                          hard:(BOOL)hard {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(
        DISPATCH_TIME_NOW,
        (int64_t)(delay * NSEC_PER_SEC)
    ), dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.assertionGeneration != generation ||
            self.systemGestureDisableAssertion != assertion) {
            return;
        }
        if (!hard && [self hasLiveTouchContact]) {
            self.assertionRoute = @"watchdog-deferred-active-gesture";
            self.deferredWatchdogCount += 1;
            [self emitEvent:@"global-gesture-assertion-watchdog-deferred"
                     details:@{
                @"timeoutSeconds": @(delay),
                @"hardTimeoutSeconds": @(
                    MFSystemCornerPanAssertionHardWatchdogSeconds),
                @"reason": @"active-gesture-preserved",
                @"recognizerState": @(self.state),
                @"touchCount": @(self.numberOfTouches)
            }];
            // Re-check after another inactivity window. A stationary finger is
            // still preserved because UIKit continues to report its live touch;
            // a missing terminal callback eventually presents zero touches and
            // is then cleaned without waiting for the hard assertion lease.
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFSystemCornerPanAssertionSoftWatchdogSeconds
                                                   hard:NO];
            return;
        }
        NSString *reason = hard
            ? @"hard-assertion-lease-deadline-expired"
            : @"touch-contact-lost-with-retained-assertion";
        [self forceInvalidateAssertionForWatchdogReason:reason
                                         timeoutSeconds:delay];
    });
}

- (void)acquireSystemGestureDisableAssertion {
    // TrollOpen keeps a single assertion for the active gesture.  Never
    // overwrite an existing lease: doing so would orphan the old assertion
    // and its watchdog could no longer release it.
    if (self.systemGestureDisableAssertion != nil) {
        self.assertionRoute = @"existing-assertion-reused";
        return;
    }
    Class managerClass = NSClassFromString(@"SBSystemGestureManager");
    Method getter = class_getClassMethod(
        managerClass, NSSelectorFromString(@"mainDisplayManager"));
    self.managerGetterTypes = MFSystemCornerMethodTypes(getter);
    if (!MFSystemCornerObjectGetter(getter)) {
        self.assertionRoute = @"manager-getter-contract-unavailable";
        return;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id manager = sendObject(
            managerClass, NSSelectorFromString(@"mainDisplayManager"));
        Method acquire = class_getInstanceMethod(
            [manager class],
            NSSelectorFromString(
                @"acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:")
        );
        self.assertionAcquireTypes = MFSystemCornerMethodTypes(acquire);
        if (!MFSystemCornerTwoObjectObjectMethod(acquire)) {
            self.assertionRoute = @"assertion-acquire-contract-unavailable";
            return;
        }
        id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
        id assertion = sendTwoObjects(
            manager,
            NSSelectorFromString(
                @"acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:"),
            @"MeiFlowFanMenuGesture",
            [NSSet set]
        );
        self.systemGestureDisableAssertion = assertion;
        self.assertionRoute = assertion == nil
            ? @"assertion-returned-nil" : @"system-gesture-assertion-acquired";
        if (assertion != nil) {
            self.assertionGeneration += 1;
            NSUInteger generation = self.assertionGeneration;
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFSystemCornerPanAssertionSoftWatchdogSeconds
                                                   hard:NO];
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFSystemCornerPanAssertionHardWatchdogSeconds
                                                   hard:YES];
        }
    } @catch (NSException *exception) {
        self.assertionRoute = @"assertion-acquire-exception";
        self.assertionExceptionName = exception.name ?: @"";
    }
}

- (BOOL)isSpringBoardLocked {
    UIApplication *application = UIApplication.sharedApplication;
    SEL selector = NSSelectorFromString(@"isLocked");
    if (![application respondsToSelector:selector]) {
        self.lockCheckRoute = @"selector-unavailable-allow";
        return NO;
    }
    Method method = class_getInstanceMethod(application.class, selector);
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:method_getTypeEncoding(method)];
    if (signature == nil || signature.numberOfArguments != 2 ||
        !strchr("BcC", signature.methodReturnType[0])) {
        self.lockCheckRoute = @"contract-unavailable-allow";
        return NO;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL locked = sendBool(application, selector);
        self.lockCheckRoute = locked ? @"locked-reject" : @"unlocked-allow";
        return locked;
    } @catch (NSException *exception) {
        self.lockCheckRoute = @"exception-allow";
        self.assertionExceptionName = exception.name ?: @"";
        return NO;
    }
}

- (void)invalidateSystemGestureDisableAssertion {
    self.assertionGeneration += 1;
    id assertion = self.systemGestureDisableAssertion;
    if (assertion == nil) {
        return;
    }
    Method invalidate = class_getInstanceMethod(
        [assertion class], NSSelectorFromString(@"invalidate"));
    self.assertionInvalidateTypes = MFSystemCornerMethodTypes(invalidate);
    @try {
        if (MFSystemCornerVoidNoArgumentMethod(invalidate)) {
            void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
            sendVoid(assertion, NSSelectorFromString(@"invalidate"));
        } else {
            self.assertionRoute = @"assertion-invalidate-contract-unavailable";
        }
    } @catch (NSException *exception) {
        self.assertionRoute = @"assertion-invalidate-exception";
        self.assertionExceptionName = exception.name ?: @"";
    }
    self.systemGestureDisableAssertion = nil;
}

- (void)dealloc {
    [self invalidateSystemGestureDisableAssertion];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != self || touch == nil ||
        self.trackingGestureActive) {
        return NO;
    }
    CGRect bounds = [self currentMainDisplayBounds];
    CGFloat effectiveRadius = self.triggerRadius > 0.0
        ? self.triggerRadius : MFFlymeCornerTriggerRadiusForBounds(bounds);
    self.effectiveTriggerRadius = effectiveRadius;
    CGPoint point = [self displayPointForTouch:touch];
    MFSmallWindowInteractionPoint candidate = { point.x, point.y };
    BOOL left = MFSmallWindowPointIsInBottomCornerRadius(
        candidate,
        CGRectGetWidth(bounds),
        CGRectGetHeight(bounds),
        true,
        effectiveRadius,
        false
    );
    BOOL right = !left && MFSmallWindowPointIsInBottomCornerRadius(
        candidate,
        CGRectGetWidth(bounds),
        CGRectGetHeight(bounds),
        false,
        effectiveRadius,
        false
    );
    if (!left && !right) {
        return NO;
    }
    BOOL locked = [self isSpringBoardLocked];
    if (locked ||
        (self.eligibilityHandler != nil && !self.eligibilityHandler())) {
        [self emitEvent:@"global-corner-touch-rejected" details:@{
            @"reason": locked ? @"springboard-locked" :
                @"launcher-eligibility-rejected",
            @"candidateSide": left ? @"left" : @"right",
            @"displayPoint": NSStringFromCGPoint(point),
            @"displayBounds": NSStringFromCGRect(bounds),
            @"touchWindowClass": self.touchWindowClass ?: @"",
            @"touchWindowBounds": self.touchWindowBounds ?: @"",
            @"triggerRadiusPoints": @(effectiveRadius),
            @"recognizerState": @(self.state),
            @"trackingGestureActive": @(self.trackingGestureActive),
            @"assertionActive": @(self.systemGestureDisableAssertion != nil),
            @"lockCheckRoute": self.lockCheckRoute ?: @"",
            @"eligibilityEvaluatedAfterCornerHit": @YES
        }];
        return NO;
    }
    self.displayBounds = bounds;
    self.latchedSide = left
        ? MFSystemCornerPanSideLeft : MFSystemCornerPanSideRight;
    self.displayStartPoint = point;
    self.displayPoint = point;
    self.displayTranslation = CGPointZero;
    self.trackingGestureActive = YES;
    self.invalidatedByWatchdog = NO;
    self.acceptedTouchCount += 1;
    [self acquireSystemGestureDisableAssertion];
    [self emitEvent:@"global-corner-touch-latched" details:@{
        @"side": left ? @"left" : @"right",
        @"displayPoint": NSStringFromCGPoint(point),
        @"displayBounds": NSStringFromCGRect(bounds),
        @"touchWindowClass": self.touchWindowClass ?: @"",
        @"touchWindowBounds": self.touchWindowBounds ?: @"",
        @"triggerGeometry":
            @"flyme-adaptive-bottom-corner-quarter-circle",
        @"triggerRadiusPoints": @(effectiveRadius),
        @"triggerRadiusMode": self.triggerRadius > 0.0
            ? @"fixed-caller-value" : @"device-relative",
        @"referenceSource": @"Flyme-product-interaction-contract",
        @"dependsOnTrollOpenAtRuntime": @NO,
        @"assertionRoute": self.assertionRoute ?: @""
    }];
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    BOOL eligible = gestureRecognizer == self &&
        self.trackingGestureActive &&
        (self.eligibilityHandler == nil || self.eligibilityHandler());
    if (!eligible && gestureRecognizer == self &&
        self.trackingGestureActive) {
        [self invalidateSystemGestureDisableAssertion];
        self.trackingGestureActive = NO;
        self.latchedSide = MFSystemCornerPanSideNone;
    }
    return eligible;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldRecognizeSimultaneouslyWithGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldRequireFailureOfGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldBeRequiredToFailByGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return NO;
}

- (BOOL)canBePreventedByGestureRecognizer:
        (UIGestureRecognizer *)preventingGestureRecognizer {
    if (self.trackingGestureActive) {
        self.refusedPreventionCount += 1;
        return NO;
    }
    return [super canBePreventedByGestureRecognizer:preventingGestureRecognizer];
}

- (BOOL)canPreventGestureRecognizer:
        (UIGestureRecognizer *)preventedGestureRecognizer {
    if (self.trackingGestureActive) {
        self.preventedCompetitorCount += 1;
        return YES;
    }
    return [super canPreventGestureRecognizer:preventedGestureRecognizer];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
            withEvent:(UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    [super touchesBegan:touches withEvent:event];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
            withEvent:(UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    [super touchesMoved:touches withEvent:event];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
            withEvent:(UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    [super touchesEnded:touches withEvent:event];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
                withEvent:(UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    [super touchesCancelled:touches withEvent:event];
}

- (void)reset {
    [super reset];
    [self invalidateSystemGestureDisableAssertion];
    self.trackingGestureActive = NO;
    self.latchedSide = MFSystemCornerPanSideNone;
    self.displayStartPoint = CGPointZero;
    self.displayPoint = CGPointZero;
    self.displayTranslation = CGPointZero;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"recognizerClass": NSStringFromClass(self.class),
        @"geometry": @"flyme-adaptive-bottom-corner-quarter-circle",
        @"configuredTriggerRadiusPoints": @(self.triggerRadius),
        @"triggerRadiusPoints": @(self.effectiveTriggerRadius),
        @"triggerRadiusMode": self.triggerRadius > 0.0
            ? @"fixed-caller-value" : @"device-relative",
        @"referenceSource": @"Flyme-product-interaction-contract",
        @"dependsOnTrollOpenAtRuntime": @NO,
        @"displayBounds": NSStringFromCGRect(self.displayBounds),
        @"latchedSide": @(self.latchedSide),
        @"displayStartPoint": NSStringFromCGPoint(self.displayStartPoint),
        @"displayPoint": NSStringFromCGPoint(self.displayPoint),
        @"displayTranslation": NSStringFromCGPoint(self.displayTranslation),
        @"trackingGestureActive": @(self.trackingGestureActive),
        @"invalidatedByWatchdog": @(self.invalidatedByWatchdog),
        @"lockCheckRoute": self.lockCheckRoute ?: @"",
        @"touchWindowClass": self.touchWindowClass ?: @"",
        @"touchWindowBounds": self.touchWindowBounds ?: @"",
        @"touchWindowSceneClass": self.touchWindowSceneClass ?: @"",
        @"coordinateConversionRoute":
            self.coordinateConversionRoute ?: @"",
        @"assertionRoute": self.assertionRoute ?: @"",
        @"assertionExceptionName": self.assertionExceptionName ?: @"",
        @"managerGetterTypes": self.managerGetterTypes ?: @"",
        @"assertionAcquireTypes": self.assertionAcquireTypes ?: @"",
        @"assertionInvalidateTypes": self.assertionInvalidateTypes ?: @"",
        @"compileTimeExpectedTypes": @{
            @"mainDisplayManager": @"object getter",
            @"acquireSystemGestureDisableAssertion":
                @"object return; two object arguments",
            @"invalidate": @"void; no arguments"
        },
        @"assertionActive": @(self.systemGestureDisableAssertion != nil),
        @"assertionSoftWatchdogSeconds": @(
            MFSystemCornerPanAssertionSoftWatchdogSeconds),
        @"assertionHardWatchdogSeconds": @(
            MFSystemCornerPanAssertionHardWatchdogSeconds),
        @"deferredWatchdogCount": @(self.deferredWatchdogCount),
        @"watchdogInvalidationCount": @(self.watchdogInvalidationCount),
        @"acceptedTouchCount": @(self.acceptedTouchCount),
        @"preventedCompetitorCount": @(self.preventedCompetitorCount),
        @"refusedPreventionCount": @(self.refusedPreventionCount),
        @"cancelsTouchesInView": @(self.cancelsTouchesInView),
        @"minimumNumberOfTouches": @(self.minimumNumberOfTouches),
        @"maximumNumberOfTouches": @(self.maximumNumberOfTouches)
    };
}

@end
