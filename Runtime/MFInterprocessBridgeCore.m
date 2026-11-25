#import "MFInterprocessBridgeCore.h"
#import "MFConstants.h"
#import "MFContentLayout.h"
#import "MFSandboxProfile.h"
#import "MFVerboseLogging.h"

#import <dlfcn.h>
#include <math.h>
#include <stdlib.h>

static CFStringRef const MFBridgePortName = CFSTR(MF_PORT_GLOBAL_IPC);
static CFStringRef const MFBridgeForegroundRefreshNotificationName =
    CFSTR("com.xcode.meiflow.foreground-state-request");
static CFStringRef const MFBridgeEventNotificationName =
    CFSTR("com.xcode.meiflow.barrage-event");
static CFStringRef const MFInterprocessKeyboardStateNotificationName =
    CFSTR("com.xcode.meiflow.keyboard-state");
// The port's messages (audit D4): one enum, so the handler table below is a
// compile-time constant. The values are the wire protocol and do not change.
typedef CF_ENUM(CFIndex, MFBridgeMessageID) {
    MFBridgeFetchEventsMessageID = 1,
    MFBridgePublishForegroundStateMessageID = 2,
    MFBridgeFetchKeyboardStateMessageID = 3,
    MFBridgePublishKeyboardFrameMessageID = 4,
    MFBridgeFetchKeyboardDismissalMessageID = 5,
    MFBridgeDiagnosticPulseMessageID = 6,
    MFBridgeCameraAccessStateMessageID = 7,
    MFBridgeBarrageOpenMessageID = 8,
};
static const CFIndex MFBridgeMaximumBarrageOpenPayloadBytes = 2048;
static const NSTimeInterval MFBridgeBarrageOpenMaximumAgeSeconds = 10.0;
// The message families' state (audit D4, second step, 2026-10-26): what
// used to be fifty file-level statics is five objects, one per family,
// reached through MFBridge<Family>(). The one lock
// Since the third step (2026-10-26) each block locks its own family's state
// object (@synchronized (MFBridgeBarrage()) …): every block touches one family,
// none nests another family's lock.

// the port itself: server port and run-loop source, the session identifier, the client profile and start flags, the client fetch and state queues, the IPC failure count, the client eligibility handler
@interface MFBridgePortState : NSObject
@property (nonatomic, assign) CFMessagePortRef serverPort;
@property (nonatomic, assign) CFRunLoopSourceRef serverSource;
@property (nonatomic, copy) MFInterprocessClientEligibilityHandler clientEligibilityHandlerBlock;
@property (nonatomic, assign) BOOL clientProfileApplied;
@property (nonatomic, assign) BOOL clientProfileApplying;
@property (nonatomic, assign) BOOL clientStarted;
@property (nonatomic, strong) dispatch_queue_t clientFetchQueue;
@property (nonatomic, assign) NSUInteger clientIPCFailureCount;
@property (nonatomic, strong) dispatch_queue_t clientStateQueue;
@property (nonatomic, strong) NSString *serverIdentifier;
@end

@implementation MFBridgePortState
@end

// barrage events: the buffered events and sequence, eligibility and refresh, the open request handler and queue, the client's event handler, render allowance and generation
@interface MFBridgeBarrageState : NSObject
@property (nonatomic, strong) NSMutableArray<NSDictionary<NSString *, id> *> *bufferedEvents;
@property (nonatomic, assign) uint64_t nextSequence;
@property (nonatomic, copy) MFInterprocessEventHandler clientEventHandler;
@property (nonatomic, assign) uint64_t clientLastSequence;
@property (nonatomic, strong) NSString *clientBarrageServerIdentifier;
@property (nonatomic, assign) NSUInteger expiredEventCountTotal;
@property (nonatomic, assign) NSUInteger overflowEventCountTotal;
@property (nonatomic, copy) BOOL (^eligibilityProvider)(NSString *);
@property (nonatomic, copy) BOOL (^audienceProvider)(void);
@property (nonatomic, strong) NSMutableDictionary<NSString *, NSNumber *> *eligibility;
@property (nonatomic, assign) BOOL refreshScheduled;
@property (nonatomic, assign) BOOL clientBarrageRenderAllowed;
@property (nonatomic, strong) NSString *clientBarrageBundleIdentifier;
@property (nonatomic, assign) NSUInteger clientBarrageRenderGeneration;
@property (nonatomic, copy) void (^openRequestHandler)(NSDictionary<NSString *, id> *);
@property (nonatomic, strong) dispatch_queue_t openQueue;
@property (nonatomic, assign) NSUInteger openPending;
@end

@implementation MFBridgeBarrageState
@end

// foreground state: the latest published state, content layouts, the client's pending payload and delivery schedule
@interface MFBridgeForegroundState : NSObject
@property (nonatomic, copy) void (^clientForegroundRefreshHandler)(void);
@property (nonatomic, assign) BOOL clientForegroundRefreshStarted;
@property (nonatomic, assign) BOOL clientForegroundRefreshScheduled;
@property (nonatomic, strong) NSDictionary<NSString *, id> *latestForegroundState;
@property (nonatomic, strong) NSMutableDictionary<NSArray *,NSDictionary *> *contentLayouts;
@property (nonatomic, strong) NSData *clientPendingForegroundPayload;
@property (nonatomic, strong) NSDate *clientPendingForegroundCapturedAt;
@property (nonatomic, assign) NSTimeInterval clientPendingForegroundDeadline;
@property (nonatomic, assign) BOOL clientForegroundDeliveryScheduled;
@property (nonatomic, assign) uint64_t clientPendingForegroundGeneration;
@property (nonatomic, assign) uint64_t clientDeliveredForegroundGeneration;
@end

@implementation MFBridgeForegroundState
@end

// keyboard: latest state and dismissal, the client's fetch queue, bundle and retry cycle
@interface MFBridgeKeyboardState : NSObject
@property (nonatomic, strong) NSDictionary<NSString *, id> *latestKeyboardState;
@property (nonatomic, strong) NSDictionary<NSString *, id> *latestKeyboardDismissal;
@property (nonatomic, strong) NSString *clientLastKeyboardDismissalIdentifier;
@property (nonatomic, strong) NSDictionary<NSString *, id> *clientLatestKeyboardState;
@property (nonatomic, strong) dispatch_queue_t clientFetchQueue;
@property (nonatomic, strong) NSString *clientBundleIdentifier;
@property (nonatomic, assign) BOOL clientStarted;
@property (nonatomic, assign) BOOL stateFetchScheduled;
@property (nonatomic, assign) NSUInteger stateFetchCycle;
@property (nonatomic, assign) BOOL stateFetchInSlowTail;
@end

@implementation MFBridgeKeyboardState
@end

// diagnostics: the pulse queue and pending count, the camera state provider
@interface MFBridgeDiagnosticsState : NSObject
@property (nonatomic, copy) NSDictionary *(^cameraStateProvider)(void);
@property (nonatomic, strong) dispatch_queue_t diagnosticQueue;
@property (nonatomic, assign) NSUInteger diagnosticPending;
@end

@implementation MFBridgeDiagnosticsState
@end

static MFBridgePortState *MFBridgePort(void) {
    static MFBridgePortState *state;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ state = [MFBridgePortState new]; });
    return state;
}

static MFBridgeBarrageState *MFBridgeBarrage(void) {
    static MFBridgeBarrageState *state;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ state = [MFBridgeBarrageState new]; });
    return state;
}

static MFBridgeForegroundState *MFBridgeForeground(void) {
    static MFBridgeForegroundState *state;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ state = [MFBridgeForegroundState new]; });
    return state;
}

static MFBridgeKeyboardState *MFBridgeKeyboard(void) {
    static MFBridgeKeyboardState *state;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ state = [MFBridgeKeyboardState new]; });
    return state;
}

static MFBridgeDiagnosticsState *MFBridgeDiagnostics(void) {
    static MFBridgeDiagnosticsState *state;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ state = [MFBridgeDiagnosticsState new]; });
    return state;
}

static NSDictionary *MFBridgeDiagnosticPulse(id value, NSDate *now) {
    if(![value isKindOfClass:NSDictionary.class])return nil;
    NSString *bundle=value[@"bundleIdentifier"],*scene=value[@"sceneIdentifier"],*reason=value[@"reason"];
    NSNumber *pid=value[@"sourcePID"],*sequence=value[@"sequence"];NSDate *date=value[@"capturedAt"];
    if(![bundle isKindOfClass:NSString.class]||bundle.length==0||bundle.length>256||
       ![scene isKindOfClass:NSString.class]||scene.length>256||
       ![reason isKindOfClass:NSString.class]||reason.length==0||reason.length>64||
       ![pid isKindOfClass:NSNumber.class]||pid.doubleValue<=0||pid.doubleValue>INT_MAX||floor(pid.doubleValue)!=pid.doubleValue||
       ![sequence isKindOfClass:NSNumber.class]||sequence.doubleValue<=0||!isfinite(sequence.doubleValue)||floor(sequence.doubleValue)!=sequence.doubleValue||
       ![date isKindOfClass:NSDate.class]||[now timeIntervalSinceDate:date]>2||[date timeIntervalSinceDate:now]>.5)return nil;
    NSSet *reasons=[NSSet setWithArray:@[@"client-start",@"app-launched",@"app-active",@"app-inactive",@"app-background",
        @"scene-active",@"scene-inactive",@"window-key",@"capture-start-request",@"capture-start-return",@"capture-stop-return",
        @"capture-running",@"capture-stopped",@"capture-interrupted",@"capture-resumed",@"capture-error",@"capture-settled",@"url-request",@"url-completion"]];
    if(![reasons containsObject:reason])return nil;
    return @{@"bundleIdentifier":bundle,@"sceneIdentifier":scene,@"reason":reason,@"sourcePID":pid,@"sequence":sequence,@"capturedAt":date};
}
static const CFIndex MFBridgeMaximumForegroundStatePayloadBytes = 4096;
static const NSTimeInterval MFBridgePayloadLifetime = 3.0;
static const NSUInteger MFBridgeMaximumBufferedEvents = 40;

// Dynamic loading/profile application must not run while the bridge state
// lock is held. It can enter dyld/libSandy and re-enter injected code.
// A tapped barrage names only identifiers; anything else, or a stale sample, is dropped.
static NSDictionary<NSString *, id> *MFBridgeAcceptedBarrageOpenRequest(id decoded, NSDate *now) {
    if (![decoded isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *candidate = decoded;
    NSString *eventIdentifier = candidate[@"eventIdentifier"];
    NSString *sectionIdentifier = candidate[@"sectionIdentifier"];
    NSString *bundleIdentifier = candidate[@"bundleIdentifier"];
    NSDate *sentAt = candidate[@"sentAt"];
    if (![eventIdentifier isKindOfClass:NSString.class] || eventIdentifier.length == 0 || eventIdentifier.length > 256 ||
        ![sectionIdentifier isKindOfClass:NSString.class] || sectionIdentifier.length == 0 || sectionIdentifier.length > 255 ||
        ![bundleIdentifier isKindOfClass:NSString.class] || bundleIdentifier.length == 0 || bundleIdentifier.length > 255 ||
        ![sentAt isKindOfClass:NSDate.class]) return nil;
    NSTimeInterval age = [now timeIntervalSinceDate:sentAt];
    if (age > MFBridgeBarrageOpenMaximumAgeSeconds || age < -MFBridgeBarrageOpenMaximumAgeSeconds) return nil;
    return @{@"eventIdentifier": eventIdentifier, @"sectionIdentifier": sectionIdentifier,
             @"bundleIdentifier": bundleIdentifier, @"sentAt": sentAt};
}
static NSString *MFBridgeBarrageInvalidationName(NSString *bundle) {
    return [@"com.xcode.meiflow.barrage-revoke." stringByAppendingString:bundle ?: @""];
}
static BOOL MFBridgeBarrageAllowed(NSString *bundle) {
    BOOL allowed = bundle.length > 0 && MFBridgeBarrage().eligibilityProvider != nil &&
        MFBridgeBarrage().eligibilityProvider(bundle);
    if (bundle.length > 0) {
        if (!MFBridgeBarrage().eligibility) MFBridgeBarrage().eligibility = [NSMutableDictionary new];
        MFBridgeBarrage().eligibility[bundle] = @(allowed);
    }
    return allowed;
}
NSNotificationName const MFInterprocessContentLayoutDidChangeNotification = MF_NS(MF_NOTIFICATION_CONTENT_LAYOUT_CHANGED);
// The bridge lock protects only this latest-value mailbox and scheduling
// ownership. The state queue performs loading and IPC outside that lock.
static NSUInteger const MFBridgeKeyboardStateMaximumFetchAttempts = 4;
static NSTimeInterval const MFBridgeKeyboardStateFetchRetryInterval = 0.10;
// B29 (444): SpringBoard answers the port from its main run loop, which a
// shrink or open hand-over keeps busy longer than the fast budget. A slow tail
// keeps asking; a fresh signal during the tail starts a new fast cycle at once.
static const NSTimeInterval MFBridgeKeyboardStateSlowRetryIntervals[] = {0.5, 1.0, 2.0};
static const NSUInteger MFBridgeKeyboardStateSlowRetryCount = 3;

NSNotificationName const MFInterprocessForegroundStateDidChangeNotification =
    MF_NS(MF_NOTIFICATION_FOREGROUND_STATE_CHANGED);
NSNotificationName const
    MFInterprocessKeyboardExternalizationStateDidChangeNotification =
        MF_NS(MF_NOTIFICATION_KEYBOARD_STATE_CHANGED);
NSNotificationName const MFInterprocessKeyboardFrameDidChangeNotification =
    MF_NS(MF_NOTIFICATION_KEYBOARD_FRAME_CHANGED);
NSNotificationName const MFInterprocessKeyboardDismissalRequestedNotification =
    MF_NS(MF_NOTIFICATION_KEYBOARD_DISMISS_REQUESTED);
static CFStringRef const MFInterprocessKeyboardDismissDarwinNotificationName =
    CFSTR("com.xcode.meiflow.keyboard-dismiss");

static const NSTimeInterval MFBridgeForegroundMaximumCaptureAge = 2.0;
static const NSTimeInterval MFBridgeForegroundMaximumFutureSkew = 0.5;
static const NSTimeInterval MFBridgeForegroundDeliveryLifetime = 1.5;
static const NSTimeInterval MFBridgeForegroundDeliveryRetryInterval = 0.10;
static const double MFBridgeForegroundMaximumDimension = 10000.0;
static const NSTimeInterval MFInterprocessKeyboardMaximumFutureSkew = 0.5;
static const NSTimeInterval MFInterprocessKeyboardDismissalLifetime = 2.0;
// A dismissal issued for a fullscreen App about to shrink: no externalization
// session exists yet, so the command is validated by bundle and freshness only.
static NSString *const MFInterprocessKeyboardDismissalShrinkScope = @"fullscreen-shrink";

static BOOL MFBridgeBooleanNumberIsValid(NSNumber *value) {
    if (![value isKindOfClass:NSNumber.class]) {
        return NO;
    }
    double numericValue = value.doubleValue;
    return isfinite(numericValue) &&
        (numericValue == 0.0 || numericValue == 1.0);
}

static BOOL MFBridgeDimensionNumberIsValid(NSNumber *value) {
    if (![value isKindOfClass:NSNumber.class]) {
        return NO;
    }
    double numericValue = value.doubleValue;
    return isfinite(numericValue) && numericValue >= 0.0 &&
        numericValue <= MFBridgeForegroundMaximumDimension;
}

static BOOL MFBridgeUnsignedGenerationNumberIsValid(NSNumber *value) {
    if (![value isKindOfClass:NSNumber.class]) {
        return NO;
    }
    double numericValue = value.doubleValue;
    return isfinite(numericValue) && numericValue >= 1.0 &&
        numericValue <= 9007199254740991.0 &&
        floor(numericValue) == numericValue;
}

NSDictionary<NSString *, id> *MFInterprocessAcceptedForegroundStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *previousState,
    NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![receivedAt isKindOfClass:NSDate.class]) {
        return nil;
    }

    NSString *bundleIdentifier =
        [candidate[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"bundleIdentifier"] : nil;
    NSString *sceneIdentifier =
        [candidate[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"sceneIdentifier"] : nil;
    NSNumber *active = candidate[@"active"];
    NSNumber *landscape = candidate[@"landscape"];
    NSNumber *interfaceOrientation = candidate[@"interfaceOrientation"];
    NSNumber *width = candidate[@"width"];
    NSNumber *height = candidate[@"height"];
    NSNumber *geometryGeneration = candidate[@"geometryGeneration"];
    NSDate *capturedAt =
        [candidate[@"capturedAt"] isKindOfClass:NSDate.class]
            ? candidate[@"capturedAt"] : nil;
    if (bundleIdentifier.length == 0 || bundleIdentifier.length > 255 ||
        [bundleIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet].location !=
                NSNotFound ||
        !MFBridgeBooleanNumberIsValid(active) ||
        !MFBridgeBooleanNumberIsValid(landscape) ||
        ![interfaceOrientation isKindOfClass:NSNumber.class] ||
        !MFBridgeDimensionNumberIsValid(width) ||
        !MFBridgeDimensionNumberIsValid(height) ||
        !MFBridgeUnsignedGenerationNumberIsValid(geometryGeneration) ||
        capturedAt == nil) {
        return nil;
    }

    NSTimeInterval captureAge = [receivedAt timeIntervalSinceDate:capturedAt];
    if (!isfinite(captureAge) ||
        captureAge < -MFBridgeForegroundMaximumFutureSkew ||
        captureAge > MFBridgeForegroundMaximumCaptureAge) {
        return nil;
    }

    BOOL isActive = active.boolValue;
    BOOL isLandscape = landscape.boolValue;
    double orientationNumericValue = interfaceOrientation.doubleValue;
    if (!isfinite(orientationNumericValue) ||
        floor(orientationNumericValue) != orientationNumericValue ||
        orientationNumericValue < 0.0 || orientationNumericValue > 4.0) {
        return nil;
    }
    NSInteger orientationValue = (NSInteger)orientationNumericValue;
    double widthValue = width.doubleValue;
    double heightValue = height.doubleValue;
    if (isActive) {
        BOOL orientationLandscape = orientationValue == 3 ||
            orientationValue == 4;
        BOOL orientationPortrait = orientationValue == 1 ||
            orientationValue == 2;
        if (sceneIdentifier.length == 0 || sceneIdentifier.length > 512 ||
            [sceneIdentifier rangeOfCharacterFromSet:
                NSCharacterSet.whitespaceAndNewlineCharacterSet].location !=
                    NSNotFound ||
            widthValue <= 0.0 || heightValue <= 0.0 ||
            isLandscape != (widthValue > heightValue) ||
            (!orientationLandscape && !orientationPortrait)) {
            return nil;
        }
    } else if (sceneIdentifier.length != 0 || orientationValue != 0 ||
            isLandscape || widthValue != 0.0 || heightValue != 0.0) {
        return nil;
    }

    NSDate *previousDate =
        [previousState[@"capturedAt"] isKindOfClass:NSDate.class]
            ? previousState[@"capturedAt"] : nil;
    if (previousDate != nil &&
        [capturedAt compare:previousDate] == NSOrderedAscending) {
        return nil;
    }
    NSString *previousBundle =
        [previousState[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? previousState[@"bundleIdentifier"] : @"";
    if (!isActive &&
        (previousBundle.length == 0 ||
         ![previousBundle isEqualToString:bundleIdentifier])) {
        return nil;
    }

    NSDictionary *contentLayout = isActive ? MFContentLayoutNormalize(candidate[@"contentLayout"]) : nil;
    MFContentLayoutGeometry contentGeometry=MFContentLayoutParse(contentLayout);
    if(contentGeometry.valid && (fabs(contentGeometry.windowBounds.size.width-widthValue)>.5 ||
       fabs(contentGeometry.windowBounds.size.height-heightValue)>.5))contentLayout=nil;
    NSMutableDictionary *accepted = [@{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier ?: @"",
        @"active": @(isActive),
        @"landscape": @(isLandscape),
        @"interfaceOrientation": @(orientationValue),
        @"width": @(widthValue),
        @"height": @(heightValue),
        @"geometryGeneration": geometryGeneration,
        @"capturedAt": capturedAt,
        @"receivedAt": receivedAt
    } mutableCopy];
    if(contentLayout)accepted[@"contentLayout"]=contentLayout;
    return accepted;
}

BOOL MFInterprocessForegroundStateSemanticallyEqual(
    NSDictionary<NSString *, id> *first,
    NSDictionary<NSString *, id> *second
) {
    if (![first isKindOfClass:NSDictionary.class] ||
        ![second isKindOfClass:NSDictionary.class]) {
        return NO;
    }
    NSString *firstBundle =
        [first[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            first[@"bundleIdentifier"] : @"";
    NSString *secondBundle =
        [second[@"bundleIdentifier"] isKindOfClass:NSString.class] ?
            second[@"bundleIdentifier"] : @"";
    NSString *firstScene =
        [first[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            first[@"sceneIdentifier"] : @"";
    NSString *secondScene =
        [second[@"sceneIdentifier"] isKindOfClass:NSString.class] ?
            second[@"sceneIdentifier"] : @"";
    BOOL sameContentLayout = first[@"contentLayout"] == second[@"contentLayout"] ||
        [first[@"contentLayout"] isEqual:second[@"contentLayout"]];
    return sameContentLayout && [firstBundle isEqualToString:secondBundle] &&
        [firstScene isEqualToString:secondScene] &&
        [first[@"active"] boolValue] == [second[@"active"] boolValue] &&
        [first[@"landscape"] boolValue] ==
            [second[@"landscape"] boolValue] &&
        [first[@"interfaceOrientation"] integerValue] ==
            [second[@"interfaceOrientation"] integerValue] &&
        [first[@"width"] doubleValue] ==
            [second[@"width"] doubleValue] &&
        [first[@"height"] doubleValue] ==
            [second[@"height"] doubleValue] &&
        [first[@"geometryGeneration"] unsignedLongLongValue] ==
            [second[@"geometryGeneration"] unsignedLongLongValue];
}

NSDictionary<NSString *, id> *
MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *previousState,
    NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![receivedAt isKindOfClass:NSDate.class]) {
        return nil;
    }
    NSString *bundleIdentifier =
        [candidate[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"bundleIdentifier"] : nil;
    NSString *sceneIdentifier =
        [candidate[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"sceneIdentifier"] : nil;
    NSString *serverIdentifier =
        [candidate[@"serverIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"serverIdentifier"] : nil;
    NSNumber *active = candidate[@"active"];
    NSNumber *generation = candidate[@"generation"];
    NSDate *publishedAt =
        [candidate[@"publishedAt"] isKindOfClass:NSDate.class]
            ? candidate[@"publishedAt"] : nil;
    double generationValue = [generation isKindOfClass:NSNumber.class]
        ? generation.doubleValue : NAN;
    BOOL bundleValid = bundleIdentifier != nil &&
        bundleIdentifier.length <= 255 &&
        [bundleIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet].location ==
                NSNotFound;
    BOOL sceneValid = sceneIdentifier != nil &&
        sceneIdentifier.length <= 512 &&
        [sceneIdentifier rangeOfCharacterFromSet:
            NSCharacterSet.newlineCharacterSet].location == NSNotFound;
    if (!bundleValid || !sceneValid || serverIdentifier.length == 0 ||
        serverIdentifier.length > 128 ||
        !MFBridgeBooleanNumberIsValid(active) ||
        ![generation isKindOfClass:NSNumber.class] ||
        !isfinite(generationValue) || generationValue < 0.0 ||
        generationValue > 9007199254740991.0 ||
        floor(generationValue) != generationValue || publishedAt == nil) {
        return nil;
    }
    NSTimeInterval futureSkew = [publishedAt timeIntervalSinceDate:receivedAt];
    if (!isfinite(futureSkew) ||
        futureSkew > MFInterprocessKeyboardMaximumFutureSkew) {
        return nil;
    }
    if (active.boolValue) {
        if (bundleIdentifier.length == 0 || sceneIdentifier.length == 0) {
            return nil;
        }
    } else if (sceneIdentifier.length != 0) {
        return nil;
    }

    NSNumber *previousGeneration =
        [previousState[@"generation"] isKindOfClass:NSNumber.class]
            ? previousState[@"generation"] : nil;
    NSString *previousServerIdentifier =
        [previousState[@"serverIdentifier"] isKindOfClass:NSString.class]
            ? previousState[@"serverIdentifier"] : @"";
    if (previousGeneration != nil &&
        [previousServerIdentifier isEqualToString:serverIdentifier] &&
        generation.unsignedLongLongValue <=
            previousGeneration.unsignedLongLongValue) {
        return nil;
    }
    return @{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"serverIdentifier": serverIdentifier,
        @"active": @(active.boolValue),
        @"generation": @(generation.unsignedLongLongValue),
        @"publishedAt": publishedAt,
        @"receivedAt": receivedAt
    };
}

NSDictionary<NSString *, id> *MFInterprocessAcceptedKeyboardFrameCandidate(
    NSDictionary<NSString *, id> *candidate,
    NSDictionary<NSString *, id> *keyboardState,
    NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![keyboardState[@"active"] boolValue]) {
        return nil;
    }
    NSString *bundleIdentifier =
        [candidate[@"bundleIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"bundleIdentifier"] : @"";
    NSString *sceneIdentifier =
        [candidate[@"sceneIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"sceneIdentifier"] : @"";
    NSString *serverIdentifier =
        [candidate[@"serverIdentifier"] isKindOfClass:NSString.class]
            ? candidate[@"serverIdentifier"] : @"";
    NSNumber *generation = candidate[@"generation"];
    NSNumber *visible = candidate[@"visible"];
    NSNumber *x = candidate[@"x"];
    NSNumber *y = candidate[@"y"];
    NSNumber *width = candidate[@"width"];
    NSNumber *height = candidate[@"height"];
    NSNumber *duration = candidate[@"duration"];
    NSNumber *curve = candidate[@"curve"];
    NSDate *capturedAt =
        [candidate[@"capturedAt"] isKindOfClass:NSDate.class]
            ? candidate[@"capturedAt"] : nil;
    if (![x isKindOfClass:NSNumber.class] ||
        ![y isKindOfClass:NSNumber.class] ||
        ![width isKindOfClass:NSNumber.class] ||
        ![height isKindOfClass:NSNumber.class]) {
        return nil;
    }
    NSArray<NSNumber *> *geometry = @[x, y, width, height];
    for (NSNumber *number in geometry) {
        if (![number isKindOfClass:NSNumber.class] ||
            !isfinite(number.doubleValue) ||
            fabs(number.doubleValue) > MFBridgeForegroundMaximumDimension) {
            return nil;
        }
    }
    double generationValue = [generation isKindOfClass:NSNumber.class]
        ? generation.doubleValue : NAN;
    NSTimeInterval captureAge = capturedAt == nil ? INFINITY :
        [receivedAt timeIntervalSinceDate:capturedAt];
    if (![bundleIdentifier isEqualToString:
            keyboardState[@"bundleIdentifier"]] ||
        ![sceneIdentifier isEqualToString:
            keyboardState[@"sceneIdentifier"]] ||
        ![serverIdentifier isEqualToString:
            keyboardState[@"serverIdentifier"]] ||
        !isfinite(generationValue) || generationValue < 0.0 ||
        floor(generationValue) != generationValue ||
        generation.unsignedLongLongValue !=
            [keyboardState[@"generation"] unsignedLongLongValue] ||
        !MFBridgeBooleanNumberIsValid(visible) ||
        ![duration isKindOfClass:NSNumber.class] ||
        !isfinite(duration.doubleValue) || duration.doubleValue < 0.0 ||
        duration.doubleValue > 5.0 ||
        ![curve isKindOfClass:NSNumber.class] ||
        !isfinite(curve.doubleValue) ||
        floor(curve.doubleValue) != curve.doubleValue ||
        curve.integerValue < 0 || curve.integerValue > 10 ||
        width.doubleValue < 0.0 || height.doubleValue < 0.0 ||
        !isfinite(captureAge) ||
        captureAge < -MFInterprocessKeyboardMaximumFutureSkew ||
        captureAge > MFBridgeForegroundMaximumCaptureAge) {
        return nil;
    }
    NSMutableDictionary *accepted=[@{
        @"bundleIdentifier": bundleIdentifier,
        @"sceneIdentifier": sceneIdentifier,
        @"visible": @(visible.boolValue),
        @"x": @(x.doubleValue),
        @"y": @(y.doubleValue),
        @"width": @(width.doubleValue),
        @"height": @(height.doubleValue),
        @"duration": @(duration.doubleValue),
        @"curve": @(curve.integerValue),
        @"generation": @(generation.unsignedLongLongValue),
        @"capturedAt": capturedAt,
        @"receivedAt": receivedAt
    } mutableCopy];
    id space=candidate[@"frameCoordinateSpace"];
    if (space != nil) {
        NSNumber *rw=candidate[@"referenceWidth"],*rh=candidate[@"referenceHeight"];
        if (![space isEqual:@"client-keyboard-reference-v1"] ||
            ![rw isKindOfClass:NSNumber.class] || ![rh isKindOfClass:NSNumber.class] ||
            !isfinite(rw.doubleValue) || !isfinite(rh.doubleValue) || rw.doubleValue<=0 || rh.doubleValue<=0 ||
            rw.doubleValue>MFBridgeForegroundMaximumDimension || rh.doubleValue>MFBridgeForegroundMaximumDimension) return nil;
        accepted[@"frameCoordinateSpace"]=space;accepted[@"referenceWidth"]=rw;accepted[@"referenceHeight"]=rh;
    }
    return [accepted copy];
}

NSDictionary<NSString *, id> *MFInterprocessAcceptedKeyboardDismissalCandidate(
    NSDictionary<NSString *, id> *candidate, NSDictionary<NSString *, id> *keyboardState,
    NSString *clientBundleIdentifier, NSDate *receivedAt
) {
    if (![candidate isKindOfClass:NSDictionary.class] ||
        ![receivedAt isKindOfClass:NSDate.class] || clientBundleIdentifier.length == 0) return nil;
    BOOL shrinkScope = [candidate[@"scope"] isKindOfClass:NSString.class] &&
        [candidate[@"scope"] isEqualToString:MFInterprocessKeyboardDismissalShrinkScope];
    if (!shrinkScope &&
        (![keyboardState isKindOfClass:NSDictionary.class] ||
         !MFBridgeBooleanNumberIsValid(keyboardState[@"active"]) ||
         ![keyboardState[@"active"] boolValue])) return nil;
    NSMutableSet *keys = [NSMutableSet setWithArray:@[@"requestIdentifier", @"bundleIdentifier",
        @"sceneIdentifier", @"serverIdentifier", @"generation", @"requestedAt", @"expiresAt"]];
    if (shrinkScope) [keys addObject:@"scope"];
    if (![[NSSet setWithArray:candidate.allKeys] isEqual:keys]) return nil;
    for (NSString *key in @[@"requestIdentifier", @"bundleIdentifier", @"sceneIdentifier", @"serverIdentifier"]) {
        id value = candidate[key];
        BOOL emptyAllowed = shrinkScope && [key isEqualToString:@"sceneIdentifier"];
        if (![value isKindOfClass:NSString.class] || ([value length] == 0 && !emptyAllowed) || [value length] > 512) return nil;
    }
    if ([candidate[@"requestIdentifier"] length] != 36 ||
        [[NSUUID alloc] initWithUUIDString:candidate[@"requestIdentifier"]] == nil ||
        ![candidate[@"bundleIdentifier"] isEqual:clientBundleIdentifier]) return nil;
    if (!shrinkScope) {
        for (NSString *key in @[@"bundleIdentifier", @"sceneIdentifier", @"serverIdentifier"]) {
            if (![candidate[key] isEqual:keyboardState[key]]) return nil;
        }
    }
    NSNumber *generation = candidate[@"generation"];
    NSNumber *currentGeneration = shrinkScope ? generation : keyboardState[@"generation"];
    if (![generation isKindOfClass:NSNumber.class] || ![currentGeneration isKindOfClass:NSNumber.class]) return nil;
    double value = generation.doubleValue;
    if (!isfinite(value) || value < 0 || value > 9007199254740991.0 ||
        floor(value) != value || value != currentGeneration.doubleValue) return nil;
    NSDate *requestedAt = candidate[@"requestedAt"], *expiresAt = candidate[@"expiresAt"];
    if (![requestedAt isKindOfClass:NSDate.class] || ![expiresAt isKindOfClass:NSDate.class]) return nil;
    NSTimeInterval age = [receivedAt timeIntervalSinceDate:requestedAt];
    NSTimeInterval lifetime = [expiresAt timeIntervalSinceDate:requestedAt];
    if (!isfinite(age) || !isfinite(lifetime) || age < -MFInterprocessKeyboardMaximumFutureSkew ||
        lifetime <= 0 || lifetime > MFInterprocessKeyboardDismissalLifetime ||
        [expiresAt compare:receivedAt] != NSOrderedDescending) return nil;
    return [candidate copy];
}

static NSUInteger MFBridgeRemoveExpiredEventsLocked(void) {
    NSDate *now = [NSDate date];
    NSIndexSet *expiredIndexes = [MFBridgeBarrage().bufferedEvents
        indexesOfObjectsPassingTest:^BOOL(NSDictionary<NSString *,id> *event,
                                          __unused NSUInteger index,
                                          __unused BOOL *stop) {
            NSDate *expiration = event[@"bridgeExpiration"];
            return ![expiration isKindOfClass:NSDate.class] ||
                [expiration compare:now] != NSOrderedDescending;
        }];
    if (expiredIndexes.count > 0) {
        [MFBridgeBarrage().bufferedEvents removeObjectsAtIndexes:expiredIndexes];
    }
    return expiredIndexes.count;
}

static BOOL MFBridgeEnsureClientProfileApplied(void) {
    BOOL cameraProcess=[NSProcessInfo.processInfo.processName isEqual:@"mediaserverd"];
    if(cameraProcess)NSLog(@"[MeiFlow] camera-transport-stage profile-entry");
    BOOL shouldApply = NO;
    @synchronized (MFBridgePort()) {
        if (MFBridgePort().clientProfileApplied) {
            return YES;
        }
        if (MFBridgePort().clientProfileApplying) {
            return NO;
        }
        MFBridgePort().clientProfileApplying = YES;
        shouldApply = YES;
    }
    if (!shouldApply) {
        return NO;
    }

    // Keep dynamic loading and profile application outside the bridge state
    // lock. dyld/libSandy may execute constructors or re-enter injected code.
    if(cameraProcess)NSLog(@"[MeiFlow] camera-transport-stage loader-enter");
    MFSandboxProfileAttempt attempt;
    BOOL applied = MFSandboxApplyProfile(MF_SANDBOX_PROFILE_GLOBAL, &attempt);
    if(cameraProcess)NSLog(@"[MeiFlow] camera-transport-stage apply-return loaded=%d symbol=%d result=%d",
        attempt.libraryLoaded, attempt.symbolPresent, attempt.result);

    @synchronized (MFBridgePort()) {
        MFBridgePort().clientProfileApplied = applied;
        MFBridgePort().clientProfileApplying = NO;
    }
    if (!attempt.libraryLoaded) {
        NSLog(@"[MeiFlow] bridge event=libsandy-load-failed error=%s",
              dlerror());
    } else if (!attempt.symbolPresent) {
        NSLog(@"[MeiFlow] bridge event=libsandy-symbol-missing error=%s",
              dlerror());
    } else {
        NSLog(@"[MeiFlow] bridge event=libsandy-profile result=%d process=%@",
              attempt.result,
              NSProcessInfo.processInfo.processName);
    }
    return applied;
}

// Call with the bridge state lock held. Capture time is never refreshed by
// transport retries; the server remains the authority for Scene readiness.
static BOOL MFBridgePendingForegroundStateIsCurrent(void) {
    if (MFBridgeForeground().clientPendingForegroundPayload == nil ||
        MFBridgeForeground().clientPendingForegroundCapturedAt == nil ||
        NSProcessInfo.processInfo.systemUptime >=
            MFBridgeForeground().clientPendingForegroundDeadline) {
        return NO;
    }
    NSTimeInterval captureAge =
        -MFBridgeForeground().clientPendingForegroundCapturedAt.timeIntervalSinceNow;
    return isfinite(captureAge) &&
        captureAge >= -MFBridgeForegroundMaximumFutureSkew &&
        captureAge <= MFBridgeForegroundMaximumCaptureAge;
}

static void MFBridgeClearPendingForegroundState(void) {
    MFBridgeForeground().clientPendingForegroundPayload = nil;
    MFBridgeForeground().clientPendingForegroundCapturedAt = nil;
    MFBridgeForeground().clientPendingForegroundDeadline = 0;
    MFBridgeForeground().clientPendingForegroundGeneration = 0;
    MFBridgeForeground().clientForegroundDeliveryScheduled = NO;
}

static void MFBridgeAttemptPendingForegroundStateDelivery(void) {
    @synchronized (MFBridgeForeground()) {
        if (!MFBridgePendingForegroundStateIsCurrent()) {
            MFBridgeClearPendingForegroundState();
            return;
        }
    }

    BOOL profileApplied = MFBridgeEnsureClientProfileApplied();
    NSData *payload = nil;
    uint64_t generation = 0;
    @synchronized (MFBridgeForeground()) {
        // Loading may have taken time or allowed newer geometry to arrive.
        // Re-read the single latest sample before issuing the request.
        if (!MFBridgePendingForegroundStateIsCurrent()) {
            MFBridgeClearPendingForegroundState();
            return;
        }
        payload = MFBridgeForeground().clientPendingForegroundPayload;
        generation = MFBridgeForeground().clientPendingForegroundGeneration;
    }

    BOOL transportSucceeded = NO;
    if (profileApplied) {
        CFMessagePortRef remotePort = CFMessagePortCreateRemote(
            kCFAllocatorDefault, MFBridgePortName);
        if (remotePort != NULL) {
            BOOL canIssue;
            @synchronized (MFBridgeForeground()) {
                // Port lookup can block too. Claim the latest still-live sample
                // only after that boundary, immediately before issuing the send.
                canIssue = MFBridgePendingForegroundStateIsCurrent();
                if (canIssue) {
                    payload = MFBridgeForeground().clientPendingForegroundPayload;
                    generation = MFBridgeForeground().clientPendingForegroundGeneration;
                }
            }
            if (canIssue) {
                SInt32 status = CFMessagePortSendRequest(
                    remotePort,
                    MFBridgePublishForegroundStateMessageID,
                    (__bridge CFDataRef)payload,
                    0.20,
                    0.0,
                    NULL,
                    NULL
                );
                transportSucceeded = status == kCFMessagePortSuccess;
                if (!transportSucceeded) {
                    NSLog(@"[MeiFlow] bridge event=foreground-state-send-failed status=%d process=%@",
                          (int)status,
                          NSProcessInfo.processInfo.processName);
                }
            }
            CFRelease(remotePort);
        }
    }

    @synchronized (MFBridgeForeground()) {
        // CFMessagePort success ends transport retry only. It does not prove
        // the receiver accepted this sample or made a native Surface ready.
        // A sample arriving during the issued send retains its own lifetime.
        if (transportSucceeded &&
            MFBridgeForeground().clientPendingForegroundPayload == payload) {
            MFBridgeForeground().clientDeliveredForegroundGeneration = generation;
            MFBridgeClearPendingForegroundState();
            return;
        }
        if (!MFBridgePendingForegroundStateIsCurrent()) {
            MFBridgeClearPendingForegroundState();
            return;
        }
    }
    // One scheduled drain owns no old snapshot. A newer publication replaces
    // the mailbox without accumulating timer blocks or queued state copies.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
        (int64_t)(MFBridgeForegroundDeliveryRetryInterval * NSEC_PER_SEC)),
        MFBridgePort().clientStateQueue, ^{
            MFBridgeAttemptPendingForegroundStateDelivery();
        });
}

// The port's message handlers (audit D4, 2026-10-26): one function per
// message, the body the callback's branch had; registered in
// MFBridgeMessageHandlers, which the callback walks. Each returns the reply
// to send, or NULL for none.
typedef CFDataRef (*MFBridgeMessageHandler)(CFDataRef data);

// --- barrage events: the App publishes an open request, SpringBoard serves the buffered events.

static CFDataRef MFBridgeHandleBarrageOpen(CFDataRef data) {
    // Main run loop: the eligibility provider and the handler are main-thread owned.
    if (data == NULL || CFDataGetLength(data) > MFBridgeMaximumBarrageOpenPayloadBytes) return NULL;
    id decoded = [NSPropertyListSerialization propertyListWithData:(__bridge NSData *)data
        options:NSPropertyListImmutable format:NULL error:NULL];
    NSDictionary<NSString *, id> *request = MFBridgeAcceptedBarrageOpenRequest(decoded, [NSDate date]);
    void (^handler)(NSDictionary<NSString *, id> *) = nil;
    @synchronized (MFBridgeBarrage()) { handler = [MFBridgeBarrage().openRequestHandler copy]; }
    BOOL eligible = request != nil && MFBridgeBarrageAllowed(request[@"bundleIdentifier"]);
    NSLog(@"[MeiFlow] bridge event=barrage-open-request accepted=%d eligible=%d bundle=%@ section=%@",
          request != nil, eligible, request[@"bundleIdentifier"] ?: @"", request[@"sectionIdentifier"] ?: @"");
    if (eligible && handler != nil) handler(request);
    return NULL;
}

static CFDataRef MFBridgeHandleFetchEvents(CFDataRef data) {
    uint64_t lastSequence = 0;
    NSString *clientServerIdentifier = nil;
    NSString *clientBundle = nil;
    if (data != NULL) {
        id request = [NSPropertyListSerialization
            propertyListWithData:(__bridge NSData *)data
                         options:NSPropertyListImmutable
                          format:NULL
                           error:NULL];
        if ([request isKindOfClass:NSDictionary.class] &&
            [request[@"lastSequence"] isKindOfClass:NSNumber.class]) {
            lastSequence = [request[@"lastSequence"] unsignedLongLongValue];
            clientBundle = [request[@"bundleIdentifier"] isKindOfClass:NSString.class] ? request[@"bundleIdentifier"] : nil;
            clientServerIdentifier = [request[@"serverIdentifier"] isKindOfClass:NSString.class]
                ? request[@"serverIdentifier"] : nil;
        }
    }

    BOOL renderAllowed = MFBridgeBarrageAllowed(clientBundle);
    if (![clientServerIdentifier isEqualToString:MFBridgePort().serverIdentifier]) {
        lastSequence = 0;
    }
    NSMutableArray<NSDictionary<NSString *, id> *> *events = [NSMutableArray array];
    @synchronized (MFBridgeBarrage()) {
        MFBridgeRemoveExpiredEventsLocked();
        for (NSDictionary<NSString *, id> *event in MFBridgeBarrage().bufferedEvents) {
            if ([event[@"bridgeSequence"] unsignedLongLongValue] <= lastSequence) {
                continue;
            }
            // Keep the original deadline through the App main-queue handoff.
            if (renderAllowed) [events addObject:[event copy]];
        }
    }

    NSDictionary<NSString *, id> *response = @{
        @"serverIdentifier": MFBridgePort().serverIdentifier ?: @"",
        @"events": events,
        @"renderAllowed": @(renderAllowed),
        @"lastSequence": @(MFBridgeBarrage().nextSequence)
    };
    NSData *reply = [NSPropertyListSerialization dataWithPropertyList:response
                                                                format:NSPropertyListBinaryFormat_v1_0
                                                               options:0
                                                                 error:NULL];
    return reply.length == 0 ? NULL : CFBridgingRetain(reply);
}

// --- foreground state: the App publishes its window state and content layout.

static CFDataRef MFBridgeHandlePublishForegroundState(CFDataRef data) {
    if (data == NULL ||
        CFDataGetLength(data) > MFBridgeMaximumForegroundStatePayloadBytes) {
        return NULL;
    }
    id decoded = data == NULL ? nil : [NSPropertyListSerialization
        propertyListWithData:(__bridge NSData *)data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    if (![decoded isKindOfClass:NSDictionary.class]) {
        return NULL;
    }
    NSDictionary<NSString *, id> *candidate = decoded;
    NSDictionary<NSString *, id> *publishedState = nil;
    NSDictionary *contentState = MFInterprocessAcceptedForegroundStateCandidate(candidate,nil,[NSDate date]);
    if(!contentState[@"contentLayout"])contentState=nil;
    BOOL semanticStateChanged = NO;
    @synchronized (MFBridgeForeground()) {
        if(contentState) {
            if(!MFBridgeForeground().contentLayouts)MFBridgeForeground().contentLayouts=[NSMutableDictionary dictionary];
            NSArray *key=@[contentState[@"bundleIdentifier"],contentState[@"sceneIdentifier"],contentState[@"contentLayout"][@"sourcePID"]];
            NSDictionary *previous=MFBridgeForeground().contentLayouts[key];
            if(previous && ([contentState[@"geometryGeneration"]unsignedLongLongValue]<=[previous[@"geometryGeneration"]unsignedLongLongValue] ||
                [contentState[@"capturedAt"]compare:previous[@"capturedAt"]]==NSOrderedAscending))contentState=nil;
            else {
                MFBridgeForeground().contentLayouts[key]=contentState;
                if(MFBridgeForeground().contentLayouts.count>16) {
                    NSArray *oldest=nil;NSDate *date=nil;
                    for(NSArray *k in MFBridgeForeground().contentLayouts) {
                        NSDate *d=MFBridgeForeground().contentLayouts[k][@"receivedAt"];
                        if(!date||[d compare:date]==NSOrderedAscending){oldest=k;date=d;}
                    }
                    if(oldest)[MFBridgeForeground().contentLayouts removeObjectForKey:oldest];
                }
            }
        }
        publishedState = MFInterprocessAcceptedForegroundStateCandidate(
            candidate,
            MFBridgeForeground().latestForegroundState,
            [NSDate date]
        );
        if (publishedState != nil) {
            semanticStateChanged =
                !MFInterprocessForegroundStateSemanticallyEqual(
                    MFBridgeForeground().latestForegroundState,
                    publishedState
                );
            MFBridgeForeground().latestForegroundState = publishedState;
        }
    }
    if (publishedState != nil && semanticStateChanged) {
        [[NSNotificationCenter defaultCenter]
            postNotificationName:
                MFInterprocessForegroundStateDidChangeNotification
                          object:MFInterprocessBridgeCore.class
                        userInfo:publishedState];
        MFVerboseLog(@"[MeiFlow] bridge event=foreground-state bundle=%@ scene=%@ active=%@ landscape=%@ interfaceOrientation=%@ bounds=%@x%@ geometryGeneration=%@",
              publishedState[@"bundleIdentifier"],
              publishedState[@"sceneIdentifier"],
              [publishedState[@"active"] boolValue] ? @"yes" : @"no",
              [publishedState[@"landscape"] boolValue] ? @"yes" : @"no",
              publishedState[@"interfaceOrientation"],
              publishedState[@"width"],
              publishedState[@"height"],
              publishedState[@"geometryGeneration"]);
    }
    if(contentState) {
        NSLog(@"[MeiFlow] content-layout-received bundle=%@ scene=%@ pid=%@ generation=%@ matrix=%@",
            contentState[@"bundleIdentifier"],contentState[@"sceneIdentifier"],contentState[@"contentLayout"][@"sourcePID"],
            contentState[@"geometryGeneration"],contentState[@"contentLayout"][@"windowToScene"]);
        [[NSNotificationCenter defaultCenter] postNotificationName:MFInterprocessContentLayoutDidChangeNotification
            object:MFInterprocessBridgeCore.class userInfo:contentState];
    }
    return NULL;
}

// --- keyboard: frame publication, state fetch, dismissal fetch.

static CFDataRef MFBridgeHandlePublishKeyboardFrame(CFDataRef data) {
    if (data == NULL ||
        CFDataGetLength(data) > MFBridgeMaximumForegroundStatePayloadBytes) {
        return NULL;
    }
    id decoded = [NSPropertyListSerialization
        propertyListWithData:(__bridge NSData *)data
                     options:NSPropertyListImmutable
                      format:NULL
                       error:NULL];
    NSDictionary<NSString *, id> *accepted = nil;
    @synchronized (MFBridgeKeyboard()) {
        accepted = MFInterprocessAcceptedKeyboardFrameCandidate(
            decoded,
            MFBridgeKeyboard().latestKeyboardState,
            [NSDate date]
        );
    }
    if (accepted != nil) {
        [[NSNotificationCenter defaultCenter]
            postNotificationName:MFInterprocessKeyboardFrameDidChangeNotification
                          object:MFInterprocessBridgeCore.class
                        userInfo:accepted];
        MFVerboseLog(@"[MeiFlow] bridge event=keyboard-frame bundle=%@ visible=%@ frame={%@,%@,%@,%@} generation=%@",
              accepted[@"bundleIdentifier"],
              [accepted[@"visible"] boolValue] ? @"yes" : @"no",
              accepted[@"x"], accepted[@"y"], accepted[@"width"],
              accepted[@"height"], accepted[@"generation"]);
    }
    return NULL;
}

static CFDataRef MFBridgeHandleFetchKeyboardState(__unused CFDataRef data) {
    NSDictionary<NSString *, id> *state = nil;
    @synchronized (MFBridgeKeyboard()) {
        state = [MFBridgeKeyboard().latestKeyboardState copy];
    }
    NSData *reply = state.count == 0 ? nil :
        [NSPropertyListSerialization dataWithPropertyList:state
            format:NSPropertyListBinaryFormat_v1_0
            options:0
            error:NULL];
    return reply.length == 0 ? NULL : CFBridgingRetain(reply);
}

static CFDataRef MFBridgeHandleFetchKeyboardDismissal(__unused CFDataRef data) {
    NSDictionary *command = nil;
    @synchronized (MFBridgeKeyboard()) {
        // A shrink-scoped command names its own bundle; the fetching client
        // verifies that it is that bundle. The active-target command is
        // bound to the externalization owner as before.
        NSString *pendingBundle = [MFBridgeKeyboard().latestKeyboardDismissal[@"scope"]
                isEqual:MFInterprocessKeyboardDismissalShrinkScope] ?
            MFBridgeKeyboard().latestKeyboardDismissal[@"bundleIdentifier"] :
            MFBridgeKeyboard().latestKeyboardState[@"bundleIdentifier"];
        command = MFInterprocessAcceptedKeyboardDismissalCandidate(
            MFBridgeKeyboard().latestKeyboardDismissal, MFBridgeKeyboard().latestKeyboardState,
            pendingBundle ?: @"", [NSDate date]);
        if (command == nil) MFBridgeKeyboard().latestKeyboardDismissal = nil;
    }
    NSData *reply = command == nil ? nil : [NSPropertyListSerialization
        dataWithPropertyList:command format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    return reply.length == 0 ? NULL : CFBridgingRetain(reply);
}

// --- diagnostics: App pulses and the camera access state.

static CFDataRef MFBridgeHandleDiagnosticPulse(CFDataRef data) {
    if(data==NULL||CFDataGetLength(data)>2048)return NULL;
    id value=[NSPropertyListSerialization propertyListWithData:(__bridge NSData *)data options:NSPropertyListImmutable format:NULL error:nil];
    NSDictionary *pulse=MFBridgeDiagnosticPulse(value,NSDate.date);
    if(pulse)[NSNotificationCenter.defaultCenter postNotificationName:@"com.xcode.meiflow.app-diagnostic-pulse" object:nil userInfo:pulse];
    return NULL;
}

static CFDataRef MFBridgeHandleCameraAccessState(__unused CFDataRef data) {
    NSDictionary *(^provider)(void);@synchronized (MFBridgeDiagnostics()) {provider=[MFBridgeDiagnostics().cameraStateProvider copy];}
    NSDictionary *state=provider?provider():nil;if(!state)return NULL;
    NSData *reply=[NSPropertyListSerialization dataWithPropertyList:state format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
    return reply.length&&reply.length<=16384?CFBridgingRetain(reply):NULL;
}

static const struct {
    MFBridgeMessageID messageID;
    MFBridgeMessageHandler handler;
} MFBridgeMessageHandlers[] = {
    { MFBridgeFetchEventsMessageID, MFBridgeHandleFetchEvents },
    { MFBridgePublishForegroundStateMessageID, MFBridgeHandlePublishForegroundState },
    { MFBridgeFetchKeyboardStateMessageID, MFBridgeHandleFetchKeyboardState },
    { MFBridgePublishKeyboardFrameMessageID, MFBridgeHandlePublishKeyboardFrame },
    { MFBridgeFetchKeyboardDismissalMessageID, MFBridgeHandleFetchKeyboardDismissal },
    { MFBridgeDiagnosticPulseMessageID, MFBridgeHandleDiagnosticPulse },
    { MFBridgeCameraAccessStateMessageID, MFBridgeHandleCameraAccessState },
    { MFBridgeBarrageOpenMessageID, MFBridgeHandleBarrageOpen },
};

static CFDataRef MFBridgeServerCallback(__unused CFMessagePortRef local,
                                        SInt32 messageID,
                                        CFDataRef data,
                                        __unused void *info) {
    for (size_t index = 0;
         index < sizeof(MFBridgeMessageHandlers) / sizeof(MFBridgeMessageHandlers[0]);
         index += 1) {
        if (MFBridgeMessageHandlers[index].messageID == messageID) {
            return MFBridgeMessageHandlers[index].handler(data);
        }
    }
    return NULL;
}

static NSArray<NSDictionary<NSString *, id> *> *MFBridgeCopyEventsFromServer(
    uint64_t lastSequence, BOOL *renderAllowedOut
) {
    *renderAllowedOut = NO;
    CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                            MFBridgePortName);
    if (remotePort == NULL) {
        MFBridgePort().clientIPCFailureCount += 1;
        NSLog(@"[MeiFlow] bridge event=fetch-failed reason=no-port failures=%lu",
              (unsigned long)MFBridgePort().clientIPCFailureCount);
        return nil;
    }

    NSData *requestData = [NSPropertyListSerialization dataWithPropertyList:@{
        @"lastSequence": @(lastSequence),
        @"serverIdentifier": MFBridgeBarrage().clientBarrageServerIdentifier ?: @"",
        @"bundleIdentifier": MFBridgeBarrage().clientBarrageBundleIdentifier ?: @""
    } format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];

    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(remotePort,
                                             MFBridgeFetchEventsMessageID,
                                             (__bridge CFDataRef)requestData,
                                             0.35,
                                             0.35,
                                             kCFRunLoopDefaultMode,
                                             &replyData);
    CFRelease(remotePort);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        MFBridgePort().clientIPCFailureCount += 1;
        NSLog(@"[MeiFlow] bridge event=fetch-failed status=%d failures=%lu",
              (int)status,
              (unsigned long)MFBridgePort().clientIPCFailureCount);
        return nil;
    }

    NSData *payload = CFBridgingRelease(replyData);
    NSError *error = nil;
    id propertyList = [NSPropertyListSerialization propertyListWithData:payload
                                                                options:NSPropertyListImmutable
                                                                 format:NULL
                                                                  error:&error];
    NSDictionary *envelope = [propertyList isKindOfClass:NSDictionary.class] ? propertyList : nil;
    NSString *serverIdentifier = [envelope[@"serverIdentifier"] isKindOfClass:NSString.class]
        ? envelope[@"serverIdentifier"] : nil;
    NSArray *receivedEvents = envelope[@"events"];
    if ([[NSUUID alloc] initWithUUIDString:serverIdentifier ?: @""] == nil ||
        ![receivedEvents isKindOfClass:NSArray.class]) {
        NSLog(@"[MeiFlow] bridge event=decode-failed reason=event-envelope error=%@", error);
        return nil;
    }
    @synchronized (MFBridgeBarrage()) {
        if (![serverIdentifier isEqualToString:MFBridgeBarrage().clientBarrageServerIdentifier]) {
            MFBridgeBarrage().clientLastSequence = 0;
        }
        MFBridgeBarrage().clientBarrageServerIdentifier = [serverIdentifier copy];
    }
    *renderAllowedOut = MFBridgeBooleanNumberIsValid(envelope[@"renderAllowed"]) && [envelope[@"renderAllowed"] boolValue];
    // Advance even when denied, so floating-period events never replay on return.
    if ([envelope[@"lastSequence"] isKindOfClass:NSNumber.class])
        MFBridgeBarrage().clientLastSequence = MAX(MFBridgeBarrage().clientLastSequence, [envelope[@"lastSequence"] unsignedLongLongValue]);
    if (!*renderAllowedOut) return @[];
    NSMutableArray<NSDictionary<NSString *, id> *> *events = [NSMutableArray array];
    for (id event in receivedEvents) {
        if (![event isKindOfClass:NSDictionary.class]) continue;
        NSDate *expiration = event[@"bridgeExpiration"];
        if ([expiration isKindOfClass:NSDate.class] && [expiration timeIntervalSinceNow] > 0.0) {
            [events addObject:event];
        }
    }
    return events;
}

static NSDictionary<NSString *, id> *
MFBridgeCopyKeyboardPayloadFromServer(SInt32 messageID) {
    CFMessagePortRef remotePort = CFMessagePortCreateRemote(kCFAllocatorDefault,
                                                            MFBridgePortName);
    if (remotePort == NULL) {
        return nil;
    }
    CFDataRef replyData = NULL;
    SInt32 status = CFMessagePortSendRequest(
        remotePort,
        messageID,
        NULL,
        0.20,
        0.20,
        kCFRunLoopDefaultMode,
        &replyData
    );
    CFRelease(remotePort);
    if (status != kCFMessagePortSuccess || replyData == NULL) {
        if (replyData != NULL) {
            CFRelease(replyData);
        }
        return nil;
    }
    NSData *payload = CFBridgingRelease(replyData);
    if (payload.length > MFBridgeMaximumForegroundStatePayloadBytes) return nil;
    id decoded = [NSPropertyListSerialization propertyListWithData:payload
        options:NSPropertyListImmutable
        format:NULL
        error:NULL];
    return [decoded isKindOfClass:NSDictionary.class] ? decoded : nil;
}

static NSDictionary<NSString *, id> *MFBridgeCopyKeyboardStateFromServer(void) {
    return MFBridgeCopyKeyboardPayloadFromServer(MFBridgeFetchKeyboardStateMessageID);
}

static BOOL MFBridgeFetchKeyboardStateForClient(void) {
    if (!MFBridgeEnsureClientProfileApplied()) {
        return NO;
    }
    NSDictionary<NSString *, id> *candidate =
        MFBridgeCopyKeyboardStateFromServer();
    if (candidate == nil) {
        return NO;
    }
    // A valid unchanged/older reply needs no retry; malformed or absent data does.
    if (MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            candidate, nil, [NSDate date]) == nil) return NO;
    NSDictionary<NSString *, id> *accepted = nil;
    @synchronized (MFBridgeKeyboard()) {
        accepted = MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            candidate,
            MFBridgeKeyboard().clientLatestKeyboardState,
            [NSDate date]
        );
        if (accepted != nil) {
            MFBridgeKeyboard().clientLatestKeyboardState = accepted;
        }
    }
    if (accepted == nil) return YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter]
            postNotificationName:
                MFInterprocessKeyboardExternalizationStateDidChangeNotification
                          object:MFInterprocessBridgeCore.class
                        userInfo:accepted];
        MFVerboseLog(@"[MeiFlow] bridge event=keyboard-state-received processBundle=%@ targetBundle=%@ active=%@ generation=%@",
              MFBridgeKeyboard().clientBundleIdentifier ?: @"",
              accepted[@"bundleIdentifier"] ?: @"",
              [accepted[@"active"] boolValue] ? @"yes" : @"no",
              accepted[@"generation"] ?: @0);
    });
    return YES;
}

static void MFBridgeAttemptKeyboardStateFetch(NSUInteger attempt, NSUInteger cycle) {
    if (cycle != MFBridgeKeyboard().stateFetchCycle) {
        return;
    }
    if (MFBridgeFetchKeyboardStateForClient()) {
        MFBridgeKeyboard().stateFetchScheduled = NO;
        MFBridgeKeyboard().stateFetchInSlowTail = NO;
        return;
    }
    NSUInteger next = attempt + 1;
    NSTimeInterval delay;
    if (next < MFBridgeKeyboardStateMaximumFetchAttempts) {
        delay = MFBridgeKeyboardStateFetchRetryInterval;
    } else if (next - MFBridgeKeyboardStateMaximumFetchAttempts <
               MFBridgeKeyboardStateSlowRetryCount) {
        delay = MFBridgeKeyboardStateSlowRetryIntervals[
            next - MFBridgeKeyboardStateMaximumFetchAttempts];
        MFBridgeKeyboard().stateFetchInSlowTail = YES;
    } else {
        MFBridgeKeyboard().stateFetchScheduled = NO;
        MFBridgeKeyboard().stateFetchInSlowTail = NO;
        NSLog(@"[MeiFlow] bridge event=keyboard-state-fetch-exhausted attempts=%lu nextEventRequired=1",
            (unsigned long)next);
        return;
    }
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(delay * NSEC_PER_SEC)),
        MFBridgeKeyboard().clientFetchQueue, ^{
            MFBridgeAttemptKeyboardStateFetch(next, cycle);
        });
}

static void MFInterprocessKeyboardDarwinNotificationCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    [MFInterprocessBridgeCore refreshKeyboardExternalizationStateForClient];
}

static void MFInterprocessKeyboardDismissDarwinNotificationCallback(
    __unused CFNotificationCenterRef center,
    __unused void *observer,
    __unused CFStringRef name,
    __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    dispatch_async(MFBridgeKeyboard().clientFetchQueue, ^{
        if (!MFBridgeEnsureClientProfileApplied()) return;
        MFBridgeFetchKeyboardStateForClient();
        // SpringBoard answers this port from its main run loop, which a shrink
        // gesture keeps busy for hundreds of milliseconds; the command lives 2 s,
        // so a few short retries land it instead of losing the dismissal.
        NSDictionary *candidate = nil;
        NSUInteger attempts = 0;
        while (candidate == nil && attempts < 5) {
            if (attempts > 0) usleep(150000);
            attempts += 1;
            candidate = MFBridgeCopyKeyboardPayloadFromServer(MFBridgeFetchKeyboardDismissalMessageID);
        }
        if (candidate == nil) {
            NSLog(@"[MeiFlow] keyboard-client route=dismiss-fetch-exhausted attempts=%lu", (unsigned long)attempts);
        }
        NSDictionary *command = nil;
        @synchronized (MFBridgeKeyboard()) {
            command = MFInterprocessAcceptedKeyboardDismissalCandidate(candidate,
                MFBridgeKeyboard().clientLatestKeyboardState, MFBridgeKeyboard().clientBundleIdentifier ?: @"", [NSDate date]);
            NSString *requestID = command[@"requestIdentifier"];
            if ([requestID isEqual:MFBridgeKeyboard().clientLastKeyboardDismissalIdentifier]) command = nil;
            else if (command != nil) MFBridgeKeyboard().clientLastKeyboardDismissalIdentifier = requestID;
        }
        if (command == nil) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            [[NSNotificationCenter defaultCenter]
                postNotificationName:MFInterprocessKeyboardDismissalRequestedNotification
                              object:MFInterprocessBridgeCore.class
                            userInfo:command];
        });
    });
}

static void MFBridgeBarrageRevokeCallback(__unused CFNotificationCenterRef center,
    __unused void *observer, __unused CFStringRef name, __unused const void *object,
    __unused CFDictionaryRef userInfo) {
    [MFInterprocessBridgeCore invalidateClientBarrageRendering];
}

static void MFBridgeDarwinNotificationCallback(__unused CFNotificationCenterRef center,
    __unused void *observer, __unused CFStringRef name, __unused const void *object,
    __unused CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        MFInterprocessClientEligibilityHandler eligibility = MFBridgePort().clientEligibilityHandlerBlock;
        if (!eligibility || !eligibility()) return;
        NSUInteger generation = MFBridgeBarrage().clientBarrageRenderGeneration;
        dispatch_async(MFBridgePort().clientFetchQueue, ^{
            if (!MFBridgeEnsureClientProfileApplied()) return;
            BOOL allowed = NO;
            NSArray *events = MFBridgeCopyEventsFromServer(MFBridgeBarrage().clientLastSequence, &allowed);
            NSString *server = [MFBridgeBarrage().clientBarrageServerIdentifier copy];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (generation != MFBridgeBarrage().clientBarrageRenderGeneration) return;
                @synchronized (MFBridgeBarrage()) {
                    if (![server isEqualToString:MFBridgeBarrage().clientBarrageServerIdentifier]) return;
                }
                BOOL active = MFBridgePort().clientEligibilityHandlerBlock && MFBridgePort().clientEligibilityHandlerBlock();
                MFBridgeBarrage().clientBarrageRenderAllowed = allowed && active;
                [[NSNotificationCenter defaultCenter] postNotificationName:@"com.xcode.meiflow.barrage-render.changed" object:nil];
                if (!MFBridgeBarrage().clientBarrageRenderAllowed) return;
                for (NSDictionary *event in events) {
                    if (generation != MFBridgeBarrage().clientBarrageRenderGeneration || !MFBridgeBarrage().clientBarrageRenderAllowed) break;
                    if ([event[@"bridgeExpiration"] timeIntervalSinceNow] <= 0.0) continue;
                    if (MFBridgeBarrage().clientEventHandler) MFBridgeBarrage().clientEventHandler(event);
                }
            });
        });
    });
}

static void MFBridgeForegroundRefreshDarwinCallback(
    __unused CFNotificationCenterRef center, __unused void *observer,
    __unused CFStringRef name, __unused const void *object,
    __unused CFDictionaryRef userInfo
) {
    @synchronized (MFBridgeForeground()) {
        if (MFBridgeForeground().clientForegroundRefreshHandler == nil ||
            MFBridgeForeground().clientForegroundRefreshScheduled) return;
        MFBridgeForeground().clientForegroundRefreshScheduled = YES;
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        void (^handler)(void);
        @synchronized (MFBridgeForeground()) {
            MFBridgeForeground().clientForegroundRefreshScheduled = NO;
            handler = [MFBridgeForeground().clientForegroundRefreshHandler copy];
        }
        // This is a request to sample now, never a replay of an old payload.
        if (handler != nil) handler();
    });
}

@implementation MFInterprocessBridgeCore
+ (void)setCameraAccessStateProvider:(NSDictionary *(^)(void))provider {
    @synchronized (MFBridgeDiagnostics()){MFBridgeDiagnostics().cameraStateProvider=[provider copy];}
}
+ (NSDictionary *)copyCameraAccessStateForClient {
    MFVerboseLog(@"[MeiFlow] camera-transport-stage copy-entry");
    if(!MFBridgeEnsureClientProfileApplied())return nil;
    MFVerboseLog(@"[MeiFlow] camera-transport-stage profile-ready");
    CFMessagePortRef port=CFMessagePortCreateRemote(kCFAllocatorDefault,MFBridgePortName);
    MFVerboseLog(@"[MeiFlow] camera-transport-stage port-return available=%d",port!=NULL);if(!port)return nil;
    CFDataRef reply=NULL;
    SInt32 status=CFMessagePortSendRequest(port,MFBridgeCameraAccessStateMessageID,NULL,.10,.10,kCFRunLoopDefaultMode,&reply);
    MFVerboseLog(@"[MeiFlow] camera-transport-stage reply status=%d present=%d",(int)status,reply!=NULL);
    CFRelease(port);
    if(status!=kCFMessagePortSuccess||!reply){if(reply)CFRelease(reply);return nil;}
    NSData *data=CFBridgingRelease(reply);if(data.length>16384)return nil;
    id value=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:nil];
    if(![value isKindOfClass:NSDictionary.class])return nil;
    NSMutableDictionary *received=[value mutableCopy];
    received[@"cameraServerReplyReceivedAt"]=NSDate.date;
    return received;
}

+ (void)publishDiagnosticPulse:(NSDictionary *)value {
    NSDictionary *pulse=MFBridgeDiagnosticPulse(value,NSDate.date);if(!pulse)return;
    @synchronized (MFBridgeDiagnostics()) {
        if(MFBridgeDiagnostics().diagnosticPending>=4)return;
        if(!MFBridgeDiagnostics().diagnosticQueue)MFBridgeDiagnostics().diagnosticQueue=dispatch_queue_create("com.xcode.meiflow.diagnostic",DISPATCH_QUEUE_SERIAL);
        MFBridgeDiagnostics().diagnosticPending++;
    }
    dispatch_async(MFBridgeDiagnostics().diagnosticQueue,^{
        @try {
            if(!MFBridgeEnsureClientProfileApplied()||!MFBridgeDiagnosticPulse(pulse,NSDate.date))return;
            NSData *data=[NSPropertyListSerialization dataWithPropertyList:pulse format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
            CFMessagePortRef port=CFMessagePortCreateRemote(kCFAllocatorDefault,MFBridgePortName);
            if(!port)return;
            if(MFBridgeDiagnosticPulse(pulse,NSDate.date))CFMessagePortSendRequest(port,MFBridgeDiagnosticPulseMessageID,(__bridge CFDataRef)data,.20,0,NULL,NULL);
            CFRelease(port);
        } @finally { @synchronized (MFBridgeDiagnostics()) {MFBridgeDiagnostics().diagnosticPending--;} }
    });
}

+ (void)setBarrageOpenRequestHandler:(void (^)(NSDictionary<NSString *, id> *))handler {
    @synchronized (MFBridgeBarrage()) { MFBridgeBarrage().openRequestHandler = [handler copy]; }
}

+ (void)requestBarrageOpenWithEventIdentifier:(NSString *)eventIdentifier
                            sectionIdentifier:(NSString *)sectionIdentifier {
    if (eventIdentifier.length == 0 || sectionIdentifier.length == 0) return;
    NSDictionary *request = @{@"eventIdentifier": eventIdentifier, @"sectionIdentifier": sectionIdentifier,
                              @"bundleIdentifier": NSBundle.mainBundle.bundleIdentifier ?: @"", @"sentAt": [NSDate date]};
    @synchronized (MFBridgeBarrage()) {
        if (MFBridgeBarrage().openPending >= 2) return;
        if (!MFBridgeBarrage().openQueue) MFBridgeBarrage().openQueue = dispatch_queue_create("com.xcode.meiflow.barrage-open", DISPATCH_QUEUE_SERIAL);
        MFBridgeBarrage().openPending++;
    }
    dispatch_async(MFBridgeBarrage().openQueue, ^{
        @try {
            if (!MFBridgeEnsureClientProfileApplied()) {
                NSLog(@"[MeiFlow] barrage event=open-send-failed reason=no-profile section=%@", sectionIdentifier);
                return;
            }
            NSData *data = [NSPropertyListSerialization dataWithPropertyList:request format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
            CFMessagePortRef port = CFMessagePortCreateRemote(kCFAllocatorDefault, MFBridgePortName);
            if (!port) {
                NSLog(@"[MeiFlow] barrage event=open-send-failed reason=no-port section=%@", sectionIdentifier);
                return;
            }
            SInt32 status = CFMessagePortSendRequest(port, MFBridgeBarrageOpenMessageID, (__bridge CFDataRef)data, .25, 0, NULL, NULL);
            NSLog(@"[MeiFlow] barrage event=open-sent status=%d section=%@", (int)status, sectionIdentifier);
            CFRelease(port);
        } @finally { @synchronized (MFBridgeBarrage()) { MFBridgeBarrage().openPending--; } }
    });
}

+ (void)setBarrageEligibilityProvider:(BOOL (^)(NSString *))provider {
    MFBridgeBarrage().eligibilityProvider = [provider copy];
}
+ (void)setBarrageAudienceProvider:(BOOL (^)(void))provider {
    MFBridgeBarrage().audienceProvider = [provider copy];
}
+ (void)refreshBarrageEligibility {
    // Role/report callers may still be finishing their main-thread mutation.
    // Coalesce to its end; no polling and no notification payload is broadcast.
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self refreshBarrageEligibility]; }); return; }
    if (MFBridgeBarrage().refreshScheduled) return;
    MFBridgeBarrage().refreshScheduled = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        MFBridgeBarrage().refreshScheduled = NO;
        for (NSString *bundle in MFBridgeBarrage().eligibility.allKeys.copy) {
            BOOL wasAllowed = [MFBridgeBarrage().eligibility[bundle] boolValue];
            if (wasAllowed && !MFBridgeBarrageAllowed(bundle)) {
                CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                    (__bridge CFStringRef)MFBridgeBarrageInvalidationName(bundle), NULL, NULL, true);
                NSLog(@"[MeiFlow] barrage event=render-revoked bundle=%@ reason=not-system-fullscreen-landscape", bundle);
            }
        }
    });
}
+ (BOOL)clientMayRenderBarrage { return MFBridgeBarrage().clientBarrageRenderAllowed; }
+ (void)invalidateClientBarrageRendering {
    if (!NSThread.isMainThread) { dispatch_async(dispatch_get_main_queue(), ^{ [self invalidateClientBarrageRendering]; }); return; }
    MFBridgeBarrage().clientBarrageRenderAllowed = NO;
    MFBridgeBarrage().clientBarrageRenderGeneration += 1;
    [[NSNotificationCenter defaultCenter] postNotificationName:@"com.xcode.meiflow.barrage-render.changed" object:nil];
}


+ (BOOL)startServer {
    if (MFBridgePort().serverPort != NULL) {
        return YES;
    }
    MFBridgeBarrage().bufferedEvents = [NSMutableArray array];
    MFBridgePort().serverIdentifier = NSUUID.UUID.UUIDString;
    MFBridgeKeyboard().latestKeyboardState = @{
        @"bundleIdentifier": @"",
        @"sceneIdentifier": @"",
        @"serverIdentifier": MFBridgePort().serverIdentifier,
        @"active": @NO,
        @"generation": @0,
        @"publishedAt": [NSDate date],
        @"receivedAt": [NSDate date]
    };

    Boolean shouldFreeInfo = false;
    CFMessagePortContext context = {0, NULL, NULL, NULL, NULL};
    MFBridgePort().serverPort = CFMessagePortCreateLocal(kCFAllocatorDefault,
                                                  MFBridgePortName,
                                                  MFBridgeServerCallback,
                                                  &context,
                                                  &shouldFreeInfo);
    if (MFBridgePort().serverPort == NULL) {
        NSLog(@"[MeiFlow] bridge event=server-start-failed");
        return NO;
    }

    MFBridgePort().serverSource = CFMessagePortCreateRunLoopSource(kCFAllocatorDefault,
                                                            MFBridgePort().serverPort,
                                                            0);
    CFRunLoopAddSource(CFRunLoopGetMain(),
                       MFBridgePort().serverSource,
                       kCFRunLoopCommonModes);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        MFBridgeForegroundRefreshNotificationName, NULL, NULL, true);
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        MFInterprocessKeyboardStateNotificationName, NULL, NULL, true);
    NSLog(@"[MeiFlow] bridge event=server-started name=%@",
          (__bridge NSString *)MFBridgePortName);
    return YES;
}

+ (void)publishEventDictionary:(NSDictionary<NSString *, id> *)eventDictionary {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self publishEventDictionary:eventDictionary];
        });
        return;
    }

    // 2026-11-25 audit B41: an event published while the frontmost App may
    // not render barrage is never shown (a denied fetch still advances the
    // client's sequence), so it is not buffered and no App is woken for it.
    BOOL (^audienceProvider)(void) = MFBridgeBarrage().audienceProvider;
    if (audienceProvider != nil && !audienceProvider()) {
        MFVerboseLog(@"[MeiFlow] bridge event=publish-skipped id=%@ reason=no-eligible-foreground-app",
              eventDictionary[@"eventIdentifier"]);
        return;
    }

    uint64_t sequence = 0;
    NSUInteger bufferedCount = 0;
    NSUInteger expiredCount = 0;
    NSUInteger overflowCount = 0;
    NSData *encodedEvent = nil;
    @synchronized (MFBridgeBarrage()) {
        expiredCount = MFBridgeRemoveExpiredEventsLocked();
        sequence = ++MFBridgeBarrage().nextSequence;
        NSMutableDictionary<NSString *, id> *bufferedEvent = [eventDictionary mutableCopy];
        bufferedEvent[@"bridgeSequence"] = @(sequence);
        bufferedEvent[@"bridgeExpiration"] =
            [NSDate dateWithTimeIntervalSinceNow:MFBridgePayloadLifetime];
        encodedEvent = [NSPropertyListSerialization dataWithPropertyList:bufferedEvent
                                                                   format:NSPropertyListBinaryFormat_v1_0
                                                                  options:0
                                                                    error:NULL];
        if (encodedEvent.length == 0) {
            return;
        }
        [MFBridgeBarrage().bufferedEvents addObject:bufferedEvent];
        while (MFBridgeBarrage().bufferedEvents.count > MFBridgeMaximumBufferedEvents) {
            [MFBridgeBarrage().bufferedEvents removeObjectAtIndex:0];
            overflowCount += 1;
        }
        MFBridgeBarrage().expiredEventCountTotal += expiredCount;
        MFBridgeBarrage().overflowEventCountTotal += overflowCount;
        bufferedCount = MFBridgeBarrage().bufferedEvents.count;
    }
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                         MFBridgeEventNotificationName,
                                         NULL,
                                         NULL,
                                         true);
    MFVerboseLog(@"[MeiFlow] bridge event=published id=%@ sequence=%llu buffered=%lu bytes=%lu",
          eventDictionary[@"eventIdentifier"],
          (unsigned long long)sequence,
          (unsigned long)bufferedCount,
          (unsigned long)encodedEvent.length);
    if (expiredCount > 0 || overflowCount > 0) {
        NSLog(@"[MeiFlow] bridge event=buffer-pruned expired=%lu overflow=%lu expiredTotal=%lu overflowTotal=%lu",
              (unsigned long)expiredCount,
              (unsigned long)overflowCount,
              (unsigned long)MFBridgeBarrage().expiredEventCountTotal,
              (unsigned long)MFBridgeBarrage().overflowEventCountTotal);
    }

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                 (int64_t)(MFBridgePayloadLifetime * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        @synchronized (MFBridgeBarrage()) {
            NSUInteger removedCount = MFBridgeRemoveExpiredEventsLocked();
            if (removedCount > 0) {
                MFBridgeBarrage().expiredEventCountTotal += removedCount;
                NSLog(@"[MeiFlow] bridge event=buffer-expired count=%lu expiredTotal=%lu",
                      (unsigned long)removedCount,
                      (unsigned long)MFBridgeBarrage().expiredEventCountTotal);
            }
        }
    });
}

+ (void)startClientWithEligibilityHandler:(MFInterprocessClientEligibilityHandler)eligibilityHandler
                             eventHandler:(MFInterprocessEventHandler)eventHandler {
    @synchronized (MFBridgePort()) {
        if (MFBridgePort().clientStarted) {
            return;
        }
        MFBridgePort().clientStarted = YES;
        if (MFBridgePort().clientFetchQueue == nil) {
            MFBridgePort().clientFetchQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-fetch",
                DISPATCH_QUEUE_SERIAL
            );
        }
        MFBridgePort().clientEligibilityHandlerBlock = [eligibilityHandler copy];
    }
    @synchronized (MFBridgeBarrage()) {
        MFBridgeBarrage().clientBarrageBundleIdentifier = [NSBundle.mainBundle.bundleIdentifier copy];
        MFBridgeBarrage().clientEventHandler = [eventHandler copy];
    }
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                    NULL,
                                    MFBridgeDarwinNotificationCallback,
                                    MFBridgeEventNotificationName,
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        MFBridgeBarrageRevokeCallback, (__bridge CFStringRef)MFBridgeBarrageInvalidationName(NSBundle.mainBundle.bundleIdentifier),
        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
    NSLog(@"[MeiFlow] bridge event=client-started process=%@",
          NSProcessInfo.processInfo.processName);
}

+ (void)startForegroundStateRefreshClientWithHandler:(void (^)(void))handler {
    if (handler == nil) return;
    @synchronized (MFBridgeForeground()) {
        if (MFBridgeForeground().clientForegroundRefreshStarted) return;
        MFBridgeForeground().clientForegroundRefreshStarted = YES;
        MFBridgeForeground().clientForegroundRefreshHandler = [handler copy];
    }
    CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
        MFBridgeForegroundRefreshDarwinCallback, MFBridgeForegroundRefreshNotificationName,
        NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
}

+ (void)publishForegroundStateDictionary:
        (NSDictionary<NSString *, id> *)stateDictionary {
    if (![stateDictionary isKindOfClass:NSDictionary.class] ||
        stateDictionary.count == 0) {
        return;
    }
    dispatch_queue_t stateQueue = nil;
    @synchronized (MFBridgePort()) {
        if (MFBridgePort().clientStateQueue == nil) {
            MFBridgePort().clientStateQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-foreground-state",
                DISPATCH_QUEUE_SERIAL
            );
        }
        stateQueue = MFBridgePort().clientStateQueue;
    }
    NSMutableDictionary<NSString *, id> *filteredState =
        [NSMutableDictionary dictionaryWithCapacity:10];
    for (NSString *key in @[
        @"bundleIdentifier", @"sceneIdentifier", @"active", @"landscape",
        @"interfaceOrientation", @"width", @"height",
        @"geometryGeneration", @"capturedAt", @"contentLayout"
    ]) {
        id value = stateDictionary[key];
        if (value != nil) {
            filteredState[key] = value;
        }
    }
    NSData *payload = [NSPropertyListSerialization
        dataWithPropertyList:filteredState
                      format:NSPropertyListBinaryFormat_v1_0
                     options:0
                       error:NULL];
    NSDate *capturedAt =
        [filteredState[@"capturedAt"] isKindOfClass:NSDate.class] ?
            filteredState[@"capturedAt"] : nil;
    if (payload.length == 0 ||
        payload.length > MFBridgeMaximumForegroundStatePayloadBytes ||
        capturedAt == nil) {
        return;
    }
    @synchronized (MFBridgeForeground()) {
        MFBridgeForeground().clientPendingForegroundPayload = payload;
        NSNumber *generationValue = filteredState[@"geometryGeneration"];
        MFBridgeForeground().clientPendingForegroundGeneration =
            MFBridgeUnsignedGenerationNumberIsValid(generationValue) ?
                generationValue.unsignedLongLongValue : 0;
        MFBridgeForeground().clientPendingForegroundCapturedAt = [capturedAt copy];
        MFBridgeForeground().clientPendingForegroundDeadline =
            NSProcessInfo.processInfo.systemUptime +
                MFBridgeForegroundDeliveryLifetime;
        if (MFBridgeForeground().clientForegroundDeliveryScheduled) {
            return;
        }
        MFBridgeForeground().clientForegroundDeliveryScheduled = YES;
        dispatch_async(stateQueue, ^{
            MFBridgeAttemptPendingForegroundStateDelivery();
        });
    }
}

+ (BOOL)hasForegroundStateDeliveryForGeneration:(uint64_t)generation {
    @synchronized (MFBridgeForeground()) {
        return generation > 0 &&
            (MFBridgeForeground().clientDeliveredForegroundGeneration == generation ||
             (MFBridgeForeground().clientPendingForegroundGeneration == generation &&
              MFBridgeForeground().clientForegroundDeliveryScheduled &&
              MFBridgePendingForegroundStateIsCurrent()));
    }
}

+ (NSDictionary<NSString *, id> *)latestForegroundStateDictionary {
    @synchronized (MFBridgeForeground()) {
        return [MFBridgeForeground().latestForegroundState copy];
    }
}
+ (NSDictionary *)contentLayoutStateForBundle:(NSString *)bundle scene:(NSString *)scene pid:(NSInteger)pid {
    if(!bundle||!scene||pid<=0)return nil;
    @synchronized (MFBridgeForeground()) {
        NSDictionary *state=MFBridgeForeground().contentLayouts[@[bundle,scene,@(pid)]];
        NSDate *date=state[@"capturedAt"];
        return date&&-[date timeIntervalSinceNow]<=MFBridgeForegroundMaximumCaptureAge?[state copy]:nil;
    }
}

+ (void)publishKeyboardExternalizationStateDictionary:
        (NSDictionary<NSString *, id> *)stateDictionary {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self publishKeyboardExternalizationStateDictionary:
                stateDictionary];
        });
        return;
    }
    if (![stateDictionary isKindOfClass:NSDictionary.class] ||
        MFBridgePort().serverIdentifier.length == 0) {
        return;
    }
    NSMutableDictionary<NSString *, id> *candidate =
        [NSMutableDictionary dictionaryWithCapacity:6];
    for (NSString *key in @[
        @"bundleIdentifier", @"sceneIdentifier", @"active", @"generation",
        @"publishedAt"
    ]) {
        id value = stateDictionary[key];
        if (value != nil) {
            candidate[key] = value;
        }
    }
    candidate[@"serverIdentifier"] = MFBridgePort().serverIdentifier;
    NSDictionary<NSString *, id> *accepted = nil;
    @synchronized (MFBridgeKeyboard()) {
        accepted = MFInterprocessAcceptedKeyboardExternalizationStateCandidate(
            candidate,
            MFBridgeKeyboard().latestKeyboardState,
            [NSDate date]
        );
        if (accepted != nil) {
            MFBridgeKeyboard().latestKeyboardState = accepted;
        }
    }
    if (accepted == nil) {
        NSLog(@"[MeiFlow] bridge event=keyboard-state-rejected generation=%@",
              stateDictionary[@"generation"] ?: @0);
        return;
    }
    [[NSNotificationCenter defaultCenter]
        postNotificationName:
            MFInterprocessKeyboardExternalizationStateDidChangeNotification
                      object:MFInterprocessBridgeCore.class
                    userInfo:accepted];
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFInterprocessKeyboardStateNotificationName,
        NULL,
        NULL,
        true
    );
    MFVerboseLog(@"[MeiFlow] bridge event=keyboard-state-published bundle=%@ scene=%@ active=%@ generation=%@",
          accepted[@"bundleIdentifier"] ?: @"",
          accepted[@"sceneIdentifier"] ?: @"",
          [accepted[@"active"] boolValue] ? @"yes" : @"no",
          accepted[@"generation"] ?: @0);
}

+ (void)refreshKeyboardExternalizationStateForClient {
    if (MFBridgeKeyboard().clientFetchQueue == nil) return;
    dispatch_async(MFBridgeKeyboard().clientFetchQueue, ^{
        if (MFBridgeKeyboard().stateFetchScheduled &&
            !MFBridgeKeyboard().stateFetchInSlowTail) return;
        // A fast cycle shares concurrent signals; a signal that lands in the
        // slow tail means SpringBoard has new state now, so ask immediately and
        // let the pending tail block find a retired cycle.
        MFBridgeKeyboard().stateFetchScheduled = YES;
        MFBridgeKeyboard().stateFetchInSlowTail = NO;
        MFBridgeKeyboard().stateFetchCycle += 1;
        MFBridgeAttemptKeyboardStateFetch(0, MFBridgeKeyboard().stateFetchCycle);
    });
}

+ (void)startKeyboardExternalizationClientForBundleIdentifier:
        (NSString *)bundleIdentifier {
    NSString *normalized = [bundleIdentifier
        stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (normalized.length == 0 || normalized.length > 255 ||
        ![normalized isEqualToString:bundleIdentifier]) {
        return;
    }
    @synchronized (MFBridgeKeyboard()) {
        if (MFBridgeKeyboard().clientStarted) {
            return;
        }
        MFBridgeKeyboard().clientStarted = YES;
        MFBridgeKeyboard().clientBundleIdentifier = [normalized copy];
        MFBridgeKeyboard().clientFetchQueue = dispatch_queue_create(
            "com.xcode.meiflow.client-keyboard-state",
            DISPATCH_QUEUE_SERIAL
        );
    }
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFInterprocessKeyboardDarwinNotificationCallback,
        MFInterprocessKeyboardStateNotificationName,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    CFNotificationCenterAddObserver(
        CFNotificationCenterGetDarwinNotifyCenter(),
        NULL,
        MFInterprocessKeyboardDismissDarwinNotificationCallback,
        MFInterprocessKeyboardDismissDarwinNotificationName,
        NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately
    );
    [self refreshKeyboardExternalizationStateForClient];
    NSLog(@"[MeiFlow] bridge event=keyboard-client-started bundle=%@",
          normalized);
}

+ (void)publishKeyboardFrameDictionary:
        (NSDictionary<NSString *, id> *)frameDictionary {
    if (![frameDictionary isKindOfClass:NSDictionary.class]) {
        return;
    }
    @synchronized (MFBridgePort()) {
        if (MFBridgePort().clientStateQueue == nil) {
            MFBridgePort().clientStateQueue = dispatch_queue_create(
                "com.xcode.meiflow.client-foreground-state",
                DISPATCH_QUEUE_SERIAL
            );
        }
    }
    NSMutableDictionary<NSString *, id> *filtered =
        [NSMutableDictionary dictionaryWithCapacity:12];
    for (NSString *key in @[
        @"bundleIdentifier", @"sceneIdentifier", @"serverIdentifier",
        @"visible", @"x", @"y", @"width", @"height", @"duration",
        @"curve", @"generation", @"capturedAt",
        @"frameCoordinateSpace", @"referenceWidth", @"referenceHeight"
    ]) {
        id value = frameDictionary[key];
        if (value != nil) {
            filtered[key] = value;
        }
    }
    NSDictionary<NSString *, id> *snapshot = [filtered copy];
    dispatch_async(MFBridgePort().clientStateQueue, ^{
        if (!MFBridgeEnsureClientProfileApplied()) {
            return;
        }
        NSData *payload = [NSPropertyListSerialization
            dataWithPropertyList:snapshot
                          format:NSPropertyListBinaryFormat_v1_0
                         options:0
                           error:NULL];
        if (payload.length == 0 ||
            payload.length > MFBridgeMaximumForegroundStatePayloadBytes) {
            return;
        }
        CFMessagePortRef remotePort = CFMessagePortCreateRemote(
            kCFAllocatorDefault, MFBridgePortName);
        if (remotePort == NULL) {
            return;
        }
        SInt32 status = CFMessagePortSendRequest(
            remotePort,
            MFBridgePublishKeyboardFrameMessageID,
            (__bridge CFDataRef)payload,
            0.20,
            0.0,
            NULL,
            NULL
        );
        CFRelease(remotePort);
        if (status != kCFMessagePortSuccess) {
            NSLog(@"[MeiFlow] bridge event=keyboard-frame-send-failed status=%d process=%@",
                  (int)status,
                  NSProcessInfo.processInfo.processName);
        }
    });
}

+ (void)requestKeyboardDismissalForActiveTarget {
    NSDictionary<NSString *, id> *state = nil;
    @synchronized (MFBridgeKeyboard()) {
        state = [MFBridgeKeyboard().latestKeyboardState copy];
        if (![state[@"active"] boolValue] ||
            [state[@"bundleIdentifier"] length] == 0 || [state[@"sceneIdentifier"] length] == 0) return;
        NSDate *requestedAt = [NSDate date];
        MFBridgeKeyboard().latestKeyboardDismissal = @{
            @"requestIdentifier": NSUUID.UUID.UUIDString,
            @"bundleIdentifier": state[@"bundleIdentifier"], @"sceneIdentifier": state[@"sceneIdentifier"],
            @"serverIdentifier": state[@"serverIdentifier"], @"generation": state[@"generation"],
            @"requestedAt": requestedAt,
            @"expiresAt": [requestedAt dateByAddingTimeInterval:MFInterprocessKeyboardDismissalLifetime]
        };
    }
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFInterprocessKeyboardDismissDarwinNotificationName,
        NULL,
        NULL,
        true
    );
    NSLog(@"[MeiFlow] bridge event=keyboard-dismiss-requested bundle=%@ scene=%@ generation=%@",
          state[@"bundleIdentifier"] ?: @"",
          state[@"sceneIdentifier"] ?: @"",
          state[@"generation"] ?: @0);
}

+ (void)requestKeyboardDismissalForBundleIdentifier:(NSString *)bundleIdentifier
                                    sceneIdentifier:(NSString *)sceneIdentifier
                                             reason:(NSString *)reason {
    if (bundleIdentifier.length == 0 || bundleIdentifier.length > 255) return;
    NSDate *requestedAt = [NSDate date];
    NSString *serverIdentifier = MFBridgePort().serverIdentifier ?: @"springboard";
    @synchronized (MFBridgeKeyboard()) {
        MFBridgeKeyboard().latestKeyboardDismissal = @{
            @"requestIdentifier": NSUUID.UUID.UUIDString,
            @"bundleIdentifier": bundleIdentifier,
            @"sceneIdentifier": sceneIdentifier ?: @"",
            @"serverIdentifier": serverIdentifier,
            @"generation": @0,
            @"requestedAt": requestedAt,
            @"expiresAt": [requestedAt dateByAddingTimeInterval:MFInterprocessKeyboardDismissalLifetime],
            @"scope": MFInterprocessKeyboardDismissalShrinkScope
        };
    }
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(),
        MFInterprocessKeyboardDismissDarwinNotificationName,
        NULL,
        NULL,
        true
    );
    NSLog(@"[MeiFlow] bridge event=keyboard-dismiss-requested scope=%@ bundle=%@ scene=%@ reason=%@",
          MFInterprocessKeyboardDismissalShrinkScope, bundleIdentifier, sceneIdentifier ?: @"", reason ?: @"");
}

+ (NSDictionary<NSString *, id> *)
        latestKeyboardExternalizationStateDictionary {
    @synchronized (MFBridgeKeyboard()) {
        return [MFBridgeKeyboard().clientLatestKeyboardState copy];
    }
}

@end
