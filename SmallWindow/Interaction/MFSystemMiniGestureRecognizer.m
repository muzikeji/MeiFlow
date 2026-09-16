#import "MFSystemGestureABI.h"
#import "MFSystemMiniGestureRecognizer.h"

#import <objc/message.h>
#import <objc/runtime.h>
#include <math.h>
#include <string.h>

#import "MFSmallWindowEnvironment.h"
#import "MFSmallWindowInteractionGeometry.h"
#import "MFKeyboardCarrierController.h"

static CGFloat const MFSystemMiniTapMovementTolerance = 12.0;
static NSTimeInterval const MFSystemMiniTapMaximumDuration = 0.65;
static NSTimeInterval const MFSystemMiniAssertionSoftWatchdogSeconds = 2.5;
static NSTimeInterval const MFSystemMiniAssertionHardWatchdogSeconds = 12.0;

#define MFSystemMiniMethodTypes MFSystemGestureMethodTypes
#define MFSystemMiniObjectGetter MFSystemGestureObjectGetter
#define MFSystemMiniTwoObjectObjectMethod MFSystemGestureTwoObjectObjectMethod
#define MFSystemMiniVoidNoArgumentMethod MFSystemGestureVoidNoArgumentMethod


static BOOL MFSystemMiniRectIsUsable(CGRect rect) {
    return !CGRectIsNull(rect) && !CGRectIsInfinite(rect) &&
        !CGRectIsEmpty(rect) && isfinite(rect.origin.x) &&
        isfinite(rect.origin.y) && isfinite(rect.size.width) &&
        isfinite(rect.size.height) && rect.size.width > 0.0 &&
        rect.size.height > 0.0;
}

static BOOL MFSystemMiniTargetIsValid(MFSystemMiniGestureTarget *target) {
    if (target.identity.length == 0 ||
        !MFSystemMiniRectIsUsable(target.visualFrame) ||
        !MFSystemMiniRectIsUsable(target.displayBounds)) {
        return NO;
    }
    CGRect intersection = CGRectIntersection(target.visualFrame,
                                              target.displayBounds);
    // Edge restoration starts with the real card entirely outside the display.
    // Its running visual driver may reserve input ownership before the first
    // tick. Touch admission still uses visualFrame, never the future anchor.
    return target.allowsOffscreenTransition ||
        (!CGRectIsNull(intersection) && !CGRectIsEmpty(intersection));
}

@implementation MFSystemMiniGestureTarget

- (instancetype)initWithIdentity:(NSString *)identity
                       generation:(NSUInteger)generation
                      visualFrame:(CGRect)visualFrame
                    displayBounds:(CGRect)displayBounds
                     anchoredLeft:(BOOL)anchoredLeft
                    anchoredAtTop:(BOOL)anchoredAtTop {
    self = [super init];
    if (self == nil) {
        return nil;
    }
    _identity = [identity copy] ?: @"";
    _excludedRects = @[];
    _generation = generation;
    _visualFrame = visualFrame;
    _displayBounds = displayBounds;
    _anchoredLeft = anchoredLeft;
    _anchoredAtTop = anchoredAtTop;
    return self;
}

@end

@interface MFSystemMiniGestureRecognizer ()

@property (nonatomic, copy, readwrite) NSString *latchedTargetIdentity;
@property (nonatomic, assign, readwrite) NSUInteger latchedTargetGeneration;
@property (nonatomic, assign, readwrite) CGRect latchedVisualFrame;
@property (nonatomic, assign, readwrite) CGRect latchedDisplayBounds;
@property (nonatomic, assign, readwrite, getter=isLatchedAnchoredLeft)
    BOOL latchedAnchoredLeft;
@property (nonatomic, assign, readwrite, getter=isLatchedAnchoredAtTop)
    BOOL latchedAnchoredAtTop;
@property (nonatomic, assign, readwrite) CGPoint displayStartPoint;
@property (nonatomic, assign, readwrite) CGPoint displayPoint;
@property (nonatomic, assign, readwrite) CGPoint displayTranslation;
@property (nonatomic, assign, readwrite) CGPoint displayVelocity;
@property (nonatomic, assign, readwrite) MFSystemMiniGestureIntent
    terminalIntent;
@property (nonatomic, assign, readwrite) BOOL trackingGestureActive;
@property (nonatomic, assign, readwrite) BOOL systemRegistrationAvailable;
@property (nonatomic, assign, readwrite) BOOL assertionContractAvailable;
@property (nonatomic, assign, readwrite) BOOL lockContractAvailable;
@property (nonatomic, strong, nullable) id systemGestureDisableAssertion;
@property (nonatomic, copy) NSString *publishedTargetIdentity;
@property (nonatomic, assign) NSUInteger publishedTargetGeneration;
@property (nonatomic, copy, nullable) MFSystemMiniGestureTargetProvider
    targetProvider;
@property (nonatomic, copy, nullable) MFSystemMiniGestureInteractionHandler
    interactionHandler;
@property (nonatomic, assign) CGPoint lastSamplePoint;
@property (nonatomic, assign) NSTimeInterval touchStartTimestamp;
@property (nonatomic, assign) NSTimeInterval lastSampleTimestamp;
@property (nonatomic, assign) CGFloat maximumDistanceFromStart;
@property (nonatomic, assign) MFSmallWindowMiniGestureIntent stickyIntent;
@property (nonatomic, assign) NSUInteger assertionGeneration;
@property (nonatomic, assign) NSUInteger registrationAttemptCount;
@property (nonatomic, assign) NSUInteger acceptedTouchCount;
@property (nonatomic, assign) NSUInteger rejectedOutsideTouchCount;
@property (nonatomic, assign) NSUInteger rejectedSystemOverlayTouchCount;
@property (nonatomic, assign) NSUInteger preventedCompetitorCount;
@property (nonatomic, assign) NSUInteger refusedPreventionCount;
@property (nonatomic, assign) NSUInteger watchdogInvalidationCount;
@property (nonatomic, copy) NSDictionary<NSString *, id> *registrationDetails;
@property (nonatomic, copy) NSDictionary<NSString *, id> *assertionProbeDetails;
@property (nonatomic, copy) NSString *assertionRoute;
@property (nonatomic, copy) NSString *assertionExceptionName;
@property (nonatomic, copy) NSString *touchWindowClass;
@property (nonatomic, copy) NSString *touchWindowBounds;
@property (nonatomic, copy) NSString *coordinateConversionRoute;
@property (nonatomic, copy) NSString *lockCheckRoute;
@property (nonatomic, copy) NSDictionary<NSString *, id> *
    lastSystemOverlayOcclusionDetails;

- (instancetype)initPrivate;

@end

@implementation MFSystemMiniGestureRecognizer

+ (instancetype)sharedRecognizer {
    static MFSystemMiniGestureRecognizer *recognizer;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        recognizer = [[self alloc] initPrivate];
    });
    return recognizer;
}

- (instancetype)initPrivate {
    self = [super initWithTarget:nil action:NULL];
    if (self == nil) {
        return nil;
    }
    _latchedTargetIdentity = @"";
    _publishedTargetIdentity = @"";
    _registrationDetails = @{};
    _assertionProbeDetails = @{};
    _assertionRoute = @"not-requested";
    _assertionExceptionName = @"";
    _touchWindowClass = @"";
    _touchWindowBounds = @"";
    _coordinateConversionRoute = @"unavailable";
    _lockCheckRoute = @"not-checked";
    _lastSystemOverlayOcclusionDetails = @{};
    self.delegate = self;
    self.cancelsTouchesInView = YES;
    self.delaysTouchesBegan = NO;
    self.delaysTouchesEnded = NO;
    return self;
}

- (BOOL)assertionActive {
    return self.systemGestureDisableAssertion != nil;
}

- (BOOL)isSpringBoardLocked {
    UIApplication *application = UIApplication.sharedApplication;
    SEL selector = NSSelectorFromString(@"isLocked");
    Method method = class_getInstanceMethod(application.class, selector);
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:
            method_getTypeEncoding(method)];
    if (signature == nil || signature.numberOfArguments != 2 ||
        !strchr("BcC", signature.methodReturnType[0])) {
        self.lockContractAvailable = NO;
        self.lockCheckRoute = @"contract-unavailable-reject";
        if (self.publishedTargetIdentity.length > 0) {
            [self emitEvent:@"mini-system-input-contract-invalidated"
                     details:@{
                @"reason": @"lock-query-contract-unavailable",
                @"targetIdentity": self.publishedTargetIdentity,
                @"targetGeneration": @(self.publishedTargetGeneration)
            }];
        }
        return YES;
    }
    @try {
        BOOL (*sendBool)(id, SEL) = (void *)objc_msgSend;
        BOOL locked = sendBool(application, selector);
        self.lockCheckRoute = locked ? @"locked-reject" : @"unlocked-allow";
        return locked;
    } @catch (NSException *exception) {
        self.lockContractAvailable = NO;
        self.lockCheckRoute = @"exception-reject";
        self.assertionExceptionName = exception.name ?: @"";
        if (self.publishedTargetIdentity.length > 0) {
            [self emitEvent:@"mini-system-input-contract-invalidated"
                     details:@{
                @"reason": @"lock-query-exception",
                @"targetIdentity": self.publishedTargetIdentity,
                @"targetGeneration": @(self.publishedTargetGeneration),
                @"exceptionName": exception.name ?: @""
            }];
        }
        return YES;
    }
}

- (BOOL)probeLockRuntimeContract {
    UIApplication *application = UIApplication.sharedApplication;
    Method method = class_getInstanceMethod(
        application.class, NSSelectorFromString(@"isLocked"));
    NSMethodSignature *signature = method == NULL ? nil :
        [NSMethodSignature signatureWithObjCTypes:
            method_getTypeEncoding(method)];
    self.lockContractAvailable = signature != nil &&
        signature.numberOfArguments == 2 &&
        strchr("BcC", signature.methodReturnType[0]) != NULL;
    self.lockCheckRoute = self.lockContractAvailable
        ? @"lock-contract-probe-succeeded"
        : @"lock-contract-probe-unavailable";
    return self.lockContractAvailable;
}

- (void)emitEvent:(NSString *)event
           details:(NSDictionary<NSString *, id> *)details {
    MFSystemMiniGestureEventHandler handler = self.eventHandler;
    if (handler != nil && event.length > 0) {
        handler(event, details ?: @{});
    }
}

- (CGPoint)displayPointForTouch:(UITouch *)touch {
    UIWindow *window=touch.window ?: touch.view.window;
    self.touchWindowClass=window ? NSStringFromClass(window.class) : @"";
    self.touchWindowBounds=window ? NSStringFromCGRect(window.bounds) : @"";
    if (!window) { self.coordinateConversionRoute=@"touch-window-missing";return CGPointMake(NAN,NAN); }
    CGPoint point=[touch locationInView:window];
    @try {
        point=[UIScreen.mainScreen.coordinateSpace convertPoint:point fromCoordinateSpace:window];
        self.coordinateConversionRoute=@"touch-window-to-physical-screen";
    } @catch (NSException *exception) {
        self.coordinateConversionRoute=@"physical-conversion-failed";
        self.assertionExceptionName=exception.name ?: @"";
        return CGPointMake(NAN,NAN);
    }
    return point;
}

- (BOOL)respectsKeyboardPriority { return YES; }

- (BOOL)invalidateAssertionObject:(id)assertion
                            route:(NSString **)route {
    if (assertion == nil) {
        return YES;
    }
    Method invalidate = class_getInstanceMethod(
        [assertion class], NSSelectorFromString(@"invalidate"));
    if (!MFSystemMiniVoidNoArgumentMethod(invalidate)) {
        if (route != NULL) {
            *route = @"assertion-invalidate-contract-unavailable";
        }
        return NO;
    }
    @try {
        void (*sendVoid)(id, SEL) = (void *)objc_msgSend;
        sendVoid(assertion, NSSelectorFromString(@"invalidate"));
        if (route != NULL) {
            *route = @"assertion-invalidated";
        }
        return YES;
    } @catch (NSException *exception) {
        self.assertionExceptionName = exception.name ?: @"";
        if (route != NULL) {
            *route = @"assertion-invalidate-exception";
        }
        return NO;
    }
}

- (id)acquireAssertionForReason:(NSString *)reason
                          route:(NSString **)route
                        details:(NSDictionary<NSString *, id> **)details {
    Class managerClass = NSClassFromString(@"SBSystemGestureManager");
    Method getter = class_getClassMethod(
        managerClass, NSSelectorFromString(@"mainDisplayManager"));
    NSMutableDictionary<NSString *, id> *snapshot = [@{
        @"managerClass": managerClass == Nil ? @"" :
            NSStringFromClass(managerClass),
        @"mainDisplayManagerTypes": MFSystemMiniMethodTypes(getter),
        @"reason": reason ?: @"",
        @"contractComplete": @NO,
        @"assertionReturned": @NO
    } mutableCopy];
    if (!MFSystemMiniObjectGetter(getter)) {
        if (route != NULL) {
            *route = @"manager-getter-contract-unavailable";
        }
        if (details != NULL) {
            *details = [snapshot copy];
        }
        return nil;
    }
    @try {
        id (*sendObject)(id, SEL) = (void *)objc_msgSend;
        id manager = sendObject(
            managerClass, NSSelectorFromString(@"mainDisplayManager"));
        Method acquire = class_getInstanceMethod(
            [manager class],
            NSSelectorFromString(
                @"acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:"));
        snapshot[@"managerInstanceClass"] = manager == nil ? @"" :
            NSStringFromClass([manager class]);
        snapshot[@"assertionAcquireTypes"] =
            MFSystemMiniMethodTypes(acquire);
        BOOL contractComplete = manager != nil &&
            MFSystemMiniTwoObjectObjectMethod(acquire);
        snapshot[@"contractComplete"] = @(contractComplete);
        if (!contractComplete) {
            if (route != NULL) {
                *route = @"assertion-acquire-contract-unavailable";
            }
            if (details != NULL) {
                *details = [snapshot copy];
            }
            return nil;
        }
        id (*sendTwoObjects)(id, SEL, id, id) = (void *)objc_msgSend;
        id assertion = sendTwoObjects(
            manager,
            NSSelectorFromString(
                @"acquireSystemGestureDisableAssertionForReason:exceptSystemGestureTypes:"),
            reason ?: @"MeiFlowMiniGesture",
            [NSSet set]
        );
        snapshot[@"assertionReturned"] = @(assertion != nil);
        snapshot[@"assertionClass"] = assertion == nil ? @"" :
            NSStringFromClass([assertion class]);
        if (route != NULL) {
            *route = assertion == nil ? @"assertion-returned-nil" :
                @"system-gesture-assertion-acquired";
        }
        if (details != NULL) {
            *details = [snapshot copy];
        }
        return assertion;
    } @catch (NSException *exception) {
        self.assertionExceptionName = exception.name ?: @"";
        snapshot[@"exceptionName"] = exception.name ?: @"";
        snapshot[@"exceptionReason"] = exception.reason ?: @"";
        if (route != NULL) {
            *route = @"assertion-acquire-exception";
        }
        if (details != NULL) {
            *details = [snapshot copy];
        }
        return nil;
    }
}

- (BOOL)probeAssertionRuntimeContract {
    NSString *route = @"not-requested";
    NSDictionary<NSString *, id> *details = nil;
    id assertion = [self acquireAssertionForReason:
        @"MeiFlowMiniGestureContractProbe"
                                           route:&route
                                         details:&details];
    BOOL acquired = assertion != nil;
    NSString *invalidateRoute = @"not-requested";
    BOOL invalidated = acquired &&
        [self invalidateAssertionObject:assertion route:&invalidateRoute];
    self.assertionContractAvailable = acquired && invalidated;
    self.assertionRoute = self.assertionContractAvailable
        ? @"runtime-contract-probe-succeeded" : route;
    NSMutableDictionary<NSString *, id> *snapshot =
        [details ?: @{} mutableCopy];
    snapshot[@"probeAssertionAcquired"] = @(acquired);
    snapshot[@"probeAssertionInvalidated"] = @(invalidated);
    snapshot[@"probeInvalidateRoute"] = invalidateRoute ?: @"";
    snapshot[@"runtimeContractAvailable"] =
        @(self.assertionContractAvailable);
    self.assertionProbeDetails = [snapshot copy];
    return self.assertionContractAvailable;
}

- (BOOL)ensureSystemRegistrationWithDetails:
        (NSDictionary<NSString *, id> **)details {
    if (![NSThread isMainThread]) {
        NSDictionary *snapshot = @{
            @"available": @NO,
            @"reason": @"registration-must-run-on-main-thread"
        };
        if (details != NULL) {
            *details = snapshot;
        }
        return NO;
    }
    self.registrationAttemptCount += 1;
    if (!self.systemRegistrationAvailable) {
        NSDictionary<NSString *, id> *registration = nil;
        BOOL registered = MFRegisterSystemGlobalGestureRecognizer(
            self, &registration);
        self.systemRegistrationAvailable = registered;
        self.registrationDetails = registration ?: @{};
    }
    if (self.systemRegistrationAvailable &&
        !self.assertionContractAvailable) {
        [self probeAssertionRuntimeContract];
    }
    [self probeLockRuntimeContract];
    BOOL available = self.systemRegistrationAvailable &&
        self.assertionContractAvailable && self.lockContractAvailable;
    NSDictionary *snapshot = @{
        @"available": @(available),
        @"systemRegistrationAvailable":
            @(self.systemRegistrationAvailable),
        @"assertionContractAvailable":
            @(self.assertionContractAvailable),
        @"lockContractAvailable": @(self.lockContractAvailable),
        @"registrationAttemptCount": @(self.registrationAttemptCount),
        @"registration": self.registrationDetails ?: @{},
        @"assertionProbe": self.assertionProbeDetails ?: @{}
    };
    if (details != NULL) {
        *details = snapshot;
    }
    return available;
}

- (void)invalidateSystemGestureDisableAssertion {
    id assertion = self.systemGestureDisableAssertion;
    if (assertion == nil) {
        return;
    }
    NSString *route = @"not-requested";
    BOOL invalidated = [self invalidateAssertionObject:assertion
                                                  route:&route];
    self.assertionRoute = route ?: @"";
    if (invalidated) {
        self.assertionGeneration += 1;
        self.systemGestureDisableAssertion = nil;
        return;
    }
    // Retain the only assertion handle so the already-scheduled watchdogs and
    // an exact-owner withdrawal can retry invalidation. Dropping this object
    // before a confirmed invalidate would make release unverifiable.
    self.assertionContractAvailable = NO;
    [self emitEvent:@"mini-system-input-contract-invalidated"
             details:@{
        @"reason": @"assertion-invalidate-failed",
        @"assertionRoute": self.assertionRoute ?: @"",
        @"targetIdentity": self.publishedTargetIdentity ?: @"",
        @"targetGeneration": @(self.publishedTargetGeneration),
        @"assertionHandleRetainedForRetry": @YES
    }];
}

- (BOOL)acquireSystemGestureDisableAssertion {
    if (self.systemGestureDisableAssertion != nil) {
        self.assertionRoute = @"existing-assertion-reused";
        return YES;
    }
    NSString *route = @"not-requested";
    NSDictionary<NSString *, id> *details = nil;
    id assertion = [self acquireAssertionForReason:@"MeiFlowMiniGesture"
                                             route:&route
                                           details:&details];
    self.assertionRoute = route ?: @"";
    if (assertion == nil) {
        self.assertionContractAvailable = NO;
        NSMutableDictionary *probe = [details ?: @{} mutableCopy];
        probe[@"runtimeContractAvailable"] = @NO;
        probe[@"failurePhase"] = @"touch-down-acquire";
        self.assertionProbeDetails = [probe copy];
        return NO;
    }
    self.systemGestureDisableAssertion = assertion;
    self.assertionGeneration += 1;
    NSUInteger generation = self.assertionGeneration;
    [self scheduleAssertionWatchdogForAssertion:assertion
                                     generation:generation
                                          delay:
        MFSystemMiniAssertionSoftWatchdogSeconds
                                           hard:NO];
    [self scheduleAssertionWatchdogForAssertion:assertion
                                     generation:generation
                                          delay:
        MFSystemMiniAssertionHardWatchdogSeconds
                                           hard:YES];
    return YES;
}

- (BOOL)hasLiveTouchContact {
    UIGestureRecognizerState state = self.state;
    return self.trackingGestureActive && self.numberOfTouches > 0 &&
        (state == UIGestureRecognizerStateBegan ||
         state == UIGestureRecognizerStateChanged);
}

- (void)scheduleAssertionWatchdogForAssertion:(id)assertion
                                    generation:(NSUInteger)generation
                                         delay:(NSTimeInterval)delay
                                          hard:(BOOL)hard {
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(delay * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        __strong typeof(weakSelf) self = weakSelf;
        if (self == nil || self.assertionGeneration != generation ||
            self.systemGestureDisableAssertion != assertion) {
            return;
        }
        if (!hard && [self hasLiveTouchContact]) {
            [self scheduleAssertionWatchdogForAssertion:assertion
                                             generation:generation
                                                  delay:
                MFSystemMiniAssertionSoftWatchdogSeconds
                                                   hard:NO];
            return;
        }
        self.watchdogInvalidationCount += 1;
        [self emitEvent:@"mini-system-input-assertion-watchdog"
                 details:@{
            @"hard": @(hard),
            @"timeoutSeconds": @(delay),
            @"targetIdentity": self.latchedTargetIdentity ?: @"",
            @"targetGeneration": @(self.latchedTargetGeneration),
            @"recognizerState": @(self.state)
        }];
        [self cancelCurrentInteraction];
    });
}

- (BOOL)publishTargetIdentity:(NSString *)identity
                   generation:(NSUInteger)generation
               targetProvider:(MFSystemMiniGestureTargetProvider)targetProvider
           interactionHandler:(MFSystemMiniGestureInteractionHandler)handler {
    if (![NSThread isMainThread] || identity.length == 0 ||
        targetProvider == nil || handler == nil ||
        !self.systemRegistrationAvailable ||
        !self.assertionContractAvailable || !self.lockContractAvailable) {
        return NO;
    }
    MFSystemMiniGestureTarget *target = targetProvider();
    if (!MFSystemMiniTargetIsValid(target) ||
        ![target.identity isEqualToString:identity] ||
        target.generation != generation) {
        return NO;
    }
    BOOL replacingOwner = self.publishedTargetIdentity.length > 0 &&
        (![self.publishedTargetIdentity isEqualToString:identity] ||
         self.publishedTargetGeneration != generation);
    if (replacingOwner) {
        [self cancelCurrentInteraction];
    }
    self.publishedTargetIdentity = [identity copy];
    self.publishedTargetGeneration = generation;
    self.targetProvider = [targetProvider copy];
    self.interactionHandler = [handler copy];
    self.enabled = YES;
    return YES;
}

- (void)withdrawTargetIdentity:(NSString *)identity
                    generation:(NSUInteger)generation {
    if (identity.length == 0 ||
        ![self.publishedTargetIdentity isEqualToString:identity] ||
        self.publishedTargetGeneration != generation) {
        return;
    }
    [self cancelCurrentInteraction];
    self.publishedTargetIdentity = @"";
    self.publishedTargetGeneration = 0;
    self.targetProvider = nil;
    self.interactionHandler = nil;
}

- (BOOL)isArmedForTargetIdentity:(NSString *)identity
                      generation:(NSUInteger)generation {
    if (!self.systemRegistrationAvailable ||
        !self.assertionContractAvailable || !self.lockContractAvailable ||
        !self.enabled || identity.length == 0 ||
        ![self.publishedTargetIdentity isEqualToString:identity] ||
        self.publishedTargetGeneration != generation ||
        self.targetProvider == nil || self.interactionHandler == nil) {
        return NO;
    }
    MFSystemMiniGestureTarget *target = self.targetProvider();
    return MFSystemMiniTargetIsValid(target) &&
        [target.identity isEqualToString:identity] &&
        target.generation == generation;
}

// Subclasses reuse the verified registration/assertion/cancellation machinery,
// but choose their own input regions and terminal business intents.
- (BOOL)target:(MFSystemMiniGestureTarget *)target admitsPoint:(CGPoint)point {
    for (NSValue *value in target.excludedRects) {
        if (CGRectContainsPoint(value.CGRectValue, point)) return NO;
    }
    return CGRectContainsPoint(target.visualFrame, point);
}

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer
       shouldReceiveTouch:(UITouch *)touch {
    if (gestureRecognizer != self || touch == nil ||
        self.trackingGestureActive || self.targetProvider == nil ||
        !self.systemRegistrationAvailable ||
        !self.assertionContractAvailable || !self.lockContractAvailable ||
        [self isSpringBoardLocked]) {
        return NO;
    }
    MFSystemMiniGestureTarget *target = self.targetProvider();
    if (!MFSystemMiniTargetIsValid(target) ||
        ![target.identity isEqualToString:self.publishedTargetIdentity] ||
        target.generation != self.publishedTargetGeneration) {
        return NO;
    }
    // Both Mini and its Lightweight subclass yield to the current keyboard
    // body and controls, including remotely delivered touches with generic
    // window/view identities. Keep the keyboard's own top-drag query narrow.
    CGRect visibleFrame = CGRectIntersection(target.visualFrame, target.displayBounds);
    if (CGRectIsNull(visibleFrame) || CGRectIsEmpty(visibleFrame)) {
        // A reserved animation owner is not a visible touch target. This also
        // prevents Lightweight's outside-card gesture from claiming Home while
        // an explicitly activated Edge is still entirely offscreen.
        return NO;
    }
    UIWindow *touchWindow = touch.window ?: touch.view.window;
    if ([self respectsKeyboardPriority] && touchWindow != nil &&
        [[MFKeyboardCarrierController sharedController]
            ownsKeyboardInteractionAtPoint:[touch locationInView:touchWindow]
                         inCoordinateSpace:touchWindow]) {
        self.rejectedOutsideTouchCount += 1;
        return NO;
    }
    CGPoint point = [self displayPointForTouch:touch];
    if ([self respectsKeyboardPriority] && [[MFKeyboardCarrierController sharedController]
            ownsPriorityInteractionAtScreenPoint:point]) {
        self.rejectedOutsideTouchCount += 1;
        [self emitEvent:@"mini-system-input-touch-yielded"
                 details:@{
            @"reason": @"keyboard-system-top-priority",
            @"displayPoint": NSStringFromCGPoint(point),
            @"targetIdentity": target.identity,
            @"targetGeneration": @(target.generation)
        }];
        return NO;
    }
    if (![self target:target admitsPoint:point]) {
        self.rejectedOutsideTouchCount += 1;
        return NO;
    }
    NSDictionary<NSString *, id> *systemOverlayDetails = nil;
    if (MFSystemOverlayOccludesStablePresentations(
            &systemOverlayDetails)) {
        self.rejectedSystemOverlayTouchCount += 1;
        self.lastSystemOverlayOcclusionDetails =
            systemOverlayDetails ?: @{};
        // System occlusion is expected and temporary. Keep the exact Mini
        // publication armed so the same object/anchor resumes immediately
        // after CoverSheet or Control Center is dismissed. This event must not
        // share the contract-failure channel consumed by Presenter fail-close.
        [self emitEvent:@"mini-system-input-touch-occluded"
                 details:@{
            @"reason": @"system-overlay-occlusion",
            @"targetIdentity": target.identity,
            @"targetGeneration": @(target.generation),
            @"visualFrame": NSStringFromCGRect(target.visualFrame),
            @"displayPoint": NSStringFromCGPoint(point),
            @"systemOverlay": systemOverlayDetails ?: @{}
        }];
        return NO;
    }
    self.lastSystemOverlayOcclusionDetails = systemOverlayDetails ?: @{};
    if (![self acquireSystemGestureDisableAssertion]) {
        [self emitEvent:@"mini-system-input-touch-rejected"
                 details:@{
            @"reason": @"assertion-acquire-failed",
            @"targetIdentity": target.identity,
            @"targetGeneration": @(target.generation),
            @"assertionRoute": self.assertionRoute ?: @""
        }];
        return NO;
    }
    self.latchedTargetIdentity = target.identity;
    self.latchedTargetGeneration = target.generation;
    self.latchedVisualFrame = target.visualFrame;
    self.latchedDisplayBounds = target.displayBounds;
    self.latchedAnchoredLeft = target.isAnchoredLeft;
    self.latchedAnchoredAtTop = target.isAnchoredAtTop;
    self.displayStartPoint = point;
    self.displayPoint = point;
    self.displayTranslation = CGPointZero;
    self.displayVelocity = CGPointZero;
    self.lastSamplePoint = point;
    self.touchStartTimestamp = touch.timestamp;
    self.lastSampleTimestamp = touch.timestamp;
    self.maximumDistanceFromStart = 0.0;
    self.stickyIntent = MFSmallWindowMiniGestureIntentNone;
    self.terminalIntent = MFSystemMiniGestureIntentNone;
    self.trackingGestureActive = YES;
    self.acceptedTouchCount += 1;
    [self emitEvent:@"mini-system-input-touch-latched"
             details:@{
        @"targetIdentity": target.identity,
        @"targetGeneration": @(target.generation),
        @"visualFrame": NSStringFromCGRect(target.visualFrame),
        @"displayBounds": NSStringFromCGRect(target.displayBounds),
        @"displayPoint": NSStringFromCGPoint(point),
        @"anchoredSide": target.isAnchoredLeft ? @"left" : @"right",
        @"anchoredAtTop": @(target.isAnchoredAtTop),
        @"assertionRoute": self.assertionRoute ?: @""
    }];
    return YES;
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    BOOL eligible = gestureRecognizer == self && self.trackingGestureActive &&
        self.assertionActive &&
        ![self isSpringBoardLocked] &&
        [self.publishedTargetIdentity isEqualToString:
            self.latchedTargetIdentity] &&
        self.publishedTargetGeneration == self.latchedTargetGeneration;
    if (!eligible && gestureRecognizer == self) {
        [self invalidateSystemGestureDisableAssertion];
        self.trackingGestureActive = NO;
    }
    return eligible;
}

- (void)updateForTouch:(UITouch *)touch {
    if (touch == nil || !self.trackingGestureActive) {
        return;
    }
    CGPoint point = [self displayPointForTouch:touch];
    NSTimeInterval timestamp = touch.timestamp;
    NSTimeInterval deltaTime = timestamp - self.lastSampleTimestamp;
    if (deltaTime > 0.001) {
        self.displayVelocity = CGPointMake(
            (point.x - self.lastSamplePoint.x) / deltaTime,
            (point.y - self.lastSamplePoint.y) / deltaTime
        );
    }
    self.displayPoint = point;
    self.displayTranslation = CGPointMake(
        point.x - self.displayStartPoint.x,
        point.y - self.displayStartPoint.y
    );
    self.maximumDistanceFromStart = MAX(
        self.maximumDistanceFromStart,
        hypot(self.displayTranslation.x, self.displayTranslation.y)
    );
    self.lastSamplePoint = point;
    self.lastSampleTimestamp = timestamp;
    CGPoint releasedCenter = CGPointMake(
        CGRectGetMidX(self.latchedVisualFrame) + self.displayTranslation.x,
        CGRectGetMidY(self.latchedVisualFrame) + self.displayTranslation.y
    );
    self.stickyIntent = MFSmallWindowStickyMiniIntentForGesture(
        self.stickyIntent,
        self.latchedAnchoredLeft,
        self.latchedAnchoredAtTop,
        (MFSmallWindowInteractionPoint){
            self.displayTranslation.x, self.displayTranslation.y
        },
        (MFSmallWindowInteractionPoint){
            releasedCenter.x, releasedCenter.y
        },
        (MFSmallWindowInteractionRect){
            self.latchedDisplayBounds.origin.x,
            self.latchedDisplayBounds.origin.y,
            self.latchedDisplayBounds.size.width,
            self.latchedDisplayBounds.size.height
        },
        CGRectGetWidth(self.latchedVisualFrame) * 0.5
    );
}

- (MFSystemMiniGestureIntent)releaseIntentForTouch:(UITouch *)touch {
    NSTimeInterval duration = MAX(0.0, touch.timestamp -
        self.touchStartTimestamp);
    if (self.maximumDistanceFromStart <= MFSystemMiniTapMovementTolerance &&
        duration <= MFSystemMiniTapMaximumDuration) {
        return MFSystemMiniGestureIntentRestoreLightweight;
    }
    CGPoint releasedCenter = CGPointMake(
        CGRectGetMidX(self.latchedVisualFrame) + self.displayTranslation.x,
        CGRectGetMidY(self.latchedVisualFrame) + self.displayTranslation.y
    );
    MFSmallWindowMiniReleaseAction action =
        self.stickyIntent != MFSmallWindowMiniGestureIntentNone
        ? MFSmallWindowMiniReleaseActionForIntent(
            self.stickyIntent, self.latchedAnchoredLeft)
        : MFSmallWindowMiniReleaseActionForGesture(
            self.latchedAnchoredLeft,
            self.latchedAnchoredAtTop,
            (MFSmallWindowInteractionPoint){
                self.displayTranslation.x, self.displayTranslation.y
            },
            (MFSmallWindowInteractionPoint){
                self.displayVelocity.x, self.displayVelocity.y
            },
            (MFSmallWindowInteractionPoint){
                releasedCenter.x, releasedCenter.y
            },
            (MFSmallWindowInteractionRect){
                self.latchedDisplayBounds.origin.x,
                self.latchedDisplayBounds.origin.y,
                self.latchedDisplayBounds.size.width,
                self.latchedDisplayBounds.size.height
            },
            CGRectGetWidth(self.latchedVisualFrame) * 0.5
        );
    switch (action) {
        case MFSmallWindowMiniReleaseActionDockLeft:
        case MFSmallWindowMiniReleaseActionSettleLeft:
            return MFSystemMiniGestureIntentSettleLeft;
        case MFSmallWindowMiniReleaseActionDockRight:
        case MFSmallWindowMiniReleaseActionSettleRight:
            return MFSystemMiniGestureIntentSettleRight;
        case MFSmallWindowMiniReleaseActionHideLeft:
            return MFSystemMiniGestureIntentHideLeft;
        case MFSmallWindowMiniReleaseActionHideRight:
            return MFSystemMiniGestureIntentHideRight;
        case MFSmallWindowMiniReleaseActionClose:
            return MFSystemMiniGestureIntentClose;
    }
    return self.latchedAnchoredLeft ? MFSystemMiniGestureIntentSettleLeft :
        MFSystemMiniGestureIntentSettleRight;
}

- (void)notifyInteractionHandler {
    MFSystemMiniGestureInteractionHandler handler = self.interactionHandler;
    if (handler != nil) {
        handler(self);
    }
}

- (void)touchesBegan:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (!self.trackingGestureActive || !self.assertionActive) {
        self.state = UIGestureRecognizerStateFailed;
        [self invalidateSystemGestureDisableAssertion];
        return;
    }
    self.state = UIGestureRecognizerStateBegan;
    if (self.state != UIGestureRecognizerStateBegan) {
        [self invalidateSystemGestureDisableAssertion];
        self.trackingGestureActive = NO;
        return;
    }
    [self notifyInteractionHandler];
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (!self.trackingGestureActive) {
        return;
    }
    self.state = UIGestureRecognizerStateChanged;
    [self notifyInteractionHandler];
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches
            withEvent:(__unused UIEvent *)event {
    UITouch *touch = touches.anyObject;
    [self updateForTouch:touch];
    if (!self.trackingGestureActive) {
        self.state = UIGestureRecognizerStateFailed;
        [self invalidateSystemGestureDisableAssertion];
        return;
    }
    self.terminalIntent = [self releaseIntentForTouch:touch];
    self.state = UIGestureRecognizerStateEnded;
    [self notifyInteractionHandler];
    [self invalidateSystemGestureDisableAssertion];
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches
                withEvent:(__unused UIEvent *)event {
    [self updateForTouch:touches.anyObject];
    if (self.trackingGestureActive) {
        self.terminalIntent = MFSystemMiniGestureIntentNone;
        self.state = UIGestureRecognizerStateCancelled;
        [self notifyInteractionHandler];
    } else {
        self.state = UIGestureRecognizerStateFailed;
    }
    [self invalidateSystemGestureDisableAssertion];
}

- (void)cancelCurrentInteraction {
    if (self.trackingGestureActive &&
        (self.state == UIGestureRecognizerStateBegan ||
         self.state == UIGestureRecognizerStateChanged)) {
        self.terminalIntent = MFSystemMiniGestureIntentNone;
        self.state = UIGestureRecognizerStateCancelled;
        [self notifyInteractionHandler];
    }
    [self invalidateSystemGestureDisableAssertion];
    self.trackingGestureActive = NO;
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

- (void)reset {
    [super reset];
    [self invalidateSystemGestureDisableAssertion];
    self.trackingGestureActive = NO;
    self.latchedTargetIdentity = @"";
    self.latchedTargetGeneration = 0;
    self.latchedVisualFrame = CGRectZero;
    self.latchedDisplayBounds = CGRectZero;
    self.latchedAnchoredLeft = NO;
    self.latchedAnchoredAtTop = NO;
    self.displayStartPoint = CGPointZero;
    self.displayPoint = CGPointZero;
    self.displayTranslation = CGPointZero;
    self.displayVelocity = CGPointZero;
    self.terminalIntent = MFSystemMiniGestureIntentNone;
    self.stickyIntent = MFSmallWindowMiniGestureIntentNone;
    self.maximumDistanceFromStart = 0.0;
}

- (NSDictionary<NSString *, id> *)diagnosticSnapshot {
    MFSystemMiniGestureTarget *target = self.targetProvider == nil ? nil :
        self.targetProvider();
    BOOL targetValid = MFSystemMiniTargetIsValid(target) &&
        [target.identity isEqualToString:self.publishedTargetIdentity] &&
        target.generation == self.publishedTargetGeneration;
    return @{
        @"recognizerClass": NSStringFromClass(self.class),
        @"singleProcessWideRecognizer": @YES,
        @"systemRegistrationAvailable":
            @(self.systemRegistrationAvailable),
        @"assertionContractAvailable":
            @(self.assertionContractAvailable),
        @"lockContractAvailable": @(self.lockContractAvailable),
        @"productionContractAvailable": @(
            self.systemRegistrationAvailable &&
            self.assertionContractAvailable &&
            self.lockContractAvailable),
        @"registration": self.registrationDetails ?: @{},
        @"assertionProbe": self.assertionProbeDetails ?: @{},
        @"assertionRoute": self.assertionRoute ?: @"",
        @"assertionExceptionName": self.assertionExceptionName ?: @"",
        @"assertionActive": @(self.assertionActive),
        @"publishedTargetIdentity": self.publishedTargetIdentity ?: @"",
        @"publishedTargetGeneration": @(self.publishedTargetGeneration),
        @"publishedTargetValid": @(targetValid),
        @"allowsOffscreenTransition": @(target.allowsOffscreenTransition),
        @"publishedVisualFrame": target == nil ? @"" :
            NSStringFromCGRect(target.visualFrame),
        @"publishedDisplayBounds": target == nil ? @"" :
            NSStringFromCGRect(target.displayBounds),
        @"latchedTargetIdentity": self.latchedTargetIdentity ?: @"",
        @"latchedTargetGeneration": @(self.latchedTargetGeneration),
        @"latchedVisualFrame": NSStringFromCGRect(self.latchedVisualFrame),
        @"latchedDisplayBounds": NSStringFromCGRect(self.latchedDisplayBounds),
        @"latchedAnchoredLeft": @(self.latchedAnchoredLeft),
        @"latchedAnchoredAtTop": @(self.latchedAnchoredAtTop),
        @"displayStartPoint": NSStringFromCGPoint(self.displayStartPoint),
        @"displayPoint": NSStringFromCGPoint(self.displayPoint),
        @"displayTranslation": NSStringFromCGPoint(self.displayTranslation),
        @"displayVelocity": NSStringFromCGPoint(self.displayVelocity),
        @"terminalIntent": @(self.terminalIntent),
        @"trackingGestureActive": @(self.trackingGestureActive),
        @"touchWindowClass": self.touchWindowClass ?: @"",
        @"touchWindowBounds": self.touchWindowBounds ?: @"",
        @"coordinateConversionRoute":
            self.coordinateConversionRoute ?: @"",
        @"lockCheckRoute": self.lockCheckRoute ?: @"",
        @"acceptedTouchCount": @(self.acceptedTouchCount),
        @"rejectedOutsideTouchCount": @(self.rejectedOutsideTouchCount),
        @"rejectedSystemOverlayTouchCount": @(
            self.rejectedSystemOverlayTouchCount),
        @"lastSystemOverlayOcclusion":
            self.lastSystemOverlayOcclusionDetails ?: @{},
        @"preventedCompetitorCount": @(self.preventedCompetitorCount),
        @"refusedPreventionCount": @(self.refusedPreventionCount),
        @"watchdogInvalidationCount": @(self.watchdogInvalidationCount),
        @"assertionSoftWatchdogSeconds": @(
            MFSystemMiniAssertionSoftWatchdogSeconds),
        @"assertionHardWatchdogSeconds": @(
            MFSystemMiniAssertionHardWatchdogSeconds),
        @"tapMovementTolerancePoints": @(
            MFSystemMiniTapMovementTolerance),
        @"tapMaximumDurationSeconds": @(
            MFSystemMiniTapMaximumDuration),
        @"cancelsTouchesInView": @(self.cancelsTouchesInView),
        @"ownershipModel":
            @"system-global-touch-down-assertion-immediate-began",
        @"outsideStartModel": @"delegate-reject-before-competition"
    };
}

@end
