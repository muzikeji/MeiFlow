#import "MFSystemGestureABI.h"
#import "MFFullscreenShrinkGestureRecognizer.h"

#import <objc/message.h>
#import <objc/runtime.h>

#import "MFFullscreenShrinkGestureGeometry.h"
#import "MFSmallWindowTransitionGeometry.h"
#import "MFSmallWindowEnvironment.h"

static CGFloat const MFFullscreenShrinkDefaultBottomBandHeight = 44.0;
static CGFloat const MFFullscreenShrinkDefaultExcludedCornerRadius = 84.0;
static NSTimeInterval const MFFullscreenShrinkAssertionSoftWatchdog = 2.5;
static NSTimeInterval const MFFullscreenShrinkAssertionHardWatchdog = 12.0;

#define MFFullscreenShrinkMethodTypes MFSystemGestureMethodTypes
#define MFFullscreenShrinkObjectGetter MFSystemGestureObjectGetter
#define MFFullscreenShrinkTwoObjectObjectMethod MFSystemGestureTwoObjectObjectMethod
#define MFFullscreenShrinkVoidNoArgumentMethod MFSystemGestureVoidNoArgumentMethod


@interface MFFullscreenShrinkGestureRecognizer ()

@property (nonatomic, copy, readwrite) NSString *latchedBundleIdentifier;
@property (nonatomic, assign, readwrite) MFFullscreenShrinkTargetSide
    targetSide;
@property (nonatomic, assign, readwrite) CGPoint displayStartPoint;
@property (nonatomic, assign, readwrite) CGPoint displayPoint;
@property (nonatomic, assign, readwrite) CGPoint displayTranslation;
@property (nonatomic, assign, readwrite) CGPoint displayVelocity;
@property (nonatomic, assign, readwrite) CGRect displayBounds;
@property (nonatomic, assign) CGAffineTransform displayToFixedTransform;
@property (nonatomic, assign, readwrite) BOOL candidateActive;
@property (nonatomic, assign, readwrite) BOOL intentCommitted;
@property (nonatomic, assign, readwrite) BOOL systemGestureAssertionDeferred;
@property (nonatomic, assign) CGFloat bottomBandHeight;
@property (nonatomic, assign) CGFloat excludedCornerRadius;
@property (nonatomic, strong, nullable) id systemGestureDisableAssertion;
@property (nonatomic, assign) NSUInteger assertionGeneration;
@property (nonatomic, assign) CGPoint lastSamplePoint;
@property (nonatomic, assign) NSTimeInterval lastSampleTimestamp;
@property (nonatomic, assign) NSTimeInterval lastProgressLogTimestamp;
@property (nonatomic, assign) NSUInteger progressSampleSequence;
@property (nonatomic, assign) NSUInteger acceptedCandidateCount;
@property (nonatomic, assign) NSUInteger committedIntentCount;
@property (nonatomic, assign) NSUInteger rejectedIntentCount;
@property (nonatomic, assign) NSUInteger ordinaryHomePassThroughCount;
@property (nonatomic, assign) NSUInteger refusedPreventionCount;
@property (nonatomic, assign) NSUInteger preventedAfterCommitCount;
@property (nonatomic, assign) NSUInteger assertionWatchdogCount;
@property (nonatomic, copy) NSString *touchWindowClass;
@property (nonatomic, copy) NSString *touchWindowBounds;
@property (nonatomic, copy) NSString *touchWindowSceneClass;
@property (nonatomic, copy) NSString *coordinateConversionRoute;
@property (nonatomic, copy) NSString *assertionRoute;
@property (nonatomic, copy) NSString *assertionExceptionName;
@property (nonatomic, copy) NSString *managerGetterTypes;
@property (nonatomic, copy) NSString *assertionAcquireTypes;
@property (nonatomic, copy) NSString *assertionInvalidateTypes;

@end

@implementation MFFullscreenShrinkGestureRecognizer

- (instancetype)initWithTarget:(id)target action:(SEL)action {
    return [self initWithTarget:target
                        action:action
              bottomBandHeight:MFFullscreenShrinkDefaultBottomBandHeight
          excludedCornerRadius:MFFullscreenShrinkDefaultExcludedCornerRadius];
}

- (instancetype)initWithTarget:(id)target
                         action:(SEL)action
               bottomBandHeight:(CGFloat)bottomBandHeight
           excludedCornerRadius:(CGFloat)excludedCornerRadius {
    self = [super initWithTarget:target action:action];
    if (self == nil) {
        return nil;
    }
    _bottomBandHeight = MAX(bottomBandHeight, 1.0);
    _excludedCornerRadius = MAX(excludedCornerRadius, 0.0);
    _latchedBundleIdentifier = @"";
    _targetSide = MFFullscreenShrinkTargetSideNone;
    _touchWindowClass = @"";
    _touchWindowBounds = @"";
    _touchWindowSceneClass = @"";
    _coordinateConversionRoute = @"unavailable";
    _assertionRoute = @"not-requested";
    _assertionExceptionName = @"";
    _managerGetterTypes = @"";
    _assertionAcquireTypes = @"";
    _assertionInvalidateTypes = @"";
    self.delegate = self;
    self.cancelsTouchesInView = YES;
    self.delaysTouchesBegan = NO;
    self.delaysTouchesEnded = NO;
    return self;
}

- (NSUInteger)intentSequence { return self.committedIntentCount; }

- (BOOL)assertionActive {
    return self.systemGestureDisableAssertion != nil;
}

- (CGRect)currentMainDisplayBounds {
    return UIScreen.mainScreen.coordinateSpace.bounds;
}

- (CGPoint)displayPointForTouch:(UITouch *)touch {
    UIWindow *window = touch.window ?: touch.view.window;
    self.touchWindowClass = window == nil ? @"" : NSStringFromClass(window.class);
    self.touchWindowBounds = window == nil ? @"" : NSStringFromCGRect(window.bounds);
    self.touchWindowSceneClass = window.windowScene == nil ? @"" : NSStringFromClass(window.windowScene.class);
    if (window == nil || window.screen != UIScreen.mainScreen) {
        self.coordinateConversionRoute=@"physical-display-unavailable";
        return CGPointMake(NAN,NAN);
    }
    @try {
        self.coordinateConversionRoute=@"touch-window-to-physical-display";
        return [window convertPoint:[touch locationInView:window]
            toCoordinateSpace:UIScreen.mainScreen.coordinateSpace];
    } @catch (NSException *exception) {
        self.coordinateConversionRoute=@"physical-display-conversion-failed";
        self.assertionExceptionName=exception.name ?: @"";
        return CGPointMake(NAN,NAN);
    }
}

- (void)updateDisplayPointForTouch:(UITouch *)touch {
    if (touch == nil || !self.candidateActive) {
        return;
    }
    CGPoint point = [self displayPointForTouch:touch];
    CGRect currentBounds = [self currentMainDisplayBounds];
    CGAffineTransform currentToFixed = [self currentDisplayToFixedTransform];
    BOOL basisMatches = CGRectEqualToRect(self.displayBounds, currentBounds) &&
        CGAffineTransformEqualToTransform(self.displayToFixedTransform, currentToFixed);
    BOOL finite = isfinite(point.x) && isfinite(point.y);
    // A committed gesture outlives the display's turn (a landscape App on its
    // way Home): its own points move to the new display space, and the finger
    // keeps driving the card through the turn.
    BOOL rebase = !basisMatches && finite && self.intentCommitted &&
        isfinite(currentToFixed.a) && isfinite(currentToFixed.d) &&
        isfinite(currentToFixed.tx) && isfinite(currentToFixed.ty);
    if (!basisMatches && !rebase) {
        // Do not subtract points expressed in different display orientations.
        // Once committed, only end input tracking; the existing handoff still
        // owns its separate business completion.
        self.candidateActive = NO;
        if (self.intentCommitted) [self invalidateSystemGestureDisableAssertion];
        self.state = self.intentCommitted ? UIGestureRecognizerStateCancelled : UIGestureRecognizerStateFailed;
        [self emitEvent:@"fullscreen-shrink-input-basis-invalidated" details:@{
            @"committed": @(self.intentCommitted), @"basisMatches": @(basisMatches)
        }];
        return;
    }
    if (rebase) {
        CGAffineTransform oldToNew = CGAffineTransformConcat(self.displayToFixedTransform,
                                                             CGAffineTransformInvert(currentToFixed));
        CGAffineTransform linear = CGAffineTransformMake(oldToNew.a, oldToNew.b, oldToNew.c, oldToNew.d, 0, 0);
        self.displayStartPoint = CGPointApplyAffineTransform(self.displayStartPoint, oldToNew);
        self.lastSamplePoint = CGPointApplyAffineTransform(self.lastSamplePoint, oldToNew);
        self.displayVelocity = CGPointApplyAffineTransform(self.displayVelocity, linear);
        self.displayBounds = currentBounds;
        self.displayToFixedTransform = currentToFixed;
        [self emitEvent:@"fullscreen-shrink-input-basis-rebased" details:@{
            @"displayBounds": NSStringFromCGRect(currentBounds),
            @"displayStartPoint": NSStringFromCGPoint(self.displayStartPoint)
        }];
    }
    self.displayPoint = point;
    NSTimeInterval timestamp = touch.timestamp;
    NSTimeInterval delta = timestamp - self.lastSampleTimestamp;
    if (delta > 0.001) {
        self.displayVelocity = CGPointMake(
            (point.x - self.lastSamplePoint.x) / delta,
            (point.y - self.lastSamplePoint.y) / delta);
    }
    self.lastSamplePoint = point;
    self.lastSampleTimestamp = timestamp;
    self.displayTranslation = CGPointMake(
        point.x - self.displayStartPoint.x,
        point.y - self.displayStartPoint.y
    );
    if (!self.intentCommitted && self.latchedBundleIdentifier.length > 0 && self.candidateSampleHandler) {
        self.candidateSampleHandler(self);
    }
}

- (CGAffineTransform)currentDisplayToFixedTransform {
    id<UICoordinateSpace> display = UIScreen.mainScreen.coordinateSpace;
    id<UICoordinateSpace> fixed = UIScreen.mainScreen.fixedCoordinateSpace;
    CGAffineTransform invalid = CGAffineTransformMake(NAN,NAN,NAN,NAN,NAN,NAN);
    if (display == nil || fixed == nil) return invalid;
    @try {
        CGPoint origin = [display convertPoint:CGPointZero toCoordinateSpace:fixed];
        CGPoint x = [display convertPoint:CGPointMake(1,0) toCoordinateSpace:fixed];
        CGPoint y = [display convertPoint:CGPointMake(0,1) toCoordinateSpace:fixed];
        CGAffineTransform transform = CGAffineTransformMake(x.x-origin.x,x.y-origin.y,
            y.x-origin.x,y.y-origin.y,origin.x,origin.y);
        if (!isfinite(transform.a) || !isfinite(transform.b) || !isfinite(transform.c) ||
            !isfinite(transform.d) || !isfinite(transform.tx) || !isfinite(transform.ty) ||
            fabs(transform.a*transform.d-transform.b*transform.c)<0.0001) return invalid;
        return transform;
    } @catch (__unused NSException *exception) {
        return invalid;
    }
}

- (void)emitEvent:(NSString *)event
           details:(NSDictionary<NSString *, id> *)details {
    MFFullscreenShrinkInteractionHandler handler =
        self.interactionEventHandler;
    if (handler != nil && event.length > 0) {
        handler(event, details ?: @{});
    }
}

- (void)emitProgressSample {
    if (!self.candidateActive) return;
    CGFloat travel = MAX(1.0, self.displayStartPoint.y -
        CGRectGetHeight(self.displayBounds) * 0.22);
    double rawProgress = fmin(fmax(-self.displayTranslation.y / travel, 0), 1);
    double easedProgress = MFSmallWindowInteractiveProgress(
        -self.displayTranslation.y, -self.displayVelocity.y, travel);
    double trackingProgress = MFSmallWindowInteractiveTrackingProgress(
        -self.displayTranslation.y, travel);
    NSTimeInterval timestamp = self.lastSampleTimestamp;
    self.progressSampleSequence += 1;
    BOOL terminal = self.state == UIGestureRecognizerStateEnded ||
        self.state == UIGestureRecognizerStateCancelled ||
        self.state == UIGestureRecognizerStateFailed;
    if (!terminal && self.progressSampleSequence > 1 &&
        timestamp - self.lastProgressLogTimestamp < 0.05) return;
    self.lastProgressLogTimestamp = timestamp;
    NSString *side = self.targetSide == MFFullscreenShrinkTargetSideLeft ?
        @"left" : (self.targetSide == MFFullscreenShrinkTargetSideRight ?
            @"right" : @"none");
    [self emitEvent:@"fullscreen-shrink-progress" details:@{
        @"rawTranslation": NSStringFromCGPoint(self.displayTranslation),
        @"displayVelocity": NSStringFromCGPoint(self.displayVelocity),
        @"rawProgress": @(rawProgress),
        @"easedProgress": @(easedProgress),
        @"trackingProgress": @(trackingProgress),
        @"recognizerState": @(self.state),
        @"intentCommitted": @(self.intentCommitted),
        @"targetSide": side,
        @"sampleSequence": @(self.progressSampleSequence),
        @"sampleIntervalSeconds": @0.05,
        @"identityLogged": @NO
    }];
}

- (void)invalidateSystemGestureDisableAssertion {
    self.assertionGeneration += 1;
    id assertion = self.systemGestureDisableAssertion;
    if (assertion == nil) {
        return;
    }
    Method invalidate = class_getInstanceMethod(
        [assertion class], NSSelectorFromString(@"invalidate"));
    self.assertionInvalidateTypes =
        MFFullscreenShrinkMethodTypes(invalidate);
    @try {
        if (MFFullscreenShrinkVoidNoArgumentMethod(invalidate)) {
            void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
            sendVoid(assertion, NSSelectorFromString(@"invalidate"));
        } else {
            self.assertionRoute =
                @"assertion-invalidate-contract-unavailable";
        }
    } @catch (NSException *exception) {
        self.assertionRoute = @"assertion-invalidate-exception";
        self.assertionExceptionName = exception.name ?: @"";
    }
    self.systemGestureDisableAssertion = nil;
}

- (BOOL)hasLiveTouchContact {
    UIGestureRecognizerState state = self.state;
    return self.candidateActive && self.numberOfTouches > 0 &&
        (state == UIGestureRecognizerStateBegan ||
         state == UIGestureRecognizerStateChanged);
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
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFFullscreenShrinkAssertionSoftWatchdog
                                                   hard:NO];
            return;
        }
        self.assertionRoute = @"watchdog-forced-invalidate";
        self.assertionWatchdogCount += 1;
        [self invalidateSystemGestureDisableAssertion];
        [self emitEvent:@"fullscreen-shrink-assertion-watchdog"
                 details:@{
            @"hard": @(hard),
            @"delaySeconds": @(delay),
            @"recognizerState": @(self.state)
        }];
        if (self.state == UIGestureRecognizerStateBegan ||
            self.state == UIGestureRecognizerStateChanged) {
            self.state = UIGestureRecognizerStateCancelled;
        }
    });
}

- (void)acquireSystemGestureDisableAssertion {
    if (self.systemGestureDisableAssertion != nil) {
        self.assertionRoute = @"existing-assertion-reused";
        return;
    }
    Class managerClass = NSClassFromString(@"SBSystemGestureManager");
    Method getter = class_getClassMethod(
        managerClass, NSSelectorFromString(@"mainDisplayManager"));
    self.managerGetterTypes = MFFullscreenShrinkMethodTypes(getter);
    if (!MFFullscreenShrinkObjectGetter(getter)) {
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
        self.assertionAcquireTypes = MFFullscreenShrinkMethodTypes(acquire);
        if (!MFFullscreenShrinkTwoObjectObjectMethod(acquire)) {
            self.assertionRoute = @"assertion-acquire-contract-unavailable";
            return;
        }
        id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
        id assertion = sendTwoObjects(
            manager,
            NSSelectorFromString(
                @"acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:"),
            @"MeiFlowFullscreenShrinkGesture",
            [NSSet set]
        );
        self.systemGestureDisableAssertion = assertion;
        self.assertionRoute = assertion == nil
            ? @"assertion-returned-nil"
            : @"system-gesture-assertion-acquired-after-intent";
        if (assertion != nil) {
            self.assertionGeneration += 1;
            NSUInteger generation = self.assertionGeneration;
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFFullscreenShrinkAssertionSoftWatchdog
                                                   hard:NO];
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFFullscreenShrinkAssertionHardWatchdog
                                                   hard:YES];
        }
    } @catch (NSException *exception) {
        self.assertionRoute = @"assertion-acquire-exception";
        self.assertionExceptionName = exception.name ?: @"";
    }
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != self || touch == nil || self.candidateActive) {
        return NO;
    }
    MFFullscreenShrinkTargetBundleProvider provider =
        self.targetBundleProvider;
    NSString *bundleIdentifier = provider == nil ? nil : provider();
    if (bundleIdentifier.length == 0) {
        return NO;
    }
    CGRect bounds = [self currentMainDisplayBounds];
    CGPoint point = [self displayPointForTouch:touch];
    BOOL eligible = MFFullscreenShrinkStartIsEligible(
        (MFFullscreenShrinkPoint){point.x, point.y},
        (MFFullscreenShrinkDisplay){
            CGRectGetWidth(bounds), CGRectGetHeight(bounds)
        },
        self.bottomBandHeight,
        self.excludedCornerRadius
    );
    if (!eligible) {
        return NO;
    }
    CGAffineTransform displayToFixed = [self currentDisplayToFixedTransform];
    if (!isfinite(displayToFixed.a)) return NO;
    self.displayBounds = bounds;
    self.displayToFixedTransform = displayToFixed;
    self.displayStartPoint = point;
    self.displayPoint = point;
    self.displayVelocity = CGPointZero;
    self.lastSamplePoint = point;
    self.lastSampleTimestamp = touch.timestamp;
    self.displayTranslation = CGPointZero;
    self.latchedBundleIdentifier = bundleIdentifier;
    self.targetSide = MFFullscreenShrinkTargetSideNone;
    self.candidateActive = YES;
    self.intentCommitted = NO;
    self.acceptedCandidateCount += 1;
    [self emitEvent:@"fullscreen-shrink-candidate-latched"
             details:@{
        @"bundleIdentifier": bundleIdentifier,
        @"displayStartPoint": NSStringFromCGPoint(point),
        @"displayBounds": NSStringFromCGRect(bounds),
        @"bottomBandHeight": @(self.bottomBandHeight),
        @"excludedCornerRadius": @(self.excludedCornerRadius),
        @"competition":
            @"possible-does-not-prevent-home-no-assertion"
    }];
    return YES;
}

- (void)evaluateCurrentMotion {
    if (!self.candidateActive || self.intentCommitted ||
        self.state != UIGestureRecognizerStatePossible) {
        return;
    }
    MFFullscreenShrinkIntent intent =
        MFFullscreenShrinkIntentForMotion(
            (MFFullscreenShrinkPoint){
                self.displayStartPoint.x, self.displayStartPoint.y
            },
            (MFFullscreenShrinkPoint){
                self.displayPoint.x, self.displayPoint.y
            },
            (MFFullscreenShrinkDisplay){
                CGRectGetWidth(self.displayBounds),
                CGRectGetHeight(self.displayBounds)
            }
        );
    if (intent == MFFullscreenShrinkIntentRejected) {
        self.rejectedIntentCount += 1;
        self.candidateActive = NO;
        [self emitEvent:@"fullscreen-shrink-candidate-rejected"
                 details:@{
            @"bundleIdentifier": self.latchedBundleIdentifier ?: @"",
            @"translation": NSStringFromCGPoint(self.displayTranslation),
            @"reason": @"trajectory-rejected-before-ownership"
        }];
        self.state = UIGestureRecognizerStateFailed;
        return;
    }
    if (intent != MFFullscreenShrinkIntentCommitLeft &&
        intent != MFFullscreenShrinkIntentCommitRight) {
        return;
    }
    MFFullscreenShrinkTargetBundleProvider provider = self.targetBundleProvider;
    NSString *currentTarget = provider == nil ? nil : provider();
    if (![currentTarget isEqualToString:self.latchedBundleIdentifier]) {
        self.candidateActive = NO;
        self.rejectedIntentCount += 1;
        self.state = UIGestureRecognizerStateFailed;
        [self emitEvent:@"fullscreen-shrink-target-changed-before-ownership" details:@{
            @"assertionWasAcquired": @NO
        }];
        return;
    }
    self.targetSide = intent == MFFullscreenShrinkIntentCommitLeft
        ? MFFullscreenShrinkTargetSideLeft
        : MFFullscreenShrinkTargetSideRight;
    self.intentCommitted = YES;
    self.committedIntentCount += 1;
    MFFullscreenShrinkIntentWillCommitHandler willCommit =
        self.intentWillCommitHandler;
    self.systemGestureAssertionDeferred = willCommit != nil && willCommit(self);
    if (self.systemGestureAssertionDeferred) {
        self.assertionRoute = @"system-gesture-assertion-deferred-to-live-handover";
    } else {
        [self acquireSystemGestureDisableAssertion];
    }
    [self emitEvent:@"fullscreen-shrink-intent-committed"
             details:@{
        @"bundleIdentifier": self.latchedBundleIdentifier ?: @"",
        @"side": self.targetSide == MFFullscreenShrinkTargetSideLeft
            ? @"left" : @"right",
        @"translation": NSStringFromCGPoint(self.displayTranslation),
        @"assertionRoute": self.assertionRoute ?: @"",
        @"competition": @"committed-may-prevent-home"
    }];
    self.state = UIGestureRecognizerStateBegan;
}

- (void)acquireDeferredSystemGestureAssertion {
    if (!self.systemGestureAssertionDeferred) return;
    self.systemGestureAssertionDeferred = NO;
    if (!self.candidateActive || !self.intentCommitted ||
        (self.state != UIGestureRecognizerStateBegan &&
         self.state != UIGestureRecognizerStateChanged)) return;
    [self acquireSystemGestureDisableAssertion];
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    if (!self.candidateActive) return;
    [self evaluateCurrentMotion];
    [self emitProgressSample];
    if (self.intentCommitted &&
        (self.state == UIGestureRecognizerStateBegan || self.state == UIGestureRecognizerStateChanged)) {
        self.state = UIGestureRecognizerStateChanged;
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    if (!self.candidateActive) return;
    [self evaluateCurrentMotion];
    if (!self.candidateActive) return;
    if (self.intentCommitted &&
        (self.state == UIGestureRecognizerStateBegan ||
         self.state == UIGestureRecognizerStateChanged)) {
        self.state = UIGestureRecognizerStateEnded;
        [self emitProgressSample];
        [self invalidateSystemGestureDisableAssertion];
        return;
    }
    self.ordinaryHomePassThroughCount += 1;
    self.candidateActive = NO;
    [self emitEvent:@"fullscreen-shrink-passed-through-home"
             details:@{
        @"bundleIdentifier": self.latchedBundleIdentifier ?: @"",
        @"translation": NSStringFromCGPoint(self.displayTranslation),
        @"reason": @"ended-without-diagonal-intent",
        @"assertionWasAcquired": @NO
    }];
    self.state = UIGestureRecognizerStateFailed;
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
                withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    if (!self.candidateActive) return;
    if (self.intentCommitted &&
        (self.state == UIGestureRecognizerStateBegan ||
         self.state == UIGestureRecognizerStateChanged)) {
        self.state = UIGestureRecognizerStateCancelled;
    } else {
        self.state = UIGestureRecognizerStateFailed;
    }
    [self invalidateSystemGestureDisableAssertion];
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
        shouldRecognizeSimultaneouslyWithGestureRecognizer:
            (__unused UIGestureRecognizer *)otherGestureRecognizer {
    return gestureRecognizer == self && self.candidateActive &&
        !self.intentCommitted;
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
    if (self.candidateActive) {
        self.refusedPreventionCount += 1;
        return NO;
    }
    return [super canBePreventedByGestureRecognizer:preventingGestureRecognizer];
}

- (BOOL)canPreventGestureRecognizer:
        (UIGestureRecognizer *)preventedGestureRecognizer {
    if (self.candidateActive && !self.intentCommitted) {
        return NO;
    }
    if (self.intentCommitted) {
        self.preventedAfterCommitCount += 1;
        return YES;
    }
    return [super canPreventGestureRecognizer:preventedGestureRecognizer];
}

- (void)reset {
    [super reset];
    [self invalidateSystemGestureDisableAssertion];
    self.candidateActive = NO;
    self.intentCommitted = NO;
    self.systemGestureAssertionDeferred = NO;
    self.targetSide = MFFullscreenShrinkTargetSideNone;
    self.latchedBundleIdentifier = @"";
    self.displayStartPoint = CGPointZero;
    self.displayPoint = CGPointZero;
    self.displayTranslation = CGPointZero;
    self.displayVelocity = CGPointZero;
    self.lastSamplePoint = CGPointZero;
    self.lastSampleTimestamp = 0;
    self.lastProgressLogTimestamp = 0;
    self.progressSampleSequence = 0;
}

- (void)dealloc {
    [self invalidateSystemGestureDisableAssertion];
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"recognizerClass": NSStringFromClass(self.class),
        // The launcher's target provider applies the settings switches.
        @"featureMode": @"provider-gated",
        @"ownershipModel":
            @"delayed-intent-before-system-gesture-assertion",
        @"latchedBundleIdentifier":
            self.latchedBundleIdentifier ?: @"",
        @"targetSide": @(self.targetSide),
        @"displayBounds": NSStringFromCGRect(self.displayBounds),
        @"displayStartPoint": NSStringFromCGPoint(self.displayStartPoint),
        @"displayPoint": NSStringFromCGPoint(self.displayPoint),
        @"displayTranslation": NSStringFromCGPoint(self.displayTranslation),
        @"candidateActive": @(self.candidateActive),
        @"intentCommitted": @(self.intentCommitted),
        @"bottomBandHeight": @(self.bottomBandHeight),
        @"excludedCornerRadius": @(self.excludedCornerRadius),
        @"touchWindowClass": self.touchWindowClass ?: @"",
        @"touchWindowBounds": self.touchWindowBounds ?: @"",
        @"touchWindowSceneClass": self.touchWindowSceneClass ?: @"",
        @"coordinateConversionRoute":
            self.coordinateConversionRoute ?: @"",
        @"assertionActive": @(self.assertionActive),
        @"systemGestureAssertionDeferred": @(self.systemGestureAssertionDeferred),
        @"assertionRoute": self.assertionRoute ?: @"",
        @"assertionExceptionName": self.assertionExceptionName ?: @"",
        @"managerGetterTypes": self.managerGetterTypes ?: @"",
        @"assertionAcquireTypes": self.assertionAcquireTypes ?: @"",
        @"assertionInvalidateTypes": self.assertionInvalidateTypes ?: @"",
        @"acceptedCandidateCount": @(self.acceptedCandidateCount),
        @"committedIntentCount": @(self.committedIntentCount),
        @"rejectedIntentCount": @(self.rejectedIntentCount),
        @"ordinaryHomePassThroughCount":
            @(self.ordinaryHomePassThroughCount),
        @"refusedPreventionCount": @(self.refusedPreventionCount),
        @"preventedAfterCommitCount": @(self.preventedAfterCommitCount),
        @"assertionWatchdogCount": @(self.assertionWatchdogCount),
        @"competitionContract": @{
            @"possible":
                @"cannot-be-prevented; cannot-prevent; no-assertion",
            @"committed":
                @"cannot-be-prevented; can-prevent; assertion-after-intent"
        }
    };
}

@end
