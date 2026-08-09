#import "MFFullscreenShrinkGestureRecognizer.h"

#import <objc/message.h>
#import <objc/runtime.h>

#import "MFFullscreenShrinkGestureGeometry.h"
#import "MFSmallWindowEnvironment.h"

static CGFloat const MFFullscreenShrinkDefaultBottomBandHeight = 44.0;
static CGFloat const MFFullscreenShrinkDefaultExcludedCornerRadius = 84.0;
static NSTimeInterval const MFFullscreenShrinkAssertionSoftWatchdog = 2.5;
static NSTimeInterval const MFFullscreenShrinkAssertionHardWatchdog = 12.0;

static NSString *MFFullscreenShrinkMethodTypes(Method method) {
    const char *types = method == NULL ? NULL : method_getTypeEncoding(method);
    return types == NULL ? @"" : [NSString stringWithUTF8String:types];
}

static BOOL MFFullscreenShrinkObjectGetter(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == '@';
}

static BOOL MFFullscreenShrinkTwoObjectObjectMethod(Method method) {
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

static BOOL MFFullscreenShrinkVoidNoArgumentMethod(Method method) {
    if (method == NULL) {
        return NO;
    }
    NSMethodSignature *signature = [NSMethodSignature
        signatureWithObjCTypes:method_getTypeEncoding(method)];
    return signature != nil && signature.numberOfArguments == 2 &&
        signature.methodReturnType[0] == 'v';
}

@interface MFFullscreenShrinkGestureRecognizer ()

@property (nonatomic, copy, readwrite) NSString *latchedBundleIdentifier;
@property (nonatomic, assign, readwrite) MFFullscreenShrinkTargetSide
    targetSide;
@property (nonatomic, assign, readwrite) CGPoint displayStartPoint;
@property (nonatomic, assign, readwrite) CGPoint displayPoint;
@property (nonatomic, assign, readwrite) CGPoint displayTranslation;
@property (nonatomic, assign, readwrite) CGRect displayBounds;
@property (nonatomic, assign, readwrite) BOOL candidateActive;
@property (nonatomic, assign, readwrite) BOOL intentCommitted;
@property (nonatomic, assign) CGFloat bottomBandHeight;
@property (nonatomic, assign) CGFloat excludedCornerRadius;
@property (nonatomic, strong, nullable) id systemGestureDisableAssertion;
@property (nonatomic, assign) NSUInteger assertionGeneration;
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

- (BOOL)assertionActive {
    return self.systemGestureDisableAssertion != nil;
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
    if (touch == nil || !self.candidateActive) {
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
    MFFullscreenShrinkInteractionHandler handler =
        self.interactionEventHandler;
    if (handler != nil && event.length > 0) {
        handler(event, details ?: @{});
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
    self.displayBounds = bounds;
    self.displayStartPoint = point;
    self.displayPoint = point;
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
    self.targetSide = intent == MFFullscreenShrinkIntentCommitLeft
        ? MFFullscreenShrinkTargetSideLeft
        : MFFullscreenShrinkTargetSideRight;
    self.intentCommitted = YES;
    self.committedIntentCount += 1;
    [self acquireSystemGestureDisableAssertion];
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

- (void)touchesBegan:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    [self evaluateCurrentMotion];
    if (self.intentCommitted &&
        self.state == UIGestureRecognizerStateBegan) {
        self.state = UIGestureRecognizerStateChanged;
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateDisplayPointForTouch:touches.anyObject];
    [self evaluateCurrentMotion];
    if (self.intentCommitted &&
        (self.state == UIGestureRecognizerStateBegan ||
         self.state == UIGestureRecognizerStateChanged)) {
        self.state = UIGestureRecognizerStateEnded;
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
    self.targetSide = MFFullscreenShrinkTargetSideNone;
    self.latchedBundleIdentifier = @"";
    self.displayStartPoint = CGPointZero;
    self.displayPoint = CGPointZero;
    self.displayTranslation = CGPointZero;
}

- (void)dealloc {
    [self invalidateSystemGestureDisableAssertion];
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    return @{
        @"recognizerClass": NSStringFromClass(self.class),
        @"runtimeDefaultEnabled": @NO,
        @"requiresExplicitDiagnosticPreference": @YES,
        @"productionContractComplete": @NO,
        @"remainingGate":
            @"device-proof-that-delayed-began-can-take-home-ownership",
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
